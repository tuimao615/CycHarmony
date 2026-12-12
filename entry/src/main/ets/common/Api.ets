import { http } from '@kit.NetworkKit';
import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import {
  Advert, ApiResp, CommentItem, CommentPostBody, DanmakuBody, DanmakuItem, FavoriteBody, FavoriteItem,
  HistoryItem, HomeGroup, ListResp, LoginBody, LoginResp, Notice, PlayUrl, RankGroup,
  RegisterBody, ReportBody, Section, Topic, UserInfo, VideoCard, VideoDetail, WeekdayGroup, Zone,
  HotResp, SuggestResp, DanmakuResp
} from '../model/Types';

const APP_NAME: string = 'cyc_android';
const BASE_HOSTS: string[] = ['https://mapi.cycback.org'];

export class ApiError extends Error {
  code: number;

  constructor(code: number, message: string) {
    super(message);
    this.code = code;
  }
}

export class Api {
  private static base: string = BASE_HOSTS[0];
  private static token: string = '';
  private static store: preferences.Preferences | null = null;
  private static ready: boolean = false;

  /** 应用启动时调用一次 */
  static async init(ctx: common.UIAbilityContext): Promise<void> {
    if (Api.ready) {
      return;
    }
    try {
      Api.store = await preferences.getPreferences(ctx, 'cyc_store');
      const saved = await Api.store.get('token', '') as string;
      Api.token = saved.length > 0 && saved.indexOf('Bearer ') !== 0 ? ('Bearer ' + saved) : saved;
      const savedUser = await Api.store.get('user', '') as string;
      if (savedUser.length > 0) {
        AppStorage.setOrCreate('cyc_user', JSON.parse(savedUser) as UserInfo);
      }
      Api.ready = true;
    } catch (e) {
      const err = e as BusinessError;
      console.error('Api.init failed: ' + JSON.stringify(err));
    }
  }

  static getToken(): string {
    return Api.token;
  }

  static isLogin(): boolean {
    return Api.token.length > 0;
  }

  static async setSession(token: string, user: UserInfo): Promise<void> {
    Api.token = token.indexOf('Bearer ') === 0 ? token : ('Bearer ' + token);
    AppStorage.setOrCreate('cyc_user', user);
    if (Api.store) {
      await Api.store.put('token', token);
      await Api.store.put('user', JSON.stringify(user));
      await Api.store.flush();
    }
  }

  static async clearSession(): Promise<void> {
    Api.token = '';
    AppStorage.setOrCreate('cyc_user', null);
    if (Api.store) {
      await Api.store.put('token', '');
      await Api.store.put('user', '');
      await Api.store.flush();
    }
  }

  static async saveLocal(key: string, value: string): Promise<void> {
    if (Api.store) {
      await Api.store.put(key, value);
      await Api.store.flush();
    }
  }

  static async readLocal(key: string, def: string): Promise<string> {
    if (Api.store) {
      return await Api.store.get(key, def) as string;
    }
    return def;
  }

  private static buildUrl(path: string, query?: Record<string, string>, appName: string = APP_NAME): string {
    const parts: string[] = ['app_name=' + appName];
    if (query) {
      const keys = Object.keys(query);
      for (let i = 0; i < keys.length; i++) {
        const k = keys[i];
        const v = query[k];
        if (v !== undefined && v !== null && v.length > 0) {
          parts.push(encodeURIComponent(k) + '=' + encodeURIComponent(v));
        }
      }
    }
    const sep = path.indexOf('?') >= 0 ? '&' : '?';
    return Api.base + path + sep + parts.join('&');
  }

  private static async request<T>(
    path: string,
    method: http.RequestMethod,
    query?: Record<string, string>,
    bodyJson?: string,
    withAuth: boolean = true,
    authStrict: boolean = true,
    appName: string = APP_NAME
  ): Promise<T> {
    const url = Api.buildUrl(path, query, appName);
    const header: Record<string, string> = {
      'X-App-Name': appName,
      'Accept': 'application/json',
      'User-Agent': 'okhttp/4.12.0',
      'Referer': 'https://www.cycani.org/'
    };
    if (bodyJson !== undefined) {
      header['Content-Type'] = 'application/json; charset=utf-8';
    }
    if (withAuth && Api.token.length > 0) {
      header['Authorization'] = Api.token;
    }

    const client = http.createHttp();
    try {
      const resp = await client.request(url, {
        method: method,
        header: header,
        extraData: bodyJson,
        expectDataType: http.HttpDataType.STRING,
        connectTimeout: 15000,
        readTimeout: 25000,
        usingCache: false
      });
      const text: string = resp.result as string;
      if (resp.responseCode === 401) {
        const hadToken = Api.token.length > 0;
        await Api.clearSession();
        if (hadToken && !authStrict) {
          // 登录态失效但接口允许匿名：降级重试一次
          return Api.request<T>(path, method, query, bodyJson, false, true, appName);
        }
        throw new ApiError(401, '登录已过期，请重新登录');
      }
      if (resp.responseCode < 200 || resp.responseCode >= 300) {
        let msg = 'HTTP ' + resp.responseCode;
        try {
          const er = JSON.parse(text) as ApiResp<object>;
          if (er.msg && er.msg.length > 0) {
            msg = er.msg;
          }
        } catch (e) {
          // ignore
        }
        throw new ApiError(resp.responseCode, msg);
      }
      const parsed = JSON.parse(text) as ApiResp<T>;
      if (parsed.code !== 0) {
        throw new ApiError(parsed.code, parsed.msg.length > 0 ? parsed.msg : '请求失败');
      }
      return parsed.data;
    } catch (e) {
      if (e instanceof ApiError) {
        throw e as ApiError;
      }
      const err = e as BusinessError;
      throw new ApiError(-1, '网络错误：' + (err.message !== undefined ? err.message : '请检查网络'));
    } finally {
      client.destroy();
    }
  }

  // ---------- 首页 / 发现 ----------

  static zones(): Promise<ListResp<Zone>> {
    return Api.request<ListResp<Zone>>('/video-zones', http.RequestMethod.GET, undefined, undefined, false);
  }

  static homepage(): Promise<ListResp<HomeGroup>> {
    return Api.request<ListResp<HomeGroup>>('/index/recommend', http.RequestMethod.GET, undefined, undefined, false);
  }

  static weekday(): Promise<ListResp<WeekdayGroup>> {
    return Api.request<ListResp<WeekdayGroup>>('/index/weekday', http.RequestMethod.GET, undefined, undefined, false);
  }

  static ranks(): Promise<ListResp<RankGroup>> {
    return Api.request<ListResp<RankGroup>>('/ranks', http.RequestMethod.GET, undefined, undefined, false);
  }

  static rankVideos(id: number, page: number, size: number): Promise<ListResp<VideoCard>> {
    const q: Record<string, string> = { 'page': page.toString(), 'page_size': size.toString() };
    return Api.request<ListResp<VideoCard>>('/ranks/' + id + '/videos', http.RequestMethod.GET, q, undefined, false);
  }

  static topics(): Promise<ListResp<Topic>> {
    return Api.request<ListResp<Topic>>('/topics', http.RequestMethod.GET, undefined, undefined, false);
  }

  static topicVideos(id: number, page: number, size: number): Promise<ListResp<VideoCard>> {
    const q: Record<string, string> = { 'page': page.toString(), 'page_size': size.toString() };
    return Api.request<ListResp<VideoCard>>('/topics/' + id + '/videos', http.RequestMethod.GET, q, undefined, false);
  }

  static notices(): Promise<ListResp<Notice>> {
    return Api.request<ListResp<Notice>>('/notices/top', http.RequestMethod.GET, undefined, undefined, false);
  }

  static adverts(position: string): Promise<ListResp<Advert>> {
    // 首页轮播与网页版保持一致：使用 cyc_web 的 app_name 拉取番剧大海报
    return Api.request<ListResp<Advert>>('/app/adverts', http.RequestMethod.GET,
      { 'position': position }, undefined, false, true, 'cyc_web');
  }

  // ---------- 视频 ----------

  static videos(zoneId: number, page: number, size: number, filters?: Record<string, string>,
    orderBy?: string): Promise<ListResp<VideoCard>> {
    const q: Record<string, string> = {
      'zone_id': zoneId.toString(),
      'page': page.toString(),
      'page_size': size.toString()
    };
    if (orderBy !== undefined && orderBy.length > 0) {
      q['order_by'] = orderBy;
    }
    if (filters) {
      const keys = Object.keys(filters);
      for (let i = 0; i < keys.length; i++) {
        q[keys[i]] = filters[keys[i]];
      }
    }
    return Api.request<ListResp<VideoCard>>('/videos', http.RequestMethod.GET, q, undefined, false);
  }

  static detail(id: number): Promise<VideoDetail> {
    return Api.request<VideoDetail>('/videos/' + id, http.RequestMethod.GET, undefined, undefined, true, false);
  }

  static recommendations(id: number): Promise<ListResp<VideoCard>> {
    return Api.request<ListResp<VideoCard>>('/videos/' + id + '/recommendations',
      http.RequestMethod.GET, undefined, undefined, false);
  }

  static sections(videoId: number, playerCode: string): Promise<ListResp<Section>> {
    const q: Record<string, string> = {};
    if (playerCode.length > 0) {
      q['player_code'] = playerCode;
    }
    return Api.request<ListResp<Section>>('/videos/' + videoId + '/sections',
      http.RequestMethod.GET, q, undefined, true, false);
  }

  static playUrl(sectionId: number): Promise<PlayUrl> {
    return Api.request<PlayUrl>('/v2/sections/' + sectionId + '/play-url',
      http.RequestMethod.GET, undefined, undefined, true);
  }

  static danmaku(sectionId: number): Promise<DanmakuResp> {
    return Api.request<DanmakuResp>('/sections/' + sectionId + '/danmaku',
      http.RequestMethod.GET, undefined, undefined, false);
  }

  static sendDanmaku(body: DanmakuBody): Promise<object> {
    return Api.request<object>('/danmaku', http.RequestMethod.POST,
      undefined, JSON.stringify(body), true);
  }

  static comments(videoId: number, page: number): Promise<ListResp<CommentItem>> {
    const q: Record<string, string> = { 'page': page.toString(), 'page_size': '20', 'order_by': 'time' };
    return Api.request<ListResp<CommentItem>>('/videos/' + videoId + '/comments',
      http.RequestMethod.GET, q, undefined, true, false);
  }

  /** 发表评论；parentId > 0 时是回复（与网页端 POST /comments 的 body 完全一致） */
  static postComment(videoId: number, content: string, parentId: number = 0): Promise<CommentItem> {
    const body: CommentPostBody = {
      video_id: videoId,
      content: content,
      parent_id: parentId > 0 ? parentId : null
    };
    return Api.request<CommentItem>('/comments', http.RequestMethod.POST,
      undefined, JSON.stringify(body), true);
  }

  /** 某条评论的回复列表 */
  static commentReplies(commentId: number, page: number): Promise<ListResp<CommentItem>> {
    const q: Record<string, string> = { 'page': page.toString(), 'page_size': '20' };
    return Api.request<ListResp<CommentItem>>('/comments/' + commentId + '/replies',
      http.RequestMethod.GET, q, undefined, true, false);
  }

  // ---------- 搜索 ----------

  static search(keyword: string, page: number, size: number): Promise<ListResp<VideoCard>> {
    const q: Record<string, string> = {
      'q': keyword,
      'page': page.toString(),
      'page_size': size.toString()
    };
    return Api.request<ListResp<VideoCard>>('/videos/search', http.RequestMethod.GET, q, undefined, false);
  }

  static hotSearch(): Promise<HotResp> {
    return Api.request<HotResp>('/videos/search/hot', http.RequestMethod.GET, undefined, undefined, false);
  }

  static suggest(keyword: string): Promise<SuggestResp> {
    return Api.request<SuggestResp>('/videos/search/suggest',
      http.RequestMethod.GET, { 'q': keyword }, undefined, false);
  }

  // ---------- 账号 ----------

  static async login(username: string, password: string): Promise<LoginResp> {
    const body: LoginBody = { username: username, password: password };
    const resp = await Api.request<LoginResp>('/auth/login', http.RequestMethod.POST,
      undefined, JSON.stringify(body), false);
    if (resp.token !== undefined && resp.token.length > 0 && resp.user !== undefined) {
      await Api.setSession(resp.token, resp.user);
    }
    return resp;
  }

  static sendCode(email: string, type: string): Promise<object> {
    return Api.request<object>('/auth/send-code', http.RequestMethod.POST,
      undefined, JSON.stringify({ 'email': email, 'type': type }), false);
  }

  static register(body: RegisterBody): Promise<LoginResp> {
    return Api.request<LoginResp>('/v2/auth/register', http.RequestMethod.POST,
      undefined, JSON.stringify(body), false);
  }

  static userProfile(): Promise<UserInfo> {
    return Api.request<UserInfo>('/user/me', http.RequestMethod.GET, undefined, undefined, true);
  }

  // ---------- 收藏 / 历史 ----------

  static favorites(category: string, page: number): Promise<ListResp<FavoriteItem>> {
    const q: Record<string, string> = { 'page': page.toString(), 'page_size': '30' };
    if (category.length > 0) {
      q['category'] = category;
    }
    return Api.request<ListResp<FavoriteItem>>('/user/favorites', http.RequestMethod.GET, q, undefined, true);
  }

  static addFavorite(videoId: number, category: string): Promise<object> {
    const body: FavoriteBody = { video_id: videoId, category: category };
    return Api.request<object>('/user/favorites', http.RequestMethod.POST,
      undefined, JSON.stringify(body), true);
  }

  static removeFavorite(videoId: number): Promise<object> {
    return Api.request<object>('/user/favorites/' + videoId, http.RequestMethod.DELETE,
      undefined, undefined, true);
  }

  static histories(page: number): Promise<ListResp<HistoryItem>> {
    const q: Record<string, string> = { 'page': page.toString(), 'page_size': '30' };
    return Api.request<ListResp<HistoryItem>>('/user/histories', http.RequestMethod.GET, q, undefined, true);
  }

  static reportHistory(body: ReportBody): Promise<object> {
    return Api.request<object>('/v2/user/histories/report', http.RequestMethod.POST,
      undefined, JSON.stringify(body), true);
  }

  static deleteHistory(ids: number[], all: boolean = false): Promise<object> {
    return Api.request<object>('/user/histories/batch-delete', http.RequestMethod.POST,
      undefined, JSON.stringify({ 'video_ids': ids, 'all': all }), true);
  }
}
