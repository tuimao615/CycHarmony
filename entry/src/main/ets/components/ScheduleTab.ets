import { Api, ApiError } from '../common/Api';
import { Theme } from '../common/Theme';
import { Utils } from '../common/Utils';
import { VideoCard, WeekdayGroup } from '../model/Types';
import { EmptyBox, ErrorBox, LoadingBox, Poster } from './CommonViews';

@Component
export struct ScheduleTab {
  @StorageLink('cyc_top_inset') topInset: number = 38;
  @StorageLink('cyc_bottom_inset') bottomInset: number = 20;
  @State weekdays: WeekdayGroup[] = [];
  @State selected: number = Utils.todayWeekday();
  @State loading: boolean = true;
  @State errMsg: string = '';

  aboutToAppear(): void {
    this.load();
  }

  async load(): Promise<void> {
    this.loading = true;
    try {
      this.weekdays = (await Api.weekday()).list;
    } catch (e) {
      this.errMsg = (e as ApiError).message;
    }
    this.loading = false;
  }

  private videos(): VideoCard[] {
    for (let i = 0; i < this.weekdays.length; i++) {
      if (this.weekdays[i].weekday === this.selected) {
        return this.weekdays[i].videos;
      }
    }
    return [];
  }

  private dateLabel(w: number): string {
    const now = new Date();
    const diff = w - Utils.todayWeekday();
    const d = new Date(now.getTime() + diff * 86400000);
    const m = d.getMonth() + 1;
    const day = d.getDate();
    return m.toString() + '/' + (day < 10 ? ('0' + day) : day.toString());
  }

  build() {
    Column() {
      Text('番剧周表')
        .fontSize(26)
        .fontWeight(FontWeight.Bold)
        .fontColor(Theme.text)
        .width('100%')
        .padding({ left: Theme.pagePadding, right: Theme.pagePadding, top: 14, bottom: 12 })

      if (this.loading) {
        LoadingBox()
      } else if (this.errMsg.length > 0) {
        ErrorBox({ text: this.errMsg, onRetry: () => { this.load(); } })
      } else {
        Row() {
          ForEach([1, 2, 3, 4, 5, 6, 7], (w: number) => {
            Column() {
              Text(['一', '二', '三', '四', '五', '六', '日'][w - 1])
                .fontSize(13)
                .fontColor(this.selected === w ? Theme.text : Theme.sub2)
              Text(this.dateLabel(w))
                .fontSize(11)
                .fontColor(this.selected === w ? Theme.accent : Theme.sub2)
                .margin({ top: 4 })
            }
            .layoutWeight(1)
            .padding({ top: 7, bottom: 7 })
            .borderRadius(10)
            .border({ width: this.selected === w ? 1 : 0, color: Theme.accent })
            .onClick(() => {
              this.selected = w;
            })
          }, (w: number) => w.toString())
        }
        .width('100%')
        .padding({ left: 8, right: 8 })

        Divider()
          .color(Theme.line)
          .strokeWidth(0.5)
          .margin({ left: Theme.pagePadding, right: Theme.pagePadding, top: 10, bottom: 8 })

        if (this.videos().length === 0) {
          EmptyBox({ text: '今天没有更新' })
        } else {
          Grid() {
            ForEach(this.videos(), (v: VideoCard) => {
              GridItem() {
                Poster({ item: v, cardWidth: 104 })
              }
            }, (v: VideoCard) => v.video_id.toString())
          }
          .columnsTemplate('repeat(3, 1fr)')
          .columnsGap(9)
          .rowsGap(16)
          .padding({ left: Theme.pagePadding, right: Theme.pagePadding })
          .layoutWeight(1)
          .scrollBar(BarState.Off)
        }
      }
    }
    .width('100%')
    .height('100%')
    .padding({ top: this.topInset })
    .backgroundColor(Theme.bg)
  }
}
