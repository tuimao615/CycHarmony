import { router } from '@kit.ArkUI';
import { promptAction } from '@kit.ArkUI';
import { Api, ApiError } from '../common/Api';
import { Theme } from '../common/Theme';
import { RegisterBody } from '../model/Types';

@Entry
@Component
struct RegisterPage {
  @StorageLink('cyc_top_inset') topInset: number = 38;
  @StorageLink('cyc_bottom_inset') bottomInset: number = 20;
  @State username: string = '';
  @State email: string = '';
  @State code: string = '';
  @State password: string = '';
  @State busy: boolean = false;
  @State errMsg: string = '';
  @State countdown: number = 0;

  private async sendCode(): Promise<void> {
    if (this.email.indexOf('@') < 0) {
      this.errMsg = '请填写正确的邮箱';
      return;
    }
    if (this.countdown > 0) {
      return;
    }
    try {
      await Api.sendCode(this.email.trim(), 'register');
      promptAction.showToast({ message: '验证码已发送，请查收邮箱' });
      this.countdown = 60;
      const timer = setInterval(() => {
        this.countdown = this.countdown - 1;
        if (this.countdown <= 0) {
          clearInterval(timer);
        }
      }, 1000);
    } catch (e) {
      const err = e as ApiError;
      this.errMsg = err.message;
    }
  }

  private async submit(): Promise<void> {
    if (this.busy) {
      return;
    }
    if (this.username.trim().length < 5) {
      this.errMsg = '用户名至少 5 个字符';
      return;
    }
    if (this.password.length < 6) {
      this.errMsg = '密码 6-20 位，需同时包含字母和数字';
      return;
    }
    if (this.code.trim().length === 0) {
      this.errMsg = '请输入邮箱验证码';
      return;
    }
    this.busy = true;
    this.errMsg = '';
    const body: RegisterBody = {
      username: this.username.trim(),
      password: this.password,
      email: this.email.trim(),
      email_code: this.code.trim()
    };
    try {
      const resp = await Api.register(body);
      if (resp.token !== undefined && resp.token.length > 0) {
        await Api.setSession(resp.token, resp.user);
      }
      promptAction.showToast({ message: '注册成功' });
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

      Text('创建账号')
        .fontSize(26)
        .fontWeight(FontWeight.Bold)
        .fontColor(Theme.text)
        .width('100%')
        .padding({ left: 24, top: 20, bottom: 24 })

      Column({ space: 12 }) {
        TextInput({ text: this.username, placeholder: '用户名（≥5 位）' })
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

        TextInput({ text: this.email, placeholder: '邮箱' })
          .type(InputType.Email)
          .height(48)
          .fontSize(14)
          .fontColor(Theme.text)
          .placeholderColor(Theme.sub2)
          .backgroundColor(Theme.card)
          .borderRadius(Theme.radius)
          .padding({ left: 14, right: 14 })
          .onChange((v: string) => {
            this.email = v;
          })

        Row() {
          TextInput({ text: this.code, placeholder: '邮箱验证码' })
            .height(48)
            .fontSize(14)
            .fontColor(Theme.text)
            .placeholderColor(Theme.sub2)
            .backgroundColor(Theme.card)
            .borderRadius(Theme.radius)
            .padding({ left: 14, right: 14 })
            .layoutWeight(1)
            .onChange((v: string) => {
              this.code = v;
            })
          Button(this.countdown > 0 ? (this.countdown.toString() + 's') : '发送验证码')
            .height(48)
            .fontSize(12)
            .fontColor(this.countdown > 0 ? Theme.sub2 : Theme.accent)
            .backgroundColor(Theme.card)
            .borderRadius(Theme.radius)
            .margin({ left: 10 })
            .enabled(this.countdown === 0)
            .onClick(() => {
              this.sendCode();
            })
        }
        .width('100%')

        TextInput({ text: this.password, placeholder: '密码（6-20 位，字母+数字）' })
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

        if (this.errMsg.length > 0) {
          Text(this.errMsg)
            .fontSize(12)
            .fontColor(Theme.danger)
            .width('100%')
        }

        Button(this.busy ? '注册中…' : '注册并登录')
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
      }
      .width('100%')
      .padding({ left: 24, right: 24 })

      Blank()
    }
    .width('100%')
    .height('100%')
    .padding({ top: this.topInset, bottom: this.bottomInset })
    .backgroundColor(Theme.bg)
  }
}
