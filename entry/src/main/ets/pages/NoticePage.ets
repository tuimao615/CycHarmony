import { router } from '@kit.ArkUI';
import { Api, ApiError } from '../common/Api';
import { Theme } from '../common/Theme';
import { Notice } from '../model/Types';
import { EmptyBox, ErrorBox, LoadingBox, TopBar } from '../components/CommonViews';

@Entry
@Component
struct NoticePage {
  @StorageLink('cyc_top_inset') topInset: number = 38;
  @StorageLink('cyc_bottom_inset') bottomInset: number = 20;
  @State list: Notice[] = [];
  @State loading: boolean = true;
  @State errMsg: string = '';

  aboutToAppear(): void {
    this.load();
  }

  async load(): Promise<void> {
    this.loading = true;
    try {
      this.list = (await Api.notices()).list;
    } catch (e) {
      this.errMsg = (e as ApiError).message;
    }
    this.loading = false;
  }

  build() {
    Column() {
      TopBar({ title: '消息通知' })
      if (this.loading) {
        LoadingBox()
      } else if (this.errMsg.length > 0) {
        ErrorBox({ text: this.errMsg, onRetry: () => { this.load(); } })
      } else if (this.list.length === 0) {
        EmptyBox({ text: '暂无公告' })
      } else {
        List({ space: 10 }) {
          ForEach(this.list, (n: Notice) => {
            ListItem() {
              Column() {
                Text(n.title)
                  .fontSize(15)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(Theme.text)
                  .width('100%')
                Text(n.content)
                  .fontSize(12)
                  .fontColor(Theme.sub)
                  .lineHeight(19)
                  .margin({ top: 8 })
                  .width('100%')
              }
              .width('100%')
              .padding(14)
              .backgroundColor(Theme.card)
              .borderRadius(Theme.radius)
            }
          }, (n: Notice) => n.id.toString())
        }
        .padding({ left: Theme.pagePadding, right: Theme.pagePadding, bottom: 20 })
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
