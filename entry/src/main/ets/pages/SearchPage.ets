import { router } from '@kit.ArkUI';
import { Api, ApiError } from '../common/Api';
import { Theme } from '../common/Theme';
import { VideoCard } from '../model/Types';
import { EmptyBox, ErrorBox, LoadingBox, Poster } from '../components/CommonViews';

@Entry
@Component
struct SearchPage {
  @StorageLink('cyc_top_inset') topInset: number = 38;
  @StorageLink('cyc_bottom_inset') bottomInset: number = 20;
  @State keyword: string = '';
  @State hot: string[] = [];
  @State suggests: string[] = [];
  @State results: VideoCard[] = [];
  @State searching: boolean = false;
  @State searched: boolean = false;
  @State loading: boolean = false;
  @State errMsg: string = '';
  @State total: number = 0;
  private page: number = 1;
  private busy: boolean = false;
  private suggestTimer: number = -1;

  aboutToAppear(): void {
    Api.hotSearch().then((r) => {
      this.hot = r.keywords;
    }).catch(() => {
      this.hot = [];
    });
  }

  async doSearch(keyword: string): Promise<void> {
    const kw = keyword.trim();
    if (kw.length === 0) {
      return;
    }
    this.keyword = kw;
    this.searching = true;
    this.searched = true;
    this.errMsg = '';
    this.page = 1;
    try {
      const res = await Api.search(kw, 1, 24);
      this.results = res.list;
      this.total = res.pager !== undefined ? res.pager.total : res.list.length;
    } catch (e) {
      const err = e as ApiError;
      this.errMsg = err.message;
      this.results = [];
    }
    this.searching = false;
  }

  async loadMore(): Promise<void> {
    if (this.busy || this.results.length >= this.total) {
      return;
    }
    this.busy = true;
    try {
      const res = await Api.search(this.keyword, this.page + 1, 24);
      this.page = this.page + 1;
      this.results = this.results.concat(res.list);
    } catch (e) {
      // ignore
    }
    this.busy = false;
  }

  private onInput(value: string): void {
    this.keyword = value;
    if (this.suggestTimer >= 0) {
      clearTimeout(this.suggestTimer);
    }
    if (value.trim().length === 0) {
      this.suggests = [];
      return;
    }
    this.suggestTimer = setTimeout(() => {
      Api.suggest(value.trim()).then((r) => {
        this.suggests = r.suggestions;
      }).catch(() => {
        this.suggests = [];
      });
    }, 220);
  }

  build() {
    Stack() {
      Column() {
      Row({ space: 10 }) {
        Row() {
          Image($r('app.media.ic_search'))
            .width(17)
            .height(17)
            .fillColor(Theme.sub2)
            .margin({ right: 8 })
          TextInput({ text: this.keyword, placeholder: '搜索你想看的动漫吧' })
            .placeholderColor(Theme.sub2)
            .fontColor(Theme.text)
            .fontSize(13)
            .backgroundColor('#00000000')
            .padding(0)
            .layoutWeight(1)
            .onChange((v: string) => {
              this.onInput(v);
            })
            .onSubmit(() => {
              this.doSearch(this.keyword);
            })
          if (this.keyword.length > 0) {
            Text('✕')
              .fontSize(12)
              .fontColor(Theme.sub2)
              .padding(4)
              .onClick(() => {
                this.keyword = '';
                this.suggests = [];
                this.searched = false;
                this.results = [];
              })
          }
        }
        .layoutWeight(1)
        .height(46)
        .padding({ left: 14, right: 10 })
        .backgroundColor(Theme.input)
        .borderRadius(23)

        Text('搜索')
          .fontSize(13)
          .fontColor(Theme.accent)
          .onClick(() => {
            this.doSearch(this.keyword);
          })
        Text('取消')
          .fontSize(13)
          .fontColor(Theme.sub)
          .onClick(() => {
            router.back();
          })
      }
      .width('100%')
      .padding({ left: Theme.pagePadding, right: Theme.pagePadding, top: 8, bottom: 8 })

      if (this.searched) {
        if (this.searching) {
          LoadingBox()
        } else if (this.errMsg.length > 0) {
          ErrorBox({ text: this.errMsg, onRetry: () => { this.doSearch(this.keyword); } })
        } else if (this.results.length === 0) {
          EmptyBox({ text: '没有找到「' + this.keyword + '」' })
        } else {
          Grid() {
            ForEach(this.results, (v: VideoCard) => {
              GridItem() {
                Poster({ item: v, cardWidth: 104 })
              }
            }, (v: VideoCard) => v.video_id.toString())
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
      } else {
        Scroll() {
          Column() {
            if (this.suggests.length > 0) {
              Column() {
                ForEach(this.suggests, (s: string) => {
                  Row() {
                    Text('⌕')
                      .fontSize(13)
                      .fontColor(Theme.sub2)
                      .margin({ right: 8 })
                    Text(s)
                      .fontSize(13)
                      .fontColor(Theme.text)
                      .maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                      .layoutWeight(1)
                  }
                  .width('100%')
                  .padding({ top: 10, bottom: 10 })
                  .onClick(() => {
                    this.doSearch(s);
                  })
                }, (s: string) => s)
              }
              .width('100%')
              .padding({ left: Theme.pagePadding, right: Theme.pagePadding })
            } else {
              Text('大家都在搜')
                .fontSize(14)
                .fontColor(Theme.text)
                .width('100%')
                .padding({ left: Theme.pagePadding, top: 10, bottom: 10 })
              Flex({ wrap: FlexWrap.Wrap }) {
                ForEach(this.hot, (h: string, i: number) => {
                  Text(h)
                    .fontSize(12)
                    .fontColor(Theme.sub)
                    .padding({ left: 12, right: 12, top: 7, bottom: 7 })
                    .backgroundColor(Theme.card)
                    .borderRadius(16)
                    .margin({ right: 8, bottom: 10 })
                    .onClick(() => {
                      this.doSearch(h);
                    })
                }, (h: string, i: number) => h + i.toString())
              }
              .width('100%')
              .padding({ left: Theme.pagePadding, right: Theme.pagePadding })
            }
          }
          .width('100%')
        }
        .layoutWeight(1)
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
