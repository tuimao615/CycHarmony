import { router } from '@kit.ArkUI';
import { PlayerLauncher } from '../common/PlayerLauncher';
import { promptAction } from '@kit.ArkUI';
import { Api, ApiError } from '../common/Api';
import { Theme } from '../common/Theme';
import { Utils } from '../common/Utils';
import { HistoryItem } from '../model/Types';
import { EmptyBox, ErrorBox, LoadingBox, TopBar } from '../components/CommonViews';

interface DayGroup {
  label: string;
  items: HistoryItem[];
}

@Entry
@Component
struct HistoryPage {
  @StorageLink('cyc_top_inset') topInset: number = 38;
  @StorageLink('cyc_bottom_inset') bottomInset: number = 20;
  @State groups: DayGroup[] = [];
  @State loading: boolean = true;
  @State errMsg: string = '';
  @State manage: boolean = false;
  @State selected: number[] = [];

  aboutToAppear(): void {
    this.load();
  }

  async load(): Promise<void> {
    this.loading = true;
    this.errMsg = '';
    try {
      const res = await Api.histories(1);
      this.groups = this.group(res.list);
    } catch (e) {
      this.errMsg = (e as ApiError).message;
    }
    this.loading = false;
  }

  private dayOf(s: string): number {
    if (s.length < 10) {
      return 0;
    }
    const y = Number(s.substring(0, 4));
    const m = Number(s.substring(5, 7));
    const d = Number(s.substring(8, 10));
    return new Date(y, m - 1, d).getTime();
  }

  private group(list: HistoryItem[]): DayGroup[] {
    const today = new Date();
    const t0 = new Date(today.getFullYear(), today.getMonth(), today.getDate()).getTime();
    const todayItems: HistoryItem[] = [];
    const weekItems: HistoryItem[] = [];
    const olderItems: HistoryItem[] = [];
    for (let i = 0; i < list.length; i++) {
      const day = this.dayOf(list[i].update_time ?? '');
      if (day >= t0) {
        todayItems.push(list[i]);
      } else if (day >= t0 - 6 * 86400000) {
        weekItems.push(list[i]);
      } else {
        olderItems.push(list[i]);
      }
    }
    const out: DayGroup[] = [];
    if (todayItems.length > 0) {
      out.push({ label: '今天', items: todayItems });
    }
    if (weekItems.length > 0) {
      out.push({ label: '7 日内', items: weekItems });
    }
    if (olderItems.length > 0) {
      out.push({ label: '更早', items: olderItems });
    }
    return out;
  }

  private timeText(s: string): string {
    if (s.length < 16) {
      return '';
    }
    const day = this.dayOf(s);
    const now = new Date();
    const t0 = new Date(now.getFullYear(), now.getMonth(), now.getDate()).getTime();
    const hm = s.substring(11, 16);
    if (day >= t0) {
      return '今天 ' + hm;
    }
    return s.substring(5, 10).replace('-', '-') + ' ' + hm;
  }

  private resume(item: HistoryItem): void {
    if (this.manage) {
      const idx = this.selected.indexOf(item.video_id);
      if (idx >= 0) {
        this.selected.splice(idx, 1);
        this.selected = this.selected.slice();
      } else {
        this.selected.push(item.video_id);
        this.selected = this.selected.slice();
      }
      return;
    }
    const params: Record<string, string | number> = {
      'videoId': item.video_id,
      'sectionId': item.section_id,
      'index': -1,
      'title': item.video !== undefined ? item.video.title : '',
      'epTitle': item.section_title ?? '',
      'playerCode': '',
      'total': 0,
      'startAt': Math.floor(item.progress / 1000)
    };
    PlayerLauncher.open(Number(params.videoId), Number(params.sectionId), Number(params.startAt));
  }

  @Builder
  row(item: HistoryItem) {
    Row() {
      Row() {
        Column() {
          Text(this.selected.indexOf(item.video_id) >= 0 ? '✓' : '')
            .fontSize(11)
            .fontColor('#FFFFFF')
        }
        .width(20)
        .height(20)
        .borderRadius(10)
        .border({ width: 1, color: this.selected.indexOf(item.video_id) >= 0 ? Theme.accent : '#66FFFFFF' })
        .backgroundColor(this.selected.indexOf(item.video_id) >= 0 ? Theme.accent : '#00000000')
        .justifyContent(FlexAlign.Center)
      }
      .width(this.manage ? 34 : 0)
      .opacity(this.manage ? 1 : 0)
      .clip(true)
      .animation({ duration: 260, curve: Curve.EaseInOut })

      Stack({ alignContent: Alignment.BottomEnd }) {
        Image(item.video !== undefined ? item.video.cover_url : '')
          .width(112)
          .height(63)
          .objectFit(ImageFit.Cover)
          .borderRadius(6)
          .backgroundColor(Theme.card)
        Text(Utils.clock(item.duration / 1000))
          .fontSize(9)
          .fontColor('#FFFFFF')
          .padding({ left: 4, right: 4, top: 1, bottom: 1 })
          .backgroundColor('#99000000')
          .borderRadius(3)
          .margin(4)
      }

      Column() {
        Text(item.video !== undefined ? item.video.title : '')
          .fontSize(15)
          .fontColor(Theme.text)
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text('· ' + (item.section_title ?? ''))
          .fontSize(11)
          .fontColor(Theme.sub2)
          .margin({ top: 5 })
        Row() {
          Image($r('app.media.ic_schedule'))
            .width(10)
            .height(10)
            .fillColor(Theme.sub2)
            .margin({ right: 4 })
          Text(this.timeText(item.update_time ?? ''))
            .fontSize(11)
            .fontColor(Theme.sub2)
        }
        .margin({ top: 5 })
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      .margin({ left: 12 })
    }
    .width('100%')
    .padding({ top: 8, bottom: 8 })
    .onClick(() => {
      this.resume(item);
    })
  }

  private toggleManage(): void {
    animateTo({ duration: 280, curve: Curve.EaseInOut }, () => {
      this.manage = !this.manage;
      this.selected = [];
    });
  }

  private allSelected(): boolean {
    let total = 0;
    for (let i = 0; i < this.groups.length; i++) {
      total += this.groups[i].items.length;
    }
    return total > 0 && this.selected.length === total;
  }

  private toggleAll(): void {
    if (this.allSelected()) {
      this.selected = [];
      return;
    }
    const ids: number[] = [];
    for (let i = 0; i < this.groups.length; i++) {
      for (let j = 0; j < this.groups[i].items.length; j++) {
        ids.push(this.groups[i].items[j].video_id);
      }
    }
    this.selected = ids;
  }

  @Builder
  rightAction() {
    Row() {
      Text(this.manage ? '完成' : '管理')
        .fontSize(13)
        .fontColor(this.manage ? Theme.accent : Theme.sub)
    }
    .height(44)
    .padding({ left: 12, right: 4 })
    .justifyContent(FlexAlign.End)
    .onClick(() => {
      this.toggleManage();
    })
  }

  build() {
    Stack() {
      Column() {
      TopBar({ title: '观看历史', rightArea: () => { this.rightAction() } })
      if (this.loading) {
        LoadingBox()
      } else if (this.errMsg.length > 0) {
        ErrorBox({ text: this.errMsg, onRetry: () => { this.load(); } })
      } else if (this.groups.length === 0) {
        EmptyBox({ text: '还没有观看记录' })
      } else {
        List() {
          ForEach(this.groups, (g: DayGroup) => {
            ListItemGroup({ header: this.groupHeader(g.label) }) {
              ForEach(g.items, (item: HistoryItem) => {
                ListItem() {
                  this.row(item)
                }
              }, (item: HistoryItem) => item.id.toString())
            }
          }, (g: DayGroup) => g.label)
        }
        .padding({ left: Theme.pagePadding, right: Theme.pagePadding })
        .layoutWeight(1)
        .scrollBar(BarState.Off)
        .animation({ duration: 260, curve: Curve.EaseInOut })
      }

      if (this.manage) {
        Row() {
          Row() {
            Column() {
              Text(this.allSelected() ? '✓' : '')
                .fontSize(11)
                .fontColor('#FFFFFF')
            }
            .width(20)
            .height(20)
            .borderRadius(10)
            .border({ width: 1, color: this.allSelected() ? Theme.accent : '#66FFFFFF' })
            .backgroundColor(this.allSelected() ? Theme.accent : '#00000000')
            .justifyContent(FlexAlign.Center)
            Text('选择全部')
              .fontSize(14)
              .fontColor(Theme.text)
              .margin({ left: 10 })
          }
          .onClick(() => {
            this.toggleAll();
          })

          Blank()

          Text(this.selected.length > 0 ? ('删除 (' + this.selected.length + ')') : '删除')
            .fontSize(14)
            .fontColor(this.selected.length > 0 ? '#FFFFFF' : Theme.sub2)
            .padding({ left: 20, right: 20, top: 9, bottom: 9 })
            .borderRadius(19)
            .backgroundColor(this.selected.length > 0 ? Theme.accent : Theme.card)
            .onClick(() => {
              if (this.selected.length === 0) {
                return;
              }
              const clearAll = this.allSelected();
              Api.deleteHistory(clearAll ? [] : this.selected, clearAll).then(() => {
                promptAction.showToast({ message: '已删除' });
                this.toggleManage();
                this.load();
              }).catch((e: ApiError) => {
                promptAction.showToast({ message: e.message });
              });
            })
        }
        .width('100%')
        .height(64)
        .padding({ left: Theme.pagePadding, right: Theme.pagePadding })
        .backgroundColor('#1B1B1B')
        .border({ width: { top: 0.5 }, color: Theme.line })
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

  @Builder
  groupHeader(label: string) {
    Text(label)
      .fontSize(12)
      .fontColor(Theme.sub2)
      .width('100%')
      .padding({ top: 14, bottom: 6 })
  }
}
