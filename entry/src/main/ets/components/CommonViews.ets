import { VideoCard } from '../model/Types';
import { PlayerLauncher } from '../common/PlayerLauncher';
import { Theme } from '../common/Theme';
import { Utils } from '../common/Utils';
import { router } from '@kit.ArkUI';

/** 3:4 封面卡片 */
@Component
export struct Poster {
  @Prop item: VideoCard;
  @Prop cardWidth: number = 108;
  @Prop showTitle: boolean = true;
  onPlay?: (id: number) => void;

  build() {
    Column() {
      Stack({ alignContent: Alignment.TopEnd }) {
        Image(this.item.cover_url)
          .width('100%')
          .aspectRatio(3 / 4)
          .objectFit(ImageFit.Cover)
          .borderRadius(8)
          .backgroundColor(Utils.coverBg(this.item.video_id))
          .alt($r('app.media.app_icon'))

        if (this.item.score !== undefined && this.item.score > 0) {
          Text(this.item.score.toFixed(1))
            .fontSize(11)
            .fontWeight(FontWeight.Bold)
            .fontColor(Theme.scoreColor(this.item.score))
            .padding({ left: 6, right: 6, top: 2, bottom: 2 })
            .backgroundColor('#CC000000')
            .borderRadius(6)
            .margin({ top: 8, right: 8 })
        }
      }
      .width('100%')

      if (this.showTitle) {
        Text(this.item.title)
          .fontSize(13)
          .fontColor(Theme.text)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
          .margin({ top: 6 })
        Text(this.item.remarks !== undefined && this.item.remarks.length > 0 ? this.item.remarks :
          ((this.item.year ?? 0) > 0 ? (this.item.year ?? 0).toString() : ''))
          .fontSize(10)
          .fontColor(Theme.sub2)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
          .margin({ top: 2 })
      }
    }
    .width(this.cardWidth)
    .alignItems(HorizontalAlign.Start)
    .stateStyles({
      pressed: {
        .scale({ x: 0.95, y: 0.95 })
        .opacity(0.86)
      },
      normal: {
        .scale({ x: 1, y: 1 })
        .opacity(1)
      }
    })
    .animation({ duration: 120, curve: Curve.FastOutSlowIn })
    .onClick(() => {
      if (this.onPlay !== undefined) {
        this.onPlay(this.item.video_id);
        return;
      }
      PlayerLauncher.open(this.item.video_id);
    })
  }
}

/** 横向一行小卡片 */
@Component
export struct PosterMini {
  @Prop item: VideoCard;

  build() {
    Row() {
      Image(this.item.cover_url)
        .width(64)
        .aspectRatio(3 / 4)
        .objectFit(ImageFit.Cover)
        .borderRadius(8)
        .backgroundColor(Utils.coverBg(this.item.video_id))
        .alt($r('app.media.app_icon'))
      Column() {
        Text(this.item.title)
          .fontSize(14)
          .fontColor(Theme.text)
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text((this.item.remarks ?? '') + ((this.item.year ?? 0) > 0 ? '  ' + (this.item.year ?? 0) + '年' : ''))
          .fontSize(11)
          .fontColor(Theme.sub2)
          .margin({ top: 4 })
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        if (this.item.score !== undefined && this.item.score > 0) {
          Text(this.item.score.toFixed(1) + ' 分')
            .fontSize(11)
            .fontColor(Theme.scoreColor(this.item.score))
            .margin({ top: 4 })
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      .margin({ left: 10 })
    }
    .width('100%')
    .onClick(() => {
      PlayerLauncher.open(this.item.video_id);
    })
  }
}

@Component
export struct SectionTitle {
  @Prop title: string;
  @Prop moreText: string = '';
  onMore?: () => void;

  build() {
    Row() {
      Text(this.title)
        .fontSize(17)
        .fontWeight(FontWeight.Medium)
        .fontColor(Theme.text)
      Blank()
      if (this.moreText.length > 0) {
        Text(this.moreText)
          .fontSize(12)
          .fontColor(Theme.sub)
          .onClick(() => {
            if (this.onMore) {
              this.onMore();
            }
          })
      }
    }
    .width('100%')
    .padding({ left: Theme.pagePadding, right: Theme.pagePadding, top: 14, bottom: 8 })
  }
}

@Component
export struct LoadingBox {
  build() {
    Column() {
      LoadingProgress()
        .width(34)
        .height(34)
        .color(Theme.accent)
      Text('加载中…')
        .fontSize(12)
        .fontColor(Theme.sub2)
        .margin({ top: 8 })
    }
    .width('100%')
    .padding({ top: 60, bottom: 60 })
    .justifyContent(FlexAlign.Center)
  }
}

@Component
export struct EmptyBox {
  @Prop text: string = '什么都没有';

  build() {
    Column() {
      Text('ᯅ̈')
        .fontSize(34)
        .fontColor(Theme.sub2)
      Text(this.text)
        .fontSize(13)
        .fontColor(Theme.sub2)
        .margin({ top: 10 })
    }
    .width('100%')
    .padding({ top: 60, bottom: 60 })
    .justifyContent(FlexAlign.Center)
  }
}

@Component
export struct ErrorBox {
  @Prop text: string;
  onRetry?: () => void;

  build() {
    Column() {
      Text('网络开小差了')
        .fontSize(14)
        .fontColor(Theme.text)
      Text(this.text)
        .fontSize(12)
        .fontColor(Theme.sub2)
        .margin({ top: 6 })
      Button('重试')
        .fontSize(13)
        .height(32)
        .backgroundColor(Theme.cardHi)
        .fontColor(Theme.text)
        .margin({ top: 14 })
        .onClick(() => {
          if (this.onRetry) {
            this.onRetry();
          }
        })
    }
    .width('100%')
    .padding({ top: 60, bottom: 60 })
    .justifyContent(FlexAlign.Center)
  }
}

/** 自定义顶部栏（返回 + 标题 + 右侧插槽） */
@Component
export struct TopBar {
  @Prop title: string;
  @Prop transparent: boolean = false;
  @BuilderParam rightArea: () => void = this.emptyArea;

  @Builder
  emptyArea() {
  }

  build() {
    Row() {
      Stack() {
        Image($r('app.media.ic_back'))
          .width(18)
          .height(18)
          .fillColor(Theme.text)
      }
      .width(44)
      .height(44)
      .onClick(() => {
        router.back();
      })
      Text(this.title)
        .fontSize(16)
        .fontWeight(FontWeight.Medium)
        .fontColor(Theme.text)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(1)
      Row() {
        this.rightArea();
      }
      .width(60)
      .justifyContent(FlexAlign.End)
    }
    .width('100%')
    .height(48)
    .padding({ left: 4, right: 12 })
    .backgroundColor(this.transparent ? '#00000000' : Theme.bg)
  }
}
