import { router } from '@kit.ArkUI';
import { PlayerLauncher } from '../common/PlayerLauncher';
import { promptAction } from '@kit.ArkUI';
import { Api, ApiError } from '../common/Api';
import { Theme } from '../common/Theme';
import { Utils } from '../common/Utils';
import { FavoriteItem, HistoryItem } from '../model/Types';
import { EmptyBox, ErrorBox, LoadingBox, TopBar } from '../components/CommonViews';

@Entry
@Component
struct FavoritesPage {
  @StorageLink('cyc_top_inset') topInset: number = 38;
  @StorageLink('cyc_bottom_inset') bottomInset: number = 20;
  @State all: FavoriteItem[] = [];
  @State historyMap: Map<string, HistoryItem> = new Map();
  @State tab: number = 0;
  @State loading: boolean = true;
  @State errMsg: string = '';
  @State manage: boolean = false;
  private cats: string[] = ['watching', 'want', 'watched'];
  private labels: string[] = ['正在追', '准备追', '已追完'];

  aboutToAppear(): void {
    this.load();
  }

  async load(): Promise<void> {
    this.loading = true;
    this.errMsg = '';
    try {
      this.all = (await Api.favorites('', 1)).list;
      const h = await Api.histories(1);
      const map: Map<string, HistoryItem> = new Map();
      for (let i = 0; i < h.list.length; i++) {
        map.set(h.list[i].video_id.toString(), h.list[i]);
      }
      this.historyMap = map;
    } catch (e) {
      this.errMsg = (e as ApiError).message;
    }
    this.loading = false;
  }

  private items(): FavoriteItem[] {
    const cat = this.cats[this.tab];
    const out: FavoriteItem[] = [];
    for (let i = 0; i < this.all.length; i++) {
      if (this.all[i].category === cat) {
        out.push(this.all[i]);
      }
    }
    return out;
  }

  private count(cat: string): number {
    let n = 0;
    for (let i = 0; i < this.all.length; i++) {
      if (this.all[i].category === cat) {
        n = n + 1;
      }
    }
    return n;
  }

  private async remove(item: FavoriteItem): Promise<void> {
    try {
      await Api.removeFavorite(item.video_id);
      const next: FavoriteItem[] = [];
      for (let i = 0; i < this.all.length; i++) {
        if (this.all[i].video_id !== item.video_id) {
          next.push(this.all[i]);
        }
      }
      this.all = next;
      promptAction.showToast({ message: '已移出' });
    } catch (e) {
      promptAction.showToast({ message: (e as ApiError).message });
    }
  }

  @Builder
  rightAction() {
    Text(this.manage ? '完成' : '管理')
      .fontSize(13)
      .fontColor(Theme.sub)
      .onClick(() => {
        this.manage = !this.manage;
      })
  }

  @Builder
  row(item: FavoriteItem) {
    Row() {
      Image(item.video !== undefined ? item.video.cover_url : '')
        .width(80)
        .aspectRatio(3 / 4)
        .objectFit(ImageFit.Cover)
        .borderRadius(6)
        .backgroundColor(Theme.card)

      Column() {
        Text(item.video !== undefined ? item.video.title : '')
          .fontSize(15)
          .fontColor(Theme.text)
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(item.video !== undefined && (item.video.remarks ?? '').length > 0 ? (item.video.remarks ?? '') : '已完结')
          .fontSize(11)
          .fontColor(Theme.sub2)
          .margin({ top: 6 })

        Row() {
          Image($r('app.media.ic_schedule'))
            .width(10)
            .height(10)
            .fillColor(Theme.sub2)
            .margin({ right: 4 })
          Text(this.progressText(item))
            .fontSize(11)
            .fontColor(Theme.sub2)
        }
        .margin({ top: 6 })
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      .margin({ left: 12 })

      if (this.manage) {
        Text('移出')
          .fontSize(12)
          .fontColor(Theme.accent)
          .padding({ left: 10, right: 10, top: 6, bottom: 6 })
          .backgroundColor(Theme.accentBg)
          .borderRadius(14)
          .onClick(() => {
            this.remove(item);
          })
      }
    }
    .width('100%')
    .padding({ top: 8, bottom: 8 })
    .onClick(() => {
      if (!this.manage) {
        PlayerLauncher.open(item.video_id);
      }
    })
  }

  private progressText(item: FavoriteItem): string {
    const h = this.historyMap.get(item.video_id.toString());
    if (h === undefined) {
      return '暂无观看记录 · --:--';
    }
    return '看到' + (h.section_title ?? '') + ' · ' + Utils.clock(h.progress / 1000);
  }

  build() {
    Stack() {
      Column() {
      TopBar({ title: '我的追番', rightArea: () => { this.rightAction() } })
      if (this.loading) {
        LoadingBox()
      } else if (this.errMsg.length > 0) {
        ErrorBox({ text: this.errMsg, onRetry: () => { this.load(); } })
      } else {
        Row() {
          ForEach(this.labels, (label: string, i: number) => {
            Column() {
              Text(label + ' (' + this.count(this.cats[i]) + ')')
                .fontSize(14)
                .fontColor(this.tab === i ? Theme.text : Theme.sub2)
                .fontWeight(this.tab === i ? FontWeight.Medium : FontWeight.Normal)
              Row()
                .width(30)
                .height(3)
                .borderRadius(2)
                .backgroundColor(this.tab === i ? Theme.accent : '#00000000')
                .margin({ top: 6 })
            }
            .layoutWeight(1)
            .onClick(() => {
              this.tab = i;
            })
          }, (label: string, i: number) => label)
        }
        .width('100%')
        .padding({ top: 4, bottom: 4 })

        if (this.items().length === 0) {
          EmptyBox({ text: '这个分类下还没有番剧' })
        } else {
          List() {
            ForEach(this.items(), (item: FavoriteItem) => {
              ListItem() {
                this.row(item)
              }
            }, (item: FavoriteItem) => item.id.toString())
          }
          .padding({ left: Theme.pagePadding, right: Theme.pagePadding })
          .layoutWeight(1)
          .scrollBar(BarState.Off)
        }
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
