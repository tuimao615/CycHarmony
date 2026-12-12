import { router } from '@kit.ArkUI';
import { Api, ApiError } from '../common/Api';
import { Theme } from '../common/Theme';
import { ListResp, VideoCard } from '../model/Types';
import { EmptyBox, ErrorBox, LoadingBox, Poster } from '../components/CommonViews';

interface FeedParams {
  kind: string;
  id: number;
  title: string;
}

@Entry
@Component
struct FeedPage {
  @StorageLink('cyc_top_inset') topInset: number = 38;
  @StorageLink('cyc_bottom_inset') bottomInset: number = 20;
  @State videos: VideoCard[] = [];
  @State loading: boolean = true;
  @State errMsg: string = '';
  @State total: number = 0;
  private kind: string = 'rank';
  private feedId: number = 0;
  private page: number = 1;
  private pageTitle: string = '';
  private busy: boolean = false;

  aboutToAppear(): void {
    const p = router.getParams() as FeedParams;
    this.kind = p.kind;
    this.feedId = p.id;
    this.pageTitle = p.title;
    this.reload();
  }

  private fetch(page: number): Promise<ListResp<VideoCard>> {
    if (this.kind === 'rank') {
      return Api.rankVideos(this.feedId, page, 24);
    }
    if (this.kind === 'zone') {
      return Api.videos(this.feedId, page, 24);
    }
    return Api.topicVideos(this.feedId, page, 24);
  }

  async reload(): Promise<void> {
    this.loading = true;
    this.errMsg = '';
    this.page = 1;
    try {
      const res = await this.fetch(1);
      this.videos = res.list;
      this.total = res.pager !== undefined ? res.pager.total : res.list.length;
    } catch (e) {
      const err = e as ApiError;
      this.errMsg = err.message;
    }
    this.loading = false;
  }

  async loadMore(): Promise<void> {
    if (this.busy || this.videos.length >= this.total) {
      return;
    }
    this.busy = true;
    try {
      const res = await this.fetch(this.page + 1);
      this.page = this.page + 1;
      this.videos = this.videos.concat(res.list);
    } catch (e) {
      // ignore
    }
    this.busy = false;
  }

  build() {
    Stack() {
      Column() {
      Row() {
        Text('‹')
          .fontSize(28)
          .fontColor(Theme.text)
          .width(36)
          .textAlign(TextAlign.Center)
          .onClick(() => {
            router.back();
          })
        Text(this.pageTitle)
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor(Theme.text)
          .layoutWeight(1)
      }
      .width('100%')
      .height(48)
      .padding({ left: 4, right: 16 })

      if (this.loading) {
        LoadingBox()
      } else if (this.errMsg.length > 0) {
        ErrorBox({ text: this.errMsg, onRetry: () => { this.reload(); } })
      } else if (this.videos.length === 0) {
        EmptyBox({ text: '暂无内容' })
      } else {
        Grid() {
          ForEach(this.videos, (v: VideoCard, i: number) => {
            GridItem() {
              Column() {
                if (this.kind === 'rank' && i < 3) {
                  Text((i + 1).toString())
                    .fontSize(10)
                    .fontColor('#FFFFFF')
                    .width(18)
                    .height(18)
                    .textAlign(TextAlign.Center)
                    .backgroundColor(Theme.accent)
                    .borderRadius(9)
                    .margin({ bottom: 4 })
                }
                Poster({ item: v, cardWidth: 104 })
              }
              .alignItems(HorizontalAlign.Start)
            }
          }, (v: VideoCard, i: number) => v.video_id.toString() + '_' + i.toString())
        }
        .columnsTemplate('repeat(3, 1fr)')
        .columnsGap(10)
        .rowsGap(14)
        .padding({ left: Theme.pagePadding, right: Theme.pagePadding, top: 8 })
        .layoutWeight(1)
        .scrollBar(BarState.Off)
        .onReachEnd(() => {
          this.loadMore();
        })
      }
    }
      .width('100%')
      .height('100%')
      .padding({ top: this.topInset, bottom: this.bottomInset })
      .backgroundColor(Theme.bg)
    }
    .width('100%')
    .height('100%')
  }
}
