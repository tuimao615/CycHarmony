import router from '@ohos.router';
import { PlayerView } from '../components/PlayerView';

interface PlayerParams {
  videoId: number;
  sectionId?: number;
  startAt?: number;
}

@Entry
@Component
struct PlayerPage {
  @State videoId: number = 0;
  @State sectionId: number = 0;
  @State startAt: number = 0;

  aboutToAppear(): void {
    const p = router.getParams() as PlayerParams;
    this.videoId = p.videoId;
    this.sectionId = p.sectionId ?? 0;
    this.startAt = p.startAt ?? 0;
  }

  build() {
    Stack() {
      PlayerView({
        videoId: this.videoId,
        startSectionId: this.sectionId,
        startAtProp: this.startAt,
        onClose: () => {
          router.back();
        }
      })
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#000000')
  }
}
