import { router } from '@kit.ArkUI';
import { PlayerLauncher } from '../common/PlayerLauncher';
import { promptAction } from '@kit.ArkUI';
import { Api } from '../common/Api';
import { Theme } from '../common/Theme';
import { Utils } from '../common/Utils';
import { HistoryItem, UserInfo } from '../model/Types';

@Component
export struct ProfileTab {
  @StorageLink('cyc_top_inset') topInset: number = 38;
  @StorageLink('cyc_bottom_inset') bottomInset: number = 20;
  @StorageLink('cyc_user') @Watch('onUserChanged') user: UserInfo | null = null;
  @StorageLink('cyc_profile_tick') @Watch('onTick') tick: number = 0;
  @State history: HistoryItem[] = [];

  aboutToAppear(): void {
    this.loadHistory();
  }

  onUserChanged(): void {
    this.loadHistory();
  }

  onTick(): void {
    this.loadHistory();
  }

  async loadHistory(): Promise<void> {
    if (!Api.isLogin()) {
      this.history = [];
      return;
    }
    try {
      const res = await Api.histories(1);
      this.history = res.list.slice(0, 5);
    } catch (e) {
      this.history = [];
    }
  }

  private pct(h: HistoryItem): number {
    if (h.duration <= 0) {
      return 0;
    }
    return Math.min(100, Math.round(h.progress * 100 / h.duration));
  }

  @Builder
  quickAction(icon: Resource, label: string, action: () => void) {
    Column() {
      Image(icon)
        .width(22)
        .height(22)
        .fillColor(Theme.text)
      Text(label)
        .fontSize(11)
        .fontColor(Theme.sub)
        .margin({ top: 7 })
    }
    .layoutWeight(1)
    .padding({ top: 14, bottom: 14 })
    .onClick(action)
  }

  @Builder
  historyCard(h: HistoryItem) {
    Column() {
      Stack({ alignContent: Alignment.BottomEnd }) {
        Image(h.video !== undefined ? h.video.cover_url : '')
          .width('100%')
          .height(128)
          .objectFit(ImageFit.Cover)
        Image($r('app.media.ic_play'))
          .width(32)
          .height(32)
          .fillColor('#D9FFFFFF')
          .position({ x: '42%', y: '36%' })
        Text(Utils.clock(h.progress / 1000))
          .fontSize(10)
          .fontColor('#FFFFFF')
          .padding({ left: 5, right: 5, top: 1, bottom: 1 })
          .backgroundColor('#99000000')
          .borderRadius(4)
          .margin(6)
      }
      .width('100%')
      .height(128)
      .borderRadius(10)
      .clip(true)

      Text(h.video !== undefined ? h.video.title : '')
        .fontSize(14)
        .fontColor(Theme.text)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')
        .margin({ top: 8 })
      Text((h.section_title ?? '') + ' · 已观看 ' +
        (h.duration > 0 ? Math.round(h.progress * 100 / h.duration) : 0) + '%')
        .fontSize(11)
        .fontColor(Theme.sub2)
        .margin({ top: 3 })
        .width('100%')
    }
    .width(230)
    .alignItems(HorizontalAlign.Start)
    .onClick(() => {
      const params: Record<string, string | number> = {
        'videoId': h.video_id,
        'sectionId': h.section_id,
        'index': -1,
        'title': h.video !== undefined ? h.video.title : '',
        'epTitle': h.section_title ?? '',
        'playerCode': '',
        'total': 0,
        'startAt': Math.floor(h.progress / 1000)
      };
      PlayerLauncher.open(Number(params.videoId), Number(params.sectionId), Number(params.startAt));
    })
  }

  build() {
    Column() {
      Scroll() {
        Column() {
          Row() {
            Blank()
          Stack() {
            Image($r('app.media.ic_gear'))
              .width(19)
              .height(19)
              .fillColor(Theme.text)
          }
          .width(38)
          .height(38)
          .backgroundColor(Theme.card)
          .borderRadius(19)
          .onClick(() => {
            router.pushUrl({ url: 'pages/SettingsPage' });
          })
        }
        .width('100%')
        .padding({ top: 2 })

        Row() {
          if (this.user !== null && (this.user.avatar_url ?? '').length > 0) {
            Image(this.user.avatar_url)
              .width(58)
              .height(58)
              .borderRadius(29)
              .objectFit(ImageFit.Cover)
              .backgroundColor(Theme.cardHi)
          } else {
            Column() {
              Image($r('app.media.ic_user'))
                .width(26)
                .height(26)
                .fillColor(Theme.sub)
            }
            .width(58)
            .height(58)
            .borderRadius(29)
            .backgroundColor(Theme.card)
            .justifyContent(FlexAlign.Center)
          }

          Column() {
            Row() {
              Text(this.user !== null ? this.user.nickname : '点击登录')
                .fontSize(20)
                .fontWeight(FontWeight.Bold)
                .fontColor(Theme.text)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
              if (this.user !== null) {
                Text(this.user.group_name ?? '普通用户')
                  .fontSize(10)
                  .fontColor(Theme.sub)
                  .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                  .border({ width: 1, color: Theme.sub2 })
                  .borderRadius(4)
                  .margin({ left: 8 })
              }
            }
            Text(this.user !== null ? ('ID: ' + this.user.id) : '登录后同步追番和观看记录')
              .fontSize(11)
              .fontColor(Theme.sub2)
              .margin({ top: 6 })
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)
          .margin({ left: 12 })

          Image($r('app.media.ic_chevron'))
            .width(16)
            .height(16)
            .fillColor(Theme.sub2)
        }
        .width('100%')
        .padding({ top: 6, bottom: 16 })
        .onClick(() => {
          if (this.user === null) {
            router.pushUrl({ url: 'pages/LoginPage' });
          }
        })

        Row() {
          this.quickAction($r('app.media.ic_heart'), '我的追番', () => {
            if (this.user === null) {
              router.pushUrl({ url: 'pages/LoginPage' });
              return;
            }
            router.pushUrl({ url: 'pages/FavoritesPage' });
          })
          this.quickAction($r('app.media.ic_download'), '下载记录', () => {
            router.pushUrl({ url: 'pages/DownloadPage' });
          })
          this.quickAction($r('app.media.ic_bell'), '消息通知', () => {
            router.pushUrl({ url: 'pages/NoticePage' });
          })
          this.quickAction($r('app.media.ic_info'), '意见反馈', () => {
            promptAction.showToast({ message: '反馈请到官网或 TG 群' });
          })
        }
        .width('100%')
        .backgroundColor(Theme.card)
        .borderRadius(14)

        if (this.user !== null) {
          Row() {
            Text('观看历史')
              .fontSize(16)
              .fontWeight(FontWeight.Medium)
              .fontColor(Theme.text)
            Blank()
            Text('更多 ›')
              .fontSize(12)
              .fontColor(Theme.sub)
              .onClick(() => {
                router.pushUrl({ url: 'pages/HistoryPage' });
              })
          }
          .width('100%')
          .padding({ top: 24, bottom: 14 })

          if (this.history.length > 0) {
          List({ space: 12 }) {
            ForEach(this.history, (h: HistoryItem) => {
              ListItem() {
                Column() {
                  Stack({ alignContent: Alignment.Bottom }) {
                    Image(h.video !== undefined ? h.video.cover_url : '')
                      .width('100%')
                      .aspectRatio(3 / 4)
                      .objectFit(ImageFit.Cover)
                      .borderRadius(8)
                      .backgroundColor(Theme.card)
                    Row() {
                      Row()
                        .width(this.pct(h) + '%')
                        .height(3)
                        .backgroundColor(Theme.accent)
                    }
                    .width('100%')
                    .height(3)
                    .backgroundColor('#66000000')
                    Text(Utils.clock(h.progress / 1000))
                      .fontSize(10)
                      .fontColor('#FFFFFF')
                      .padding({ left: 5, right: 5, top: 1, bottom: 1 })
                      .backgroundColor('#99000000')
                      .borderRadius(4)
                      .margin({ bottom: 6 })
                  }
                  .width('100%')
                  .borderRadius(8)
                  .clip(true)

                  Text(h.video !== undefined ? h.video.title : '')
                    .fontSize(13)
                    .fontColor(Theme.text)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                    .width('100%')
                    .margin({ top: 8 })
                  Text((h.section_title ?? '') + ' · 已看 ' + this.pct(h) + '%')
                    .fontSize(10)
                    .fontColor(Theme.sub2)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                    .width('100%')
                    .margin({ top: 3 })
                }
                .width(104)
                .alignItems(HorizontalAlign.Start)
                .onClick(() => {
                  const params: Record<string, string | number> = {
                    'videoId': h.video_id,
                    'sectionId': h.section_id,
                    'startAt': Math.floor(h.progress / 1000)
                  };
                  PlayerLauncher.open(Number(params.videoId), Number(params.sectionId), Number(params.startAt));
                })
              }
            }, (h: HistoryItem) => h.id.toString())
          }
          .listDirection(Axis.Horizontal)
          .scrollBar(BarState.Off)
          .edgeEffect(EdgeEffect.Spring)
          .width('100%')
          .height(196)
          } else {
            Column() {
              Text('暂无历史')
                .fontSize(13)
                .fontColor(Theme.sub2)
            }
            .width('100%')
            .height(196)
            .justifyContent(FlexAlign.Center)
          }
        }

          }
          .width('100%')
        }
        .scrollBar(BarState.Off)
        .width('100%')
        .layoutWeight(1)

    if (this.user !== null) {
      Button('退出登录')
        .fontSize(14)
        .fontColor(Theme.danger)
        .backgroundColor(Theme.card)
        .width('100%')
        .height(46)
        .borderRadius(14)
        .margin({ top: 20, bottom: 12 })
        .onClick(() => {
          Api.clearSession().then(() => {
            this.user = null;
            this.history = [];
            promptAction.showToast({ message: '已退出登录' });
          });
        })
    }

    Text('内容来自 www.cycani.org · 仅供个人使用')
      .fontSize(10)
      .fontColor(Theme.sub2)
      .margin({ top: 24, bottom: 30 })
  }
  .width('100%')
  .height('100%')
  .padding({ left: Theme.pagePadding, right: Theme.pagePadding, top: this.topInset, bottom: this.bottomInset })
  .backgroundColor(Theme.bg)
  }
}
