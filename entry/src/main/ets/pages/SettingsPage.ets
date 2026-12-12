import { router } from '@kit.ArkUI';
import { promptAction } from '@kit.ArkUI';
import { Api } from '../common/Api';
import { ExternalDanmaku } from '../common/ExternalDanmaku';
import { Theme } from '../common/Theme';

@Entry
@Component
struct SettingsPage {
  @StorageLink('cyc_top_inset') topInset: number = 38;
  @StorageLink('cyc_bottom_inset') bottomInset: number = 20;
  @State danmakuOn: boolean = true;
  @State autoSkip: boolean = false;
  @State skipSec: number = 90;
  @State speed: number = 1.0;
  @State ready: boolean = false;
  @State ddpId: string = '';
  @State ddpSecret: string = '';
  @State ddpTest: string = '';
  @State ddpTesting: boolean = false;

  private async testDdp(): Promise<void> {
    if (this.ddpTesting) {
      return;
    }
    this.ddpTesting = true;
    this.ddpTest = '正在请求 api.dandanplay.net…';
    const msg = await ExternalDanmaku.ddpPing(this.ddpId, this.ddpSecret);
    this.ddpTest = msg;
    this.ddpTesting = false;
    promptAction.showToast({ message: msg });
  }

  aboutToAppear(): void {
    Api.readLocal('ddp_appid', '').then((v) => {
      this.ddpId = v;
    });
    Api.readLocal('ddp_secret', '').then((v) => {
      this.ddpSecret = v;
    });
    Api.readLocal('danmaku_on', '1').then((v) => {
      this.danmakuOn = v === '1';
    });
    Api.readLocal('auto_skip', '0').then((v) => {
      this.autoSkip = v === '1';
    });
    Api.readLocal('skip_sec', '90').then((v) => {
      const n = Number(v);
      if (!isNaN(n) && n >= 1 && n <= 180) {
        this.skipSec = n;
      }
      this.ready = true;
    });
  }

  @Builder
  switchRow(title: string, desc: string, checked: boolean, onChange: (v: boolean) => void) {
    Row() {
      Column() {
        Text(title)
          .fontSize(15)
          .fontColor(Theme.text)
        if (desc.length > 0) {
          Text(desc)
            .fontSize(11)
            .fontColor(Theme.sub2)
            .margin({ top: 3 })
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      Toggle({ type: ToggleType.Switch, isOn: checked })
        .selectedColor(Theme.accent)
        .onChange((v: boolean) => {
          onChange(v);
        })
    }
    .width('100%')
    .padding({ left: 14, right: 14, top: 12, bottom: 12 })
  }

  build() {
    Column() {
      Row() {
        Text('‹')
          .fontSize(28)
          .fontColor(Theme.text)
          .width(36)
          .textAlign(TextAlign.Center)
          .onClick(() => {
            router.back();
          })
        Text('设置')
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor(Theme.text)
          .layoutWeight(1)
      }
      .width('100%')
      .height(48)
      .padding({ left: 4, right: 16 })

      Scroll() {
        Column({ space: 14 }) {
          Column() {
            this.switchRow('弹幕', '播放时显示弹幕', this.danmakuOn, (v: boolean) => {
              this.danmakuOn = v;
              Api.saveLocal('danmaku_on', v ? '1' : '0');
            })
            Divider().color(Theme.line).margin({ left: 14, right: 14 })
            this.switchRow('自动跳过片头', '进入播放后自动跳到正片', this.autoSkip, (v: boolean) => {
              this.autoSkip = v;
              Api.saveLocal('auto_skip', v ? '1' : '0');
            })
          }
          .width('100%')
          .backgroundColor(Theme.card)
          .borderRadius(Theme.radiusL)

          Column() {
            Row() {
              Text('片头时长')
                .fontSize(15)
                .fontColor(Theme.text)
              Blank()
              Text(this.skipSec + ' 秒')
                .fontSize(13)
                .fontColor(Theme.accent)
            }
            .width('100%')
            .padding({ left: 14, right: 14, top: 14 })

            Slider({
              value: this.skipSec,
              min: 1,
              max: 180,
              step: 1,
              style: SliderStyle.OutSet
            })
              .selectedColor(Theme.accent)
              .blockColor(Theme.accent)
              .trackColor(Theme.cardHi)
              .width('100%')
              .padding({ left: 10, right: 10 })
              .onChange((value: number, mode: SliderChangeMode) => {
                this.skipSec = Math.round(value);
                if (mode === SliderChangeMode.End || mode === SliderChangeMode.Click) {
                  Api.saveLocal('skip_sec', this.skipSec.toString());
                }
              })

            Text('播放页「跳过片头」按钮会跳到这个时间点；数值按番剧自行调整')
              .fontSize(10)
              .fontColor(Theme.sub2)
              .width('100%')
              .padding({ left: 14, right: 14, bottom: 14 })
          }
          .width('100%')
          .backgroundColor(Theme.card)
          .borderRadius(Theme.radiusL)

          Column() {
            Row() {
              Text('外部弹幕 · 弹弹play')
                .fontSize(15)
                .fontColor(Theme.text)
              Blank()
              Text('可选')
                .fontSize(11)
                .fontColor(Theme.sub2)
            }
            .width('100%')
            .padding({ left: 14, right: 14, top: 14, bottom: 2 })

            Text('弹弹play 的弹幕库最全，也带上它关联的 B 站/A 站弹幕；接口要鉴权，去 dev.dandanplay.com 申请 AppId / AppSecret 填这里。不填不影响 B 站弹幕和本站弹幕。')
              .fontSize(10)
              .fontColor(Theme.sub2)
              .lineHeight(15)
              .width('100%')
              .padding({ left: 14, right: 14, top: 4, bottom: 8 })

            TextInput({ placeholder: 'AppId', text: this.ddpId })
              .fontSize(13)
              .fontColor(Theme.text)
              .placeholderColor(Theme.sub2)
              .backgroundColor(Theme.cardHi)
              .borderRadius(8)
              .height(40)
              .margin({ left: 14, right: 14 })
              .onChange((v: string) => {
                this.ddpId = v.trim();
              })

            TextInput({ placeholder: 'AppSecret', text: this.ddpSecret })
              .type(InputType.Password)
              .fontSize(13)
              .fontColor(Theme.text)
              .placeholderColor(Theme.sub2)
              .backgroundColor(Theme.cardHi)
              .borderRadius(8)
              .height(40)
              .margin({ left: 14, right: 14, top: 8 })
              .onChange((v: string) => {
                this.ddpSecret = v.trim();
              })

            Row() {
              Blank()
              Button(this.ddpTesting ? '测试中…' : '测试连接')
                .fontSize(13)
                .fontColor(Theme.accent)
                .backgroundColor(Theme.cardHi)
                .height(34)
                .padding({ left: 16, right: 16 })
                .enabled(!this.ddpTesting)
                .onClick(() => {
                  this.testDdp();
                })
              Button('保存')
                .fontSize(13)
                .fontColor('#FFFFFF')
                .backgroundColor(Theme.accent)
                .height(34)
                .padding({ left: 22, right: 22 })
                .margin({ left: 8 })
                .onClick(() => {
                  Api.saveLocal('ddp_appid', this.ddpId);
                  Api.saveLocal('ddp_secret', this.ddpSecret);
                  promptAction.showToast({
                    message: this.ddpId.length > 0 && this.ddpSecret.length > 0 ? '已保存，播放页可用弹弹play' : '已清空弹弹play配置'
                  });
                })
            }
            .width('100%')
            .padding({ left: 14, right: 14, top: 10, bottom: this.ddpTest.length > 0 ? 4 : 14 })

            if (this.ddpTest.length > 0) {
              Text(this.ddpTest)
                .fontSize(11)
                .fontColor(this.ddpTest.indexOf('可用') >= 0 ? '#7ED39A' : '#E97F84')
                .lineHeight(16)
                .width('100%')
                .padding({ left: 14, right: 14, bottom: 14 })
            }
          }
          .width('100%')
          .backgroundColor(Theme.card)
          .borderRadius(Theme.radiusL)

          Column() {
            Row() {
              Text('清除本地缓存')
                .fontSize(15)
                .fontColor(Theme.text)
              Blank()
              Text('›')
                .fontSize(20)
                .fontColor(Theme.sub2)
            }
            .width('100%')
            .padding(14)
            .onClick(() => {
              Api.saveLocal('image_cache', '').then(() => {
                promptAction.showToast({ message: '已清理' });
              });
            })
          }
          .width('100%')
          .backgroundColor(Theme.card)
          .borderRadius(Theme.radiusL)

          Column() {
            Row() {
              Text('检查更新')
                .fontSize(15)
                .fontColor(Theme.text)
              Blank()
              Text('v1.0.0')
                .fontSize(12)
                .fontColor(Theme.sub2)
            }
            .width('100%')
            .padding(14)
            .onClick(() => {
              promptAction.showToast({ message: '当前已是最新版本' });
            })
          }
          .width('100%')
          .backgroundColor(Theme.card)
          .borderRadius(Theme.radiusL)

          Text('次元城动画 鸿蒙版\n内容版权归原站所有，仅限个人使用')
            .fontSize(10)
            .fontColor(Theme.sub2)
            .textAlign(TextAlign.Center)
            .width('100%')
            .margin({ top: 20, bottom: 30 })
        }
        .width('100%')
        .padding({ left: Theme.pagePadding, right: Theme.pagePadding })
      }
      .layoutWeight(1)
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
    .padding({ top: this.topInset, bottom: this.bottomInset })
    .backgroundColor(Theme.bg)
  }
}
