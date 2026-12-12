import { router } from '@kit.ArkUI';

/**
 * 全局播放器入口：所有打开视频的地方统一走这里，
 * 通过路由跳转到详情页 PlayerPage。
 */
export class PlayerLauncher {
  static open(videoId: number, sectionId: number = 0, startAt: number = 0): void {
    if (videoId <= 0) {
      return;
    }
    router.pushUrl({
      url: 'pages/PlayerPage',
      params: {
        videoId: videoId,
        sectionId: sectionId,
        startAt: startAt
      }
    });
  }
}
