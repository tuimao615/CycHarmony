import { Theme } from '../common/Theme';
import { HomeTab } from '../components/HomeTab';
import { CategoryTab } from '../components/CategoryTab';
import { RankTab } from '../components/RankTab';
import { ScheduleTab } from '../components/ScheduleTab';
import { ProfileTab } from '../components/ProfileTab';
import { UserInfo } from '../model/Types';


@Entry
@Component
struct Index {
  @StorageLink('cyc_top_inset') topInset: number = 38;
  @StorageLink('cyc_bottom_inset') bottomInset: number = 20;
  @State current: number = 0;
  private swiperCtrl: SwiperController = new SwiperController();

  private switchTab(index: number): void {
    if (index === this.current) {
      return;
    }
    this.current = index;
    if (index === 4) {
      AppStorage.setOrCreate('cyc_profile_tick', Date.now());
    }
    this.swiperCtrl.changeIndex(index, true);
  }

  @Builder
  tabChild(index: number) {
    if (index === 0) {
      HomeTab()
    } else if (index === 1) {
      CategoryTab()
    } else if (index === 2) {
      RankTab()
    } else if (index === 3) {
      ScheduleTab()
    } else {
      ProfileTab()
    }
  }
  @StorageLink('cyc_user') user: UserInfo | null = null;

  @Builder
  tabItem(index: number, title: string, icon: Resource) {
    Column() {
      if (index === 4 && this.user !== null && (this.user.avatar_url ?? '').length > 0) {
        Image(this.user.avatar_url)
          .width(24)
          .height(24)
          .borderRadius(12)
          .objectFit(ImageFit.Cover)
          .border({ width: this.current === index ? 1.5 : 0, color: Theme.accent })
      } else {
        Image(icon)
          .width(23)
          .height(23)
          .fillColor(this.current === index ? Theme.accent : Theme.sub2)
      }
      Text(title)
        .fontSize(10)
        .maxLines(1)
        .textAlign(TextAlign.Center)
        .width('100%')
        .fontColor(this.current === index ? Theme.accent : Theme.sub2)
        .margin({ top: 4 })
    }
    .width('100%')
    .height('100%')
    .padding({ bottom: this.bottomInset })
    .justifyContent(FlexAlign.Center)
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      Column() {
      Swiper(this.swiperCtrl) {
        ForEach([0, 1, 2, 3, 4], (i: number) => {
          Column() {
            this.tabChild(i)
          }
          .width('100%')
          .height('100%')
        }, (i: number) => i.toString())
      }
      .indicator(false)
      .loop(false)
      .duration(280)
      .curve(Curve.EaseOut)
      .cachedCount(2)
      .width('100%')
      .layoutWeight(1)
      .onChange((index: number) => {
        if (this.current !== index) {
          this.current = index;
          if (index === 4) {
            AppStorage.setOrCreate('cyc_profile_tick', Date.now());
          }
        }
      })

      Row() {
        ForEach([0, 1, 2, 3, 4], (i: number) => {
          Column() {
            this.tabItem(i, ['主页', '分类', '排行榜', '周表', '我的'][i],
              [0, 1, 2, 3, 4][i] === 0 ? $r('app.media.ic_home') :
                (i === 1 ? $r('app.media.ic_category') :
                  (i === 2 ? $r('app.media.ic_rank') : (i === 3 ? $r('app.media.ic_schedule') :
                    $r('app.media.ic_user')))))
          }
          .layoutWeight(1)
          .height('100%')
          .onClick(() => {
            this.switchTab(i);
          })
        }, (i: number) => i.toString())
      }
      .width('100%')
      .height(58 + this.bottomInset)
      .backgroundColor('#1B1B1B')
      .padding({ top: 6 })
    }
      .width('100%')
      .height('100%')
      .backgroundColor(Theme.bg)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(Theme.bg)
  }
}
