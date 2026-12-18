// HarmonyOS responsive breakpoint & form-factor layout adapter calibrated against
// DevEco Studio official device profiles (emulator.json API 12-26.0.1 & Previewer configs):
// - Pura X Cover Square: 980x980 @ 480dpi  -> 327x327 vp (1.00)
// - Compact Phone / Cover: 1260x2720@520 / 1316x2832@560 / 1080x2504@500 -> 346-388x776-837 vp (2.15-2.32)
// - Wide Phone / Pura X Inner: 1320x2232@480 (16:9.5) / 1320x2120@480 (16:10) -> 440x707-744 vp (1.61-1.69)
// - Foldable Expanded / Tri-fold Dual: 2224x2496@500 / 2048x2232@460 -> 712x776-799 vp (1.09-1.12)
// - Tri-fold Full / Tablet Landscape: 3184x2232@460 / 2560x1600@360 / 1024x640 -> 1024-1138x640-776 vp (0.625-0.70)

export type WidthBreakpoint = 'xs' | 'sm' | 'md' | 'lg';
export type HeightBreakpoint = 'sm' | 'md' | 'lg';

export type ScreenFormFactor =
  | 'cover_square'
  | 'compact_phone'
  | 'wide_phone'
  | 'phone_landscape'
  | 'fold_expanded'
  | 'fold_half'
  | 'tablet_wide';

export interface LayoutMetrics {
  widthVp: number;
  heightVp: number;
  aspectRatio: number;
  widthBp: WidthBreakpoint;
  heightBp: HeightBreakpoint;
  formFactor: ScreenFormFactor;
  isWideCanvas: boolean;
  isCompactHeight: boolean;
  toolbarHeight: number;
  toolbarBtnSize: number;
  floatingBarMaxWidth: number;
  floatingBarSideAnchor: boolean;
  ntpColumns: number;
  ntpMaxWidth: number;
  ntpTopSpacer: number;
  ntpIconSize: number;
  ntpLogoSize: number;
  tabGridColumns: number;
  tabCardHeight: number;
  settingsMaxWidth: number;
  uaCardWidthPct: string;
  sheetMaxWidth: number;
  overflowMenuWidth: number;
  horizontalPadding: number;
}

export function resolveWidthBreakpoint(wVp: number): WidthBreakpoint {
  if (wVp < 320) { return 'xs'; }
  if (wVp < 600) { return 'sm'; }
  if (wVp < 840) { return 'md'; }
  return 'lg';
}

export function resolveHeightBreakpoint(wVp: number, hVp: number): HeightBreakpoint {
  if (wVp <= 0 || hVp <= 0) { return 'lg'; }
  const ratio = hVp / wVp;
  if (ratio < 0.8) { return 'sm'; }
  if (ratio <= 1.2) { return 'md'; }
  return 'lg';
}

export function classifyFormFactor(wVp: number, hVp: number, isHalfFolded: boolean): ScreenFormFactor {
  if (isHalfFolded) { return 'fold_half'; }
  if (wVp <= 0 || hVp <= 0) { return 'wide_phone'; }
  const ratio = hVp / wVp;

  // Pura X 3.5" square cover screen (327x327 vp) or mini external screens
  if (wVp <= 370 && hVp <= 460 && ratio >= 0.75 && ratio <= 1.35) {
    return 'cover_square';
  }
  // Phone in landscape orientation (e.g. 809x376 vp or 744x440 vp)
  if (wVp >= 520 && hVp < 500 && ratio < 0.8) {
    return 'phone_landscape';
  }
  // HarmonyOS lg breakpoint (>= 840 vp): Mate XT tri-fold full (1107x776) & MatePad Tablet (1024-1138 vp)
  if (wVp >= 840) {
    return 'tablet_wide';
  }
  // HarmonyOS md breakpoint (600..839 vp): Mate X expanded (712x799), Mate XT dual (712x776), Tablet portrait (711x1138)
  if (wVp >= 600) {
    return 'fold_expanded';
  }
  // Wide straight-screen (16:9.5 ACO-AL00 440x744) & WideFold inner (16:10 Pura X 440x707)
  if (wVp >= 405 || ratio <= 1.88) {
    return 'wide_phone';
  }
  // Standard / compact straight phones & narrow cover screens (346..395 vp, H/W 1.95..2.35)
  return 'compact_phone';
}

export function resolveLayoutMetrics(wVp: number, hVp: number, formFactor: ScreenFormFactor): LayoutMetrics {
  const safeW = wVp > 0 ? wVp : 440;
  const safeH = hVp > 0 ? hVp : 744;
  const widthBp = resolveWidthBreakpoint(safeW);
  const heightBp = resolveHeightBreakpoint(safeW, safeH);
  const ratio = Math.round((safeH / safeW) * 100) / 100;

  if (formFactor === 'cover_square') {
    return {
      widthVp: safeW, heightVp: safeH, aspectRatio: ratio, widthBp, heightBp, formFactor,
      isWideCanvas: false, isCompactHeight: true,
      toolbarHeight: 46, toolbarBtnSize: 30, floatingBarMaxWidth: 320, floatingBarSideAnchor: false,
      ntpColumns: 3, ntpMaxWidth: 320, ntpTopSpacer: 8, ntpIconSize: 40, ntpLogoSize: 36,
      tabGridColumns: 1, tabCardHeight: 132, settingsMaxWidth: 340, uaCardWidthPct: '100%',
      sheetMaxWidth: 306, overflowMenuWidth: 252, horizontalPadding: 10
    };
  }
  if (formFactor === 'phone_landscape') {
    return {
      widthVp: safeW, heightVp: safeH, aspectRatio: ratio, widthBp, heightBp, formFactor,
      isWideCanvas: true, isCompactHeight: true,
      toolbarHeight: 46, toolbarBtnSize: 32, floatingBarMaxWidth: 520, floatingBarSideAnchor: true,
      ntpColumns: 6, ntpMaxWidth: 680, ntpTopSpacer: 10, ntpIconSize: 42, ntpLogoSize: 38,
      tabGridColumns: 3, tabCardHeight: 146, settingsMaxWidth: 680, uaCardWidthPct: '32%',
      sheetMaxWidth: 440, overflowMenuWidth: 288, horizontalPadding: 18
    };
  }
  if (formFactor === 'tablet_wide') {
    return {
      widthVp: safeW, heightVp: safeH, aspectRatio: ratio, widthBp, heightBp, formFactor,
      isWideCanvas: true, isCompactHeight: false,
      toolbarHeight: 54, toolbarBtnSize: 36, floatingBarMaxWidth: 660, floatingBarSideAnchor: true,
      ntpColumns: 5, ntpMaxWidth: 760, ntpTopSpacer: 36, ntpIconSize: 54, ntpLogoSize: 54,
      tabGridColumns: 4, tabCardHeight: 204, settingsMaxWidth: 820, uaCardWidthPct: '32%',
      sheetMaxWidth: 520, overflowMenuWidth: 312, horizontalPadding: 24
    };
  }
  if (formFactor === 'fold_expanded' || formFactor === 'fold_half') {
    return {
      widthVp: safeW, heightVp: safeH, aspectRatio: ratio, widthBp, heightBp, formFactor,
      isWideCanvas: true, isCompactHeight: false,
      toolbarHeight: 52, toolbarBtnSize: 34, floatingBarMaxWidth: 540, floatingBarSideAnchor: true,
      ntpColumns: 5, ntpMaxWidth: 660, ntpTopSpacer: 30, ntpIconSize: 52, ntpLogoSize: 50,
      tabGridColumns: 3, tabCardHeight: 194, settingsMaxWidth: 720, uaCardWidthPct: '32%',
      sheetMaxWidth: 460, overflowMenuWidth: 300, horizontalPadding: 20
    };
  }
  if (formFactor === 'wide_phone') {
    return {
      widthVp: safeW, heightVp: safeH, aspectRatio: ratio, widthBp, heightBp, formFactor,
      isWideCanvas: false, isCompactHeight: false,
      toolbarHeight: 52, toolbarBtnSize: 34, floatingBarMaxWidth: 720, floatingBarSideAnchor: false,
      ntpColumns: 4, ntpMaxWidth: 560, ntpTopSpacer: 32, ntpIconSize: 50, ntpLogoSize: 50,
      tabGridColumns: 2, tabCardHeight: 188, settingsMaxWidth: 640, uaCardWidthPct: '48.6%',
      sheetMaxWidth: 410, overflowMenuWidth: 286, horizontalPadding: 16
    };
  }
  // compact_phone
  return {
    widthVp: safeW, heightVp: safeH, aspectRatio: ratio, widthBp, heightBp, formFactor,
    isWideCanvas: false, isCompactHeight: false,
    toolbarHeight: 52, toolbarBtnSize: 34, floatingBarMaxWidth: 720, floatingBarSideAnchor: false,
    ntpColumns: 4, ntpMaxWidth: 540, ntpTopSpacer: 28, ntpIconSize: 46, ntpLogoSize: 46,
    tabGridColumns: 2, tabCardHeight: 182, settingsMaxWidth: 600, uaCardWidthPct: '48.6%',
    sheetMaxWidth: 380, overflowMenuWidth: 274, horizontalPadding: 14
  };
}

export function createDefaultLayoutMetrics(): LayoutMetrics {
  return resolveLayoutMetrics(440, 744, 'wide_phone');
}

export function buildGridColumnsTemplate(cols: number): string {
  const n = Math.max(1, Math.min(6, Math.round(cols)));
  const parts: string[] = [];
  for (let i = 0; i < n; i++) { parts.push('1fr'); }
  return parts.join(' ');
}
