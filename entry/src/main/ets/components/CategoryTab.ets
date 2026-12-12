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
  /** 接口 categories 里混着站点提示语（“分类资源不代表全部资源”），它不是筛选项，单独当说明文字渲染 */
  @State tagHint: string = '';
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
      const cats: string[] = f !== undefined ? (f.categories ?? []) : [];
      const pure: string[] = [];
      let hint: string = '';
      for (const c of cats) {
        if (c.indexOf('不代表') >= 0) {
          hint = c;
        } else if (c.length > 0) {
          pure.push(c);
        }
      }
      this.tagHint = hint;
      this.tags = pure;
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

  /** 筛选/排序选中判断必须写在使用处：@Builder 的按值参数不会跟着状态重绘（这是选中框不出现的根因） */
  @Builder
  filterChip(label: string, kind: string, value: string) {
    Text(label)
      .fontSize(13)
      .fontColor((kind === 'year' ? this.year === value : this.tag === value) ? Theme.accent : Theme.sub)
      .padding({ left: 15, right: 15, top: 8, bottom: 8 })
      .backgroundColor((kind === 'year' ? this.year === value : this.tag === value) ? Theme.accentBg : '#00000000')
      .border({
        width: 1,
        color: (kind === 'year' ? this.year === value : this.tag === value) ? Theme.accent : '#00000000'
      })
      .borderRadius(17)
      .margin({ right: 10 })
      .onClick(() => {
        this.pickFilter(kind, value);
      })
  }

  @Builder
  orderChip(label: string, i: number) {
    Text(label)
      .fontSize(13)
      .fontColor(this.order === i ? Theme.accent : Theme.sub)
      .padding({ left: 15, right: 15, top: 8, bottom: 8 })
      .backgroundColor(this.order === i ? Theme.accentBg : '#00000000')
      .border({ width: 1, color: this.order === i ? Theme.accent : '#00000000' })
      .borderRadius(17)
      .margin({ right: 10 })
      .onClick(() => {
        this.pickOrder(i);
      })
  }

  /** 选同一个筛选项不再变化（之前是 toggle，连点会在“筛选”和“不筛选”之间来回跳） */
  private pickFilter(kind: string, value: string): void {
    if (kind === 'year') {
      if (this.year === value) {
        return;
      }
      this.year = value;
    } else {
      if (this.tag === value) {
        return;
      }
      this.tag = value;
    }
    this.reload();
  }

  private pickOrder(i: number): void {
    if (this.order === i) {
      return;
    }
    this.order = i;
    this.reload();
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
            Row() {
              Scroll() {
                Row() {
                  ForEach(this.zones, (z: Zone, i: number) => {
                    this.zoneChip(z, i)
                  }, (z: Zone) => z.id.toString())
                }
                .padding({ left: Theme.pagePadding, right: 10 })
              }
              .scrollable(ScrollDirection.Horizontal)
              .scrollBar(BarState.Off)
              .layoutWeight(1)
              .align(Alignment.Start)

              if (this.tagHint.length > 0) {
                Text(this.tagHint)
                  .fontSize(10)
                  .fontColor(Theme.sub2)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .constraintSize({ maxWidth: 150 })
                  .margin({ right: Theme.pagePadding })
              }
            }
            .width('100%')
            .alignItems(VerticalAlign.Center)

            Row() {
              this.orderChip('最新', 0)
              this.orderChip('热度最高', 1)
              this.orderChip('好评', 2)
            }
            .width('100%')
            .padding({ left: Theme.pagePadding, right: Theme.pagePadding, top: 14 })

            Scroll() {
              Row() {
                this.filterChip('全部', 'year', '')
                ForEach(this.years, (y: string) => {
                  this.filterChip(y, 'year', y)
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
                this.filterChip('全部', 'tag', '')
                ForEach(this.tags, (t: string) => {
                  this.filterChip(t, 'tag', t)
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
