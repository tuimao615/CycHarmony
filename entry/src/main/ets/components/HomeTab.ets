import { router } from '@kit.ArkUI';
import { PlayerLauncher } from '../common/PlayerLauncher';
import { Api, ApiError } from '../common/Api';
import { Theme } from '../common/Theme';
import { Utils } from '../common/Utils';
import { Advert, HistoryItem, HomeGroup, Topic, VideoCard } from '../model/Types';
import { EmptyBox, ErrorBox, LoadingBox, Poster, SectionTitle } from './CommonViews';

interface BannerItem {
  id: number;
  actionValue: string;
  title: string;
  desc: string;
  cover: string;
}

@Component
export struct HomeTab {
  @StorageLink('cyc_top_inset') topInset: number = 38;
  @StorageLink('cyc_bottom_inset') bottomInset: number = 20;
  @State groups: HomeGroup[] = [];
  @State bannerItems: BannerItem[] = [];
  @State topics: Topic[] = [];
  @State history: HistoryItem[] = [];
  @State loading: boolean = true;
  @State errMsg: string = '';
  @State refreshing: boolean = false;

  aboutToAppear(): void {
    this.load();
  }

  async load(): Promise<void> {
    this.errMsg = '';
    try {
      this.groups = (await Api.homepage()).list;
      this.loading = false;
    } catch (e) {
      this.errMsg = (e as ApiError).message;
      this.loading = false;
      return;
    }
    try {
      const ads = (await Api.adverts('banner')).list;
      const items: BannerItem[] = [];
      const tasks: Promise<void>[] = [];
      for (let i = 0; i < ads.length; i++) {
        const ad = ads[i];
        const fallback: BannerItem = {
          id: ad.id,
          actionValue: ad.action_value,
          title: ad.name,
          desc: '',
          cover: ad.content
        };
        if (ad.action_type === 'video') {
          const vid = Number(ad.action_value);
          tasks.push(Api.detail(vid).then((d) => {
            items[i] = {
              id: ad.id,
              actionValue: ad.action_value,
              title: d.title,
              desc: d.description ?? '',
              cover: ad.content
            };
          }).catch(() => {
            items[i] = fallback;
          }));
        } else {
          items[i] = fallback;
        }
      }
      await Promise.all(tasks);
      this.bannerItems = items;
    } catch (e) {
      this.bannerItems = [];
    }
    try {
      this.topics = (await Api.topics()).list;
    } catch (e) {
      this.topics = [];
    }
    if (Api.isLogin()) {
      try {
        const h = await Api.histories(1);
        this.history = h.list.slice(0, 8);
      } catch (e) {
        this.history = [];
      }
    } else {
      this.history = [];
    }
  }

  private episodeNo(item: HistoryItem): string {
    const t = item.section_title ?? '';
    const nums = t.replace(/[^0-9]/g, '');
    return nums.length > 0 ? Number(nums).toString() : '?';
  }

  private percent(item: HistoryItem): number {
    if (item.duration <= 0) {
      return 0;
    }
    return Math.min(100, Math.round(item.progress * 100 / item.duration));
  }

  @Builder
  topBar() {
    Row({ space: 10 }) {
      Row() {
        Image($r('app.media.ic_search'))
          .width(17)
          .height(17)
          .fillColor(Theme.sub2)
          .margin({ right: 8 })
        Text('搜索你想看的动漫吧')
          .fontSize(13)
          .fontColor(Theme.sub2)
          .layoutWeight(1)
      }
      .height(46)
      .layoutWeight(1)
      .padding({ left: 14, right: 14 })
      .backgroundColor(Theme.input)
      .borderRadius(23)
      .onClick(() => {
        router.pushUrl({ url: 'pages/SearchPage' });
      })

    }
    .width('100%')
    .padding({ left: Theme.pagePadding, right: Theme.pagePadding, top: 8, bottom: 10 })
  }

  @Builder
  bannerView() {
    if (this.bannerItems.length > 0) {
      Swiper() {
        ForEach(this.bannerItems, (b: BannerItem) => {
          Stack({ alignContent: Alignment.BottomStart }) {
            Image(b.cover)
              .width('100%')
              .aspectRatio(16 / 9)
              .objectFit(ImageFit.Cover)
              .borderRadius(12)
            Column() {
              Text(b.title)
                .fontSize(16)
                .fontWeight(FontWeight.Medium)
                .fontColor('#FFFFFF')
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
              if (b.desc.length > 0) {
                Text(b.desc)
                  .fontSize(11)
                  .fontColor('#CCFFFFFF')
                  .lineHeight(15)
                  .maxLines(2)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .margin({ top: 4 })
              }
            }
            .width('100%')
            .padding({ left: 14, right: 14, bottom: 12, top: 40 })
            .linearGradient({
              angle: 180,
              colors: [['#00000000', 0.0], ['#A6000000', 1.0]]
            })
          }
          .width('100%')
          .height(198)
          .borderRadius(12)
          .clip(true)
          .onClick(() => {
            PlayerLauncher.open(Number(b.actionValue));
          })
        }, (b: BannerItem) => b.id.toString())
      }
      .autoPlay(true)
      .interval(4500)
      .indicator(new DotIndicator().color('#40FFFFFF').selectedColor(Theme.accent))
      .height(198)
      .margin({ bottom: 4 })
      .padding({ left: Theme.pagePadding, right: Theme.pagePadding })
      .borderRadius(12)
      .clip(true)
    }
  }

  @Builder
  continueRow() {
    if (this.history.length > 0) {
      SectionTitle({ title: '继续观看', moreText: '查看全部 ›' , onMore: () => {
        router.pushUrl({ url: 'pages/HistoryPage' });
      } })
      List({ space: 10 }) {
        ForEach(this.history, (h: HistoryItem) => {
          ListItem() {
            Column() {
              Stack({ alignContent: Alignment.Center }) {
                Image(h.video !== undefined ? h.video.cover_url : '')
                  .width('100%')
                  .height(140)
                  .objectFit(ImageFit.Cover)
                Image($r('app.media.ic_play'))
                  .width(38)
                  .height(38)
                  .fillColor('#E6FFFFFF')
                Row() {
                  Text(Utils.clock(h.progress / 1000))
                    .fontSize(10)
                    .fontColor('#FFFFFF')
                    .padding({ left: 5, right: 5, top: 1, bottom: 1 })
                    .backgroundColor('#99000000')
                    .borderRadius(4)
                }
                .width('100%')
                .height('100%')
                .justifyContent(FlexAlign.End)
                .alignItems(VerticalAlign.Bottom)
                .padding(6)
              }
              .width('100%')
              .height(140)
              .borderRadius(10)
              .clip(true)

              Text(h.video !== undefined ? h.video.title : (h.section_title ?? ''))
                .fontSize(14)
                .fontColor(Theme.text)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .margin({ top: 8 })
                .width('100%')
              Text(this.episodeNo(h) + ' / ' + (h.video !== undefined ? (h.video.total ?? 0) : 0) + ' 集 · 已观看 ' +
                this.percent(h) + '%')
                .fontSize(11)
                .fontColor(Theme.sub2)
                .margin({ top: 3 })
                .width('100%')
            }
            .width(250)
            .alignItems(HorizontalAlign.Start)
            .onClick(() => {
              const params: Record<string, string | number> = {
                'videoId': h.video_id,
                'sectionId': h.section_id,
                'index': -1,
                'title': h.video !== undefined ? h.video.title : '',
                'epTitle': h.section_title ?? '',
                'playerCode': '',
                'total': h.video !== undefined ? (h.video.total ?? 0) : 0,
                'startAt': Math.floor(h.progress / 1000)
              };
              PlayerLauncher.open(Number(params.videoId), Number(params.sectionId), Number(params.startAt));
            })
          }
        }, (h: HistoryItem) => h.id.toString())
      }
      .listDirection(Axis.Horizontal)
      .scrollBar(BarState.Off)
      .padding({ left: Theme.pagePadding, right: Theme.pagePadding })
      .height(196)
    }
  }

  @Builder
  topicRow() {
    if (this.topics.length > 0) {
      SectionTitle({ title: '季度新番', moreText: '往季回顾 ›', onMore: () => {
        router.pushUrl({ url: 'pages/TopicListPage' });
      } })
      List({ space: 10 }) {
        ForEach(this.topics, (t: Topic) => {
          ListItem() {
            Stack({ alignContent: Alignment.BottomStart }) {
              Image(t.cover_url ?? '')
                .width('100%')
                .height(126)
                .objectFit(ImageFit.Cover)
              Column() {
                Text(t.name)
                  .fontSize(14)
                  .fontWeight(FontWeight.Medium)
                  .fontColor('#FFFFFF')
                  .maxLines(2)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
              }
              .width('100%')
              .padding({ left: 10, right: 10, bottom: 10, top: 24 })
              .linearGradient({
                angle: 180,
                colors: [['#00000000', 0.0], ['#B3000000', 1.0]]
              })
            }
            .width(232)
            .height(126)
            .borderRadius(10)
            .clip(true)
            .onClick(() => {
              router.pushUrl({ url: 'pages/FeedPage', params: { kind: 'topic', id: t.id, title: t.name } });
            })
          }
        }, (t: Topic) => t.id.toString())
      }
      .listDirection(Axis.Horizontal)
      .scrollBar(BarState.Off)
      .padding({ left: Theme.pagePadding, right: Theme.pagePadding })
      .height(132)
    }
  }

  @Builder
  groupRow(g: HomeGroup) {
    Column() {
      SectionTitle({
        title: g.name,
        moreText: '更多 ›',
        onMore: () => {
          if (g.link_type === 'zone' && g.zone_id !== undefined) {
            router.pushUrl({ url: 'pages/FeedPage', params: { kind: 'zone', id: g.zone_id, title: g.name } });
          }
        }
      })
      List({ space: 9 }) {
        ForEach(g.videos, (v: VideoCard) => {
          ListItem() {
            Poster({
              item: v, cardWidth: 112,
              onPlay: (id: number) => {
                PlayerLauncher.open(id);
              }
            })
          }
        }, (v: VideoCard) => v.video_id.toString())
      }
      .listDirection(Axis.Horizontal)
      .scrollBar(BarState.Off)
      .padding({ left: Theme.pagePadding, right: Theme.pagePadding })
      .height(214)
    }
  }

  build() {
    Column() {
      this.topBar()
      if (this.loading) {
        LoadingBox()
      } else if (this.errMsg.length > 0) {
        ErrorBox({ text: this.errMsg, onRetry: () => { this.load(); } })
      } else {
        Refresh({ refreshing: $$this.refreshing }) {
          Scroll() {
            Column() {
              this.bannerView()
              this.continueRow()
              this.topicRow()
              ForEach(this.groups, (g: HomeGroup) => {
                this.groupRow(g)
              }, (g: HomeGroup) => g.id.toString())
              Text('已经到底啦')
                .fontSize(11)
                .fontColor(Theme.sub2)
                .width('100%')
                .textAlign(TextAlign.Center)
                .padding({ top: 18, bottom: 24 })
            }
            .width('100%')
          }
          .scrollBar(BarState.Off)
          .edgeEffect(EdgeEffect.Spring)
        }
        .onRefreshing(() => {
          this.load().then(() => {
            this.refreshing = false;
          });
        })
        .layoutWeight(1)
      }
    }
    .width('100%')
    .height('100%')
    .padding({ top: this.topInset })
    .backgroundColor(Theme.card)
  }
}
