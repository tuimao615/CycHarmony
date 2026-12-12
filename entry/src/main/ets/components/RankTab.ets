import { router } from '@kit.ArkUI';
import { PlayerLauncher } from '../common/PlayerLauncher';
import { Api, ApiError } from '../common/Api';
import { Theme } from '../common/Theme';
import { Utils } from '../common/Utils';
import { RankGroup, VideoCard } from '../model/Types';
import { EmptyBox, ErrorBox, LoadingBox } from './CommonViews';

@Component
export struct RankTab {
  @StorageLink('cyc_top_inset') topInset: number = 38;
  @StorageLink('cyc_bottom_inset') bottomInset: number = 20;
  @State ranks: RankGroup[] = [];
  @State videos: VideoCard[] = [];
  @State active: number = 0;
  @State loading: boolean = true;
  @State errMsg: string = '';
  @State total: number = 0;
  private page: number = 1;
  private busy: boolean = false;

  aboutToAppear(): void {
    this.init();
  }

  async init(): Promise<void> {
    try {
      this.ranks = (await Api.ranks()).list;
      if (this.ranks.length > 0) {
        await this.loadRank(0);
      } else {
        this.loading = false;
      }
    } catch (e) {
      this.errMsg = (e as ApiError).message;
      this.loading = false;
    }
  }

  async loadRank(index: number): Promise<void> {
    this.loading = true;
    this.errMsg = '';
    this.active = index;
    this.page = 1;
    try {
      const res = await Api.rankVideos(this.ranks[index].id, 1, 20);
      this.videos = res.list;
      this.total = res.pager !== undefined ? res.pager.total : res.list.length;
    } catch (e) {
      this.errMsg = (e as ApiError).message;
      this.videos = [];
    }
    this.loading = false;
  }

  async loadMore(): Promise<void> {
    if (this.busy || this.videos.length >= this.total) {
      return;
    }
    this.busy = true;
    try {
      const res = await Api.rankVideos(this.ranks[this.active].id, this.page + 1, 20);
      this.page = this.page + 1;
      this.videos = this.videos.concat(res.list);
    } catch (e) {
      // ignore
    }
    this.busy = false;
  }

  private rankColor(i: number): string {
    if (i === 0) {
      return '#FF6A3D';
    }
    if (i === 1) {
      return '#F5536B';
    }
    if (i === 2) {
      return '#FFB300';
    }
    return '#5A5A5F';
  }

  @Builder
  row(v: VideoCard, i: number) {
    Column() {
      Row() {
        Stack({ alignContent: Alignment.TopStart }) {
          Image(v.cover_url)
            .width(94)
            .aspectRatio(3 / 4)
            .objectFit(ImageFit.Cover)
            .borderRadius(8)
            .backgroundColor(Theme.card)
          Text((i + 1).toString())
            .fontSize(12)
            .fontWeight(FontWeight.Bold)
            .fontColor('#FFFFFF')
            .width(22)
            .height(22)
            .textAlign(TextAlign.Center)
            .backgroundColor(this.rankColor(i))
            .borderRadius({ topLeft: 8, bottomRight: 8 })
        }
        .width(94)

        Column() {
          Row() {
            Text(v.title)
              .fontSize(16)
              .fontWeight(FontWeight.Medium)
              .fontColor(Theme.text)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .layoutWeight(1)
            Image($r('app.media.ic_flame'))
              .width(12)
              .height(12)
              .fillColor(Theme.accent)
              .margin({ left: 6 })
            Text(Utils.hits(v.hits ?? 0))
              .fontSize(11)
              .fontColor(Theme.accent)
              .margin({ left: 2 })
          }
          .width('100%')

          Row() {
            Text((v.remarks !== undefined && v.remarks.length > 0) ? v.remarks : '已完结')
              .fontSize(10)
              .fontColor('#FFFFFF')
              .padding({ left: 6, right: 6, top: 2, bottom: 2 })
              .backgroundColor(Theme.accent)
              .borderRadius(4)
              .margin({ right: 6 })
            Scroll() {
              Row() {
                ForEach((v.tags ?? []).slice(0, 6), (t: string) => {
                  Text(t)
                    .fontSize(10)
                    .fontColor(Theme.sub2)
                    .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                    .backgroundColor(Theme.cardHi)
                    .borderRadius(4)
                    .margin({ right: 6 })
                }, (t: string) => t)
              }
            }
            .scrollable(ScrollDirection.Horizontal)
            .scrollBar(BarState.Off)
            .layoutWeight(1)
          }
          .width('100%')
          .margin({ top: 7 })

          Text(v.description ?? '')
            .fontSize(11)
            .fontColor(Theme.sub)
            .lineHeight(16)
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
            .margin({ top: 7 })
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
        .margin({ left: 12 })
        .height(125)
      }
      .width('100%')
      .alignItems(VerticalAlign.Top)
    }
    .width('100%')
    .padding({ bottom: 18 })
    .onClick(() => {
      PlayerLauncher.open(v.video_id);
    })
  }

  build() {
    Column() {
      Text('根据近期热度排名，实时更新')
        .fontSize(11)
        .fontColor(Theme.sub2)
        .width('100%')
        .padding({ left: Theme.pagePadding, right: Theme.pagePadding, top: 10 })

      Row({ space: 22 }) {
        ForEach(this.ranks, (r: RankGroup, i: number) => {
          Column() {
            Text(r.name)
              .fontSize(22)
              .fontWeight(this.active === i ? FontWeight.Bold : FontWeight.Medium)
              .fontColor(this.active === i ? Theme.text : Theme.sub2)
            Row()
              .width(24)
              .height(3)
              .backgroundColor(this.active === i ? Theme.accent : '#00000000')
              .borderRadius(2)
              .margin({ top: 6 })
          }
          .onClick(() => {
            if (this.active !== i) {
              this.loadRank(i);
            }
          })
        }, (r: RankGroup) => r.id.toString())
      }
      .width('100%')
      .padding({ left: Theme.pagePadding, right: Theme.pagePadding, top: 10, bottom: 6 })

      if (this.loading) {
        LoadingBox()
      } else if (this.errMsg.length > 0) {
        ErrorBox({ text: this.errMsg, onRetry: () => { this.loadRank(this.active); } })
      } else if (this.videos.length === 0) {
        EmptyBox({ text: '暂无排行数据' })
      } else {
        List() {
          ForEach(this.videos, (v: VideoCard, i: number) => {
            ListItem() {
              this.row(v, i)
            }
          }, (v: VideoCard, i: number) => v.video_id.toString() + '_' + i.toString())
        }
        .padding({ left: Theme.pagePadding, right: Theme.pagePadding })
        .layoutWeight(1)
        .scrollBar(BarState.Off)
        .onReachEnd(() => {
          this.loadMore();
        })
      }
    }
    .width('100%')
    .height('100%')
    .padding({ top: this.topInset })
    .backgroundColor(Theme.bg)
  }
}
