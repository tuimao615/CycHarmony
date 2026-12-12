import { http } from '@kit.NetworkKit';
import { util } from '@kit.ArkTS';
import { cryptoFramework } from '@kit.CryptoArchitectureKit';
import { DanmakuItem } from '../model/Types';

/**
 * 外部弹幕源（B 站 / 弹弹play）
 *
 * 两者都是「番剧名 + 集数」→ 剧集 id → 弹幕列表：
 * - B 站：search/all/v2 匿名可搜（实测 200，能拿到 media_bangumi 分组）
 *          → pgc/view/web/season?season_id= → episodes[].cid
 *          → comment.bilibili.com/{cid}.xml（免登录，实测 200，单集几万条）
 * - 弹弹play：开放弹幕网络，必须带 AppId/AppSecret 签名头（base64(sha256(AppId+Timestamp+Path+AppSecret))）
 *          → /api/v2/search/episodes → /api/v2/comment/{episodeId}
 */

const UA: string =
  'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36';

/** B 站番剧（搜索结果里的一条） */
export interface BiliSeason {
  seasonId: number;
  title: string;
  epCount: number;
}

/** B 站剧集：cid 就是弹幕池 id */
export interface BiliEpisode {
  index: number;
  cid: number;
  title: string;
}

/** 一整季（含每集 cid） */
export interface BiliSeasonDetail {
  seasonId: number;
  title: string;
  episodes: BiliEpisode[];
}

interface BiliSearchItem {
  title?: string;
  media_id?: number;
  season_id?: number;
  ep_size?: number;
}

interface BiliSearchGroup {
  result_type?: string;
  data?: BiliSearchItem[];
}

interface BiliSearchResp {
  code?: number;
  message?: string;
  data?: BiliSearchData;
}

interface BiliSearchData {
  result?: BiliSearchGroup[];
}

interface BiliEpRaw {
  id?: number;
  cid?: number;
  title?: string;
  long_title?: string;
}

interface BiliSeasonRaw {
  season_id?: number;
  title?: string;
  episodes?: BiliEpRaw[];
}

interface BiliSeasonResp {
  code?: number;
  message?: string;
  result?: BiliSeasonRaw;
}

interface DdpMatch {
  episodeId?: number;
  animeTitle?: string;
  episodeTitle?: string;
  typeDescription?: string;
}

interface DdpSearchResp {
  success?: boolean;
  errorCode?: number;
  errorMessage?: string;
  matches?: DdpMatch[];
  animes?: DdpMatch[];
}

/** 「测试连接」用的探测结果 */
interface DmProbe {
  code: number;
  text: string;
  hint: string;
}

interface DdpCommentRaw {
  cid?: number;
  p?: string;
  m?: string;
}

interface DdpCommentResp {
  count?: number;
  comments?: DdpCommentRaw[];
}

/** protobuf varint 读取结果 */
interface Varint {
  value: number;
  next: number;
}

export class ExternalDanmaku {
  /** 单集弹幕上限，防止 XML 里塞了几万条把内存拖爆 */
  private static readonly MAX_ITEM: number = 30000;

  // ---------- 公共 HTTP ----------

  private static async get(url: string, headers: Record<string, string>): Promise<string> {
    const client = http.createHttp();
    try {
      const resp = await client.request(url, {
        method: http.RequestMethod.GET,
        header: headers,
        expectDataType: http.HttpDataType.STRING,
        connectTimeout: 15000,
        readTimeout: 30000,
        usingCache: false
      });
      const text: string = resp.result as string;
      if (resp.responseCode < 200 || resp.responseCode >= 300) {
        throw new Error('HTTP ' + resp.responseCode + ExternalDanmaku.headerHint(resp.header));
      }
      return text;
    } finally {
      client.destroy();
    }
  }

  /** 服务端会把原因放在 x-error-message 里（弹弹play：Invalid AppId / Signature verification failed），原样带上便于定位 */
  private static headerHint(header: Object): string {
    if (header === undefined || header === null) {
      return '';
    }
    try {
      const h = header as Record<string, Object>;
      const v: Object = h['x-error-message'];
      if (v !== undefined && v !== null) {
        const s = v as string;
        if (s.length > 0) {
          return ' ' + s;
        }
      }
    } catch (e) {
      // ignore
    }
    return '';
  }

  /** 不抛异常的一版，给「测试连接」用：需要同时拿到状态码和服务端错误头 */
  private static async probe(url: string, headers: Record<string, string>): Promise<DmProbe> {
    const client = http.createHttp();
    try {
      const resp = await client.request(url, {
        method: http.RequestMethod.GET,
        header: headers,
        expectDataType: http.HttpDataType.STRING,
        connectTimeout: 15000,
        readTimeout: 20000,
        usingCache: false
      });
      const body: string = resp.result as string;
      return { code: resp.responseCode, text: body ?? '', hint: ExternalDanmaku.headerHint(resp.header).trim() };
    } catch (e) {
      return { code: -1, text: '', hint: (e as Error).message };
    } finally {
      client.destroy();
    }
  }

  private static async getBytes(url: string, headers: Record<string, string>): Promise<ArrayBuffer> {
    const client = http.createHttp();
    try {
      const resp = await client.request(url, {
        method: http.RequestMethod.GET,
        header: headers,
        expectDataType: http.HttpDataType.ARRAY_BUFFER,
        connectTimeout: 15000,
        readTimeout: 30000,
        usingCache: false
      });
      if (resp.responseCode < 200 || resp.responseCode >= 300) {
        throw new Error('HTTP ' + resp.responseCode);
      }
      return resp.result as ArrayBuffer;
    } finally {
      client.destroy();
    }
  }

  private static biliHeaders(): Record<string, string> {
    const h: Record<string, string> = {
      'User-Agent': UA,
      'Referer': 'https://www.bilibili.com/',
      'Accept': '*/*'
    };
    return h;
  }

  // ---------- B 站 ----------

  /** 按番剧名搜 B 站番剧；搜不到返回空数组（例如已下架的作品） */
  static async biliSearch(keyword: string): Promise<BiliSeason[]> {
    const key = keyword.trim();
    if (key.length === 0) {
      return [];
    }
    const url = 'https://api.bilibili.com/x/web-interface/search/all/v2?keyword=' + encodeURIComponent(key);
    let text = '';
    try {
      text = await ExternalDanmaku.get(url, ExternalDanmaku.biliHeaders());
    } catch (e) {
      return [];
    }
    let resp: BiliSearchResp;
    try {
      resp = JSON.parse(text) as BiliSearchResp;
    } catch (e) {
      return [];
    }
    const out: BiliSeason[] = [];
    const groups = resp.data?.result;
    if (groups === undefined) {
      return out;
    }
    for (let i = 0; i < groups.length; i++) {
      const g = groups[i];
      if (g.result_type !== 'media_bangumi') {
        continue;
      }
      const items = g.data;
      if (items === undefined) {
        continue;
      }
      for (let j = 0; j < items.length; j++) {
        const it = items[j];
        // 注意：media_id 是「媒资 id」，season_id 才是 pgc 季 id（用错会 -404）
        const sid = (it.season_id !== undefined && it.season_id > 0) ? it.season_id : (it.media_id ?? 0);
        const title = ExternalDanmaku.cleanText(it.title ?? '');
        if (sid > 0 && title.length > 0) {
          const item: BiliSeason = { seasonId: sid, title: title, epCount: it.ep_size ?? 0 };
          out.push(item);
        }
      }
    }
    return out;
  }

  /** 某季的全部剧集（含 cid） */
  static async biliSeason(seasonId: number): Promise<BiliSeasonDetail | null> {
    return ExternalDanmaku.fetchSeason('season_id=' + seasonId);
  }

  /** 用某一集（ep）反查整季，用于「粘贴链接」绑定 */
  static async biliSeasonByEp(epId: number): Promise<BiliSeasonDetail | null> {
    return ExternalDanmaku.fetchSeason('ep_id=' + epId);
  }

  private static async fetchSeason(query: string): Promise<BiliSeasonDetail | null> {
    const url = 'https://api.bilibili.com/pgc/view/web/season?' + query;
    let text = '';
    try {
      text = await ExternalDanmaku.get(url, ExternalDanmaku.biliHeaders());
    } catch (e) {
      return null;
    }
    let resp: BiliSeasonResp;
    try {
      resp = JSON.parse(text) as BiliSeasonResp;
    } catch (e) {
      return null;
    }
    const season = resp.result;
    if (season === undefined) {
      return null;
    }
    const eps = season.episodes;
    const out: BiliEpisode[] = [];
    if (eps !== undefined) {
      for (let i = 0; i < eps.length; i++) {
        const e = eps[i];
        const cid = e.cid ?? 0;
        if (cid <= 0) {
          continue;
        }
        const long = (e.long_title ?? '').trim();
        const title = long.length > 0 ? long : (e.title ?? ('第' + (i + 1) + '集'));
        const item: BiliEpisode = { index: out.length, cid: cid, title: title };
        out.push(item);
      }
    }
    if (out.length === 0) {
      return null;
    }
    const detail: BiliSeasonDetail = {
      seasonId: season.season_id ?? 0,
      title: (season.title ?? '').trim(),
      episodes: out
    };
    return detail;
  }

  /** 拉某个 cid 的全部弹幕：先走 XML（一集一个请求），拿不到再退回分段的 protobuf 接口 */
  static async biliDanmaku(cid: number): Promise<DanmakuItem[]> {
    try {
      const url = 'https://comment.bilibili.com/' + cid + '.xml';
      const text = await ExternalDanmaku.get(url, ExternalDanmaku.biliHeaders());
      const items = ExternalDanmaku.parseBiliXml(text);
      if (items.length > 0) {
        return items;
      }
    } catch (e) {
      // 落到分段接口
    }
    return ExternalDanmaku.biliDanmakuSeg(cid);
  }

  /**
   * 分段接口（每段 6 分钟，proto: DanmakuElem{id=1,progress=2(ms),mode=3,fontsize=4,color=5,
   * midHash=6,content=7,...}）。XML 那条路会被服务器 deflate 压缩，万一 http 不解压就走这里，
   * 这个接口返回的是未压缩二进制。
   */
  private static async biliDanmakuSeg(cid: number): Promise<DanmakuItem[]> {
    const out: DanmakuItem[] = [];
    let id = 0;
    for (let seg = 1; seg <= 12 && id < ExternalDanmaku.MAX_ITEM; seg++) {
      const url = 'https://api.bilibili.com/x/v2/dm/web/seg.so?type=1&oid=' + cid + '&segment_index=' + seg;
      let buf: ArrayBuffer;
      try {
        buf = await ExternalDanmaku.getBytes(url, ExternalDanmaku.biliHeaders());
      } catch (e) {
        break;
      }
      if (buf.byteLength === 0) {
        break;
      }
      const got = ExternalDanmaku.parseSeg(buf, id);
      if (got.length === 0) {
        break;
      }
      id = id + got.length;
      for (let i = 0; i < got.length; i++) {
        out.push(got[i]);
      }
    }
    out.sort((a: DanmakuItem, b: DanmakuItem) => a.time_point - b.time_point);
    return out;
  }

  private static parseSeg(buf: ArrayBuffer, base: number): DanmakuItem[] {
    const bytes = new Uint8Array(buf);
    const out: DanmakuItem[] = [];
    const decoder = new util.TextDecoder('utf-8');
    let i = 0;
    while (i < bytes.length) {
      const key = ExternalDanmaku.readVarint(bytes, i);
      i = key.next;
      const field = Math.floor(key.value / 8);
      const wire = key.value % 8;
      if (wire === 0) {
        i = ExternalDanmaku.readVarint(bytes, i).next;
      } else if (wire === 2) {
        const len = ExternalDanmaku.readVarint(bytes, i);
        i = len.next;
        const end = i + len.value;
        if (end > bytes.length) {
          break;
        }
        if (field === 1) {
          const item = ExternalDanmaku.parseElem(bytes, i, end, base + out.length + 1, decoder);
          if (item !== null) {
            out.push(item);
          }
        }
        i = end;
      } else if (wire === 5) {
        i = i + 4;
      } else if (wire === 1) {
        i = i + 8;
      } else {
        break;
      }
    }
    return out;
  }

  private static parseElem(bytes: Uint8Array, start: number, end: number, id: number,
    decoder: util.TextDecoder): DanmakuItem | null {
    let i = start;
    let progress = -1;
    let mode = 1;
    let color = 16777215;
    let content = '';
    while (i < end) {
      const key = ExternalDanmaku.readVarint(bytes, i);
      i = key.next;
      const field = Math.floor(key.value / 8);
      const wire = key.value % 8;
      if (wire === 0) {
        const v = ExternalDanmaku.readVarint(bytes, i);
        i = v.next;
        if (field === 2) {
          progress = v.value;
        } else if (field === 3) {
          mode = v.value;
        } else if (field === 5) {
          color = v.value;
        }
      } else if (wire === 2) {
        const len = ExternalDanmaku.readVarint(bytes, i);
        i = len.next;
        const stop = i + len.value;
        if (stop > end) {
          break;
        }
        if (field === 7) {
          content = decoder.decodeToString(bytes.subarray(i, stop)).trim();
        }
        i = stop;
      } else if (wire === 5) {
        i = i + 4;
      } else if (wire === 1) {
        i = i + 8;
      } else {
        break;
      }
    }
    if (progress < 0 || content.length === 0) {
      return null;
    }
    const item: DanmakuItem = {
      id: -id,
      user_id: 0,
      content: content,
      time_point: progress / 1000,
      color: color <= 0 ? 16777215 : color,
      mode: mode === 5 ? 'top' : (mode === 4 ? 'bottom' : 'normal')
    };
    return item;
  }

  private static readVarint(bytes: Uint8Array, pos: number): Varint {
    let value = 0;
    let shift = 1;
    let i = pos;
    let byte = 0;
    do {
      byte = bytes[i];
      i++;
      value = value + (byte & 0x7f) * shift;
      shift = shift * 128;
    } while ((byte & 0x80) !== 0 && i < bytes.length);
    const out: Varint = { value: value, next: i };
    return out;
  }

  /**
   * 解析 B 站弹幕 XML：<d p="时间(秒),模式,字号,颜色,时间戳,池,uid,dmid,...">内容</d>
   * 模式 1/2/3 滚动、4 底部、5 顶部（6 逆向也当滚动）
   */
  private static parseBiliXml(xml: string): DanmakuItem[] {
    const out: DanmakuItem[] = [];
    const re = new RegExp('<d p="([^"]*)"[^>]*>([\\s\\S]*?)</d>', 'g');
    let m: RegExpExecArray | null = re.exec(xml);
    let id = 0;
    while (m !== null && id < ExternalDanmaku.MAX_ITEM) {
      const p = m[1].split(',');
      if (p.length >= 4) {
        const t = Number(p[0]);
        const mode = Number(p[1]);
        const color = Number(p[3]);
        const content = ExternalDanmaku.decodeXml(m[2]).trim();
        if (!isNaN(t) && t >= 0 && content.length > 0) {
          id++;
          const item: DanmakuItem = {
            id: -id,
            user_id: 0,
            content: content,
            time_point: t,
            color: (isNaN(color) || color <= 0) ? 16777215 : color,
            mode: mode === 5 ? 'top' : (mode === 4 ? 'bottom' : 'normal')
          };
          out.push(item);
        }
      }
      m = re.exec(xml);
    }
    out.sort((a: DanmakuItem, b: DanmakuItem) => a.time_point - b.time_point);
    return out;
  }

  // ---------- 弹弹play ----------

  /**
   * 凭证自检：拿固定的关键词打一次 search/episodes，只看鉴权结果。
   * 返回一句人话，直接显示在设置页。
   */
  static async ddpPing(appId: string, secret: string): Promise<string> {
    if (appId.length === 0 || secret.length === 0) {
      return '还没填 AppId / AppSecret';
    }
    const path = '/api/v2/search/episodes';
    const headers = await ExternalDanmaku.ddpHeaders(path, appId, secret);
    const url = 'https://api.dandanplay.net' + path + '?anime=' + encodeURIComponent('葬送的芙莉莲') + '&episode=1';
    const r = await ExternalDanmaku.probe(url, headers);
    console.info('CYC-DM ddpPing code=' + r.code + ' hint=' + r.hint);
    if (r.code === 200) {
      try {
        const j = JSON.parse(r.text) as DdpSearchResp;
        if (j.errorCode !== undefined && j.errorCode !== 0) {
          return '鉴权通过但有业务错误 ' + j.errorCode + '：' + (j.errorMessage ?? '');
        }
        const list = j.animes !== undefined ? j.animes : (j.matches ?? []);
        return '凭证可用（测试搜索命中 ' + list.length + ' 部）';
      } catch (e) {
        return '凭证可用，但返回体解析失败';
      }
    }
    if (r.code === 403) {
      if (r.hint.indexOf('Invalid AppId') >= 0) {
        return '凭证无效：弹弹play 不认这个 AppId（重新申请或检查是否填错）';
      }
      if (r.hint.indexOf('Signature') >= 0 || r.hint.indexOf('signature') >= 0) {
        return '签名校验失败：检查 AppSecret 是否输错';
      }
      return '被拒绝 403' + (r.hint.length > 0 ? '：' + r.hint : '');
    }
    if (r.code === 401) {
      return '需要鉴权 401' + (r.hint.length > 0 ? '：' + r.hint : '');
    }
    if (r.code === -1) {
      return '连不上弹弹play：' + r.hint;
    }
    return 'HTTP ' + r.code + (r.hint.length > 0 ? '：' + r.hint : '');
  }

  static async ddpSearch(keyword: string, episode: number, appId: string, secret: string): Promise<number> {
    const path = '/api/v2/search/episodes';
    let q = '?anime=' + encodeURIComponent(keyword.trim());
    if (episode > 0) {
      q = q + '&episode=' + episode;
    }
    const headers = await ExternalDanmaku.ddpHeaders(path, appId, secret);
    const text = await ExternalDanmaku.get('https://api.dandanplay.net' + path + q, headers);
    let resp: DdpSearchResp;
    try {
      resp = JSON.parse(text) as DdpSearchResp;
    } catch (e) {
      return 0;
    }
    const matches = resp.matches;
    if (matches === undefined || matches.length === 0) {
      return 0;
    }
    return matches[0].episodeId ?? 0;
  }

  /** p 字段：时间(秒),模式,颜色,用户id —— 和 B 站同一套约定 */
  static async ddpComments(episodeId: number, appId: string, secret: string): Promise<DanmakuItem[]> {
    const path = '/api/v2/comment/' + episodeId;
    const headers = await ExternalDanmaku.ddpHeaders(path, appId, secret);
    const text = await ExternalDanmaku.get(
      'https://api.dandanplay.net' + path + '?withRelated=true&chConvert=0', headers);
    let resp: DdpCommentResp;
    try {
      resp = JSON.parse(text) as DdpCommentResp;
    } catch (e) {
      return [];
    }
    const list = resp.comments;
    const out: DanmakuItem[] = [];
    if (list === undefined) {
      return out;
    }
    for (let i = 0; i < list.length && i < ExternalDanmaku.MAX_ITEM; i++) {
      const c = list[i];
      const p = (c.p ?? '').split(',');
      const content = (c.m ?? '').trim();
      if (p.length < 3 || content.length === 0) {
        continue;
      }
      const t = Number(p[0]);
      const mode = Number(p[1]);
      const color = Number(p[2]);
      if (isNaN(t) || t < 0) {
        continue;
      }
      const item: DanmakuItem = {
        id: -(i + 1),
        user_id: 0,
        content: content,
        time_point: t,
        color: (isNaN(color) || color <= 0) ? 16777215 : color,
        mode: mode === 5 ? 'top' : (mode === 4 ? 'bottom' : 'normal')
      };
      out.push(item);
    }
    out.sort((a: DanmakuItem, b: DanmakuItem) => a.time_point - b.time_point);
    return out;
  }

  private static async ddpHeaders(path: string, appId: string, secret: string): Promise<Record<string, string>> {
    const ts = Math.floor(Date.now() / 1000);
    const sign = await ExternalDanmaku.sha256Base64(appId + ts.toString() + path.toLowerCase() + secret);
    const h: Record<string, string> = {
      'X-AppId': appId,
      'X-Timestamp': ts.toString(),
      'X-Signature': sign,
      'Accept': 'application/json',
      'User-Agent': 'cyc-harmony/1.0'
    };
    return h;
  }

  /** base64(sha256(明文))，弹弹play 签名用 */
  private static async sha256Base64(input: string): Promise<string> {
    const md = cryptoFramework.createMd('SHA256');
    const encoder = new util.TextEncoder();
    await md.update({ data: encoder.encodeInto(input) });
    const digest = await md.digest();
    return new util.Base64Helper().encodeToStringSync(digest.data);
  }

  // ---------- 文本工具 ----------

  /** 去掉搜索结果里的 <em class="keyword"> 高亮标签与实体 */
  private static cleanText(raw: string): string {
    const noTag = raw.replace(new RegExp('<[^>]*>', 'g'), '');
    return ExternalDanmaku.decodeXml(noTag).trim();
  }

  private static decodeXml(raw: string): string {
    let s = raw;
    s = s.replace(new RegExp('&lt;', 'g'), '<');
    s = s.replace(new RegExp('&gt;', 'g'), '>');
    s = s.replace(new RegExp('&quot;', 'g'), '"');
    s = s.replace(new RegExp('&apos;', 'g'), "'");
    s = s.replace(new RegExp('&#39;', 'g'), "'");
    s = s.replace(new RegExp('&amp;', 'g'), '&');
    return s;
  }

  /**
   * 搜番剧时用的关键词：把「第三季」「Part.2」「第2期」这类去掉，
   * 全名搜不到时再退回原名。B 站那边「进击的巨人」已被下架，搜不到很正常。
   */
  static baseTitle(title: string): string {
    let t = title.trim();
    // 先去「～副标题～」「(xxx)」这种挂件，再去季/期/部/部分/クール 这类序号
    t = t.replace(new RegExp('[\\s　]*[～~][^～~]{1,30}[～~]', 'g'), '');
    t = t.replace(new RegExp('[\\s　]*[（(][^）)]*[)）]', 'g'), '');
    t = t.replace(new RegExp('[\\s　]*第[一二三四五六七八九十0-9]+(部分|クール|シーズン|季|期|部|章|幕|篇|话|話)', 'g'), '');
    t = t.replace(new RegExp('[\\s　]*Part[\\.\\s]*[0-9]+', 'gi'), '');
    t = t.replace(new RegExp('[\\s　]*Season[\\s]*[0-9]+', 'gi'), '');
    return t.trim();
  }
}
