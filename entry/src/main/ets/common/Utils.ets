/** 小工具：时间、播放量、剧集标题解析 */
export class Utils {
  /** 秒 -> 12:34 / 1:02:03 */
  static clock(seconds: number): string {
    let s = Math.max(0, Math.floor(seconds));
    const h = Math.floor(s / 3600);
    s = s % 3600;
    const m = Math.floor(s / 60);
    const sec = s % 60;
    const mm = m < 10 ? '0' + m.toString() : m.toString();
    const ss = sec < 10 ? '0' + sec.toString() : sec.toString();
    if (h > 0) {
      return h.toString() + ':' + mm + ':' + ss;
    }
    return mm + ':' + ss;
  }

  /** 2864301 -> 286.4万 */
  static hits(n: number): string {
    if (n >= 100000000) {
      return (n / 100000000).toFixed(1) + '亿';
    }
    if (n >= 10000) {
      return (n / 10000).toFixed(1) + '万';
    }
    return n.toString();
  }

  static weekdayName(w: number): string {
    const names: string[] = ['周一', '周二', '周三', '周四', '周五', '周六', '周日'];
    if (w >= 1 && w <= 7) {
      return names[w - 1];
    }
    return '其他';
  }

  /** 今天星期几（1-7） */
  static todayWeekday(): number {
    const d = new Date().getDay();
    return d === 0 ? 7 : d;
  }

  /** 从 remarks 里解析"10|周五23:05后"之类，取集数 */
  static remarksTotal(remarks: string, fallback: number): string {
    if (remarks && remarks.length > 0) {
      const seg = remarks.split('|');
      if (seg.length > 0 && seg[0].length > 0) {
        return seg[0];
      }
    }
    return fallback > 0 ? fallback.toString() : '';
  }

  /** 生成 3:4 封面占位色，避免灰块跳动 */
  static coverBg(id: number): string {
    const colors: string[] = ['#1E1B24', '#1B2028', '#221B20', '#1B2220', '#211E1A'];
    return colors[Math.abs(id) % colors.length];
  }
}
