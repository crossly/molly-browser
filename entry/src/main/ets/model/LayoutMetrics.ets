// HarmonyOS responsive breakpoint & form-factor layout adapter calibrated against DevEco Studio profiles

export type WidthBreakpoint = 'xs' | 'sm' | 'md' | 'lg';
export type ScreenFormFactor = 'cover_square' | 'compact_phone' | 'wide_phone' | 'phone_landscape' | 'fold_expanded' | 'fold_half' | 'tablet_wide';

export interface LayoutMetrics {
  widthVp: number; heightVp: number; widthBp: WidthBreakpoint; formFactor: ScreenFormFactor; isCompactHeight: boolean;
  toolbarHeight: number; toolbarBtnSize: number; floatingBarMaxWidth: number; floatingBarSideAnchor: boolean;
  ntpColumns: number; ntpMaxWidth: number; ntpTopSpacer: number; ntpIconSize: number; ntpLogoSize: number;
  tabGridColumns: number; tabCardHeight: number; settingsMaxWidth: number; uaCardWidthPct: string;
  sheetMaxWidth: number; overflowMenuWidth: number; horizontalPadding: number;
}

interface FormFactorSpec {
  compactH: boolean; tbH: number; tbBtn: number; floatW: number; sideAnchor: boolean;
  ntpCols: number; ntpW: number; ntpTop: number; ntpIcon: number; ntpLogo: number;
  tabCols: number; tabH: number; setW: number; uaPct: string; sheetW: number; menuW: number; hPad: number;
}

const FOLD_SPEC: FormFactorSpec = { compactH: false, tbH: 52, tbBtn: 36, floatW: 540, sideAnchor: true, ntpCols: 5, ntpW: 660, ntpTop: 30, ntpIcon: 52, ntpLogo: 50, tabCols: 3, tabH: 228, setW: 720, uaPct: '32%', sheetW: 460, menuW: 300, hPad: 20 };
const FORM_FACTOR_SPECS: Record<ScreenFormFactor, FormFactorSpec> = {
  'cover_square': { compactH: true, tbH: 46, tbBtn: 32, floatW: 320, sideAnchor: false, ntpCols: 3, ntpW: 320, ntpTop: 8, ntpIcon: 40, ntpLogo: 36, tabCols: 1, tabH: 150, setW: 340, uaPct: '100%', sheetW: 306, menuW: 252, hPad: 10 },
  'phone_landscape': { compactH: true, tbH: 46, tbBtn: 34, floatW: 520, sideAnchor: true, ntpCols: 6, ntpW: 680, ntpTop: 10, ntpIcon: 42, ntpLogo: 38, tabCols: 3, tabH: 162, setW: 680, uaPct: '32%', sheetW: 440, menuW: 288, hPad: 18 },
  'tablet_wide': { compactH: false, tbH: 54, tbBtn: 38, floatW: 660, sideAnchor: true, ntpCols: 5, ntpW: 760, ntpTop: 36, ntpIcon: 54, ntpLogo: 54, tabCols: 4, tabH: 240, setW: 820, uaPct: '32%', sheetW: 520, menuW: 312, hPad: 24 },
  'fold_expanded': FOLD_SPEC,
  'fold_half': FOLD_SPEC,
  'wide_phone': { compactH: false, tbH: 52, tbBtn: 36, floatW: 720, sideAnchor: false, ntpCols: 4, ntpW: 560, ntpTop: 32, ntpIcon: 50, ntpLogo: 50, tabCols: 2, tabH: 220, setW: 640, uaPct: '48.6%', sheetW: 410, menuW: 286, hPad: 16 },
  'compact_phone': { compactH: false, tbH: 52, tbBtn: 36, floatW: 720, sideAnchor: false, ntpCols: 4, ntpW: 540, ntpTop: 28, ntpIcon: 46, ntpLogo: 46, tabCols: 2, tabH: 210, setW: 600, uaPct: '48.6%', sheetW: 380, menuW: 274, hPad: 14 }
};

export function resolveWidthBreakpoint(wVp: number): WidthBreakpoint {
  return wVp < 320 ? 'xs' : (wVp < 600 ? 'sm' : (wVp < 840 ? 'md' : 'lg'));
}

export function classifyFormFactor(wVp: number, hVp: number, isHalfFolded: boolean): ScreenFormFactor {
  if (isHalfFolded) { return 'fold_half'; }
  if (wVp <= 0 || hVp <= 0) { return 'wide_phone'; }
  const ratio = hVp / wVp;
  if (wVp <= 370 && hVp <= 460 && ratio >= 0.75 && ratio <= 1.35) { return 'cover_square'; }
  if (wVp >= 520 && hVp < 500 && ratio < 0.8) { return 'phone_landscape'; }
  if (wVp >= 840) { return 'tablet_wide'; }
  if (wVp >= 600) { return 'fold_expanded'; }
  return (wVp >= 405 || ratio <= 1.88) ? 'wide_phone' : 'compact_phone';
}

export function resolveLayoutMetrics(wVp: number, hVp: number, formFactor: ScreenFormFactor): LayoutMetrics {
  const safeW = wVp > 0 ? wVp : 440;
  const safeH = hVp > 0 ? hVp : 744;
  const s = FORM_FACTOR_SPECS[formFactor] ?? FORM_FACTOR_SPECS['compact_phone'];
  return {
    widthVp: safeW, heightVp: safeH, widthBp: resolveWidthBreakpoint(safeW), formFactor, isCompactHeight: s.compactH,
    toolbarHeight: s.tbH, toolbarBtnSize: s.tbBtn, floatingBarMaxWidth: s.floatW, floatingBarSideAnchor: s.sideAnchor,
    ntpColumns: s.ntpCols, ntpMaxWidth: s.ntpW, ntpTopSpacer: s.ntpTop, ntpIconSize: s.ntpIcon, ntpLogoSize: s.ntpLogo,
    tabGridColumns: s.tabCols, tabCardHeight: s.tabH, settingsMaxWidth: s.setW, uaCardWidthPct: s.uaPct,
    sheetMaxWidth: s.sheetW, overflowMenuWidth: s.menuW, horizontalPadding: s.hPad
  };
}

export function layoutMetricsEqual(a: LayoutMetrics, b: LayoutMetrics): boolean {
  return a.formFactor === b.formFactor && a.widthBp === b.widthBp &&
    Math.round(a.widthVp) === Math.round(b.widthVp) && Math.round(a.heightVp) === Math.round(b.heightVp);
}

export function createDefaultLayoutMetrics(): LayoutMetrics { return resolveLayoutMetrics(440, 744, 'wide_phone'); }

export function shouldAvoidTopStatusBarForWeb(formFactor: ScreenFormFactor, isFoldableDevice: boolean): boolean {
  return !isFoldableDevice && formFactor === 'compact_phone';
}

export function buildGridColumnsTemplate(cols: number): string {
  const n = Math.max(1, Math.min(6, Math.round(cols)));
  const parts: string[] = [];
  for (let i = 0; i < n; i++) { parts.push('1fr'); }
  return parts.join(' ');
}
