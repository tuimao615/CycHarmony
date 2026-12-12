import { router } from '@kit.ArkUI';
import { Api, ApiError } from '../common/Api';
import { Theme } from '../common/Theme';
import { Topic } from '../model/Types';
import { EmptyBox, ErrorBox, LoadingBox, TopBar } from '../components/CommonViews';

@Entry
@Component
struct TopicListPage {
  @StorageLink('cyc_top_inset') topInset: number = 38;
  @StorageLink('cyc_bottom_inset') bottomInset: number = 20;
  @State list: Topic[] = [];
  @State loading: boolean = true;
  @State errMsg: string = '';

  aboutToAppear(): void {
    Api.topics().then((r) => {
      this.list = r.list;
      this.loading = false;
    }).catch((e: ApiError) => {
      this.errMsg = e.message;
      this.loading = false;
    });
  }

  build() {
    Column() {
      TopBar({ title: '往季回顾' })
      if (this.loading) {
        LoadingBox()
      } else if (this.errMsg.length > 0) {
        ErrorBox({ text: this.errMsg })
      } else if (this.list.length === 0) {
        EmptyBox({ text: '暂无专题' })
      } else {
        Grid() {
          ForEach(this.list, (t: Topic) => {
            GridItem() {
              Stack({ alignContent: Alignment.BottomStart }) {
                Image(t.cover_url ?? '')
                  .width('100%')
                  .height('100%')
                  .objectFit(ImageFit.Cover)
                Column() {
                  Text(t.name)
                    .fontSize(13)
                    .fontWeight(FontWeight.Medium)
                    .fontColor('#FFFFFF')
                    .maxLines(2)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                }
                .width('100%')
                .padding({ left: 9, right: 9, bottom: 9, top: 20 })
                .linearGradient({
                  angle: 180,
                  colors: [['#00000000', 0.0], ['#B3000000', 1.0]]
                })
              }
              .width('100%')
              .height(112)
              .borderRadius(Theme.radius)
              .clip(true)
              .onClick(() => {
                router.pushUrl({ url: 'pages/FeedPage', params: { kind: 'topic', id: t.id, title: t.name } });
              })
            }
          }, (t: Topic) => t.id.toString())
        }
        .columnsTemplate('repeat(2, 1fr)')
        .columnsGap(10)
        .rowsGap(10)
        .padding({ left: Theme.pagePadding, right: Theme.pagePadding })
        .layoutWeight(1)
        .scrollBar(BarState.Off)
      }
    }
    .width('100%')
    .height('100%')
    .padding({ top: this.topInset, bottom: this.bottomInset })
    .backgroundColor(Theme.bg)
  }
}
