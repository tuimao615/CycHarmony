import { router } from '@kit.ArkUI';
import { promptAction } from '@kit.ArkUI';
import { Api, ApiError } from '../common/Api';
import { Theme } from '../common/Theme';

@Entry
@Component
struct LoginPage {
  @StorageLink('cyc_top_inset') topInset: number = 38;
  @StorageLink('cyc_bottom_inset') bottomInset: number = 20;
  @State username: string = '';
  @State password: string = '';
  @State busy: boolean = false;
  @State errMsg: string = '';

  async submit(): Promise<void> {
    if (this.username.trim().length === 0 || this.password.length === 0) {
      this.errMsg = '请输入账号和密码';
      return;
    }
    if (this.busy) {
      return;
    }
    this.busy = true;
    this.errMsg = '';
    try {
      const resp = await Api.login(this.username.trim(), this.password);
      promptAction.showToast({ message: '欢迎回来，' + ((resp.user.nickname ?? '').length > 0 ? resp.user.nickname : resp.user.username) });
      router.back();
    } catch (e) {
      const err = e as ApiError;
      this.errMsg = err.message;
    }
    this.busy = false;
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
        Blank()
      }
      .width('100%')
      .height(48)

      Column() {
        Text('次元城')
          .fontSize(28)
          .fontWeight(FontWeight.Bold)
          .fontColor(Theme.text)
        Text('登录后同步收藏、历史与弹幕')
          .fontSize(12)
          .fontColor(Theme.sub2)
          .margin({ top: 6 })
      }
      .alignItems(HorizontalAlign.Start)
      .width('100%')
      .padding({ left: 24, right: 24, top: 30, bottom: 26 })

      Column({ space: 12 }) {
        TextInput({ text: this.username, placeholder: '用户名' })
          .height(48)
          .fontSize(14)
          .fontColor(Theme.text)
          .placeholderColor(Theme.sub2)
          .backgroundColor(Theme.card)
          .borderRadius(Theme.radius)
          .padding({ left: 14, right: 14 })
          .onChange((v: string) => {
            this.username = v;
          })
        TextInput({ text: this.password, placeholder: '密码' })
          .type(InputType.Password)
          .height(48)
          .fontSize(14)
          .fontColor(Theme.text)
          .placeholderColor(Theme.sub2)
          .backgroundColor(Theme.card)
          .borderRadius(Theme.radius)
          .padding({ left: 14, right: 14 })
          .onChange((v: string) => {
            this.password = v;
          })
          .onSubmit(() => {
            this.submit();
          })

        if (this.errMsg.length > 0) {
          Text(this.errMsg)
            .fontSize(12)
            .fontColor(Theme.danger)
            .width('100%')
        }

        Button(this.busy ? '登录中…' : '登录')
          .width('100%')
          .height(46)
          .fontSize(15)
          .fontColor('#FFFFFF')
          .backgroundColor(Theme.accent)
          .borderRadius(Theme.radius)
          .enabled(!this.busy)
          .onClick(() => {
            this.submit();
          })

        Row() {
          Text('还没有账号？')
            .fontSize(12)
            .fontColor(Theme.sub2)
          Text('去注册')
            .fontSize(12)
            .fontColor(Theme.accent)
            .onClick(() => {
              router.pushUrl({ url: 'pages/RegisterPage' });
            })
        }
        .width('100%')
        .justifyContent(FlexAlign.Center)
        .margin({ top: 8 })
      }
      .width('100%')
      .padding({ left: 24, right: 24 })

      Blank()
      Text('登录即表示同意用户协议与隐私政策')
        .fontSize(10)
        .fontColor(Theme.sub2)
        .margin({ bottom: 30 })
    }
    .width('100%')
    .height('100%')
    .padding({ top: this.topInset, bottom: this.bottomInset })
    .backgroundColor(Theme.bg)
  }
}
