import { AbilityConstant, ConfigurationConstant, UIAbility, Want } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { window, display } from '@kit.ArkUI';
import { BusinessError } from '@kit.BasicServicesKit';
import { Api } from '../common/Api';

const TAG: string = 'CycEntry';

export default class EntryAbility extends UIAbility {
  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    // 全局深色模式，与官网一致
    try {
      this.context.getApplicationContext().setColorMode(ConfigurationConstant.ColorMode.COLOR_MODE_DARK);
    } catch (e) {
      hilog.warn(0x0000, TAG, 'setColorMode failed');
    }
    AppStorage.setOrCreate('cyc_user', null);
    hilog.info(0x0000, TAG, 'onCreate');
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    // 先把本地登录态读出来，再加载界面，避免首屏闪一下未登录
    Api.init(this.context).then(() => {
      this.loadIndex(windowStage);
    }).catch(() => {
      this.loadIndex(windowStage);
    });
  }

  private loadIndex(windowStage: window.WindowStage): void {
    windowStage.loadContent('pages/Index', (err: BusinessError) => {
      if (err.code) {
        hilog.error(0x0000, TAG, 'loadContent failed: %{public}s', JSON.stringify(err));
        return;
      }
      this.setupWindow(windowStage);
    });
  }

  private setupWindow(windowStage: window.WindowStage): void {
    try {
      const win = windowStage.getMainWindowSync();
      win.setWindowLayoutFullScreen(true);
      // 窗口背景铺满整屏，配合透明系统栏，消除上下黑边
      win.setWindowBackgroundColor('#121212');
      win.setWindowSystemBarProperties({
        statusBarColor: '#00000000',
        navigationBarColor: '#00000000',
        statusBarContentColor: '#FFFFFF',
        navigationBarContentColor: '#FFFFFF'
      });
      win.setWindowKeepScreenOn(false);
      // 保证启动时是竖屏（播放页可能把窗口留在横屏）
      win.setPreferredOrientation(window.Orientation.PORTRAIT);
      // 计算安全区，供各页面做内边距（全屏下内容会顶到状态栏/导航条下面）
      let density = 3.5;
      try {
        density = display.getDefaultDisplaySync().densityPixels;
      } catch (e) {
        // ignore
      }
      try {
        const sys = win.getWindowAvoidArea(window.AvoidAreaType.TYPE_SYSTEM);
        const nav = win.getWindowAvoidArea(window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR);
        const topVp = sys.topRect.height / density;
        const bottomVp = Math.max(nav.bottomRect.height, sys.bottomRect.height) / density;
        AppStorage.setOrCreate('cyc_top_inset', topVp);
        AppStorage.setOrCreate('cyc_bottom_inset', bottomVp);
        hilog.info(0x0000, TAG, 'insets top=%{public}f bottom=%{public}f', topVp, bottomVp);
      } catch (e) {
        AppStorage.setOrCreate('cyc_top_inset', 38);
        AppStorage.setOrCreate('cyc_bottom_inset', 20);
      }
    } catch (e) {
      hilog.error(0x0000, TAG, 'setupWindow failed: %{public}s', JSON.stringify(e));
    }
  }

  onWindowStageDestroy(): void {
    hilog.info(0x0000, TAG, 'onWindowStageDestroy');
  }

  onForeground(): void {
  }

  onBackground(): void {
  }
}
