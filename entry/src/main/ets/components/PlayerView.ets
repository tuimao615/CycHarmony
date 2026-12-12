import { router, promptAction, window, display } from '@kit.ArkUI';
import { media } from '@kit.MediaKit';
import { webview } from '@kit.ArkWeb';
import { BusinessError } from '@kit.BasicServicesKit';
import { Api, ApiError } from '../common/Api';
import { Theme } from '../common/Theme';
import { Utils } from '../common/Utils';
import { BiliEpisode, BiliSeason, BiliSeasonDetail, ExternalDanmaku } from '../common/ExternalDanmaku';
import {
  CommentItem, DanmakuBody, DanmakuItem, PlayFrom, PlayUrl, ReportBody, Section, UserInfo, VideoCard, VideoDetail
} from '../model/Types';
import { EmptyBox, Poster } from '../components/CommonViews';

interface ActiveDm {
  text: string;
  color: string;
  start: number;
  lane: number;
  width: number;
  /** 滚动弹幕：vp/视频秒 */
  speed: number;
  /** 0 滚动 / 1 顶部 / 2 底部 */
  mode: number;
  /** 顶部、底部弹幕停留的秒数 */
  dur: number;
}

/** B 站目录绑定缓存（存 preferences，key = bili_map_<videoId>） */
interface BiliMapStore {
  sid: number;
  title: string;
  cids: number[];
  off: number;
}

/** 左右滑动快进快退：横向滑满一屏宽度对应的基准秒数占视频总时长的比例 */
const SWIPE_FULL_RATIO: number = 0.06;
/** 基准秒数的上下限（秒） */
const SWIPE_FULL_MIN: number = 60;
const SWIPE_FULL_MAX: number = 180;
/** 速度加权上限：手速再快，单个位移的换算倍率也不会超过这个值 */
const SWIPE_BOOST_MAX: number = 2.5;
/** 拖动过程中让画面跟随跳转的最小间隔（毫秒） */
const SWIPE_SEEK_GAP: number = 130;

/**
 * 弹幕可选颜色（十进制 RGB）：与官网页端插件 COLOR 调色板一致
 * #FFFFFF / #E97F84 / #FFD166 / #8BD3DD / #A8DADC
 */
const DM_COLORS: number[] = [16777215, 15302532, 16765286, 9163741, 11066076];

/** 弹幕速度档位：一条弹幕横向穿过整屏所需的视频秒数（对齐官网页端 SPEED 极慢…极快） */
const DM_SPEED_SEC: number[] = [10, 7.5, 5, 2.5, 1];
const DM_SPEED_NAME: string[] = ['极慢', '较慢', '适中', '较快', '极快'];
/** 顶部 / 底部固定弹幕的停留秒数（官网页端 lockTime: 3） */
const DM_LOCK_TIME: number = 3;

@Component
export struct PlayerView {
  @Prop videoId: number = 0;
  @Prop startSectionId: number = 0;
  @Prop startAtProp: number = 0;
  onClose: () => void = () => {};

  // ---------- 数据 ----------
  @State detail: VideoDetail | null = null;
  @State sources: PlayFrom[] = [];
  @State activeSource: string = '';
  @State sections: Section[] = [];
  @State currentIndex: number = 0;
  @State epTitle: string = '';
  @State recs: VideoCard[] = [];
  @State comments: CommentItem[] = [];
  @State commentTotal: number = 0;
  @State cmText: string = '';
  @State cmSending: boolean = false;
  @State cmErr: string = '';
  @State cmReplyId: number = 0;
  @State cmReplyName: string = '';
  @State infoTab: number = 0;
  @State favCategory: string = '';

  // ---------- 播放状态 ----------
  @State playing: boolean = false;
  @State curTime: number = 0;
  @State duration: number = 0;
  private dragging: boolean = false;
  @State buffering: boolean = false;
  @State loading: boolean = true;
  @State errMsg: string = '';
  @State controlsVisible: boolean = true;
  @State fullscreen: boolean = false;
  @State locked: boolean = false;
  @State lockHint: boolean = false;
  @State descExpanded: boolean = false;
  @State portraitH: number = 202;
  @State danmakuOn: boolean = true;
  @State speed: number = 1.0;
  @State clock: string = '';
  @State needLogin: boolean = false;

  // ---------- 面板 ----------
  @State panel: string = '';
  @State showEpisodes: boolean = false;
  @State showSpeed: boolean = false;
  @State showSource: boolean = false;
  @State showFav: boolean = false;
  @State showDmSend: boolean = false;
  @State showSkip: boolean = false;
  @State dmText: string = '';
  @State dmColor: number = 16777215;

  // ---------- 弹幕设置 ----------
  @State dmOpacity: number = 0.78;
  @State dmScale: number = 0.5;
  @State dmArea: number = 0;
  @State dmSpeedSec: number = 5;
  @State dmSync: boolean = true;
  @State dmAnti: boolean = true;
  @State blkBottom: boolean = false;
  @State blkTop: boolean = false;
  @State blkScroll: boolean = false;
  @State blkColor: boolean = false;
  /** 发送弹幕的显示模式：0 滚动 / 1 顶部 / 2 底部 */
  @State dmMode: number = 0;

  // ---------- 外部弹幕源 ----------
  /** self 本站 / bili 哔哩哔哩 / ddp 弹弹play */
  @State dmSrc: string = 'self';
  @State showDmSrc: boolean = false;
  @State dmSrcBusy: boolean = false;
  @State dmSrcNote: string = '';
  /** B 站搜到的候选番剧 */
  @State biliCands: BiliSeason[] = [];
  @State biliBoundTitle: string = '';
  /** 绑定后缓存的每集 cid（下标 = B 站剧集顺序） */
  @State biliCids: number[] = [];
  /** 本站第 N 集 ↔ B 站第 N+offset 集的偏移，用户可手动微调 */
  @State biliOffset: number = 0;
  @State ddpReady: boolean = false;
  @State biliLink: string = '';
  private ddpAppId: string = '';
  private ddpSecret: string = '';
  private ddpEpiCache: Map<string, number> = new Map();

  // ---------- 画面比例 ----------
  @State videoBoxW: number = 320;
  @State videoBoxH: number = 180;
  @State rootW: number = 0;

  // ---------- 左右滑动快进快退 ----------
  @State seekHint: boolean = false;
  @State seekTarget: number = 0;
  @State seekDelta: number = 0;
  @State seekDir: number = 1;
  private swipeActive: boolean = false;
  private swipeBase: number = 0;
  private swipeBoost: number = 1;
  private swipeSeekAt: number = 0;
  private swipeW: number = 360;
  private swipeH: number = 202;
  private downY: number = -1;
  private touchSlider: boolean = false;
  private seekHoldUntil: number = 0;
  private seekHintTimer: number = -1;

  // ---------- 内部 ----------
  @StorageLink('cyc_user') @Watch('onUserChanged') user: UserInfo | null = null;
  @StorageLink('cyc_top_inset') topInset: number = 38;
  @StorageLink('cyc_bottom_inset') bottomInset: number = 20;
  private wantSectionId: number = 0;
  private startAt: number = 0;
  private player: media.AVPlayer | null = null;
  private surfaceId: string = '';
  private xc: XComponentController = new XComponentController();
  private canvasCtx: CanvasRenderingContext2D = new CanvasRenderingContext2D(new RenderingContextSettings(true));
  private canvasReady: boolean = false;
  private videoW: number = 16;
  private videoH: number = 9;
  private vx: number = 0;
  private vy: number = 0;
  private vw: number = 360;
  private vh: number = 202;
  private cw: number = 360;
  private ch: number = 200;
  private dmAll: DanmakuItem[] = [];
  private dmActive: ActiveDm[] = [];
  private dmCursor: number = 0;
  private localDm: DanmakuItem | null = null;
  private laneFreeS: number[] = [];
  private laneFreeT: number[] = [];
  private laneFreeB: number[] = [];
  private dmRR: number = 0;
  private tickTimer: number = -1;
  private hideTimer: number = -1;
  private lockTimer: number = -1;
  private lastReport: number = 0;
  private basePos: number = 0;
  private baseTs: number = 0;
  // 实际推进速率：给 smoothTime 用。与 this.speed 分开，播放器不支持变速时靠 timeUpdate 观测纠正
  private rateEst: number = 1;
  private lastVPos: number = -1;
  private lastVTs: number = 0;
  private dmTick: number = 0;
  private needSizeCheck: boolean = true;
  private dmClock: number = 0;
  private dmClockTs: number = 0;
  private starting: boolean = false;
  private autoSkipped: boolean = false;
  private autoNextDone: boolean = false;
  private skipSec: number = 90;
  private autoSkipOn: boolean = false;
  /** 偏好设置（含弹幕源）读完再开播，避免首帧用错弹幕源 */
  private prefsReady: Promise<void> = Promise.resolve();

  // 兼容内核
  @State useWeb: boolean = false;
  @State webReady: boolean = false;
  private webCtrl: webview.WebviewController = new webview.WebviewController();
  private epScroller: Scroller = new Scroller();
  private infoScroller: Scroller = new Scroller();
  private currentUrl: string = '';

  // ---------- 生命周期 ----------
  aboutToAppear(): void {
    this.wantSectionId = this.startSectionId;
    this.startAt = this.startAtProp;
    this.measureVideo();
    this.applyPortraitImmersive();
    this.keepScreenOn(true);
    this.prefsReady = this.loadPrefs();
    this.updateClock();
    this.startTick();
    this.init();
    this.showControls();
  }

  aboutToDisappear(): void {
    this.cancelSwipe();
    this.report();
    this.keepScreenOn(false);
    this.stopTimers();
    this.releasePlayer();
    this.exitLandscape();
    this.restoreSystemBars();
  }

  onUserChanged(): void {
    if (this.user !== null && this.needLogin) {
      this.needLogin = false;
      this.playCurrent();
    }
  }

  // ---------- 初始化 ----------
  private measureVideo(): void {
    try {
      const d = display.getDefaultDisplaySync();
      this.portraitH = px2vp(d.width) * 9 / 16;
    } catch (e) {
      this.portraitH = 202;
    }
    this.layoutVideoBox();
  }

  private layoutVideoBox(): void {
    try {
      const d = display.getDefaultDisplaySync();
      this.videoBoxW = Math.max(px2vp(d.width), px2vp(d.height));
      this.videoBoxH = Math.min(px2vp(d.width), px2vp(d.height));
    } catch (e) {
      this.videoBoxW = 640;
      this.videoBoxH = 360;
    }
  }

  private keepScreenOn(on: boolean): void {
    try {
      window.getLastWindow(getContext(this)).then((win) => {
        win.setWindowKeepScreenOn(on);
      }).catch(() => {
      });
    } catch (e) {
      // ignore
    }
  }

  private async loadPrefs(): Promise<void> {
    this.danmakuOn = (await Api.readLocal('danmaku_on', '1')) === '1';
    this.autoSkipOn = (await Api.readLocal('auto_skip', '0')) === '1';
    const skip = Number(await Api.readLocal('skip_sec', '90'));
    if (!isNaN(skip) && skip > 0) {
      this.skipSec = skip;
    }
    const op = Number(await Api.readLocal('dm_opacity', '0.78'));
    if (!isNaN(op) && op > 0.1) {
      this.dmOpacity = op;
    }
    const sc = Number(await Api.readLocal('dm_scale', '0.4'));
    if (!isNaN(sc) && sc > 0.1) {
      this.dmScale = sc;
    }
    const ar = Number(await Api.readLocal('dm_area', '0'));
    if (!isNaN(ar) && ar >= 0 && ar <= 3) {
      this.dmArea = ar;
    }
    const sp = Number(await Api.readLocal('dm_speed', '5'));
    if (!isNaN(sp) && sp >= 1 && sp <= 10) {
      this.dmSpeedSec = sp;
    }
    this.dmSync = (await Api.readLocal('dm_sync', '1')) === '1';
    this.dmAnti = (await Api.readLocal('dm_anti', '1')) === '1';
    this.blkTop = (await Api.readLocal('dm_blk_top', '0')) === '1';
    this.blkBottom = (await Api.readLocal('dm_blk_bottom', '0')) === '1';
    this.blkScroll = (await Api.readLocal('dm_blk_scroll', '0')) === '1';
    this.blkColor = (await Api.readLocal('dm_blk_color', '0')) === '1';
    // 外部弹幕：来源 + 弹弹play 凭证 + 本番剧的 B 站绑定
    const src = await Api.readLocal('dm_source', 'self');
    this.dmSrc = (src === 'bili' || src === 'ddp') ? src : 'self';
    this.ddpAppId = await Api.readLocal('ddp_appid', '');
    this.ddpSecret = await Api.readLocal('ddp_secret', '');
    this.ddpReady = this.ddpAppId.length > 0 && this.ddpSecret.length > 0;
    this.restoreBiliMap(await Api.readLocal(this.biliMapKey(), ''));
  }

  private biliMapKey(): string {
    return 'bili_map_' + this.videoId;
  }

  private restoreBiliMap(raw: string): void {
    if (raw.length === 0) {
      return;
    }
    try {
      const obj = JSON.parse(raw) as BiliMapStore;
      this.biliBoundTitle = obj.title ?? '';
      this.biliCids = obj.cids ?? [];
      this.biliOffset = obj.off ?? 0;
    } catch (e) {
      // 坏数据忽略
    }
  }

  private updateClock(): void {
    const d = new Date();
    const hh = d.getHours() < 10 ? '0' + d.getHours() : d.getHours().toString();
    const mm = d.getMinutes() < 10 ? '0' + d.getMinutes() : d.getMinutes().toString();
    this.clock = hh + ':' + mm;
  }

  private async init(): Promise<void> {
    await this.prefsReady;
    this.loading = true;
    this.errMsg = '';
    try {
      const d = await Api.detail(this.videoId);
      this.detail = d;
      this.sources = d.play_from ?? [];
      this.favCategory = d.favorite_category ?? '';
      this.activeSource = this.sources.length > 0 ? this.sources[0].code : '';
      await this.loadSections();
      this.pickEpisode();
      this.loadRecommendations();
      this.loadComments(1);
      if (Api.isLogin()) {
        this.playCurrent();
      } else {
        this.needLogin = true;
        this.loading = false;
      }
    } catch (e) {
      this.errMsg = (e as ApiError).message;
      this.loading = false;
    }
  }

  private async loadSections(): Promise<void> {
    try {
      const res = await Api.sections(this.videoId, this.activeSource);
      this.sections = res.list;
    } catch (e) {
      this.sections = [];
    }
  }

  private pickEpisode(): void {
    let idx = -1;
    if (this.wantSectionId > 0) {
      for (let i = 0; i < this.sections.length; i++) {
        if (this.sections[i].id === this.wantSectionId) {
          idx = i;
          break;
        }
      }
    }
    if (idx < 0 && this.detail !== null && this.detail.watch_progress !== undefined) {
      const wp = this.detail.watch_progress;
      const wid = wp.section_id;
      for (let i = 0; i < this.sections.length; i++) {
        if (this.sections[i].id === wid) {
          idx = i;
          if (this.startAt <= 0 && wp.progress > 0) {
            this.startAt = wp.progress / 1000;
          }
          break;
        }
      }
    }
    if (idx < 0) {
      idx = 0;
    }
    this.currentIndex = idx;
    this.epTitle = idx < this.sections.length ? this.sections[idx].title : '';
  }

  private async loadRecommendations(): Promise<void> {
    try {
      this.recs = (await Api.recommendations(this.videoId)).list;
    } catch (e) {
      this.recs = [];
    }
  }

  private async loadComments(page: number): Promise<void> {
    try {
      const res = await Api.comments(this.videoId, page);
      this.commentTotal = res.pager !== undefined ? res.pager.total : res.list.length;
      this.comments = page === 1 ? res.list : this.comments.concat(res.list);
    } catch (e) {
      this.comments = [];
      this.commentTotal = 0;
    }
  }

  /** 发表评论（parent_id 为空）或回复（带 parent_id），字数上限 1000 与网页端一致 */
  private async sendComment(): Promise<void> {
    const text = this.cmText.trim();
    if (!Api.isLogin()) {
      this.cmErr = '登录后才能发表评论';
      promptAction.showToast({ message: '登录后才能发表评论' });
      return;
    }
    if (text.length === 0) {
      this.cmErr = '请输入评论内容';
      return;
    }
    if (text.length > 1000) {
      this.cmErr = '评论不能超过 1000 个字符';
      return;
    }
    if (this.cmSending) {
      return;
    }
    this.cmSending = true;
    this.cmErr = '';
    try {
      if (this.cmReplyId > 0) {
        await Api.postComment(this.videoId, text, this.cmReplyId);
        // 回复成功后重拉第一页，楼中楼才会带上新回复
        await this.loadComments(1);
      } else {
        const item = await Api.postComment(this.videoId, text, 0);
        if (item !== undefined && item !== null) {
          // 后端 POST 的返回体不带作者信息，本地补上，否则刚发的评论会显示“匿名”
          if ((item.user_nickname ?? '').length === 0 && this.user !== null) {
            item.user_nickname = this.user.nickname;
            item.user_avatar_url = this.user.avatar_url;
          }
          if ((item.content ?? '').length === 0) {
            item.content = text;
          }
          this.comments = [item].concat(this.comments);
          this.commentTotal = this.commentTotal + 1;
        } else {
          await this.loadComments(1);
        }
      }
      this.cmText = '';
      this.cmReplyId = 0;
      this.cmReplyName = '';
      promptAction.showToast({ message: '评论已发布' });
    } catch (e) {
      this.cmErr = (e as ApiError).message;
    }
    this.cmSending = false;
  }

  // ---------- 播放 ----------
  private playCurrent(): void {
    if (this.currentIndex >= this.sections.length) {
      return;
    }
    const sec = this.sections[this.currentIndex];
    this.epTitle = sec.title;
    this.loadDanmaku(sec.id);
    this.startPlay(sec.id);
  }

  private async startPlay(sectionId: number): Promise<void> {
    if (this.starting) {
      return;
    }
    this.cancelSwipe();
    this.starting = true;
    this.loading = true;
    this.errMsg = '';
    this.autoSkipped = false;
    this.autoNextDone = false;
    let urlInfo: PlayUrl | null = null;
    try {
      urlInfo = await Api.playUrl(sectionId);
    } catch (e) {
      const err = e as ApiError;
      this.errMsg = err.code === 401 ? '登录已过期，请重新登录' : err.message;
      if (err.code === 401) {
        this.needLogin = true;
      }
      this.loading = false;
      this.starting = false;
      return;
    }
    if (urlInfo === null || urlInfo.url.length === 0) {
      this.errMsg = '没有拿到播放地址';
      this.loading = false;
      this.starting = false;
      return;
    }
    this.currentUrl = urlInfo.url;
    if (this.useWeb) {
      this.loading = false;
      this.starting = false;
      this.playInWeb(urlInfo.url);
      return;
    }
    await this.setupPlayer(urlInfo.url);
    this.starting = false;
  }

  private applyScale(): void {
    const p = this.player;
    if (p === null) {
      return;
    }
    try {
      p.videoScaleType = media.VideoScaleType.VIDEO_SCALE_TYPE_SCALED_ASPECT;
    } catch (e) {
      // 低版本忽略
    }
  }

  private async setupPlayer(url: string): Promise<void> {
    await this.releasePlayer();
    try {
      const p = await media.createAVPlayer();
      this.player = p;
      this.applyScale();
      p.on('stateChange', (state: string) => {
        if (state === 'initialized') {
          if (this.surfaceId.length > 0) {
            p.surfaceId = this.surfaceId;
          }
          p.prepare();
        } else if (state === 'prepared') {
          this.loading = false;
          this.duration = p.duration / 1000;
          this.applyScale();
          try {
            p.setSpeed(this.speedToEnum(this.speed));
          } catch (e) {
            // 恢复倍速失败时忽略
          }
          this.rateEst = this.speed > 0 ? this.speed : 1;
          this.lastVPos = -1;
          if (this.startAt > 5) {
            p.seek(Math.floor(this.startAt * 1000), media.SeekMode.SEEK_CLOSEST);
          }
          p.play();
          if (this.autoSkipOn && this.startAt < 5) {
            setTimeout(() => {
              if (!this.autoSkipped && this.duration > this.skipSec + 30) {
                this.autoSkipped = true;
                this.seekTo(this.skipSec);
              }
            }, 1200);
          }
        } else if (state === 'playing') {
          // 暂停期间外推是停摆的，恢复时重新锚定，否则这段“时间差”会被当成跳了一大段
          if (!this.playing) {
            this.baseTs = Date.now();
            this.lastVPos = -1;
          }
          this.playing = true;
        } else if (state === 'paused') {
          // 定格在暂停那一刻的位置，别等到下次 timeUpdate 才对齐
          if (this.playing) {
            this.basePos = this.smoothTime();
            this.baseTs = Date.now();
          }
          this.playing = false;
        } else if (state === 'completed') {
          this.playing = false;
          this.onCompleted();
        } else if (state === 'error') {
          this.switchToWeb('系统播放器不支持该片源，已切换兼容模式');
        }
      });
      p.on('timeUpdate', (time: number) => {
        const vPos = time / 1000;
        const nowTs = Date.now();
        // 1) 用相邻两次回调观测播放器的真实推进速率（覆盖“设了倍速但其实没生效/被片源忽略”的情况）
        if (this.lastVPos >= 0) {
          const dTs = (nowTs - this.lastVTs) / 1000;
          const dPos = vPos - this.lastVPos;
          if (dTs > 0.06 && dPos >= 0 && dPos < dTs * 8) {
            const inst = dPos / dTs;
            // 只采信接近设定倍速的观测，避免 seek / 卡顿把估计带偏
            const near = Math.max(0.45, this.speed * 0.6);
            if (Math.abs(inst - this.speed) <= near) {
              this.rateEst = this.rateEst + (inst - this.rateEst) * 0.5;
            }
          }
        }
        this.lastVPos = vPos;
        this.lastVTs = nowTs;
        // 2) 软对齐：差值小就只修正一部分，让画面连续，不产生一次性跳变
        const est = this.smoothTime();
        const diff = vPos - est;
        if (Math.abs(diff) > 0.6) {
          this.basePos = vPos;
        } else {
          this.basePos = vPos - diff * 0.55;
        }
        this.baseTs = nowTs;
        // 刚 seek 完的几百毫秒内，timeUpdate 可能还是旧位置，别把进度回写回去
        const holding = this.seekHoldUntil > 0 && nowTs < this.seekHoldUntil;
        if (!this.dragging && !holding) {
          this.curTime = vPos;
        }
      });
      p.on('durationUpdate', (d: number) => {
        this.duration = d / 1000;
      });
      p.on('videoSizeChange', (width: number, height: number) => {
        if (width > 0 && height > 0) {
          this.videoW = width;
          this.videoH = height;
        }
      });
      p.on('bufferingUpdate', (infoType: media.BufferingInfoType) => {
        if (infoType === media.BufferingInfoType.BUFFERING_START) {
          this.buffering = true;
        } else if (infoType === media.BufferingInfoType.BUFFERING_END) {
          this.buffering = false;
        }
      });
      p.on('error', (err: BusinessError) => {
        this.switchToWeb('播放出错（' + err.code + '），已切换兼容模式');
      });
      p.url = url;
    } catch (e) {
      const err = e as BusinessError;
      this.errMsg = '播放器初始化失败：' + err.message;
      this.loading = false;
    }
  }

  private async releasePlayer(): Promise<void> {
    const p = this.player;
    this.player = null;
    if (p !== null) {
      try {
        p.off('stateChange');
        p.off('timeUpdate');
        p.off('durationUpdate');
        p.off('bufferingUpdate');
        p.off('videoSizeChange');
        p.off('error');
        await p.release();
      } catch (e) {
        // ignore
      }
    }
  }

  private onSurfaceReady(): void {
    this.surfaceId = this.xc.getXComponentSurfaceId();
    if (this.player !== null) {
      this.player.surfaceId = this.surfaceId;
    }
  }

  private togglePlay(): void {
    const p = this.player;
    if (p === null) {
      this.playCurrent();
      return;
    }
    // 先切状态，图标立即响应
    if (this.playing) {
      // 暂停前把外推位置定格，恢复时重新锚定，避免暂停时长被当成“跳了一大段”
      this.basePos = this.smoothTime();
      this.baseTs = Date.now();
      this.playing = false;
      p.pause();
    } else {
      this.baseTs = Date.now();
      this.lastVPos = -1;
      this.playing = true;
      p.play();
    }
    this.showControls();
  }

  /** 全屏顶栏“正在播第几集”：优先后端给的章节标题（形如“第03集”），没有才用序号兜底 */
  private curEpLabel(): string {
    if (this.sections.length === 0 || this.currentIndex < 0 || this.currentIndex >= this.sections.length) {
      return '';
    }
    const t = this.sections[this.currentIndex].title;
    if (t !== undefined && t !== null && t.length > 0) {
      return '· ' + t;
    }
    return '· 第' + (this.currentIndex + 1).toString() + '集';
  }

  private seekTo(seconds: number): void {
    const p = this.player;
    if (p !== null) {
      p.seek(Math.floor(seconds * 1000), media.SeekMode.SEEK_CLOSEST);
      this.basePos = seconds;
      this.baseTs = Date.now();
      this.lastVPos = -1;
      this.curTime = seconds;
    }
  }

  private onCompleted(): void {
    if (this.currentIndex + 1 < this.sections.length) {
      this.switchEpisode(this.currentIndex + 1);
    }
  }

  // ---------- 左右滑动快进快退 ----------

  /** 横向滑满一屏对应的秒数，按片长自适应（短番 60s 起，长片封顶 180s） */
  private swipeFullSec(): number {
    let d = this.duration * SWIPE_FULL_RATIO;
    if (d < SWIPE_FULL_MIN) {
      d = SWIPE_FULL_MIN;
    }
    if (d > SWIPE_FULL_MAX) {
      d = SWIPE_FULL_MAX;
    }
    return d;
  }

  /** 只有正常播放、未锁屏、没有面板遮挡时才允许滑动快进快退 */
  private canSwipeSeek(): boolean {
    if (this.useWeb || this.needLogin || this.errMsg.length > 0) {
      return false;
    }
    if (this.player === null || this.duration < 5) {
      return false;
    }
    if (this.fullscreen && this.locked) {
      return false;
    }
    if (this.panel.length > 0 || this.showDmSend || this.showEpisodes || this.showSpeed ||
      this.showSource || this.showFav || this.showSkip) {
      return false;
    }
    return true;
  }

  private swipePercent(sec: number): string {
    if (this.duration <= 0) {
      return '0%';
    }
    let r = sec / this.duration * 100;
    if (r < 0) {
      r = 0;
    }
    if (r > 100) {
      r = 100;
    }
    return r.toFixed(2) + '%';
  }

  private onSwipeStart(): void {
    this.swipeActive = false;
    if (this.touchSlider) {
      return;
    }
    // 竖屏控制条上的进度条区域不响应（手指落在进度条上是要拖进度）
    if (!this.fullscreen && this.controlsVisible && this.downY > this.swipeH - 46) {
      return;
    }
    if (!this.canSwipeSeek()) {
      return;
    }
    this.swipeActive = true;
    this.swipeBase = this.curTime;
    this.swipeBoost = 1;
    this.seekTarget = this.curTime;
    this.seekDelta = 0;
    this.seekDir = 1;
    this.swipeSeekAt = 0;
    this.seekHint = false;
    if (this.seekHintTimer >= 0) {
      clearTimeout(this.seekHintTimer);
      this.seekHintTimer = -1;
    }
    // 拖动期间不让 timeUpdate 把进度写回去
    this.dragging = true;
  }

  private onSwipeUpdate(ev: GestureEvent): void {
    if (!this.swipeActive) {
      return;
    }
    const w = this.swipeW > 1 ? this.swipeW : 360;
    const dx = ev.offsetX;
    // 手速越快，同样的位移换算的时间越多（1.0 ~ 2.5 倍），倍率只增不减，避免手指停住时目标位置往回跳
    const boost = Math.min(1 + Math.abs(ev.velocityX) / 1600, SWIPE_BOOST_MAX);
    if (boost > this.swipeBoost) {
      this.swipeBoost = boost;
    }
    if (Math.abs(dx) < 6) {
      return;
    }
    let target = this.swipeBase + (dx / w) * this.swipeFullSec() * this.swipeBoost;
    if (target < 0) {
      target = 0;
    }
    if (target > this.duration) {
      target = this.duration;
    }
    this.seekDir = dx > 0 ? 1 : -1;
    this.seekTarget = target;
    this.seekDelta = target - this.swipeBase;
    this.seekHint = true;
    const now = Date.now();
    if (now - this.swipeSeekAt >= SWIPE_SEEK_GAP) {
      this.swipeSeekAt = now;
      this.applySwipeSeek(target, false);
    }
  }

  /** 拖动中的 seek 用 PREV_SYNC（快），松手时用 CLOSEST（准） */
  private applySwipeSeek(sec: number, exact: boolean): void {
    const p = this.player;
    if (p === null) {
      return;
    }
    try {
      p.seek(Math.floor(sec * 1000), exact ? media.SeekMode.SEEK_CLOSEST : media.SeekMode.SEEK_PREV_SYNC);
    } catch (e) {
      // 个别片源 seek 失败时忽略，至少保证进度提示还在
    }
    this.basePos = sec;
    this.baseTs = Date.now();
    this.lastVPos = -1;
    this.curTime = sec;
    if (exact) {
      // 松手后等 seek 真正落地，期间不让旧位置的 timeUpdate 覆盖界面
      this.seekHoldUntil = Date.now() + 1200;
    }
  }

  private onSwipeEnd(): void {
    if (!this.swipeActive) {
      return;
    }
    this.swipeActive = false;
    this.dragging = false;
    // 位移太小当作误触，跳回原位
    const finalSec = Math.abs(this.seekDelta) >= 1 ? this.seekTarget : this.swipeBase;
    if (this.seekHint || Math.abs(this.seekDelta) >= 1) {
      this.applySwipeSeek(finalSec, true);
      this.showControls();
    }
    if (this.seekHintTimer >= 0) {
      clearTimeout(this.seekHintTimer);
    }
    this.seekHintTimer = setTimeout(() => {
      this.seekHint = false;
      this.seekHintTimer = -1;
    }, 420);
  }

  /** 锁屏、切集、开面板、进出全屏时立刻收掉滑动手势状态 */
  private cancelSwipe(): void {
    this.swipeActive = false;
    this.dragging = false;
    this.seekHint = false;
    if (this.seekHintTimer >= 0) {
      clearTimeout(this.seekHintTimer);
      this.seekHintTimer = -1;
    }
  }

  private switchEpisode(index: number): void {
    if (index < 0 || index >= this.sections.length) {
      return;
    }
    this.cancelSwipe();
    this.report();
    this.currentIndex = index;
    this.startAt = 0;
    this.panel = '';
    this.showEpisodes = false;
    this.playCurrent();
    this.showControls();
  }

  private speedToEnum(v: number): media.PlaybackSpeed {
    if (v === 0.5) {
      return media.PlaybackSpeed.SPEED_FORWARD_0_50_X;
    }
    if (v === 0.75) {
      return media.PlaybackSpeed.SPEED_FORWARD_0_75_X;
    }
    if (v === 1.25) {
      return media.PlaybackSpeed.SPEED_FORWARD_1_25_X;
    }
    if (v === 1.5) {
      return media.PlaybackSpeed.SPEED_FORWARD_1_50_X;
    }
    if (v === 1.75) {
      return media.PlaybackSpeed.SPEED_FORWARD_1_75_X;
    }
    if (v === 2.0) {
      return media.PlaybackSpeed.SPEED_FORWARD_2_00_X;
    }
    return media.PlaybackSpeed.SPEED_FORWARD_1_00_X;
  }

  private setSpeed(v: number): void {
    // 先把当前时间锚定在旧速率上，再切速率，否则换档瞬间弹幕会整屏跳一下
    this.basePos = this.smoothTime();
    this.baseTs = Date.now();
    const p = this.player;
    if (p !== null) {
      try {
        p.setSpeed(this.speedToEnum(v));
      } catch (e) {
        // 低版本或个别片源不支持变速时忽略
      }
    }
    this.speed = v;
    this.rateEst = v;
    this.lastVPos = -1;
    this.panel = '';
    this.showSpeed = false;
    this.showControls();
  }

  private showControls(): void {
    this.controlsVisible = true;
    if (this.hideTimer >= 0) {
      clearTimeout(this.hideTimer);
    }
    this.hideTimer = setTimeout(() => {
      if (this.playing && this.panel.length === 0 && !this.locked && !this.showDmSend) {
        this.controlsVisible = false;
      }
    }, 3000);
  }

  private enterLock(): void {
    this.cancelSwipe();
    this.locked = true;
    this.panel = '';
    this.showDmSend = false;
    this.controlsVisible = false;
    this.showLockHint();
  }

  private showLockHint(): void {
    this.lockHint = true;
    if (this.lockTimer >= 0) {
      clearTimeout(this.lockTimer);
    }
    this.lockTimer = setTimeout(() => {
      this.lockHint = false;
      this.lockTimer = -1;
    }, 3000);
  }

  private unlock(): void {
    this.locked = false;
    this.lockHint = false;
    if (this.lockTimer >= 0) {
      clearTimeout(this.lockTimer);
      this.lockTimer = -1;
    }
    this.showControls();
  }

  private hideControls(): void {
    this.controlsVisible = false;
    if (this.hideTimer >= 0) {
      clearTimeout(this.hideTimer);
      this.hideTimer = -1;
    }
  }

  private toggleControls(): void {
    if (this.controlsVisible) {
      this.controlsVisible = false;
      if (this.hideTimer >= 0) {
        clearTimeout(this.hideTimer);
        this.hideTimer = -1;
      }
    } else {
      this.showControls();
    }
  }

  // ---------- 全屏 ----------
  private async enterLandscape(): Promise<void> {
    this.cancelSwipe();
    this.panel = '';
    this.locked = false;
    this.layoutVideoBox();
    this.fullscreen = true;
    this.needSizeCheck = true;
    try {
      const win = await window.getLastWindow(getContext(this));
      await win.setPreferredOrientation(window.Orientation.LANDSCAPE);
      await win.setWindowSystemBarEnable([]);
      win.setWindowLayoutFullScreen(true);
    } catch (e) {
      // ignore
    }
    setTimeout(() => {
      this.layoutVideoBox();
      this.showControls();
    }, 320);
  }

  private async applyPortraitImmersive(): Promise<void> {
    try {
      const win = await window.getLastWindow(getContext(this));
      win.setWindowLayoutFullScreen(true);
      await win.setWindowSystemBarEnable(['status', 'navigation']);
      win.setWindowSystemBarProperties({
        statusBarColor: '#00000000',
        navigationBarColor: '#00000000',
        statusBarContentColor: '#FFFFFF',
        navigationBarContentColor: '#FFFFFF'
      });
    } catch (e) {
      // ignore
    }
  }

  private async exitLandscape(): Promise<void> {
    if (!this.fullscreen) {
      return;
    }
    this.cancelSwipe();
    this.panel = '';
    this.showDmSend = false;
    this.locked = false;
    this.fullscreen = false;
    this.needSizeCheck = true;
    try {
      const win = await window.getLastWindow(getContext(this));
      await win.setPreferredOrientation(window.Orientation.PORTRAIT);
      await this.applyPortraitImmersive();
    } catch (e) {
      // ignore
    }
    setTimeout(() => {
      this.measureVideo();
      this.showControls();
    }, 60);
  }

  private async restoreSystemBars(): Promise<void> {
    try {
      const win = await window.getLastWindow(getContext(this));
      await win.setWindowSystemBarEnable(['status', 'navigation']);
      // 保持全屏布局（边到边），各页面已按安全区留白；关掉会导致二次内边距
      win.setWindowLayoutFullScreen(true);
      win.setWindowSystemBarProperties({
        statusBarColor: '#00000000',
        navigationBarColor: '#00000000',
        statusBarContentColor: '#FFFFFF',
        navigationBarContentColor: '#FFFFFF'
      });
    } catch (e) {
      // ignore
    }
  }

  // ---------- 弹幕 ----------
  private clearDmBuffers(): void {
    this.dmAll = [];
    this.dmActive = [];
    this.dmCursor = 0;
    this.laneFreeS = [];
    this.laneFreeT = [];
    this.laneFreeB = [];
    this.dmRR = 0;
  }

  private applyDm(items: DanmakuItem[]): void {
    for (let i = 0; i < items.length; i++) {
      items[i].color = this.normalizeColor(items[i].color);
    }
    this.dmAll = items.sort((a: DanmakuItem, b: DanmakuItem) => a.time_point - b.time_point);
  }

  private async loadDanmaku(sectionId: number): Promise<void> {
    this.clearDmBuffers();
    const src = this.dmSrc;
    if (src === 'bili') {
      const ok = await this.loadBiliDm();
      if (ok) {
        return;
      }
    } else if (src === 'ddp') {
      const ok = await this.loadDdpDm();
      if (ok) {
        return;
      }
    }
    try {
      const res = await Api.danmaku(sectionId);
      this.applyDm(res.items ?? []);
    } catch (e) {
      this.dmAll = [];
    }
  }

  /** 本站第 index 集 ↔ B 站第几集（0 基） */
  private biliEpIndex(index: number): number {
    const n = index + this.biliOffset;
    if (n < 0 || n >= this.biliCids.length) {
      return -1;
    }
    return n;
  }

  private async loadBiliDm(): Promise<boolean> {
    if (this.biliCids.length === 0) {
      this.dmSrcNote = '还没绑定 B 站番剧，点下面「搜索 B 站番剧」';
      return false;
    }
    const ep = this.biliEpIndex(this.currentIndex);
    if (ep < 0) {
      this.dmSrcNote = '这一集超出 B 站集数，可在弹幕换源里改对应集';
      return false;
    }
    this.dmSrcBusy = true;
    try {
      const items = await ExternalDanmaku.biliDanmaku(this.biliCids[ep]);
      if (items.length === 0) {
        this.dmSrcNote = 'B 站第 ' + (ep + 1) + ' 集没有弹幕，先用本站';
        this.dmSrcBusy = false;
        return false;
      }
      this.applyDm(items);
      this.dmSrcNote = '哔哩哔哩 第 ' + (ep + 1) + ' 集 · ' + items.length + ' 条';
      console.info('CYC-DM bili ok cid=' + this.biliCids[ep] + ' ep=' + (ep + 1) + ' count=' + items.length);
      this.dmSrcBusy = false;
      return true;
    } catch (e) {
      this.dmSrcNote = 'B 站弹幕拉取失败，已用本站';
      console.info('CYC-DM bili fail: ' + (e as Error).message);
      this.dmSrcBusy = false;
      return false;
    }
  }

  private async loadDdpDm(): Promise<boolean> {
    if (!this.ddpReady) {
      this.dmSrcNote = '还没填弹弹play AppId，去设置里配置';
      return false;
    }
    const epNo = this.currentIndex + 1;
    const key = this.videoId + '_' + epNo;
    this.dmSrcBusy = true;
    try {
      let epi = this.ddpEpiCache.get(key) ?? 0;
      if (epi === 0) {
        const title = this.searchableTitle();
        epi = await ExternalDanmaku.ddpSearch(title, epNo, this.ddpAppId, this.ddpSecret);
        if (epi === 0) {
          const base = ExternalDanmaku.baseTitle(this.searchableTitle());
          if (base.length > 0 && base !== title) {
            epi = await ExternalDanmaku.ddpSearch(base, epNo, this.ddpAppId, this.ddpSecret);
          }
        }
        if (epi > 0) {
          this.ddpEpiCache.set(key, epi);
        }
      }
      if (epi === 0) {
        this.dmSrcNote = '弹弹play 没匹配到第 ' + epNo + ' 集，已用本站';
        this.dmSrcBusy = false;
        return false;
      }
      const items = await ExternalDanmaku.ddpComments(epi, this.ddpAppId, this.ddpSecret);
      if (items.length === 0) {
        this.dmSrcNote = '弹弹play 第 ' + epNo + ' 集没有弹幕，先用本站';
        this.dmSrcBusy = false;
        return false;
      }
      this.applyDm(items);
      this.dmSrcNote = '弹弹play 第 ' + epNo + ' 集 · ' + items.length + ' 条';
      console.info('CYC-DM ddp ok episodeId=' + epi + ' ep=' + epNo + ' count=' + items.length);
      this.dmSrcBusy = false;
      return true;
    } catch (e) {
      this.dmSrcNote = '弹弹play 拉取失败（' + (e as Error).message + '），已用本站';
      console.info('CYC-DM ddp fail: ' + (e as Error).message);
      this.dmSrcBusy = false;
      return false;
    }
  }

  private searchableTitle(): string {
    const d = this.detail;
    if (d === null) {
      return '';
    }
    const t = (d.title ?? '').trim();
    if (t.length > 0) {
      return t;
    }
    return (d.subtitle ?? '').trim();
  }

  /** 换源后重拉当前集的弹幕 */
  private async reloadDmNow(): Promise<void> {
    if (this.currentIndex >= this.sections.length) {
      return;
    }
    await this.loadDanmaku(this.sections[this.currentIndex].id);
    const n = this.dmAll.length;
    promptAction.showToast({
      message: n > 0 ? ('弹幕已切换 · ' + n + ' 条') : '这个源暂时没有弹幕'
    });
  }

  /** 选 B 站番剧：拉全部 cid 并落盘 */
  private async bindBili(season: BiliSeason): Promise<void> {
    this.dmSrcBusy = true;
    try {
      const detail = await ExternalDanmaku.biliSeason(season.seasonId);
      if (detail === null) {
        promptAction.showToast({ message: '这个番剧没有可用的剧集' });
        this.dmSrcBusy = false;
        return;
      }
      await this.applyBiliDetail(detail.title.length > 0 ? detail.title : season.title, detail.episodes);
    } catch (e) {
      promptAction.showToast({ message: 'B 站剧集拉取失败' });
    }
    this.dmSrcBusy = false;
  }

  /** 粘贴 B 站链接（ss 季 / ep 单集）绑定 */
  private async bindBiliLink(): Promise<void> {
    const raw = this.biliLink.trim();
    if (raw.length === 0) {
      promptAction.showToast({ message: '先粘贴 B 站番剧链接' });
      return;
    }
    const epM = raw.match(new RegExp('ep(\\d+)'));
    const ssM = raw.match(new RegExp('ss(\\d+)'));
    const sidM = raw.match(new RegExp('season_id=(\\d+)'));
    this.dmSrcBusy = true;
    try {
      let detail: BiliSeasonDetail | null = null;
      if (epM !== null) {
        detail = await ExternalDanmaku.biliSeasonByEp(Number(epM[1]));
      } else if (ssM !== null) {
        detail = await ExternalDanmaku.biliSeason(Number(ssM[1]));
      } else if (sidM !== null) {
        detail = await ExternalDanmaku.biliSeason(Number(sidM[1]));
      }
      if (detail === null) {
        promptAction.showToast({ message: '没认出链接，支持 ss / ep / season_id' });
        this.dmSrcBusy = false;
        return;
      }
      this.biliLink = '';
      await this.applyBiliDetail(detail.title, detail.episodes);
    } catch (e) {
      promptAction.showToast({ message: '链接解析失败' });
    }
    this.dmSrcBusy = false;
  }

  private async applyBiliDetail(title: string, episodes: BiliEpisode[]): Promise<void> {
    const cids: number[] = [];
    for (let i = 0; i < episodes.length; i++) {
      cids.push(episodes[i].cid);
    }
    this.biliCids = cids;
    this.biliBoundTitle = title;
    this.biliOffset = 0;
    this.biliCands = [];
    const store: BiliMapStore = {
      sid: 0,
      title: title,
      cids: cids,
      off: 0
    };
    Api.saveLocal(this.biliMapKey(), JSON.stringify(store));
    this.dmSrc = 'bili';
    Api.saveLocal('dm_source', 'bili');
    await this.reloadDmNow();
  }

  /** 自动匹配：先全名，再退回去掉「第X季/Part」的名字 */
  private async autoMatchBili(): Promise<void> {
    const full = this.searchableTitle();
    if (full.length === 0) {
      return;
    }
    this.dmSrcBusy = true;
    this.biliCands = [];
    try {
      let list = await ExternalDanmaku.biliSearch(full);
      if (list.length === 0) {
        const base = ExternalDanmaku.baseTitle(full);
        if (base.length > 0 && base !== full) {
          list = await ExternalDanmaku.biliSearch(base);
        }
      }
      this.biliCands = list;
      console.info('CYC-DM bili search "' + full + '" → ' + list.length + ' 部');
      if (list.length === 0) {
        promptAction.showToast({ message: 'B 站没搜到这部番（可能已下架）' });
      }
    } catch (e) {
      console.info('CYC-DM bili search fail: ' + (e as Error).message);
      promptAction.showToast({ message: 'B 站搜索失败，检查网络' });
    }
    this.dmSrcBusy = false;
  }

  private useDmSource(kind: string): void {
    this.dmSrc = kind;
    // 换源后清掉上一个源留下的结果/报错，避免 A 源的失败提示挂在 B 源下面
    this.dmSrcNote = '';
    Api.saveLocal('dm_source', kind);
    if (kind === 'self') {
      this.biliCands = [];
      this.reloadDmNow();
      return;
    }
    if (kind === 'bili') {
      if (this.biliCids.length > 0) {
        this.reloadDmNow();
      } else {
        this.autoMatchBili();
      }
      return;
    }
    if (kind === 'ddp') {
      if (this.ddpReady) {
        this.reloadDmNow();
      } else {
        promptAction.showToast({ message: '先在设置里填弹弹play AppId/Secret' });
      }
    }
  }

  /** 手动微调「本站第几集 = B 站第几集」 */
  private nudgeBiliOffset(delta: number): void {
    const next = this.biliOffset + delta;
    if (next + this.currentIndex < 0 || next + this.currentIndex >= this.biliCids.length) {
      return;
    }
    this.biliOffset = next;
    const store: BiliMapStore = {
      sid: 0,
      title: this.biliBoundTitle,
      cids: this.biliCids,
      off: next
    };
    Api.saveLocal(this.biliMapKey(), JSON.stringify(store));
    this.reloadDmNow();
  }

  private normalizeColor(raw: Object | undefined): number {
    if (raw === undefined || raw === null) {
      return 16777215;
    }
    if (typeof raw === 'number') {
      return raw > 0 ? raw : 16777215;
    }
    const str = raw.toString().trim();
    if (str.length === 0 || str === 'null') {
      return 16777215;
    }
    if (str.startsWith('#')) {
      const hex = str.substring(1);
      const v = parseInt(hex, 16);
      return isNaN(v) ? 16777215 : v;
    }
    const n = Number(str);
    return isNaN(n) || n <= 0 ? 16777215 : n;
  }

  private smoothTime(): number {
    let t = this.basePos;
    if (this.playing) {
      // 关键：按“实际推进速率”外推，而不是恒定 1x。
      // 旧写法在 2 倍速下每秒只推进 1 秒，只能靠 timeUpdate 回调一次性追平，
      // 于是弹幕表现成“几乎不动 → 猛跳一下”的锯齿，观感就是一卡一卡。
      t = t + (Date.now() - this.baseTs) / 1000 * this.rateEst;
    }
    if (this.duration > 0 && t > this.duration) {
      t = this.duration;
    }
    return t;
  }

  /** 弹幕专用时钟：按帧步长积分，JS 定时器偶尔卡顿时不会一次性“补跳”，观感始终匀速 */
  private dmTime(): number {
    const ts = Date.now();
    const target = this.smoothTime();
    if (this.dmClockTs === 0) {
      this.dmClock = target;
      this.dmClockTs = ts;
      return target;
    }
    let dt = (ts - this.dmClockTs) / 1000;
    this.dmClockTs = ts;
    if (dt < 0) {
      dt = 0;
    }
    if (dt > 0.05) {
      // 单帧最多推进 50ms，剩下的缺口交给下面的缓慢追平，避免画面猛跳
      dt = 0.05;
    }
    this.dmClock = this.dmClock + dt * (this.playing ? this.rateEst : 0);
    const drift = target - this.dmClock;
    if (Math.abs(drift) > 0.4) {
      // seek / 暂停恢复 / 切集：直接对齐，别慢慢追
      this.dmClock = target;
    } else {
      this.dmClock = this.dmClock + drift * 0.15;
    }
    return this.dmClock;
  }

  private dmFontVp(): number {
    return Math.max(8, Math.round(40 * this.dmScale));
  }

  private areaRatio(): number {
    if (this.dmArea === 1) {
      return 0.75;
    }
    if (this.dmArea === 2) {
      return 0.5;
    }
    if (this.dmArea === 3) {
      return 0.25;
    }
    return 1.0;
  }

  /** 接口 mode 归一：top / bottom / 其它（normal）→ 1 / 2 / 0，对齐官网页端 Vr() */
  private dmModeOf(item: DanmakuItem): number {
    const mode = (item.mode ?? 'normal').toString().toLowerCase();
    if (mode.indexOf('top') >= 0) {
      return 1;
    }
    if (mode.indexOf('bottom') >= 0) {
      return 2;
    }
    if (mode === '1') {
      return 1;
    }
    if (mode === '2') {
      return 2;
    }
    return 0;
  }

  private blocked(item: DanmakuItem): boolean {
    const mode = this.dmModeOf(item);
    if (mode === 1 && this.blkTop) {
      return true;
    }
    if (mode === 2 && this.blkBottom) {
      return true;
    }
    if (mode === 0 && this.blkScroll) {
      return true;
    }
    if (this.blkColor) {
      const rgb = item.color > 0 ? item.color : 16777215;
      if (rgb !== 16777215) {
        return true;
      }
    }
    return false;
  }

  /** 一条弹幕穿过整屏所需的视频秒数：同步视频速度时固定，否则随倍速缩放 */
  private dmRestTime(): number {
    const rate = this.speed > 0 ? this.speed : 1;
    return this.dmSync ? this.dmSpeedSec : this.dmSpeedSec * rate;
  }

  private prepareLanes(lanes: number): void {
    if (this.laneFreeS.length === lanes) {
      return;
    }
    this.laneFreeS = [];
    this.laneFreeT = [];
    this.laneFreeB = [];
    for (let i = 0; i < lanes; i++) {
      this.laneFreeS.push(0);
      this.laneFreeT.push(0);
      this.laneFreeB.push(0);
    }
  }

  private spawn(item: DanmakuItem, now: number, laneH: number, lanes: number): void {
    const text = item.content;
    if (text === undefined || text === null || text.length === 0) {
      return;
    }
    if (this.blocked(item)) {
      return;
    }
    const mode = this.dmModeOf(item);
    const w = this.canvasCtx.measureText(text).width;
    const rest = Math.max(0.4, this.dmRestTime());
    const speed = (this.cw + w) / rest;
    const lockSec = this.dmSync ? DM_LOCK_TIME : DM_LOCK_TIME * Math.max(1, this.speed);
    this.prepareLanes(lanes);
    let lane = -1;
    if (mode === 0) {
      for (let i = 0; i < lanes; i++) {
        if (this.laneFreeS[i] <= now) {
          lane = i;
          break;
        }
      }
      if (lane < 0) {
        if (this.dmAnti) {
          return;
        }
        lane = this.dmRR % lanes;
      }
      this.dmRR = this.dmRR + 1;
      // 尾巴完全进入画面（再多留半个行高的空档）后同轨道才可复用
      this.laneFreeS[lane] = now + (w + laneH * 0.6) / speed;
    } else {
      const arr: number[] = mode === 1 ? this.laneFreeT : this.laneFreeB;
      if (this.dmAnti) {
        for (let i = 0; i < lanes; i++) {
          if (arr[i] <= now) {
            lane = i;
            break;
          }
        }
        if (lane < 0) {
          return;
        }
      } else {
        lane = this.dmRR % lanes;
        this.dmRR = this.dmRR + 1;
      }
      arr[lane] = now + lockSec;
    }
    if (this.dmActive.length > lanes * 4) {
      return;
    }
    const rgb = item.color > 0 ? item.color : 16777215;
    const r = Math.floor(rgb / 65536) % 256;
    const g = Math.floor(rgb / 256) % 256;
    const b = rgb % 256;
    this.dmActive.push({
      text: text,
      color: 'rgb(' + r + ',' + g + ',' + b + ')',
      start: now,
      lane: lane,
      width: w,
      speed: speed,
      mode: mode,
      dur: lockSec
    } as ActiveDm);
  }

  private ensureCanvasSize(): void {
    try {
      const d = display.getDefaultDisplaySync();
      const w = px2vp(d.width);
      const h = this.fullscreen ? px2vp(d.height) : w * 9 / 16;
      if (Math.abs(this.cw - w) > 40 || Math.abs(this.ch - h) > 40 || this.cw < 120) {
        this.cw = w;
        this.ch = h;
      }
    } catch (e) {
      if (this.cw < 120) {
        this.cw = 360;
        this.ch = 200;
      }
    }
    const srcW = this.videoW > 0 ? this.videoW : 16;
    const srcH = this.videoH > 0 ? this.videoH : 9;
    const scale = Math.min(this.cw / srcW, this.ch / srcH);
    this.vw = srcW * scale;
    this.vh = srcH * scale;
    this.vx = (this.cw - this.vw) / 2;
    this.vy = (this.ch - this.vh) / 2;
  }

  private drawDanmaku(): void {
    if (!this.canvasReady) {
      return;
    }
    // display.getDefaultDisplaySync() 是跨进程调用，每帧都问会拖慢绘制（高倍速下尤其明显），
    // 改成进全屏/首帧时立刻查，其余每 ~0.25s 复核一次
    this.dmTick = this.dmTick + 1;
    if (this.needSizeCheck || this.dmTick % 15 === 0) {
      this.needSizeCheck = false;
      this.ensureCanvasSize();
    }
    const ctx = this.canvasCtx;
    ctx.clearRect(0, 0, this.cw, this.ch);
    if (this.useWeb) {
      return;
    }
    const now = this.dmTime();
    if (this.dmCursor > 0 && this.dmCursor <= this.dmAll.length &&
      this.dmAll[this.dmCursor - 1].time_point > now + 2) {
      this.dmCursor = 0;
      this.dmActive = [];
      this.laneFreeS = [];
      this.laneFreeT = [];
      this.laneFreeB = [];
    }
    const fontVp = this.dmFontVp();
    const laneH = fontVp + 8;
    const areaH = this.ch * this.areaRatio();
    const lanes = Math.max(1, Math.floor(areaH / laneH));
    const px = Math.max(8, Math.round(vp2px(fontVp)));
    // B 站观感：半粗黑体 + 四向 1px 黑色描边（对齐 artplayer-plugin-danmuku 的 cssText）
    ctx.font = 'bold ' + px.toString() + 'px sans-serif';
    ctx.textBaseline = 'top';
    ctx.lineJoin = 'round';
    ctx.lineWidth = Math.min(3, Math.max(1, Math.round(px * 0.055)));
    ctx.strokeStyle = 'rgba(0,0,0,0.9)';
    ctx.globalAlpha = this.danmakuOn ? this.dmOpacity : 0;
    if (this.localDm !== null) {
      this.spawn(this.localDm, now, laneH, lanes);
      this.localDm = null;
    }
    while (this.dmCursor < this.dmAll.length && this.dmAll[this.dmCursor].time_point <= now) {
      this.spawn(this.dmAll[this.dmCursor], now, laneH, lanes);
      this.dmCursor = this.dmCursor + 1;
    }

    const next: ActiveDm[] = [];
    for (let i = 0; i < this.dmActive.length; i++) {
      const d = this.dmActive[i];
      const age = now - d.start;
      let x = 0;
      let y = 0;
      if (d.mode === 0) {
        x = this.cw - age * d.speed;
        if (x + d.width < 0) {
          continue;
        }
        y = d.lane * laneH + 4;
      } else {
        if (age > d.dur) {
          continue;
        }
        x = (this.cw - d.width) / 2;
        y = d.mode === 1 ? (d.lane * laneH + 4) : (areaH - (d.lane + 1) * laneH + 4);
        if (y < 0) {
          y = 0;
        }
      }
      if (this.danmakuOn) {
        ctx.fillStyle = d.color;
        ctx.strokeText(d.text, x, y);
        ctx.fillText(d.text, x, y);
      }
      next.push(d);
    }

    ctx.globalAlpha = 1;
    this.dmActive = next;
  }

  private async sendDanmaku(): Promise<void> {
    const text = this.dmText.trim();
    if (text.length === 0) {
      return;
    }
    if (!Api.isLogin()) {
      promptAction.showToast({ message: '登录后才能发弹幕' });
      return;
    }
    if (this.currentIndex >= this.sections.length) {
      return;
    }
    const body: DanmakuBody = {
      section_id: this.sections[this.currentIndex].id,
      content: text,
      time_point: Math.round(Math.max(0, this.smoothTime()) * 10) / 10,
      color: this.dmColor,
      mode: this.dmMode === 1 ? 'top' : (this.dmMode === 2 ? 'bottom' : 'normal')
    };
    try {
      await Api.sendDanmaku(body);
      // 本地立即显示（带颜色与模式），不用等重新拉取
      const local: DanmakuItem = {
        id: Date.now() * -1,
        user_id: 0,
        content: text,
        time_point: body.time_point,
        color: body.color,
        mode: body.mode
      };
      this.localDm = local;
      this.dmText = '';
      this.showDmSend = false;
      this.showControls();
      promptAction.showToast({ message: '弹幕已发送' });
    } catch (e) {
      promptAction.showToast({ message: '发送失败：' + (e as ApiError).message });
    }
  }

  // ---------- 上报 ----------
  private startTick(): void {
    // 16ms ≈ 60fps：弹幕位移按速率外推，帧率只影响采样密度
    let n = 0;
    this.tickTimer = setInterval(() => {
      this.drawDanmaku();
      // 非绘制类逻辑降频到 ~0.5s，避免每帧都去动 @State 拖累绘制节奏
      n = n + 1;
      if (n % 30 === 0) {
        this.maybeAutoNext();
        this.maybeReport();
        this.updateClock();
      }
    }, 16);
  }

  private stopTimers(): void {
    if (this.tickTimer >= 0) {
      clearInterval(this.tickTimer);
      this.tickTimer = -1;
    }
    if (this.hideTimer >= 0) {
      clearTimeout(this.hideTimer);
      this.hideTimer = -1;
    }
    if (this.lockTimer >= 0) {
      clearTimeout(this.lockTimer);
      this.lockTimer = -1;
    }
  }

  private maybeAutoNext(): void {
    if (this.autoNextDone || this.duration < 5) {
      return;
    }
    if (this.curTime >= this.duration - 0.8) {
      this.autoNextDone = true;
      this.onCompleted();
    }
  }

  private maybeReport(): void {
    const now = Date.now();
    if (now - this.lastReport > 15000 && this.playing && this.duration > 0) {
      this.lastReport = now;
      this.report();
    }
  }

  private report(): void {
    if (!Api.isLogin() || this.duration <= 1) {
      return;
    }
    const body: ReportBody = {
      video_id: this.videoId,
      player_code: this.activeSource,
      episode_index: this.currentIndex,
      progress: Math.floor(this.smoothTime() * 1000),
      duration: Math.floor(this.duration * 1000)
    };
    Api.reportHistory(body).catch(() => {
    });
  }

  // ---------- 追番 ----------
  private favLabel(): string {
    if (this.favCategory === 'watching') {
      return '正在追';
    }
    if (this.favCategory === 'want') {
      return '想看';
    }
    if (this.favCategory === 'watched') {
      return '看过';
    }
    return '追番';
  }

  private dmSrcLabel(): string {
    if (this.dmSrc === 'bili') {
      return 'B站弹幕';
    }
    if (this.dmSrc === 'ddp') {
      return '弹弹play';
    }
    return '弹幕换源';
  }

  /** 弹幕设置面板顶部的一行来源说明 */
  private dmSourceLine(): string {
    if (this.dmSrc === 'self') {
      return '本站弹幕';
    }
    if (this.dmSrcNote.length > 0) {
      return this.dmSrcNote;
    }
    return this.dmSrcLabel();
  }

  /** 面板里显示的「B 站第几集」（1 基，越界时夹住） */
  private biliEpShow(): number {
    const n = this.currentIndex + this.biliOffset + 1;
    if (n < 1) {
      return 1;
    }
    if (this.biliCids.length > 0 && n > this.biliCids.length) {
      return this.biliCids.length;
    }
    return n;
  }

  private activeSourceName(): string {
    for (let i = 0; i < this.sources.length; i++) {
      if (this.sources[i].code === this.activeSource) {
        return this.sources[i].title;
      }
    }
    return '默认';
  }

  private async toggleFavorite(): Promise<void> {
    if (!Api.isLogin()) {
      promptAction.showToast({ message: '请先登录' });
      router.pushUrl({ url: 'pages/LoginPage' });
      return;
    }
    try {
      if (this.favCategory.length > 0) {
        await Api.removeFavorite(this.videoId);
        this.favCategory = '';
        promptAction.showToast({ message: '已取消追番' });
      } else {
        await Api.addFavorite(this.videoId, 'watching');
        this.favCategory = 'watching';
        promptAction.showToast({ message: '已标记为正在追' });
      }
    } catch (e) {
      promptAction.showToast({ message: (e as ApiError).message });
    }
  }

  private async markFavorite(cat: string): Promise<void> {
    if (!Api.isLogin()) {
      promptAction.showToast({ message: '请先登录' });
      router.pushUrl({ url: 'pages/LoginPage' });
      return;
    }
    try {
      if (cat.length === 0) {
        await Api.removeFavorite(this.videoId);
        this.favCategory = '';
        promptAction.showToast({ message: '已取消追番' });
      } else {
        await Api.addFavorite(this.videoId, cat);
        this.favCategory = cat;
        let label = '已标记为正在追';
        if (cat === 'want') {
          label = '已标记为想看';
        } else if (cat === 'watched') {
          label = '已标记为看过';
        }
        promptAction.showToast({ message: label });
      }
    } catch (e) {
      promptAction.showToast({ message: (e as ApiError).message });
    }
    this.showFav = false;
  }

  // ---------- 兼容内核 ----------
  private async switchToWeb(tip: string): Promise<void> {
    if (this.useWeb) {
      return;
    }
    this.useWeb = true;
    this.errMsg = '';
    this.loading = false;
    promptAction.showToast({ message: tip });
    await this.releasePlayer();
    if (this.currentUrl.length > 0) {
      this.playInWeb(this.currentUrl);
    }
  }

  private playInWeb(url: string): void {
    this.currentUrl = url;
    if (this.webReady) {
      try {
        this.webCtrl.runJavaScript("start('" + url + "')");
      } catch (e) {
        // ignore
      }
    }
  }

  private async backToNative(): Promise<void> {
    this.useWeb = false;
    this.webReady = false;
    this.startAt = this.curTime;
    this.playCurrent();
  }

  private async changeSource(code: string): Promise<void> {
    if (code === this.activeSource) {
      this.showSource = false;
      this.panel = '';
      return;
    }
    const keepId = this.currentIndex < this.sections.length ? this.sections[this.currentIndex].id : 0;
    const keepNo = this.currentIndex;
    this.activeSource = code;
    this.showSource = false;
    this.panel = '';
    await this.loadSections();
    let idx = -1;
    for (let i = 0; i < this.sections.length; i++) {
      if (this.sections[i].id === keepId) {
        idx = i;
        break;
      }
    }
    if (idx < 0) {
      idx = Math.min(keepNo, Math.max(0, this.sections.length - 1));
    }
    if (this.sections.length === 0) {
      promptAction.showToast({ message: '该线路暂无剧集' });
      return;
    }
    this.currentIndex = idx;
    this.startAt = 0;
    this.playCurrent();
    promptAction.showToast({ message: '已切换线路' });
  }

  private closePanels(): void {
    this.cancelSwipe();
    this.panel = '';
    this.showEpisodes = false;
    this.showSpeed = false;
    this.showSource = false;
    this.showDmSrc = false;
    this.showDmSend = false;
    this.showSkip = false;
  }

  private openPanel(name: string): void {
    this.cancelSwipe();
    this.panel = name;
    this.showControls();
  }

  private resetDm(): void {
    this.dmOpacity = 0.78;
    this.dmScale = 0.4;
    this.dmArea = 0;
    this.dmSpeedSec = 5;
    this.dmSync = true;
    this.dmAnti = true;
    this.blkBottom = false;
    this.blkTop = false;
    this.blkScroll = false;
    this.blkColor = false;
    this.dmActive = [];
    this.laneFreeS = [];
    this.laneFreeT = [];
    this.laneFreeB = [];
    Api.saveLocal('dm_opacity', '0.78');
    Api.saveLocal('dm_scale', '0.4');
    Api.saveLocal('dm_area', '0');
    Api.saveLocal('dm_speed', '5');
    Api.saveLocal('dm_sync', '1');
    Api.saveLocal('dm_anti', '1');
    Api.saveLocal('dm_blk_top', '0');
    Api.saveLocal('dm_blk_bottom', '0');
    Api.saveLocal('dm_blk_scroll', '0');
    Api.saveLocal('dm_blk_color', '0');
  }

  // ==================================================================
  // UI 组件
  // ==================================================================

  @Builder
  boldIcon(icon: Resource, size: number, tint: string) {
    Stack() {
      Image(icon).width(size).height(size).fillColor(tint).offset({ x: -0.25 })
      Image(icon).width(size).height(size).fillColor(tint).offset({ x: 0.25 })
      Image(icon).width(size).height(size).fillColor(tint).offset({ y: -0.25 })
      Image(icon).width(size).height(size).fillColor(tint).offset({ y: 0.25 })
      Image(icon).width(size).height(size).fillColor(tint)
    }
  }

  @Builder
  iconBtn(icon: Resource, size: number, tint: string, action: () => void) {
    Stack() {
      this.boldIcon(icon, size, tint)
    }
    .width(42)
    .height(46)
    .onClick(action)
  }

  @Builder
  roundBtn(icon: Resource, size: number, iconSize: number, action: () => void) {
    Stack() {
      Image(icon)
        .width(iconSize)
        .height(iconSize)
        .fillColor('#FFFFFF')
    }
    .width(size)
    .height(size)
    .borderRadius(size / 2)
    .backgroundColor('#73000000')
    .clip(true)
    .onClick(action)
  }

  @Builder
  videoSurface() {
    Stack({ alignContent: Alignment.Center }) {
      XComponent({ id: 'cyc_video', type: XComponentType.SURFACE, controller: this.xc })
        .width('100%')
        .height('100%')
        .onLoad(() => {
          this.onSurfaceReady();
        })

      if (this.useWeb) {
        Web({ src: $rawfile('player.html'), controller: this.webCtrl })
          .width('100%')
          .height('100%')
          .javaScriptAccess(true)
          .domStorageAccess(true)
          .mediaPlayGestureAccess(false)
          .onPageEnd(() => {
            this.webReady = true;
            this.playInWeb(this.currentUrl);
          })
      }

      Canvas(this.canvasCtx)
        .width('100%')
        .height('100%')
        .onReady(() => {
          this.canvasReady = true;
        })
        .onAreaChange((oldArea: Area, newArea: Area) => {
          this.cw = Number(newArea.width);
          this.ch = Number(newArea.height);
        })

      if (this.needLogin) {
        Column() {
          Text('登录后观看完整番剧')
            .fontSize(13)
            .fontColor('#FFFFFF')
          Button('立即登录')
            .fontSize(13)
            .height(34)
            .fontColor('#FFFFFF')
            .backgroundColor(Theme.accent)
            .margin({ top: 10 })
            .onClick(() => {
              router.pushUrl({ url: 'pages/LoginPage' });
            })
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.Center)
        .backgroundColor('#66000000')
      }

      if (this.errMsg.length > 0) {
        Column() {
          Text(this.errMsg)
            .fontSize(12)
            .fontColor('#FFFFFF')
          Button('重试')
            .fontSize(12)
            .height(28)
            .margin({ top: 8 })
            .onClick(() => {
              this.playCurrent();
            })
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.Center)
        .backgroundColor('#99000000')
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#000000')

  }

  // ---------- 滑动快进快退提示层 ----------
  @Builder
  seekHintLayer() {
    Stack({ alignContent: Alignment.Center }) {
      Column() {
        Row() {
          Image(this.seekDir >= 0 ? $r('app.media.ic_next') : $r('app.media.ic_prev'))
            .width(this.fullscreen ? 20 : 13)
            .height(this.fullscreen ? 20 : 13)
            .fillColor('#FFFFFF')
          Text(Utils.clock(this.seekTarget))
            .fontSize(this.fullscreen ? 30 : 17)
            .fontWeight(FontWeight.Bold)
            .fontColor('#FFFFFF')
            .margin({ left: 8 })
            .letterSpacing(0.5)
          Text(' / ' + Utils.clock(this.duration))
            .fontSize(this.fullscreen ? 15 : 11)
            .fontColor('#99FFFFFF')
            .margin({ left: 2 })
        }
        .alignItems(VerticalAlign.Center)

        Text((this.seekDir >= 0 ? '快进 ' : '快退 ') + Math.floor(Math.abs(this.seekDelta)).toString() + ' 秒')
          .fontSize(this.fullscreen ? 13 : 10)
          .fontColor(Theme.accent)
          .margin({ top: this.fullscreen ? 6 : 3 })
      }
      .padding({
        left: this.fullscreen ? 22 : 14,
        right: this.fullscreen ? 22 : 14,
        top: this.fullscreen ? 14 : 8,
        bottom: this.fullscreen ? 14 : 8
      })
      .backgroundColor('#A6000000')
      .borderRadius(14)

      Column() {
        Blank()
        Stack({ alignContent: Alignment.Start }) {
          Row()
            .width('100%')
            .height(3)
            .backgroundColor('#40FFFFFF')
            .borderRadius(2)
          Row()
            .width(this.swipePercent(this.seekTarget))
            .height(3)
            .backgroundColor(Theme.accent)
            .borderRadius(2)
        }
        .width('86%')
        .height(3)
        .margin({ bottom: this.fullscreen ? 34 : 12 })
      }
      .width('100%')
      .height('100%')
    }
    .width('100%')
    .height('100%')
    .hitTestBehavior(HitTestMode.None)
  }

  // ---------- 竖屏控制层 ----------
  @Builder
  portraitOverlay() {
    Column() {
      Row() {
        this.iconBtn($r('app.media.bili_back'), 21, '#FFFFFF', () => {
          this.onClose();
        })
        Blank()
        this.iconBtn($r('app.media.ic_skip'), 18, '#FFFFFF', () => {
          this.showSkip = true;
        })
      }
      .width('100%')
      .padding({ left: 2, right: 8 })

      Blank()

      if (!this.seekHint) {
        Row({ space: 44 }) {
          this.roundBtn($r('app.media.ic_prev'), 44, 20, () => {
            this.switchEpisode(this.currentIndex - 1);
          })
          Stack({ alignContent: Alignment.Center }) {
            if (this.playing) {
              Image($r('app.media.bili_pause')).width(24).height(24)
            } else {
              Image($r('app.media.bili_play')).width(26).height(26)
            }
          }
          .width(56)
          .height(56)
          .borderRadius(28)
          .backgroundColor('#A6000000')
          .clip(true)
          .onClick(() => {
            this.togglePlay();
          })
          this.roundBtn($r('app.media.ic_next'), 44, 20, () => {
            this.switchEpisode(this.currentIndex + 1);
          })
        }
        .width('100%')
        .justifyContent(FlexAlign.Center)
      }

      Blank()

      Row() {
        Text(Utils.clock(this.curTime) + ' / ' + Utils.clock(this.duration))
          .fontSize(11)
          .fontWeight(FontWeight.Medium)
          .fontColor('#FFFFFF')
          .letterSpacing(0.2)
        Blank()
        this.iconBtn($r('app.media.bili_fullscreen'), 19, '#FFFFFF', () => {
          this.enterLandscape();
        })
      }
      .width('100%')
      .padding({ left: 16, right: 8 })

      Slider({
        value: this.curTime,
        min: 0,
        max: this.duration > 0 ? this.duration : 1,
        step: 0.1
      })
        .selectedColor(Theme.accent)
        .trackColor('#40FFFFFF')
        .blockColor(Theme.accent)
        .blockSize({ width: 10, height: 10 })
        .trackThickness(3)
        .width('100%')
        .height(22)
        .onTouch((e: TouchEvent) => {
          this.touchSlider = e.type === TouchType.Down || e.type === TouchType.Move;
        })
        .onChange((value: number, mode: SliderChangeMode) => {
          if (mode === SliderChangeMode.Begin) {
            this.dragging = true;
            this.showControls();
          } else if (mode === SliderChangeMode.Moving) {
            this.dragging = true;
            this.curTime = value;
          } else if (mode === SliderChangeMode.End || mode === SliderChangeMode.Click) {
            this.dragging = false;
            this.seekTo(value);
          }
        })
    }
    .width('100%')
    .height('100%')
    .padding({ left: 4, right: 4, top: 4, bottom: 0 })
    .linearGradient({
      angle: 180,
      colors: [['#99000000', 0.0], ['#33000000', 0.20], ['#00000000', 0.66], ['#8C000000', 1.0]]
    })
    .onClick(() => {
      this.hideControls();
    })
  }

  // ---------- 全屏控制层 ----------
  @Builder
  landTopBar() {
    Row() {
      this.iconBtn($r('app.media.bili_back'), 25, '#FFFFFF', () => {
        this.exitLandscape();
      })
      Text(this.detail !== null ? this.detail.title : '')
        .fontSize(16)
        .fontWeight(FontWeight.Medium)
        .fontColor('#FFFFFF')
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .margin({ left: 4 })
        .constraintSize({ maxWidth: '46%' })
      Text(this.curEpLabel())
        .fontSize(13)
        .fontColor('#B3FFFFFF')
        .margin({ left: 6 })
        .maxLines(1)

      Blank()

      this.iconBtn($r('app.media.ic_skip'), 20, '#FFFFFF', () => {
        this.openPanel('skip');
      })
      Text(this.speed.toString() + 'x')
        .fontSize(16)
        .fontWeight(FontWeight.Medium)
        .fontColor('#FFFFFF')
        .width(46)
        .height(26)
        .textAlign(TextAlign.Center)
        .margin({ left: 4, right: 2 })
        .onClick(() => {
          this.openPanel('speed');
        })
      Text(this.clock)
        .fontSize(16)
        .fontWeight(FontWeight.Medium)
        .fontColor('#FFFFFF')
        .margin({ left: 8, right: 16 })
    }
    .width('100%')
    .height(54)
    .alignItems(VerticalAlign.Center)
    .padding({ left: 28, right: 28, top: 10 })
  }

  @Builder
  landBottomBar() {
    Row() {
      Text(Utils.clock(this.curTime))
        .fontSize(13)
        .fontWeight(FontWeight.Medium)
        .fontColor('#FFFFFF')
        .height(46)
        .width(52)
        .textAlign(TextAlign.Center)

      Slider({
        value: this.curTime,
        min: 0,
        max: this.duration > 0 ? this.duration : 1,
        step: 0.1
      })
        .selectedColor('#FFFFFF')
        .trackColor('#4DFFFFFF')
        .blockColor('#FFFFFF')
        .blockSize({ width: 10, height: 10 })
        .trackThickness(2.5)
        .layoutWeight(1)
        .height(46)
        .onTouch((e: TouchEvent) => {
          this.touchSlider = e.type === TouchType.Down || e.type === TouchType.Move;
        })
        .onChange((value: number, mode: SliderChangeMode) => {
          if (mode === SliderChangeMode.Begin) {
            this.dragging = true;
            this.showControls();
          } else if (mode === SliderChangeMode.Moving) {
            this.dragging = true;
            this.curTime = value;
          } else if (mode === SliderChangeMode.End || mode === SliderChangeMode.Click) {
            this.dragging = false;
            this.seekTo(value);
          }
        })

      Text(Utils.clock(this.duration))
        .fontSize(13)
        .fontWeight(FontWeight.Medium)
        .fontColor('#FFFFFF')
        .height(46)
        .width(52)
        .textAlign(TextAlign.Center)

      Divider()
        .vertical(true)
        .height(18)
        .color('#33FFFFFF')
        .margin({ left: 6, right: 8 })

      Stack({ alignContent: Alignment.Center }) {
        if (this.danmakuOn) {
          Image($r('app.media.bili_dm_on')).width(23).height(23).fillColor(Theme.accent)
        } else {
          Image($r('app.media.bili_dm_off')).width(23).height(23).fillColor('#8AFFFFFF')
        }
      }
      .width(36)
      .height(46)
      .onClick(() => {
        this.danmakuOn = !this.danmakuOn;
        Api.saveLocal('danmaku_on', this.danmakuOn ? '1' : '0');
        this.showControls();
      })

      Column() {
        Image($r('app.media.bili_dm_set')).width(23).height(23)
      }
      .width(36)
      .height(46)
      .justifyContent(FlexAlign.Center)
      .onClick(() => {
        this.openPanel('dmset');
      })

      Text('倍速')
        .fontSize(13)
        .fontWeight(FontWeight.Medium)
        .fontColor('#FFFFFF')
        .height(46)
        .padding({ left: 12, right: 12 })
        .textAlign(TextAlign.Center)
        .onClick(() => {
          this.openPanel('speed');
        })
      Text('选集')
        .fontSize(13)
        .fontWeight(FontWeight.Medium)
        .fontColor('#FFFFFF')
        .height(46)
        .padding({ left: 12, right: 12 })
        .textAlign(TextAlign.Center)
        .onClick(() => {
          this.openPanel('ep');
        })
    }
    .width('100%')
    .height(46)
    .alignItems(VerticalAlign.Center)
    .padding({ left: 8, right: 8 })
    .backgroundColor('#E61E1E1E')
    .borderRadius(14)
    .clip(true)
  }

  @Builder
  landscapeOverlay() {
    Stack({ alignContent: Alignment.Center }) {
      Column() {
        if (this.panel.length === 0) {
          this.landTopBar()
          Blank()
          Row() {
            Row() {
              this.boldIcon($r('app.media.ic_dm_send'), 20, '#E6FFFFFF')
              Text('发条弹幕参与一下吧')
                .fontSize(14)
                .fontWeight(FontWeight.Medium)
                .fontColor('#E6FFFFFF')
                .margin({ left: 9 })
            }
            .height(46)
            .padding({ left: 18, right: 22 })
            .backgroundColor('#59000000')
            .borderRadius(23)
            .clip(true)
            .onClick(() => {
              this.showDmSend = true;
            })
            Blank()
          }
          .width('100%')
          .padding({ left: 16, bottom: 10 })

          Row() {
            this.landBottomBar()
          }
          .width('100%')
          .padding({ left: 28, right: 28, bottom: 22 })
        }
      }
      .width('100%')
      .height('100%')

      if (this.panel.length === 0 && !this.seekHint) {
        Row({ space: 46 }) {
          this.roundBtn($r('app.media.ic_prev'), 56, 24, () => {
            this.switchEpisode(this.currentIndex - 1);
          })
          Stack({ alignContent: Alignment.Center }) {
            if (this.playing) {
              Image($r('app.media.bili_pause')).width(30).height(30)
            } else {
              Image($r('app.media.bili_play')).width(30).height(30)
            }
          }
          .width(72)
          .height(72)
          .borderRadius(36)
          .backgroundColor('#73000000')
          .clip(true)
          .onClick(() => {
            this.togglePlay();
          })
          this.roundBtn($r('app.media.ic_next'), 56, 24, () => {
            this.switchEpisode(this.currentIndex + 1);
          })
        }
        .justifyContent(FlexAlign.Center)
      }
    }
    .width('100%')
    .height('100%')
    .linearGradient({
      angle: 180,
      colors: [['#80000000', 0.0], ['#00000000', 0.16], ['#00000000', 0.6], ['#CC000000', 1.0]]
    })
    .transition(TransitionEffect.OPACITY.animation({ duration: 180 }))
    .onClick(() => {
      if (this.panel.length > 0) {
        this.panel = '';
        this.showControls();
      } else {
        this.hideControls();
      }
    })
  }

  @Builder
  lockButton() {
    Column() {
      if (this.locked) {
        Image($r('app.media.bili_lock')).width(24).height(24)
      } else {
        Image($r('app.media.bili_lock_open')).width(24).height(24)
      }
    }
    .width(40)
    .height(40)
    .borderRadius(20)
    .backgroundColor('#33000000')
    .clip(true)
    .justifyContent(FlexAlign.Center)
    .position({ right: 36, top: '44.5%' })
    .onClick(() => {
      if (this.locked) {
        this.unlock();
      } else {
        this.enterLock();
      }
    })
  }

  // ---------- 信息面板（竖屏） ----------
  @Builder
  infoHeader() {
    Row() {
      Text('动漫')
        .fontSize(15)
        .fontColor(this.infoTab === 0 ? Theme.text : Theme.sub2)
        .fontWeight(this.infoTab === 0 ? FontWeight.Medium : FontWeight.Normal)
        .letterSpacing(0.3)
        .onClick(() => {
          this.infoTab = 0;
        })
      Row() {
        Text('评论')
          .fontSize(15)
          .fontColor(this.infoTab === 1 ? Theme.text : Theme.sub2)
          .fontWeight(this.infoTab === 1 ? FontWeight.Medium : FontWeight.Normal)
          .letterSpacing(0.3)
        Text(this.commentTotal.toString())
          .fontSize(15)
          .fontColor(Theme.accent)
          .margin({ left: 3 })
      }
      .margin({ left: 18 })
      .onClick(() => {
        this.infoTab = 1;
      })

      Blank()

      Row() {
        Text('点我发弹幕')
          .fontSize(12)
          .fontColor(Theme.sub)
        Image($r('app.media.bili_dm_on'))
          .width(16)
          .height(16)
          .fillColor(Theme.sub)
          .margin({ left: 6 })
      }
      .padding({ left: 12, right: 12, top: 6, bottom: 6 })
      .backgroundColor(Theme.card)
      .borderRadius(16)
      .onClick(() => {
        this.showDmSend = true;
      })
    }
    .width('100%')
    .height(46)
  }

  @Builder
  actionItem(icon: Resource, label: string, active: boolean, action: () => void) {
    Column() {
      Image(icon)
        .width(22)
        .height(22)
        .fillColor(active ? Theme.accent : Theme.text)
      Text(label)
        .fontSize(11)
        .fontColor(active ? Theme.accent : Theme.sub)
        .margin({ top: 6 })
        .maxLines(1)
    }
    .layoutWeight(1)
    .onClick(action)
  }

  @Builder
  detailBlock() {
    Column() {
      Text(this.detail !== null ? this.detail.title : '')
        .fontSize(20)
        .fontWeight(FontWeight.Bold)
        .fontColor(Theme.text)
        .width('100%')
        .letterSpacing(0.3)
        .margin({ top: 8 })

      if (this.detail !== null && (this.detail.subtitle ?? '').length > 0) {
        Text(this.detail.subtitle)
          .fontSize(12)
          .fontColor(Theme.sub2)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
          .margin({ top: 6 })
      }

      this.scoreBar()

      if (this.detail !== null && this.detail.tags !== undefined && this.detail.tags.length > 0) {
        Text((this.detail.tags as string[]).slice(0, 5).join(' | '))
          .fontSize(13)
          .fontColor(Theme.sub)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
          .margin({ top: 10 })
          .letterSpacing(0.2)
      }

      Column() {
        Text(this.detail !== null ? (this.detail.description ?? '暂无简介') : '')
          .fontSize(13)
          .fontColor(Theme.sub)
          .lineHeight(22)
          .width('100%')
          .maxLines(this.descExpanded ? 60 : 3)
          .textOverflow({ overflow: TextOverflow.Ellipsis })

        Row() {
          Blank()
          Row() {
            Text(this.descExpanded ? '收起' : '展开')
              .fontSize(12)
              .fontColor(Theme.accent)
            Image($r('app.media.ic_chevron'))
              .width(12)
              .height(12)
              .fillColor(Theme.accent)
              .margin({ left: 2 })
              .rotate({ angle: this.descExpanded ? -90 : 90 })
          }
          .padding({ top: 6, bottom: 2, left: 8 })
          .onClick(() => {
            this.descExpanded = !this.descExpanded;
          })
        }
        .width('100%')
      }
      .width('100%')
      .margin({ top: 10 })

      Row() {
        this.actionItem($r('app.media.ic_danmaku'), this.dmSrcLabel(), this.dmSrc !== 'self', () => {
          this.showDmSrc = true;
        })
        Column() {
          Image(this.favCategory.length > 0 ? $r('app.media.bili_fav_5') : $r('app.media.bili_fav_0'))
            .width(24)
            .height(24)
          Text(this.favLabel())
            .fontSize(11)
            .fontColor(this.favCategory.length > 0 ? Theme.accent : Theme.sub)
            .margin({ top: 6 })
            .maxLines(1)
        }
        .layoutWeight(1)
        .onClick(() => {
          if (!Api.isLogin()) {
            promptAction.showToast({ message: '请先登录' });
            router.pushUrl({ url: 'pages/LoginPage' });
            return;
          }
          this.showFav = true;
        })
      }
      .width('100%')
      .padding({ top: 8, bottom: 8 })
      .backgroundColor(Theme.card)
      .borderRadius(12)
      .margin({ top: 16 })

      Row() {
        Text('选集')
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor(Theme.text)
          .letterSpacing(0.3)
        Blank()
        if (this.sources.length > 1) {
          Text('线路 · ' + this.activeSourceName() + ' ›')
            .fontSize(12)
            .fontColor(Theme.sub)
            .margin({ right: 12 })
            .onClick(() => {
              this.showSource = true;
            })
        }
        Text(this.detail !== null && this.detail.completed === true ? '已完结 ›' : '更新中 ›')
          .fontSize(12)
          .fontColor(Theme.sub)
          .onClick(() => {
            this.showEpisodes = true;
          })
      }
      .width('100%')
      .padding({ top: 18, bottom: 10 })

      if (this.sections.length > 0) {
        List({ space: 10, initialIndex: this.currentIndex, scroller: this.epScroller }) {
          ForEach(this.sections, (s: Section, i: number) => {
            ListItem() {
              Text(s.title)
                .fontSize(14)
                .fontColor(i === this.currentIndex ? Theme.accent : Theme.text)
                .width(112)
                .height(44)
                .textAlign(TextAlign.Center)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .backgroundColor(i === this.currentIndex ? '#2A1416' : Theme.card)
                .borderRadius(8)
                .border({ width: i === this.currentIndex ? 1 : 0, color: Theme.accent })
                .onClick(() => {
                  if (i !== this.currentIndex) {
                    this.switchEpisode(i);
                  }
                })
            }
          }, (s: Section) => s.id.toString())
        }
        .listDirection(Axis.Horizontal)
        .scrollBar(BarState.Off)
        .width('100%')
        .height(44)
        .onAppear(() => {
          try {
            this.epScroller.scrollToIndex(this.currentIndex, true);
          } catch (e) {
            // ignore
          }
        })
      }

      this.infoBlock()

      if (this.recs.length > 0) {
        Text('猜你喜欢')
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor(Theme.text)
          .width('100%')
          .margin({ top: 22, bottom: 10 })
          .letterSpacing(0.3)
        Grid() {
          ForEach(this.recs, (v: VideoCard) => {
            GridItem() {
              Poster({ item: v, cardWidth: 104 })
            }
          }, (v: VideoCard) => v.video_id.toString())
        }
        .columnsTemplate('repeat(3, 1fr)')
        .columnsGap(9)
        .rowsGap(14)
        .width('100%')
      }
    }
    .width('100%')
  }

  @Builder
  scoreBar() {
    if (this.detail !== null && ((this.detail.score ?? 0) > 0 || (this.detail.hits ?? 0) > 0)) {
      Row() {
        Row({ space: 8 }) {
          Text(this.detail.score !== undefined && this.detail.score > 0 ? this.detail.score.toFixed(1) : '-')
            .fontSize(32)
            .fontWeight(FontWeight.Bold)
            .fontColor(Theme.scoreColor(this.detail.score ?? 0))
          Column() {
            Text('BGM 评分')
              .fontSize(12)
              .fontColor(Theme.text)
            if (this.detail.score_num !== undefined && this.detail.score_num > 0) {
              Text(this.detail.score_num + ' 人评')
                .fontSize(10)
                .fontColor(Theme.sub2)
                .margin({ top: 2 })
            }
          }
          .alignItems(HorizontalAlign.Start)
        }

        Divider()
          .vertical(true)
          .height(34)
          .color(Theme.line)
          .margin({ left: 18, right: 18 })

        Column() {
          Text(Utils.hits(this.detail.hits ?? 0))
            .fontSize(17)
            .fontWeight(FontWeight.Bold)
            .fontColor(Theme.text)
          Text('热度')
            .fontSize(10)
            .fontColor(Theme.sub2)
            .margin({ top: 2 })
        }
        .alignItems(HorizontalAlign.Start)

        Blank()

        if (this.detail.weekday !== undefined && this.detail.weekday >= 1 && this.detail.weekday <= 7) {
          Column() {
            Text('每周' + Utils.weekdayName(this.detail.weekday))
              .fontSize(13)
              .fontColor(Theme.text)
            Text((this.detail.total ?? 0) > 0 ? ('全 ' + this.detail.total + ' 话') : '')
              .fontSize(10)
              .fontColor(Theme.sub2)
              .margin({ top: 2 })
          }
          .alignItems(HorizontalAlign.End)
        }
      }
      .width('100%')
      .padding(16)
      .backgroundColor(Theme.card)
      .borderRadius(Theme.radius)
      .margin({ top: 12 })
    }
  }

  @Builder
  infoRow(label: string, value: string) {
    if (value.length > 0) {
      Row() {
        Text(label)
          .fontSize(12)
          .fontColor(Theme.sub2)
          .width(58)
        Text(value)
          .fontSize(13)
          .fontColor(Theme.text)
          .lineHeight(20)
          .layoutWeight(1)
          .maxLines(5)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .width('100%')
      .alignItems(VerticalAlign.Top)
      .padding({ top: 5, bottom: 5 })
    }
  }

  @Builder
  infoBlock() {
    if (this.detail !== null) {
      Column() {
        Text('番剧信息')
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor(Theme.text)
          .width('100%')
          .padding({ bottom: 8 })

        this.infoRow('首播', this.detail.publish_date ?? '')
        this.infoRow('更新', this.detail.weekday !== undefined && this.detail.weekday >= 1 && this.detail.weekday <= 7 ?
          ('每周' + Utils.weekdayName(this.detail.weekday)) : '')
        this.infoRow('地区', this.detail.area ?? '')
        this.infoRow('语言', this.detail.language ?? '')
        this.infoRow('版本', this.detail.version ?? '')
        this.infoRow('集数', (this.detail.total ?? 0) > 0 ? ('全 ' + this.detail.total + ' 话') : '')
        this.infoRow('监督', (this.detail.director ?? []).join('、'))
        this.infoRow('声优', (this.detail.actor ?? []).join('、'))
        this.infoRow('编剧', this.detail.writer ?? '')
      }
      .width('100%')
      .padding(16)
      .backgroundColor(Theme.card)
      .borderRadius(Theme.radius)
      .margin({ top: 16 })
    }
  }

  /** 没有头像时用昵称首字生成初始头像 */
  private avaInitial(c: CommentItem): string {
    const n = (c.user_nickname ?? '').trim();
    if (n.length === 0) {
      return '匿';
    }
    return n.substring(0, 1).toUpperCase();
  }

  /** 同一个昵称永远得到同一个底色，避免列表滚动时颜色乱跳 */
  private avaColor(c: CommentItem): string {
    const n = (c.user_nickname ?? '匿名').trim();
    let h = 0;
    for (let i = 0; i < n.length; i++) {
      h = (h * 31 + n.charCodeAt(i)) % 100000;
    }
    const palette: string[] = ['#D96C7B', '#5B8FF9', '#55A98B', '#C08A4E', '#8E7CC3', '#4F9DA6', '#B4718F'];
    return palette[h % palette.length];
  }

  /** 当前登录用户伪装成 CommentItem，好复用初始头像/图片头像逻辑 */
  private meAsUser(): CommentItem {
    const u = this.user;
    const item: CommentItem = {
      id: 0,
      user_id: u !== null ? u.id : 0,
      content: '',
      user_nickname: u !== null ? (u.nickname ?? '我') : '我',
      user_avatar_url: u !== null ? (u.avatar_url ?? '') : ''
    };
    return item;
  }

  private commentTime(c: CommentItem): string {
    const raw = c.create_time ?? '';
    if (raw.length < 10) {
      return raw;
    }
    const s = raw.replace('T', ' ');
    // 有具体时刻就显示“月-日 时:分”，否则只留日期
    return s.length >= 16 ? s.substring(5, 16) : s.substring(5, 10);
  }

  @Builder
  commentAvatar(c: CommentItem, size: number) {
    // 初始头像垫在底下：有头像就盖上去，头像加载失败时自然露出首字，不会出现灰饼
    Stack({ alignContent: Alignment.Center }) {
      Text(this.avaInitial(c))
        .fontSize(Math.round(size * 0.42))
        .fontWeight(FontWeight.Bold)
        .fontColor('#FFFFFF')
      if ((c.user_avatar_url ?? '').length > 0) {
        Image(c.user_avatar_url)
          .width(size)
          .height(size)
          .objectFit(ImageFit.Cover)
      }
    }
    .width(size)
    .height(size)
    .borderRadius(size / 2)
    .clip(true)
    .backgroundColor(this.avaColor(c))
  }

  @Builder
  commentComposer() {
    Column() {
      Row() {
        this.commentAvatar(this.meAsUser(), 32)
        TextArea({
          text: this.cmText,
          placeholder: this.cmReplyId > 0 ? ('回复 ' + this.cmReplyName + '…') : '聊聊这部番剧…'
        })
          .placeholderColor(Theme.sub2)
          .fontSize(14)
          .fontColor(Theme.text)
          .backgroundColor('#00000000')
          .borderRadius(0)
          .maxLength(1000)
          .height(this.cmText.length > 0 ? 66 : 40)
          .padding({ left: 6, right: 4, top: 4, bottom: 4 })
          .layoutWeight(1)
          .onChange((v: string) => {
            this.cmText = v;
            if (this.cmErr.length > 0) {
              this.cmErr = '';
            }
          })
      }
      .width('100%')
      .alignItems(VerticalAlign.Top)

      Row() {
        if (this.cmReplyId > 0) {
          Row() {
            Text('回复 ' + this.cmReplyName)
              .fontSize(11)
              .fontColor(Theme.accent)
              .maxLines(1)
              .constraintSize({ maxWidth: '55%' })
              .textOverflow({ overflow: TextOverflow.Ellipsis })
            Text('取消')
              .fontSize(11)
              .fontColor(Theme.sub2)
              .margin({ left: 8 })
              .onClick(() => {
                this.cmReplyId = 0;
                this.cmReplyName = '';
              })
          }
        }
        Blank()
        Text(this.cmText.length.toString() + '/1000')
          .fontSize(10)
          .fontColor(Theme.sub2)
          .margin({ right: 10 })
        Text(this.cmSending ? '发送中…' : '发送')
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.cmText.trim().length > 0 && !this.cmSending ? '#FFFFFF' : Theme.sub2)
          .backgroundColor(this.cmText.trim().length > 0 && !this.cmSending ? Theme.accent : Theme.cardHi)
          .borderRadius(14)
          .padding({ left: 16, right: 16, top: 6, bottom: 6 })
          .onClick(() => {
            this.sendComment();
          })
      }
      .width('100%')
      .margin({ top: 6 })

      if (this.cmErr.length > 0) {
        Text(this.cmErr)
          .fontSize(11)
          .fontColor(Theme.danger)
          .width('100%')
          .margin({ top: 4 })
      }
    }
    .width('100%')
    .padding(12)
    .backgroundColor(Theme.card)
    .borderRadius(Theme.radiusL)
    .border({ width: 1, color: Theme.line })
    .margin({ bottom: 10 })
  }

  @Builder
  commentCard(c: CommentItem) {
    Column() {
      Row() {
        this.commentAvatar(c, 36)
        Column() {
          Text(c.user_nickname ?? '匿名')
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor(Theme.text)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
          Text(this.commentTime(c))
            .fontSize(10)
            .fontColor(Theme.sub2)
            .margin({ top: 3 })
            .width('100%')
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
        .margin({ left: 10 })

        Row() {
          Text('回复')
            .fontSize(11)
            .fontColor(Theme.sub2)
            .margin({ right: 10 })
            .onClick(() => {
              this.cmReplyId = c.id;
              this.cmReplyName = c.user_nickname ?? '匿名';
              if (this.cmErr.length > 0) {
                this.cmErr = '';
              }
              // 输入框在列表顶部，滚回去，否则点了“回复”看不到自己在回谁
              try {
                this.infoScroller.scrollEdge(Edge.Top);
              } catch (e) {
                // ignore
              }
            })
          Text((c.is_liked ?? false) ? '♥' : '♡')
            .fontSize(13)
            .fontColor((c.is_liked ?? false) ? Theme.accent : Theme.sub2)
          if ((c.like_count ?? 0) > 0) {
            Text((c.like_count ?? 0).toString())
              .fontSize(11)
              .fontColor((c.is_liked ?? false) ? Theme.accent : Theme.sub2)
              .margin({ left: 3 })
          }
        }
        .margin({ left: 8 })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Text(c.content)
        .fontSize(14)
        .fontColor(Theme.text)
        .lineHeight(22)
        .width('100%')
        .margin({ top: 10 })

      if (c.replies !== undefined && c.replies !== null && c.replies.length > 0) {
        Column() {
          ForEach(c.replies, (r: CommentItem, i: number) => {
            Row() {
              this.commentAvatar(r, 24)
              Column() {
                Row() {
                  Text(r.user_nickname ?? '匿名')
                    .fontSize(12)
                    .fontColor(Theme.sub)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                    .constraintSize({ maxWidth: '62%' })
                  Text(this.commentTime(r))
                    .fontSize(10)
                    .fontColor(Theme.sub2)
                    .margin({ left: 6 })
                }
                Text(r.content)
                  .fontSize(13)
                  .fontColor(Theme.text)
                  .lineHeight(19)
                  .width('100%')
                  .margin({ top: 3 })
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1)
              .margin({ left: 8 })
            }
            .width('100%')
            .alignItems(VerticalAlign.Top)
            .padding({ top: 8, bottom: 8 })
            .border((i === 0) ? { width: { top: 1 }, color: Theme.line } : { width: 0 })
          }, (r: CommentItem, i: number) => 'r' + r.id.toString() + '_' + i.toString())
        }
        .width('100%')
        .padding({ left: 10, right: 10, top: 2, bottom: 2 })
        .backgroundColor('#14FFFFFF')
        .borderRadius(Theme.radius)
        .margin({ top: 10 })
      } else if ((c.reply_count ?? 0) > 0) {
        Text('共 ' + (c.reply_count ?? 0) + ' 条回复')
          .fontSize(11)
          .fontColor(Theme.accent)
          .margin({ top: 8 })
      }
    }
    .alignItems(HorizontalAlign.Start)
    .width('100%')
    .padding(14)
    .backgroundColor(Theme.card)
    .borderRadius(Theme.radiusL)
    .border({ width: 1, color: Theme.line })
  }

  @Builder
  commentsBlock() {
    Column() {
      this.commentComposer()
      if (this.comments.length === 0) {
        EmptyBox({ text: '还没有评论' })
      } else {
        ForEach(this.comments, (c: CommentItem, i: number) => {
          Column() {
            this.commentCard(c)
          }
          .width('100%')
          .margin({ top: i === 0 ? 4 : 10 })
        }, (c: CommentItem, i: number) => c.id.toString() + '_' + i.toString())
        Text('共 ' + this.commentTotal + ' 条评论')
          .fontSize(11)
          .fontColor(Theme.sub2)
          .width('100%')
          .textAlign(TextAlign.Center)
          .padding({ top: 18, bottom: 24 })
      }
    }
    .width('100%')
    .padding({ left: 2, right: 2 })
  }

  @Builder
  infoPanel() {
    Scroll(this.infoScroller) {
      Column() {
        this.infoHeader()
        if (this.infoTab === 0) {
          this.detailBlock()
        } else {
          this.commentsBlock()
        }
        Blank().height(30)
      }
      .width('100%')
      .padding({ left: 14, right: 14, bottom: this.bottomInset + 10 })
    }
    .scrollBar(BarState.Off)
    .backgroundColor(Theme.bg)
    .layoutWeight(1)
  }

  // ---------- 全屏侧边面板 ----------
  @Builder
  panelHeader(title: string) {
    Row() {
      Text(title)
        .fontSize(17)
        .fontWeight(FontWeight.Medium)
        .fontColor('#FFFFFF')
        .letterSpacing(0.3)
      Blank()
      if (title === '选集') {
        this.boldIcon($r('app.media.ic_sort'), 18, '#B3FFFFFF')
      }
    }
    .width('100%')
    .padding({ bottom: 6 })
  }

  @Builder
  epPanel() {
    Column() {
      this.panelHeader('选集')
      Scroll() {
        Flex({ wrap: FlexWrap.Wrap }) {
          ForEach(this.sections, (s: Section, i: number) => {
            Text(s.title)
              .fontSize(14)
              .fontWeight(FontWeight.Medium)
              .fontColor(i === this.currentIndex ? '#E8919A' : '#E8E8E8')
              .width('46%')
              .height(50)
              .textAlign(TextAlign.Center)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .backgroundColor(i === this.currentIndex ? '#4A2E32' : '#4A4A4A')
              .border({ width: i === this.currentIndex ? 1 : 0, color: '#E06A76' })
              .borderRadius(10)
              .margin({ right: 10, bottom: 12 })
              .onClick(() => {
                this.switchEpisode(i);
              })
          }, (s: Section) => s.id.toString())
        }
        .width('100%')
      }
      .scrollBar(BarState.Off)
      .height(286)
    }
  }

  @Builder
  speedPanel() {
    Column() {
      this.panelHeader('倍速')
      Scroll() {
        Column() {
          ForEach([0.5, 0.75, 1.0, 1.25, 1.5, 2.0], (v: number) => {
            Text(v.toString() + 'x')
              .fontSize(14)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.speed === v ? '#E8919A' : '#E8E8E8')
              .width('100%')
              .height(52)
              .textAlign(TextAlign.Center)
              .backgroundColor(this.speed === v ? '#4A2E32' : '#4A4A4A')
              .border({ width: this.speed === v ? 1 : 0, color: '#E06A76' })
              .borderRadius(10)
              .margin({ bottom: 12 })
              .onClick(() => {
                this.setSpeed(v);
              })
          }, (v: number) => v.toString())
        }
        .width('100%')
      }
      .scrollBar(BarState.Off)
      .height(256)
    }
  }

  @Builder
  skipPanel() {
    Column() {
      this.panelHeader('快进')
      Text('设置每次快进的时长，并快速跳过当前视频')
        .fontSize(13)
        .fontColor('#B3FFFFFF')
        .lineHeight(20)
        .width('100%')
        .margin({ bottom: 14 })

      Row() {
        Text('跳过时长')
          .fontSize(14)
          .fontColor('#E0E0E0')
        Blank()
        Text(this.skipSec + ' 秒')
          .fontSize(14)
          .fontColor('#FFFFFF')
      }
      .width('100%')
      .margin({ bottom: 10 })

      Row({ space: 10 }) {
        Column() {
          Image($r('app.media.ic_back'))
            .width(16)
            .height(16)
            .fillColor('#FFFFFF')
        }
        .width(40)
        .height(40)
        .borderRadius(20)
        .backgroundColor('#4A4A4A')
        .justifyContent(FlexAlign.Center)
        .onClick(() => {
          this.skipSec = Math.max(10, this.skipSec - 10);
          Api.saveLocal('skip_sec', this.skipSec.toString());
        })

        Slider({
          value: this.skipSec,
          min: 10,
          max: 180,
          step: 10
        })
          .selectedColor('#E06A76')
          .trackColor('#4DFFFFFF')
          .blockColor('#FFFFFF')
          .blockSize({ width: 14, height: 14 })
          .layoutWeight(1)
          .onChange((value: number, mode: SliderChangeMode) => {
            this.skipSec = Math.round(value);
            if (mode === SliderChangeMode.End || mode === SliderChangeMode.Click) {
              Api.saveLocal('skip_sec', this.skipSec.toString());
            }
          })

        Column() {
          Image($r('app.media.ic_chevron'))
            .width(16)
            .height(16)
            .fillColor('#FFFFFF')
        }
        .width(40)
        .height(40)
        .borderRadius(20)
        .backgroundColor('#4A4A4A')
        .justifyContent(FlexAlign.Center)
        .onClick(() => {
          this.skipSec = Math.min(180, this.skipSec + 10);
          Api.saveLocal('skip_sec', this.skipSec.toString());
        })
      }
      .width('100%')
      .margin({ top: 2 })

      Button('立即快进 ' + this.skipSec + ' 秒')
        .fontSize(15)
        .fontWeight(FontWeight.Medium)
        .fontColor('#FFFFFF')
        .backgroundColor('#E4565F')
        .width('100%')
        .height(46)
        .borderRadius(23)
        .margin({ top: 18 })
        .onClick(() => {
          const target = this.duration > 1 ? Math.min(this.duration - 1, this.curTime + this.skipSec) :
            (this.curTime + this.skipSec);
          this.seekTo(target);
          this.panel = '';
          this.showSkip = false;
          promptAction.showToast({ message: '已快进 ' + this.skipSec + ' 秒' });
        })
    }
  }

  /** 屏蔽开关状态（0 底部 / 1 顶部 / 2 滚动 / 3 彩色），在 Builder 内直接读状态才能触发刷新 */
  private blkOn(kind: number): boolean {
    if (kind === 0) {
      return this.blkBottom;
    }
    if (kind === 1) {
      return this.blkTop;
    }
    if (kind === 2) {
      return this.blkScroll;
    }
    return this.blkColor;
  }

  private toggleBlk(kind: number): void {
    if (kind === 0) {
      this.blkBottom = !this.blkBottom;
      Api.saveLocal('dm_blk_bottom', this.blkBottom ? '1' : '0');
    } else if (kind === 1) {
      this.blkTop = !this.blkTop;
      Api.saveLocal('dm_blk_top', this.blkTop ? '1' : '0');
    } else if (kind === 2) {
      this.blkScroll = !this.blkScroll;
      Api.saveLocal('dm_blk_scroll', this.blkScroll ? '1' : '0');
    } else {
      this.blkColor = !this.blkColor;
      Api.saveLocal('dm_blk_color', this.blkColor ? '1' : '0');
    }
  }

  @Builder
  dmBlockBtn(icon: Resource, label: string, kind: number) {
    Column() {
      Column() {
        this.boldIcon(icon, 22, this.blkOn(kind) ? '#E8919A' : '#CCFFFFFF')
      }
      .width('100%')
      .height(42)
      .borderRadius(9)
      .margin({ left: 4, right: 4 })
      .backgroundColor(this.blkOn(kind) ? '#4A2E32' : '#4A4A4A')
      .border({ width: this.blkOn(kind) ? 1 : 0, color: '#E06A76' })
      .justifyContent(FlexAlign.Center)
      .onClick(() => {
        this.toggleBlk(kind);
      })

      Text(label)
        .fontSize(10)
        .fontColor(this.blkOn(kind) ? '#E8919A' : '#A6FFFFFF')
        .margin({ top: 4 })
        .maxLines(1)
    }
    .layoutWeight(1)
    .padding({ left: 3, right: 3 })
  }

  @Builder
  dmAreaBox(label: string, idx: number) {
    Column() {
      Stack({ alignContent: Alignment.Top }) {
        Row()
          .width('100%')
          .height(this.dmArea === idx ? '100%' : (idx === 0 ? '100%' : (idx === 1 ? '75%' : (idx === 2 ? '50%' : '25%'))))
          .backgroundColor(this.dmArea === idx ? '#E8919A' : '#7A7A7A')
      }
      .width(44)
      .height(30)
      .backgroundColor('#4A4A4A')
      .borderRadius(7)
      .border({ width: this.dmArea === idx ? 1 : 0, color: '#E06A76' })
      .clip(true)
      .onClick(() => {
        this.dmArea = idx;
        Api.saveLocal('dm_area', idx.toString());
      })

      Text(label)
        .fontSize(10)
        .fontColor(this.dmArea === idx ? '#E8919A' : '#A6FFFFFF')
        .margin({ top: 4 })
    }
    .layoutWeight(1)
  }

  @Builder
  dmSpeedBox(label: string, sec: number) {
    Text(label)
      .fontSize(11)
      .fontColor(this.dmSpeedSec === sec ? '#E8919A' : '#A6FFFFFF')
      .textAlign(TextAlign.Center)
      .height(30)
      .layoutWeight(1)
      .margin({ left: 2, right: 2 })
      .backgroundColor(this.dmSpeedSec === sec ? '#4A2E32' : '#4A4A4A')
      .borderRadius(7)
      .border({ width: this.dmSpeedSec === sec ? 1 : 0, color: '#E06A76' })
      .onClick(() => {
        this.dmSpeedSec = sec;
        Api.saveLocal('dm_speed', sec.toString());
      })
  }

  /** 开关状态（0 防重叠 / 1 同步速度） */
  private switchOn(kind: number): boolean {
    return kind === 0 ? this.dmAnti : this.dmSync;
  }

  private toggleSwitch(kind: number): void {
    if (kind === 0) {
      this.dmAnti = !this.dmAnti;
      Api.saveLocal('dm_anti', this.dmAnti ? '1' : '0');
    } else {
      this.dmSync = !this.dmSync;
      Api.saveLocal('dm_sync', this.dmSync ? '1' : '0');
    }
  }

  @Builder
  dmSwitchRow(label: string, desc: string, kind: number) {
    Row() {
      Column() {
        Text(label)
          .fontSize(13)
          .fontColor('#FFFFFF')
        Text(desc)
          .fontSize(10)
          .fontColor('#80FFFFFF')
          .margin({ top: 2 })
          .maxLines(1)
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      Toggle({ type: ToggleType.Switch, isOn: this.switchOn(kind) })
        .selectedColor('#E06A76')
        .switchPointColor('#FFFFFF')
        .width(38)
        .height(22)
        .onChange((isOn: boolean) => {
          if (isOn !== this.switchOn(kind)) {
            this.toggleSwitch(kind);
          }
        })
    }
    .width('100%')
    .height(46)
    .margin({ top: 4 })
  }

  @Builder
  dmsetPanel() {
    Column() {
      Scroll() {
        Column() {
          this.panelHeader('弹幕设置')

          Row() {
            Text('来源')
              .fontSize(11)
              .fontColor('#80FFFFFF')
            Text('：' + this.dmSourceLine())
              .fontSize(11)
              .fontColor('#B3FFFFFF')
              .layoutWeight(1)
              .maxLines(2)
              .margin({ left: 2 })
            Text('切换')
              .fontSize(11)
              .fontColor(Theme.accent)
              .onClick(() => {
                this.showDmSrc = true;
              })
          }
          .width('100%')
          .padding({ left: 2, right: 2, bottom: 6 })

        Row() {
          Text('不透明度')
            .fontSize(13)
            .fontColor('#B3FFFFFF')
          Blank()
          Text(Math.round(this.dmOpacity * 100) + '%')
            .fontSize(13)
            .fontColor('#FFFFFF')
        }
        .width('100%')

        Slider({
          value: this.dmOpacity * 100,
          min: 20,
          max: 100,
          step: 1
        })
          .height(26)
          .selectedColor('#E06A76')
          .trackColor('#4DFFFFFF')
          .blockColor('#FFFFFF')
          .blockSize({ width: 12, height: 12 })
          .width('100%')
          .onChange((value: number, mode: SliderChangeMode) => {
            this.dmOpacity = value / 100;
            if (mode === SliderChangeMode.End || mode === SliderChangeMode.Click) {
              Api.saveLocal('dm_opacity', this.dmOpacity.toString());
            }
          })

        Text('屏蔽弹幕类型')
          .fontSize(13)
          .fontColor('#B3FFFFFF')
          .width('100%')
          .margin({ top: 10, bottom: 8 })

        Row() {
          this.dmBlockBtn($r('app.media.ic_dm_bottom'), '屏蔽底部', 0)
          this.dmBlockBtn($r('app.media.ic_dm_top'), '屏蔽顶部', 1)
          this.dmBlockBtn($r('app.media.ic_dm_scroll'), '屏蔽滚动', 2)
          this.dmBlockBtn($r('app.media.ic_dm_color'), '屏蔽彩色', 3)
        }
        .width('100%')

        Text('防重叠与同步')
          .fontSize(13)
          .fontColor('#B3FFFFFF')
          .width('100%')
          .margin({ top: 10 })

        this.dmSwitchRow('防止弹幕重叠', '同一轨道错开出现，避免压字', 0)
        this.dmSwitchRow('同步视频速度', '二倍速时弹幕同步变快', 1)

        Text('弹幕速度')
          .fontSize(13)
          .fontColor('#B3FFFFFF')
          .width('100%')
          .margin({ top: 8, bottom: 6 })

        Row() {
          this.dmSpeedBox(DM_SPEED_NAME[0], DM_SPEED_SEC[0])
          this.dmSpeedBox(DM_SPEED_NAME[1], DM_SPEED_SEC[1])
          this.dmSpeedBox(DM_SPEED_NAME[2], DM_SPEED_SEC[2])
          this.dmSpeedBox(DM_SPEED_NAME[3], DM_SPEED_SEC[3])
          this.dmSpeedBox(DM_SPEED_NAME[4], DM_SPEED_SEC[4])
        }
        .width('100%')

        Text('显示区域')
          .fontSize(13)
          .fontColor('#B3FFFFFF')
          .width('100%')
          .margin({ top: 10, bottom: 6 })

        Row() {
          this.dmAreaBox('全屏', 0)
          this.dmAreaBox('3/4', 1)
          this.dmAreaBox('半屏', 2)
          this.dmAreaBox('1/4', 3)
        }
        .width('100%')

        Row() {
          Text('字号大小')
            .fontSize(13)
            .fontColor('#B3FFFFFF')
          Blank()
          Text(Math.round(this.dmScale * 100) + '%')
            .fontSize(13)
            .fontColor('#FFFFFF')
        }
        .width('100%')
        .margin({ top: 8 })

        Slider({
          value: this.dmScale * 100,
          min: 10,
          max: 100,
          step: 1
        })
          .height(26)
          .selectedColor('#E06A76')
          .trackColor('#4DFFFFFF')
          .blockColor('#FFFFFF')
          .blockSize({ width: 12, height: 12 })
          .width('100%')
          .onChange((value: number, mode: SliderChangeMode) => {
            this.dmScale = value / 100;
            if (mode === SliderChangeMode.End || mode === SliderChangeMode.Click) {
              Api.saveLocal('dm_scale', this.dmScale.toString());
            }
          })

      }
      .width('100%')
    }
    .scrollBar(BarState.Off)
    .height(280)

    Text('恢复默认设置')
      .fontSize(13)
      .fontColor('#CCFFFFFF')
      .width('100%')
      .height(42)
      .textAlign(TextAlign.Center)
      .backgroundColor('#3DFFFFFF')
      .borderRadius(19)
      .clip(true)
      .margin({ top: 10 })
      .onClick(() => {
        this.resetDm();
      })
    }
  }

  @Builder
  sidePanel() {
    Column() {
      if (this.panel === 'ep') {
        this.epPanel()
      } else if (this.panel === 'speed') {
        this.speedPanel()
      } else if (this.panel === 'skip') {
        this.skipPanel()
      } else if (this.panel === 'dmset') {
        this.dmsetPanel()
      }
    }
    .width(326)
    .padding({ left: 18, right: 18, top: 10, bottom: 10 })
    .constraintSize({ maxHeight: 380 })
    .backgroundColor('#F21F1F1F')
    .borderRadius(16)
    .clip(true)
    .transition(TransitionEffect.translate({ x: 40 }).combine(TransitionEffect.OPACITY)
      .animation({ duration: 220, curve: Curve.EaseOut }))
  }

  @Builder
  panelLayer() {
    Stack({ alignContent: Alignment.End }) {
      Row()
        .width('100%')
        .height('100%')
        .onClick(() => {
          this.panel = '';
          this.showControls();
        })

      Row() {
        this.sidePanel()
        Column() {
          this.boldIcon($r('app.media.ic_chevron'), 22, '#FFFFFF')
        }
        .width(44)
        .height(68)
        .borderRadius(22)
        .backgroundColor('#59000000')
        .clip(true)
        .justifyContent(FlexAlign.Center)
        .margin({ left: 14, right: 12 })
        .onClick(() => {
          this.panel = '';
          this.showControls();
        })
      }
      .justifyContent(FlexAlign.End)
    }
    .width('100%')
    .height('100%')
  }

  // ---------- 弹幕发送 ----------
  @Builder
  dmModeChip(label: string, mode: number) {
    Text(label)
      .fontSize(11)
      .fontColor(this.dmMode === mode ? '#FFFFFF' : '#A6FFFFFF')
      .textAlign(TextAlign.Center)
      .height(26)
      .padding({ left: 14, right: 14 })
      .margin({ right: 8 })
      .backgroundColor(this.dmMode === mode ? '#E4565F' : '#4A4A4A')
      .borderRadius(13)
      .onClick(() => {
        this.dmMode = mode;
      })
  }

  @Builder
  dmSendPanel() {
    Column() {
      Row() {
        ForEach(DM_COLORS, (c: number) => {
          Stack() {
            Circle()
              .width(20)
              .height(20)
              .fill(this.dmColor === c ? this.intToColor(c) : this.intToColor(c))
            if (this.dmColor === c) {
              Circle()
                .width(26)
                .height(26)
                .fillOpacity(0)
                .stroke('#FFFFFF')
                .strokeWidth(1.6)
            }
          }
          .width(28)
          .height(28)
          .onClick(() => {
            this.dmColor = c;
          })
        }, (c: number) => c.toString())
      }
      .width('100%')
      .justifyContent(FlexAlign.SpaceBetween)

      Row() {
        this.dmModeChip('滚动', 0)
        this.dmModeChip('顶部', 1)
        this.dmModeChip('底部', 2)
        Blank()
        Text(this.dmText.length + '/100')
          .fontSize(10)
          .fontColor('#80FFFFFF')
      }
      .width('100%')
      .margin({ top: 10 })

      Row() {
        TextInput({ text: this.dmText, placeholder: '发送一条友好的弹幕吧' })
          .fontSize(12)
          .fontColor('#FFFFFF')
          .placeholderColor('#80FFFFFF')
          .backgroundColor('#4A4A4A')
          .borderRadius(18)
          .height(36)
          .padding({ left: 14 })
          .maxLength(100)
          .layoutWeight(1)
          .onChange((v: string) => {
            this.dmText = v;
          })
          .onSubmit(() => {
            this.sendDanmaku();
          })
        Text('发送')
          .fontSize(12)
          .fontColor(this.dmText.length > 0 ? '#FFFFFF' : '#80FFFFFF')
          .width(58)
          .height(36)
          .textAlign(TextAlign.Center)
          .backgroundColor(this.dmText.length > 0 ? '#E4565F' : '#4A4A4A')
          .borderRadius(18)
          .margin({ left: 10 })
          .onClick(() => {
            this.sendDanmaku();
          })
      }
      .width('100%')
      .margin({ top: 12 })
    }
    .width(this.fullscreen ? '62%' : '92%')
    .padding({ left: 16, right: 16, top: 14, bottom: 14 })
    .backgroundColor('#E6232323')
    .borderRadius(16)
    .margin({ bottom: this.fullscreen ? 84 : (this.bottomInset + 20) })
    .transition(TransitionEffect.OPACITY.combine(TransitionEffect.translate({ y: 20 }))
      .animation({ duration: 200 }))
  }

  private intToColor(v: number): string {
    const r = Math.floor(v / 65536) % 256;
    const g = Math.floor(v / 256) % 256;
    const b = v % 256;
    return 'rgb(' + r + ',' + g + ',' + b + ')';
  }

  // ---------- 竖屏底部弹层 ----------
  @Builder
  skipSheet() {
    Column() {
      Text('快进')
        .fontSize(16)
        .fontWeight(FontWeight.Medium)
        .fontColor(Theme.text)
        .width('100%')
        .padding({ left: 16, right: 16, top: 16, bottom: 4 })

      Text('设置每次快进的时长，并快速跳过当前视频')
        .fontSize(13)
        .fontColor(Theme.sub)
        .lineHeight(20)
        .width('100%')
        .padding({ left: 16, right: 16, top: 6, bottom: 14 })

      Row() {
        Text('跳过时长')
          .fontSize(14)
          .fontColor(Theme.text)
        Blank()
        Text(this.skipSec + ' 秒')
          .fontSize(14)
          .fontColor(Theme.text)
      }
      .width('100%')
      .padding({ left: 16, right: 16, bottom: 8 })

      Row({ space: 12 }) {
        Column() {
          Image($r('app.media.ic_back'))
            .width(16)
            .height(16)
            .fillColor(Theme.text)
        }
        .width(44)
        .height(44)
        .borderRadius(22)
        .backgroundColor(Theme.card)
        .justifyContent(FlexAlign.Center)
        .onClick(() => {
          this.skipSec = Math.max(10, this.skipSec - 10);
          Api.saveLocal('skip_sec', this.skipSec.toString());
        })

        Slider({
          value: this.skipSec,
          min: 10,
          max: 180,
          step: 10
        })
          .selectedColor('#E06A76')
          .trackColor('#33FFFFFF')
          .blockColor('#E06A76')
          .blockSize({ width: 16, height: 16 })
          .trackThickness(4)
          .layoutWeight(1)
          .height(44)
          .onChange((value: number, mode: SliderChangeMode) => {
            this.skipSec = Math.round(value);
            if (mode === SliderChangeMode.End || mode === SliderChangeMode.Click) {
              Api.saveLocal('skip_sec', this.skipSec.toString());
            }
          })

        Column() {
          Image($r('app.media.ic_chevron'))
            .width(16)
            .height(16)
            .fillColor(Theme.text)
        }
        .width(44)
        .height(44)
        .borderRadius(22)
        .backgroundColor(Theme.card)
        .justifyContent(FlexAlign.Center)
        .onClick(() => {
          this.skipSec = Math.min(180, this.skipSec + 10);
          Api.saveLocal('skip_sec', this.skipSec.toString());
        })
      }
      .width('100%')
      .padding({ left: 16, right: 16 })

      Button('立即快进 ' + this.skipSec + ' 秒')
        .fontSize(15)
        .fontColor('#FFFFFF')
        .backgroundColor('#E4565F')
        .width('96%')
        .height(48)
        .borderRadius(24)
        .margin({ top: 20, bottom: this.bottomInset + 16 })
        .onClick(() => {
          const target = this.duration > 1 ? Math.min(this.duration - 1, this.curTime + this.skipSec) :
            (this.curTime + this.skipSec);
          this.seekTo(target);
          this.showSkip = false;
          promptAction.showToast({ message: '已快进 ' + this.skipSec + ' 秒' });
        })
    }
    .width('100%')
    .backgroundColor(Theme.bgAlt)
    .borderRadius({ topLeft: 18, topRight: 18 })
  }

  @Builder
  episodeSheet() {
    Column() {
      Row() {
        Text('选集')
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor(Theme.text)
        Text('共 ' + this.sections.length + ' 集')
          .fontSize(11)
          .fontColor(Theme.sub2)
          .margin({ left: 6 })
        Blank()
        Text('关闭')
          .fontSize(12)
          .fontColor(Theme.sub)
          .onClick(() => {
            this.showEpisodes = false;
          })
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 14, bottom: 10 })

      Scroll() {
        Flex({ wrap: FlexWrap.Wrap }) {
          ForEach(this.sections, (s: Section, i: number) => {
            Text(s.title)
              .fontSize(12)
              .fontColor(i === this.currentIndex ? Theme.accent : Theme.text)
              .backgroundColor(i === this.currentIndex ? '#2A1416' : Theme.card)
              .border({ width: i === this.currentIndex ? 1 : 0, color: Theme.accent })
              .padding({ left: 12, right: 12, top: 10, bottom: 10 })
              .borderRadius(8)
              .margin({ right: 8, bottom: 8 })
              .onClick(() => {
                this.showEpisodes = false;
                this.switchEpisode(i);
              })
          }, (s: Section) => s.id.toString())
        }
        .width('100%')
        .padding({ left: 16, right: 16, bottom: 24 })
      }
      .constraintSize({ maxHeight: 360 })
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .backgroundColor(Theme.bgAlt)
    .borderRadius({ topLeft: 18, topRight: 18 })
  }

  @Builder
  speedSheet() {
    Column() {
      Text('播放速度')
        .fontSize(14)
        .fontColor(Theme.text)
        .width('100%')
        .padding({ left: 16, top: 14, bottom: 6 })
      ForEach([0.5, 0.75, 1.0, 1.25, 1.5, 2.0], (v: number) => {
        Row() {
          Text(v.toString() + 'x')
            .fontSize(14)
            .fontColor(this.speed === v ? Theme.accent : Theme.text)
          Blank()
          if (this.speed === v) {
            Text('✓')
              .fontSize(14)
              .fontColor(Theme.accent)
          }
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 12, bottom: 12 })
        .onClick(() => {
          this.setSpeed(v);
        })
      }, (v: number) => v.toString())
    }
    .width('100%')
    .padding({ bottom: 16 })
    .backgroundColor(Theme.bgAlt)
    .borderRadius({ topLeft: 18, topRight: 18 })
  }

  @Builder
  sourceSheet() {
    Column() {
      Text('播放线路')
        .fontSize(14)
        .fontColor(Theme.text)
        .width('100%')
        .padding({ left: 16, top: 14, bottom: 6 })
      if (this.sources.length === 0) {
        Text('没有更多线路')
          .fontSize(12)
          .fontColor(Theme.sub2)
          .padding(16)
      } else {
        ForEach(this.sources, (s: PlayFrom) => {
          Row() {
            Text(s.title)
              .fontSize(14)
              .fontColor(this.activeSource === s.code ? Theme.accent : Theme.text)
            Text('（' + s.count + ' 集）')
              .fontSize(11)
              .fontColor(Theme.sub2)
              .margin({ left: 4 })
            Blank()
            if (this.activeSource === s.code) {
              Text('✓')
                .fontSize(14)
                .fontColor(Theme.accent)
            }
          }
          .width('100%')
          .padding({ left: 16, right: 16, top: 12, bottom: 12 })
          .onClick(() => {
            this.changeSource(s.code);
          })
        }, (s: PlayFrom) => s.code)
      }
    }
    .width('100%')
    .padding({ bottom: 16 })
    .backgroundColor(Theme.bgAlt)
    .borderRadius({ topLeft: 18, topRight: 18 })
  }

  @Builder
  dmSrcRow(kind: string, title: string, sub: string) {
    Row() {
      Column() {
        Text(title)
          .fontSize(14)
          .fontColor(this.dmSrc === kind ? Theme.accent : Theme.text)
        Text(sub)
          .fontSize(10)
          .fontColor(Theme.sub2)
          .lineHeight(15)
          .margin({ top: 3 })
          .maxLines(2)
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      if (this.dmSrc === kind) {
        Text('✓')
          .fontSize(14)
          .fontColor(Theme.accent)
      }
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 11, bottom: 11 })
    .onClick(() => {
      this.useDmSource(kind);
    })
  }

  @Builder
  dmSrcStatus(kind: string) {
    if (this.dmSrc === kind && this.dmSrcNote.length > 0) {
      Text(this.dmSrcNote)
        .fontSize(10)
        .fontColor(this.dmSrcNote.indexOf('条') >= 0 ? '#7ED39A' : '#E97F84')
        .lineHeight(15)
        .width('100%')
        .padding({ left: 16, right: 16, bottom: 6 })
    }
  }

  @Builder
  dmSourceSheet() {
    Column() {
      Row() {
        Text('弹幕换源')
          .fontSize(14)
          .fontColor(Theme.text)
        Blank()
        Text('关闭')
          .fontSize(12)
          .fontColor(Theme.sub2)
          .onClick(() => {
            this.showDmSrc = false;
          })
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 14, bottom: 4 })

      Scroll() {
        Column() {
          this.dmSrcRow('self', '本站弹幕', '与番剧集数严格对应，默认选择')

          this.dmSrcRow('bili', '哔哩哔哩弹幕',
            this.biliCids.length > 0
              ? ('已绑定「' + this.biliBoundTitle + '」· 第 ' + this.biliEpShow() + ' / ' +
                this.biliCids.length + ' 集')
              : '免登录，弹幕量最大；第一次用需要匹配一次番剧')
          this.dmSrcStatus('bili')

          if (this.dmSrc === 'bili' && this.biliCids.length === 0) {
            Text(this.biliCands.length > 0 ? '重新搜索 B 站番剧' : '搜索 B 站番剧')
              .fontSize(12)
              .fontColor(Theme.accent)
              .width('100%')
              .padding({ left: 16, bottom: 8 })
              .onClick(() => {
                this.autoMatchBili();
              })
          }

          if (this.dmSrc === 'bili' && this.biliCids.length > 0) {
            Row() {
              Text('对应 B 站集数')
                .fontSize(11)
                .fontColor(Theme.sub2)
              Blank()
              Text('－')
                .fontSize(16)
                .fontColor(Theme.text)
                .padding({ left: 14, right: 14 })
                .onClick(() => {
                  this.nudgeBiliOffset(-1);
                })
              Text(this.biliEpShow().toString())
                .fontSize(13)
                .fontColor(Theme.accent)
              Text('＋')
                .fontSize(16)
                .fontColor(Theme.text)
                .padding({ left: 14, right: 14 })
                .onClick(() => {
                  this.nudgeBiliOffset(1);
                })
            }
            .width('100%')
            .padding({ left: 16, right: 16, bottom: 8 })

            Text('重新匹配番剧')
              .fontSize(12)
              .fontColor(Theme.accent)
              .width('100%')
              .padding({ left: 16, bottom: 10 })
              .onClick(() => {
                this.biliCids = [];
                this.autoMatchBili();
              })
          }

          if (this.dmSrcBusy) {
            Row() {
              LoadingProgress()
                .width(14)
                .height(14)
                .color(Theme.accent)
              Text('正在匹配…')
                .fontSize(11)
                .fontColor(Theme.sub2)
                .margin({ left: 6 })
            }
            .width('100%')
            .padding({ left: 16, bottom: 8 })
          }

          if (this.biliCands.length > 0) {
            Text('B 站搜到这些，点一下绑定：')
              .fontSize(10)
              .fontColor(Theme.sub2)
              .width('100%')
              .padding({ left: 16, bottom: 2 })
            ForEach(this.biliCands, (c: BiliSeason) => {
              Row() {
                Text(c.title)
                  .fontSize(13)
                  .fontColor(Theme.text)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .layoutWeight(1)
                if (c.epCount > 0) {
                  Text(c.epCount + ' 集')
                    .fontSize(11)
                    .fontColor(Theme.sub2)
                    .margin({ left: 8 })
                }
              }
              .width('100%')
              .padding({ left: 16, right: 16, top: 10, bottom: 10 })
              .onClick(() => {
                this.bindBili(c);
              })
            }, (c: BiliSeason) => c.seasonId.toString())
          }

          Row() {
            TextInput({ placeholder: '搜不到就贴 B 站链接：…/bangumi/play/ep123456', text: this.biliLink })
              .fontSize(11)
              .fontColor(Theme.text)
              .placeholderColor(Theme.sub2)
              .backgroundColor(Theme.cardHi)
              .borderRadius(8)
              .height(34)
              .layoutWeight(1)
              .onChange((v: string) => {
                this.biliLink = v;
              })
            Button('绑定')
              .fontSize(11)
              .fontColor('#FFFFFF')
              .backgroundColor(Theme.accent)
              .height(34)
              .margin({ left: 8 })
              .onClick(() => {
                this.bindBiliLink();
              })
          }
          .width('100%')
          .padding({ left: 16, right: 16, top: 6, bottom: 8 })

          this.dmSrcRow('ddp', '弹弹play 弹幕',
            this.ddpReady
              ? '官方弹幕库 + 关联第三方站点，按番名/集数自动匹配'
              : '还没配置（我的 → 设置 → 外部弹幕 填 AppId / AppSecret）')
          this.dmSrcStatus('ddp')

          Text('外部弹幕按番名与集数匹配，可能与画面有几秒偏差；对不上时用「对应 B 站集数」微调。\n' +
            'B 站弹幕来源：哔哩哔哩；弹弹play 数据来源：弹弹play开放弹幕网络')
            .fontSize(10)
            .fontColor(Theme.sub2)
            .lineHeight(15)
            .width('100%')
            .padding({ left: 16, right: 16, top: 6, bottom: 14 })
        }
        .width('100%')
      }
      .constraintSize({ maxHeight: 350 })
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .backgroundColor(Theme.bgAlt)
    .borderRadius({ topLeft: 18, topRight: 18 })
  }

  @Builder
  favSheet() {
    Column() {
      Text('追番状态')
        .fontSize(14)
        .fontColor(Theme.text)
        .width('100%')
        .padding({ left: 16, top: 14, bottom: 4 })
      ForEach([
        { 'cat': 'watching', 'label': '正在追', 'desc': '更新时提醒我' },
        { 'cat': 'want', 'label': '想看', 'desc': '先收藏，等有空看' },
        { 'cat': 'watched', 'label': '看过', 'desc': '已经追完了' },
        { 'cat': '', 'label': '取消追番', 'desc': '从追番列表移除' }
      ], (item: Record<string, string>) => {
        Row() {
          Column() {
            Text(item.label)
              .fontSize(14)
              .fontColor(item.cat === this.favCategory ? Theme.accent : Theme.text)
            Text(item.desc)
              .fontSize(11)
              .fontColor(Theme.sub2)
              .margin({ top: 3 })
          }
          .alignItems(HorizontalAlign.Start)
          Blank()
          if (item.cat === this.favCategory) {
            Text('✓')
              .fontSize(14)
              .fontColor(Theme.accent)
          }
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 11, bottom: 11 })
        .onClick(() => {
          this.markFavorite(item.cat);
        })
      }, (item: Record<string, string>) => item.cat + item.label)
    }
    .width('100%')
    .padding({ bottom: this.bottomInset + 12 })
    .backgroundColor(Theme.bgAlt)
    .borderRadius({ topLeft: 18, topRight: 18 })
  }

  // ---------- 兼容模式顶栏 ----------
  @Builder
  webTopBar() {
    Row() {
      this.iconBtn($r('app.media.ic_back'), 20, '#FFFFFF', () => {
        if (this.fullscreen) {
          this.exitLandscape();
        } else {
          this.onClose();
        }
      })
      Column() {
        Text(this.detail !== null ? this.detail.title : '')
          .fontSize(13)
          .fontColor('#FFFFFF')
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(this.epTitle + ' · 兼容模式')
          .fontSize(10)
          .fontColor('#B3FFFFFF')
          .margin({ top: 2 })
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      .margin({ left: 4 })

      Text('系统播放')
        .fontSize(11)
        .fontColor('#FFFFFF')
        .padding({ left: 10, right: 10, top: 5, bottom: 5 })
        .backgroundColor('#4D000000')
        .borderRadius(12)
        .onClick(() => {
          this.backToNative();
        })
      Text('选集')
        .fontSize(11)
        .fontColor('#FFFFFF')
        .padding({ left: 10, right: 10, top: 5, bottom: 5 })
        .backgroundColor('#4D000000')
        .borderRadius(12)
        .margin({ left: 8 })
        .onClick(() => {
          if (this.fullscreen) {
            this.openPanel('ep');
          } else {
            this.showEpisodes = true;
          }
        })
      if (this.fullscreen) {
        Text('退出全屏')
          .fontSize(11)
          .fontColor('#FFFFFF')
          .padding({ left: 10, right: 10, top: 5, bottom: 5 })
          .backgroundColor('#4D000000')
          .borderRadius(12)
          .margin({ left: 8 })
          .onClick(() => {
            this.exitLandscape();
          })
      }
    }
    .width('100%')
    .padding({ left: 6, right: 12, top: this.topInset + 4 })
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      Column() {
        Column() {
          Stack({ alignContent: Alignment.Center }) {
            Stack({ alignContent: Alignment.Center }) {
              this.videoSurface()
            }
            .width(this.fullscreen ? this.videoBoxW : '100%')
            .height(this.fullscreen ? this.videoBoxH : this.portraitH)
            .backgroundColor('#000000')

            if (this.useWeb) {
              this.webTopBar()
            } else if (this.fullscreen) {
              if (this.locked) {
                Row()
                  .width('100%')
                  .height('100%')
                  .onClick(() => {
                    this.showLockHint();
                  })
                if (this.lockHint) {
                  this.lockButton()
                }
              } else {
                if (!this.controlsVisible) {
                  Row()
                    .width('100%')
                    .height('100%')
                    .onClick(() => {
                      this.showControls();
                    })
                }
                if (this.controlsVisible) {
                  this.landscapeOverlay()
                }
                if (this.controlsVisible && this.panel.length === 0) {
                  this.lockButton()
                }
              }
            } else if (!this.controlsVisible) {
              Row()
                .width('100%')
                .height('100%')
                .onClick(() => {
                  this.showControls();
                })
            } else {
              this.portraitOverlay()
            }

            if (this.seekHint) {
              this.seekHintLayer()
            }
          }
          .width('100%')
          .height(this.fullscreen ? '100%' : this.portraitH)
          .backgroundColor('#000000')
          .onAreaChange((oldArea: Area, newArea: Area) => {
            const w = Number(newArea.width);
            const h = Number(newArea.height);
            if (w > 1 && h > 1) {
              this.swipeW = w;
              this.swipeH = h;
            }
          })
          .onTouch((e: TouchEvent) => {
            if (e.type === TouchType.Down && e.touches.length > 0) {
              this.downY = e.touches[0].y;
            } else if (e.type === TouchType.Up || e.type === TouchType.Cancel) {
              this.touchSlider = false;
            }
          })
          .parallelGesture(
            PanGesture({ fingers: 1, direction: PanDirection.Horizontal, distance: 10 })
              .onActionStart(() => {
                this.onSwipeStart();
              })
              .onActionUpdate((ev: GestureEvent) => {
                this.onSwipeUpdate(ev);
              })
              .onActionEnd(() => {
                this.onSwipeEnd();
              })
              .onActionCancel(() => {
                this.onSwipeEnd();
              })
          )
        }
        .width('100%')
        .padding({ top: this.fullscreen ? 0 : this.topInset })
        .backgroundColor('#000000')

        if (!this.fullscreen) {
          this.infoPanel()
        }
      }
      .width('100%')
      .height('100%')
      .onAreaChange((oldArea: Area, newArea: Area) => {
        const w = Number(newArea.width);
        if (w > 1 && Math.abs(w - this.rootW) > 1) {
          this.rootW = w;
          if (!this.fullscreen) {
            this.portraitH = w * 9 / 16;
          }
        }
      })

      if (this.fullscreen && this.panel.length > 0) {
        this.panelLayer()
      }

      if (this.showDmSend) {
        Column() {
          Blank()
            .layoutWeight(1)
            .onClick(() => {
              this.showDmSend = false;
              this.showControls();
            })
          Row() {
            Blank()
            this.dmSendPanel()
            Blank()
          }
          .width('100%')
        }
        .width('100%')
        .height('100%')
      }

      if (!this.fullscreen && this.showEpisodes) {
        Column() {
          Blank()
            .layoutWeight(1)
            .onClick(() => {
              this.closePanels();
            })
          this.episodeSheet()
        }
        .width('100%')
        .height('100%')
        .backgroundColor('#99000000')
      }

      if (!this.fullscreen && this.showSpeed) {
        Column() {
          Blank()
            .layoutWeight(1)
            .onClick(() => {
              this.closePanels();
            })
          this.speedSheet()
        }
        .width('100%')
        .height('100%')
        .backgroundColor('#99000000')
      }

      if (this.showSource) {
        Column() {
          Blank()
            .layoutWeight(1)
            .onClick(() => {
              this.closePanels();
            })
          this.sourceSheet()
        }
        .width('100%')
        .height('100%')
        .backgroundColor('#99000000')
      }

      if (this.showDmSrc) {
        Column() {
          Blank()
            .layoutWeight(1)
            .onClick(() => {
              this.showDmSrc = false;
            })
          this.dmSourceSheet()
        }
        .width('100%')
        .height('100%')
        .backgroundColor('#99000000')
      }

      if (this.showSkip && !this.fullscreen) {
        Column() {
          Blank()
            .layoutWeight(1)
            .onClick(() => {
              this.showSkip = false;
            })
          this.skipSheet()
        }
        .width('100%')
        .height('100%')
        .backgroundColor('#99000000')
      }

      if (this.showFav) {
        Column() {
          Blank()
            .layoutWeight(1)
            .onClick(() => {
              this.showFav = false;
            })
          this.favSheet()
        }
        .width('100%')
        .height('100%')
        .backgroundColor('#99000000')
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(Theme.bg)
  }
}