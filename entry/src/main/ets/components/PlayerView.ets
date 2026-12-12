import { router, promptAction, window, display } from '@kit.ArkUI';
import { media } from '@kit.MediaKit';
import { webview } from '@kit.ArkWeb';
import { BusinessError } from '@kit.BasicServicesKit';
import { Api, ApiError } from '../common/Api';
import { Theme } from '../common/Theme';
import { Utils } from '../common/Utils';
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
  speed: number;
}

/** 弹幕可选颜色（十进制 RGB） */
const DM_COLORS: number[] = [
  16777215, 16726832, 16739125, 16754483, 16767370, 16771405, 15262538, 9159498, 5036388, 3135190, 4886745
];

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
  @State blkBottom: boolean = false;
  @State blkTop: boolean = false;
  @State blkScroll: boolean = false;
  @State blkColor: boolean = false;

  // ---------- 画面比例 ----------
  @State videoBoxW: number = 320;
  @State videoBoxH: number = 180;
  @State rootW: number = 0;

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
  private laneFree: number[] = [];
  private tickTimer: number = -1;
  private hideTimer: number = -1;
  private lockTimer: number = -1;
  private lastReport: number = 0;
  private basePos: number = 0;
  private baseTs: number = 0;
  private starting: boolean = false;
  private autoSkipped: boolean = false;
  private autoNextDone: boolean = false;
  private skipSec: number = 90;
  private autoSkipOn: boolean = false;

  // 兼容内核
  @State useWeb: boolean = false;
  @State webReady: boolean = false;
  private webCtrl: webview.WebviewController = new webview.WebviewController();
  private epScroller: Scroller = new Scroller();
  private currentUrl: string = '';

  // ---------- 生命周期 ----------
  aboutToAppear(): void {
    this.wantSectionId = this.startSectionId;
    this.startAt = this.startAtProp;
    this.measureVideo();
    this.applyPortraitImmersive();
    this.keepScreenOn(true);
    this.loadPrefs();
    this.updateClock();
    this.startTick();
    this.init();
    this.showControls();
  }

  aboutToDisappear(): void {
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

  private loadPrefs(): void {
    Api.readLocal('danmaku_on', '1').then((v) => {
      this.danmakuOn = v === '1';
    });
    Api.readLocal('auto_skip', '0').then((v) => {
      this.autoSkipOn = v === '1';
    });
    Api.readLocal('skip_sec', '90').then((v) => {
      const n = Number(v);
      if (!isNaN(n) && n > 0) {
        this.skipSec = n;
      }
    });
    Api.readLocal('dm_opacity', '0.78').then((v) => {
      const n = Number(v);
      if (!isNaN(n) && n > 0.1) {
        this.dmOpacity = n;
      }
    });
    Api.readLocal('dm_scale', '0.4').then((v) => {
      const n = Number(v);
      if (!isNaN(n) && n > 0.1) {
        this.dmScale = n;
      }
    });
    Api.readLocal('dm_area', '0').then((v) => {
      const n = Number(v);
      if (!isNaN(n) && n >= 0 && n <= 3) {
        this.dmArea = n;
      }
    });
  }

  private updateClock(): void {
    const d = new Date();
    const hh = d.getHours() < 10 ? '0' + d.getHours() : d.getHours().toString();
    const mm = d.getMinutes() < 10 ? '0' + d.getMinutes() : d.getMinutes().toString();
    this.clock = hh + ':' + mm;
  }

  private async init(): Promise<void> {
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
          this.playing = true;
        } else if (state === 'paused') {
          this.playing = false;
        } else if (state === 'completed') {
          this.playing = false;
          this.onCompleted();
        } else if (state === 'error') {
          this.switchToWeb('系统播放器不支持该片源，已切换兼容模式');
        }
      });
      p.on('timeUpdate', (time: number) => {
        this.basePos = time / 1000;
        this.baseTs = Date.now();
        if (!this.dragging) {
          this.curTime = this.basePos;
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
    this.playing = !this.playing;
    if (this.playing) {
      p.play();
    } else {
      p.pause();
    }
    this.showControls();
  }

  private seekTo(seconds: number): void {
    const p = this.player;
    if (p !== null) {
      p.seek(Math.floor(seconds * 1000), media.SeekMode.SEEK_CLOSEST);
      this.basePos = seconds;
      this.baseTs = Date.now();
      this.curTime = seconds;
    }
  }

  private onCompleted(): void {
    if (this.currentIndex + 1 < this.sections.length) {
      this.switchEpisode(this.currentIndex + 1);
    }
  }

  private switchEpisode(index: number): void {
    if (index < 0 || index >= this.sections.length) {
      return;
    }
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
    const p = this.player;
    if (p !== null) {
      try {
        p.setSpeed(this.speedToEnum(v));
      } catch (e) {
        // 低版本或个别片源不支持变速时忽略
      }
    }
    this.speed = v;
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
    this.panel = '';
    this.locked = false;
    this.layoutVideoBox();
    this.fullscreen = true;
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
    this.panel = '';
    this.showDmSend = false;
    this.locked = false;
    this.fullscreen = false;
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
  private async loadDanmaku(sectionId: number): Promise<void> {
    this.dmAll = [];
    this.dmActive = [];
    this.dmCursor = 0;
    this.laneFree = [];
    try {
      const res = await Api.danmaku(sectionId);
      const items = res.items ?? [];
      for (let i = 0; i < items.length; i++) {
        items[i].color = this.normalizeColor(items[i].color);
      }
      this.dmAll = items.sort((a: DanmakuItem, b: DanmakuItem) => a.time_point - b.time_point);
    } catch (e) {
      this.dmAll = [];
    }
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
      t = t + (Date.now() - this.baseTs) / 1000;
    }
    if (this.duration > 0 && t > this.duration) {
      t = this.duration;
    }
    return t;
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

  private blocked(item: DanmakuItem): boolean {
    const mode = (item.mode ?? 'normal').toLowerCase();
    const isTop = mode.indexOf('top') >= 0;
    const isBottom = mode.indexOf('bottom') >= 0;
    if (isTop && this.blkTop) {
      return true;
    }
    if (isBottom && this.blkBottom) {
      return true;
    }
    if (!isTop && !isBottom && this.blkScroll) {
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

  private spawn(item: DanmakuItem, now: number, laneH: number, lanes: number): void {
    if (item.content.length === 0) {
      return;
    }
    if (this.blocked(item)) {
      return;
    }
    const text = item.content;
    const w = this.canvasCtx.measureText(text).width;
    if (this.laneFree.length !== lanes) {
      this.laneFree = [];
      for (let i = 0; i < lanes; i++) {
        this.laneFree.push(0);
      }
    }
    let lane = -1;
    for (let i = 0; i < lanes; i++) {
      if (this.laneFree[i] <= now) {
        lane = i;
        break;
      }
    }
    if (lane < 0) {
      return;
    }
    if (this.dmActive.length > lanes * 2) {
      return;
    }
    this.laneFree[lane] = now + 4.2;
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
      speed: (this.cw + w) / 8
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
    this.ensureCanvasSize();
    const ctx = this.canvasCtx;
    ctx.clearRect(0, 0, this.cw, this.ch);
    if (this.useWeb) {
      return;
    }
    const now = this.smoothTime();
    if (this.dmCursor > 0 && this.dmCursor <= this.dmAll.length &&
      this.dmAll[this.dmCursor - 1].time_point > now + 2) {
      this.dmCursor = 0;
      this.dmActive = [];
      this.laneFree = [];
    }
    const fontVp = this.dmFontVp();
    const laneH = fontVp + 8;
    const lanes = Math.max(1, Math.floor((this.ch * this.areaRatio()) / laneH));
    ctx.font = Math.round(vp2px(fontVp)).toString() + 'px sans-serif';
    ctx.textBaseline = 'top';
    if (this.danmakuOn) {
      ctx.globalAlpha = this.dmOpacity;
    }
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
      const x = this.cw - (now - d.start) * d.speed;
      if (x + d.width < 0) {
        continue;
      }
      const y = d.lane * laneH + 4;
      if (this.danmakuOn) {
        ctx.fillStyle = d.color;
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
      time_point: Math.floor(this.smoothTime()),
      color: this.dmColor,
      mode: 'normal'
    };
    try {
      await Api.sendDanmaku(body);
      // 本地立即显示（带颜色），不用等重新拉取
      const local: DanmakuItem = {
        id: Date.now() * -1,
        user_id: 0,
        content: text,
        time_point: body.time_point,
        color: body.color,
        mode: 'normal'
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
    // 16ms ≈ 60fps：弹幕位移用墙钟计算，帧率只影响采样密度
    this.tickTimer = setInterval(() => {
      this.drawDanmaku();
      this.maybeAutoNext();
      this.maybeReport();
      this.updateClock();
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
    this.panel = '';
    this.showEpisodes = false;
    this.showSpeed = false;
    this.showSource = false;
    this.showDmSend = false;
    this.showSkip = false;
  }

  private openPanel(name: string): void {
    this.panel = name;
    this.showControls();
  }

  private resetDm(): void {
    this.dmOpacity = 0.78;
    this.dmScale = 0.4;
    this.dmArea = 0;
    this.blkBottom = false;
    this.blkTop = false;
    this.blkScroll = false;
    this.blkColor = false;
    Api.saveLocal('dm_opacity', '0.78');
    Api.saveLocal('dm_scale', '0.5');
    Api.saveLocal('dm_area', '0');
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
      Text(this.sections.length > 0 ? ('· ' + this.sections.length + '集') : '')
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

      if (this.panel.length === 0) {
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
        this.actionItem($r('app.media.ic_swap'), '换源', false, () => {
          this.showSource = true;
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

  @Builder
  commentsBlock() {
    Column() {
      if (this.comments.length === 0) {
        EmptyBox({ text: '还没有评论' })
      } else {
        ForEach(this.comments, (c: CommentItem, i: number) => {
          Row() {
            if ((c.user_avatar_url ?? '').length > 0) {
              Image(c.user_avatar_url)
                .width(32)
                .height(32)
                .borderRadius(16)
                .objectFit(ImageFit.Cover)
            } else {
              Stack() {
                Text('次')
                  .fontSize(12)
                  .fontColor(Theme.sub)
              }
              .width(32)
              .height(32)
              .borderRadius(16)
              .backgroundColor(Theme.cardHi)
            }

            Column() {
              Row() {
                Text(c.user_nickname ?? '匿名')
                  .fontSize(12)
                  .fontColor(Theme.sub)
                Blank()
                if ((c.like_count ?? 0) > 0) {
                  Text('♥ ' + (c.like_count ?? 0))
                    .fontSize(11)
                    .fontColor(Theme.sub2)
                }
              }
              .width('100%')
              Text(c.content)
                .fontSize(14)
                .fontColor(Theme.text)
                .lineHeight(21)
                .width('100%')
                .margin({ top: 4 })
              Text((c.create_time ?? '').substring(0, Math.min(16, (c.create_time ?? '').length)).replace('T', ' '))
                .fontSize(10)
                .fontColor(Theme.sub2)
                .margin({ top: 6 })
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1)
            .margin({ left: 10 })
          }
          .width('100%')
          .alignItems(VerticalAlign.Top)
          .padding({ top: 12, bottom: 12 })
        }, (c: CommentItem, i: number) => c.id.toString() + '_' + i.toString())
        Text('共 ' + this.commentTotal + ' 条评论')
          .fontSize(11)
          .fontColor(Theme.sub2)
          .width('100%')
          .textAlign(TextAlign.Center)
          .padding({ top: 16, bottom: 24 })
      }
    }
    .width('100%')
    .padding({ top: 4 })
  }

  @Builder
  infoPanel() {
    Scroll() {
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

  @Builder
  dmBlockBtn(icon: Resource, label: string, on: boolean, action: () => void) {
    Column() {
      Column() {
        this.boldIcon(icon, 22, on ? '#E8919A' : '#CCFFFFFF')
      }
      .width('100%')
      .height(42)
      .borderRadius(9)
      .margin({ left: 4, right: 4 })
      .backgroundColor(on ? '#4A2E32' : '#4A4A4A')
      .border({ width: on ? 1 : 0, color: '#E06A76' })
      .justifyContent(FlexAlign.Center)
      .onClick(action)

      Text(label)
        .fontSize(10)
        .fontColor(on ? '#E8919A' : '#A6FFFFFF')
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
  dmsetPanel() {
    Column() {
      Scroll() {
        Column() {
          this.panelHeader('弹幕设置')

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
          this.dmBlockBtn($r('app.media.ic_dm_bottom'), '屏蔽底部', this.blkBottom, () => {
            this.blkBottom = !this.blkBottom;
          })
          this.dmBlockBtn($r('app.media.ic_dm_top'), '屏蔽顶部', this.blkTop, () => {
            this.blkTop = !this.blkTop;
          })
          this.dmBlockBtn($r('app.media.ic_dm_scroll'), '屏蔽滚动', this.blkScroll, () => {
            this.blkScroll = !this.blkScroll;
          })
          this.dmBlockBtn($r('app.media.ic_dm_color'), '屏蔽彩色', this.blkColor, () => {
            this.blkColor = !this.blkColor;
          })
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
    .height(282)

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
    .constraintSize({ maxHeight: 350 })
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
        TextInput({ text: this.dmText, placeholder: '发送一条友好的弹幕吧' })
          .fontSize(12)
          .fontColor('#FFFFFF')
          .placeholderColor('#80FFFFFF')
          .backgroundColor('#4A4A4A')
          .borderRadius(18)
          .height(36)
          .padding({ left: 14 })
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
      Text('换源')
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
          }
          .width('100%')
          .height(this.fullscreen ? '100%' : this.portraitH)
          .backgroundColor('#000000')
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
