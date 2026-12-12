/** 全局视觉规范：对齐 Android 原版（暗色 + 珊瑚红强调色） */
export class Theme {
  static readonly bg: string = '#121212';
  static readonly bgAlt: string = '#1B1B1B';
  static readonly card: string = '#1E1E1E';
  static readonly input: string = '#292929';
  static readonly cardHi: string = '#2A2A2A';
  static readonly line: string = '#2A2A2A';
  static readonly text: string = '#F2F2F2';
  static readonly sub: string = '#9B9B9F';
  static readonly sub2: string = '#6E6E73';
  static readonly accent: string = '#EC5C64';
  static readonly accent2: string = '#F58389';
  static readonly accentBg: string = '#33EC5C64';
  static readonly gold: string = '#FFC94D';
  static readonly danger: string = '#EC5C64';

  static readonly radius: number = 10;
  static readonly radiusL: number = 16;
  static readonly pagePadding: number = 14;

  static scoreColor(score: number): string {
    if (score >= 8) {
      return '#FF7A45';
    }
    if (score >= 7) {
      return Theme.gold;
    }
    return Theme.sub;
  }
}
