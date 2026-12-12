import { Theme } from '../common/Theme';
import { TopBar } from '../components/CommonViews';

@Entry
@Component
struct DownloadPage {
  @StorageLink('cyc_top_inset') topInset: number = 38;
  @StorageLink('cyc_bottom_inset') bottomInset: number = 20;
  build() {
    Column() {
      TopBar({ title: '下载历史' })
      Row() {
        Text('下载占用 0B / 剩余 354.3G')
          .fontSize(12)
          .fontColor(Theme.sub2)
        Blank()
        Text('同时缓存: 2')
          .fontSize(12)
          .fontColor(Theme.sub2)
      }
      .width('100%')
      .padding({ left: Theme.pagePadding, right: Theme.pagePadding, top: 10, bottom: 10 })
      .backgroundColor(Theme.card)

      Text('下载中')
        .fontSize(13)
        .fontColor(Theme.sub)
        .width('100%')
        .padding({ left: Theme.pagePadding, top: 14, bottom: 14 })
        .backgroundColor('#191919')

      Column() {
        Text('暂无进行中的下载任务')
          .fontSize(13)
          .fontColor(Theme.sub2)
      }
      .width('100%')
      .height(120)
      .justifyContent(FlexAlign.Center)
      .backgroundColor('#161616')

      Text('已下载')
        .fontSize(13)
        .fontColor(Theme.sub)
        .width('100%')
        .padding({ left: Theme.pagePadding, top: 14, bottom: 14 })
        .backgroundColor('#191919')

      Column() {
        Text('暂无已完成的缓存')
          .fontSize(13)
          .fontColor(Theme.sub2)
      }
      .width('100%')
      .height(140)
      .justifyContent(FlexAlign.Center)
      .backgroundColor('#161616')

      Blank()
      Text('离线下载功能尚未实现，先用在线播放')
        .fontSize(11)
        .fontColor(Theme.sub2)
        .margin({ bottom: 30 })
    }
    .width('100%')
    .height('100%')
    .padding({ top: this.topInset, bottom: this.bottomInset })
    .backgroundColor(Theme.bg)
  }
}
