import { router } from '@kit.ArkUI';
import { Api, ApiError } from '../common/Api';
import { Theme } from '../common/Theme';
import { Utils } from '../common/Utils';
import { VideoCard, Zone } from '../model/Types';
import { EmptyBox, ErrorBox, LoadingBox, Poster } from './CommonViews';

@Component
export struct CategoryTab {
  @StorageLink('cyc_top_inset') topInset: number = 38;
  @StorageLink('cyc_bottom_inset') bottomInset: number = 20;
  @State zones: Zone[] = [];
  @State videos: VideoCard[] = [];
  @State zoneIndex: number = 0;
  @State order: number = 0;
  @State year: string = '';
  @State tag: string = '';
  @State years: string[] = [];
  @State tags: string[] = [];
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
      this.zones = (await Api.zones()).list;
      this.applyZone();
      await this.reload();
    } catch (e) {
      this.errMsg = (e as ApiError).message;
      this.loading = false;
    }
  }

  private applyZone(): void {
    this.year = '';
    this.tag = '';
    if (this.zoneIndex < this.zones.length) {
      const f = this.zones[this.zoneIndex].filters;
      this.years = f !== undefined ? (f.years ?? []) : [];
      this.tags = f !== undefined ? (f.categories ?? []) : [];
    }
  }

  private orderValue(): string {
    if (this.order === 1) {
      return 'hits';
    }
    if (this.order === 2) {
      return 'score';
    }
    return '';
  }

  async reload(): Promise<void> {
    if (this.zones.length === 0) {
      return;
    }
    this.loading = true;
    this.errMsg = '';
    this.page = 1;
    const filters: Record<string, string> = {};
    if (this.year.length > 0) {
      filters['year'] = this.year;
    }
    if (this.tag.length > 0) {
      filters['tag'] = this.tag;
    }
    try {
      const res = await Api.videos(this.zones[this.zoneIndex].id, 1, 24, filters, this.orderValue());
      this.videos = res.list;
      this.total = res.pager !== undefined ? res.pager.total : res.list.length;
    } catch (e) {
      this.errMsg = (e as ApiError).message;
    }
    this.loading = false;
  }

  async loadMore(): Promise<void> {
    if (this.busy || this.videos.length >= this.total || this.zones.length === 0) {
      return;
    }
    this.busy = true;
    const filters: Record<string, string> = {};
    if (this.year.length > 0) {
      filters['year'] = this.year;
    }
    if (this.tag.length > 0) {
      filters['tag'] = this.tag;
    }
    try {
      const res = await Api.videos(this.zones[this.zoneIndex].id, this.page + 1, 24, filters, this.orderValue());
      this.page = this.page + 1;
      this.videos = this.videos.concat(res.list);
    } catch (e) {
      // ignore
    }
    this.busy = false;
  }

  @Builder
  zoneChip(z: Zone, i: number) {
    Row() {
      Image($r('app.media.ic_category'))
        .width(14)
        .height(14)
        .fillColor(this.zoneIndex === i ? Theme.accent : Theme.sub)
        .margin({ right: 6 })
      Text(z.name)
        .fontSize(13)
        .fontColor(this.zoneIndex === i ? Theme.accent : Theme.sub)
    }
    .padding({ left: 14, right: 14, top: 8, bottom: 8 })
    .backgroundColor(this.zoneIndex === i ? Theme.accentBg : Theme.card)
    .borderRadius(18)
    .border({ width: this.zoneIndex === i ? 1 : 0, color: Theme.accent })
    .margin({ right: 10 })
    .onClick(() => {
      if (this.zoneIndex !== i) {
        this.zoneIndex = i;
        this.applyZone();
        this.reload();
      }
    })
  }

  @Builder
  textChip(label: string, active: boolean, onTap: () => void) {
    Text(label)
      .fontSize(13)
      .fontColor(active ? Theme.accent : Theme.sub)
      .padding({ left: 15, right: 15, top: 8, bottom: 8 })
      .backgroundColor(active ? Theme.accentBg : '#00000000')
      .border({ width: active ? 1 : 0, color: Theme.accent })
      .borderRadius(17)
      .margin({ right: 10 })
      .onClick(onTap)
  }

  @Builder
  orderChip(label: string, i: number) {
    Text(label)
      .fontSize(13)
      .fontColor(this.order === i ? Theme.accent : Theme.sub)
      .padding({ left: 15, right: 15, top: 8, bottom: 8 })
      .backgroundColor(this.order === i ? Theme.accentBg : '#00000000')
      .border({ width: this.order === i ? 1 : 0, color: Theme.accent })
      .borderRadius(17)
      .margin({ right: 10 })
      .onClick(() => {
        this.order = i;
        this.reload();
      })
  }

  build() {
    Column() {
      Row() {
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

      if (this.loading && this.videos.length === 0) {
        LoadingBox()
      } else if (this.errMsg.length > 0) {
        ErrorBox({ text: this.errMsg, onRetry: () => { this.reload(); } })
      } else {
        Scroll() {
          Column() {
            Scroll() {
              Row() {
                ForEach(this.zones, (z: Zone, i: number) => {
                  this.zoneChip(z, i)
                }, (z: Zone) => z.id.toString())
              }
              .padding({ left: Theme.pagePadding, right: Theme.pagePadding })
            }
            .scrollable(ScrollDirection.Horizontal)
            .scrollBar(BarState.Off)
            .width('100%')
            .align(Alignment.Start)

            Row() {
              this.orderChip('最新', 0)
              this.orderChip('热度最高', 1)
              this.orderChip('好评', 2)
            }
            .width('100%')
            .padding({ left: Theme.pagePadding, right: Theme.pagePadding, top: 14 })

            Scroll() {
              Row() {
                this.textChip('全部', this.year.length === 0, () => {
                  this.year = '';
                  this.reload();
                })
                ForEach(this.years, (y: string) => {
                  this.textChip(y, this.year === y, () => {
                    this.year = this.year === y ? '' : y;
                    this.reload();
                  })
                }, (y: string) => y)
              }
              .padding({ left: Theme.pagePadding, right: Theme.pagePadding })
            }
            .scrollable(ScrollDirection.Horizontal)
            .scrollBar(BarState.Off)
            .width('100%')
            .margin({ top: 12 })

            Scroll() {
              Row() {
                this.textChip('全部', this.tag.length === 0, () => {
                  this.tag = '';
                  this.reload();
                })
                ForEach(this.tags, (t: string) => {
                  this.textChip(t, this.tag === t, () => {
                    this.tag = this.tag === t ? '' : t;
                    this.reload();
                  })
                }, (t: string) => t)
              }
              .padding({ left: Theme.pagePadding, right: Theme.pagePadding })
            }
            .scrollable(ScrollDirection.Horizontal)
            .scrollBar(BarState.Off)
            .width('100%')
            .margin({ top: 10 })
          }
          .width('100%')
        }
        .scrollBar(BarState.Off)
        .constraintSize({ maxHeight: 190 })

        if (this.videos.length === 0) {
          EmptyBox({ text: '这个筛选条件下没有番剧' })
        } else {
          Grid() {
            ForEach(this.videos, (v: VideoCard) => {
              GridItem() {
                Poster({ item: v, cardWidth: 104 })
              }
            }, (v: VideoCard) => v.video_id.toString())
          }
          .columnsTemplate('repeat(3, 1fr)')
          .columnsGap(9)
          .rowsGap(14)
          .padding({ left: Theme.pagePadding, right: Theme.pagePadding, top: 10 })
          .layoutWeight(1)
          .scrollBar(BarState.Off)
          .onReachEnd(() => {
            this.loadMore();
          })
        }
      }
    }
    .width('100%')
    .height('100%')
    .padding({ top: this.topInset })
    .backgroundColor(Theme.card)
  }
}
