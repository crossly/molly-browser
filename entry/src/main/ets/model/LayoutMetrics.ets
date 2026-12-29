// HarmonyOS responsive breakpoint, real-time window geometry & unified viewport/toolbar insets model
import { isBottomToolbar, SIDE_DOCK_RATIO_MAX, SIDE_DOCK_RATIO_MIN, ToolbarPosition } from './BrowserTypes';

export type WidthBreakpoint = 'xs' | 'sm' | 'md' | 'lg';
export type ScreenFormFactor = 'cover_square' | 'compact_phone' | 'wide_phone' | 'phone_landscape' | 'fold_expanded' | 'fold_half' | 'tablet_wide';
export type SystemNavMode = 'gesture' | 'three_button' | 'none';

export interface WindowSafeInsets {
  sysTop: number;
  sysBottom: number;
  sysLeft: number;
  sysRight: number;
  indicatorBottom: number;
  cutoutTop: number;
  cutoutLeft: number;
  cutoutRight: number;
  safeTop: number;
  safeBottom: number;
  safeLeft: number;
  safeRight: number;
  navMode: SystemNavMode;
  isPortraitThreeButton: boolean;
  isMultiWindow: boolean;
}

export interface LayoutMetrics {
  widthVp: number; heightVp: number; widthBp: WidthBreakpoint; formFactor: ScreenFormFactor; isCompactHeight: boolean;
  toolbarHeight: number; toolbarBtnSize: number; floatingBarMaxWidth: number; floatingBarSideAnchor: boolean;
  ntpColumns: number; ntpMaxWidth: number; ntpTopSpacer: number; ntpIconSize: number; ntpLogoSize: number;
  tabGridColumns: number; tabCardHeight: number; settingsMaxWidth: number; uaCardWidthPct: string;
  sheetMaxWidth: number; overflowMenuWidth: number; horizontalPadding: number;
}

export interface BrowserViewportMetrics {
  effectiveToolbarPosition: ToolbarPosition;
  effectiveToolbarVisible: boolean;
  fixedToolbarHeight: number;
  floatingBottomPad: number;
  toolbarExpandBottom: boolean;
  shouldExpandWebTop: boolean;
  shouldExpandWebBottom: boolean;
  webSafeAreaEdges: Array<SafeAreaEdge>;
  webPadTop: number;
  webPadBottom: number;
  toolbarTopBelowSafe: number;
  toolbarBottomAboveSafe: number;
  menuTopMargin: number;
  menuBottomMargin: number;
  menuStartPad: number;
  menuEndPad: number;
  pullRefreshTopOffset: number;
  snackbarBottomMargin: number;
  showImmersiveTopScrim: boolean;
  sheetExpandBottom: boolean;
  sheetContentBottomPad: number;
  scrollListExpandBottom: boolean;
  scrollListBottomPad: number;
  tabDockBottomPad: number;
  tabGridBottomPad: number;
  toolbarLeftPad: number;
  toolbarRightPad: number;
  toolbarHideTranslateY: number;
  sideDockEdgeMargin: number;
  sideDockLeftMargin: number;
  sideDockRightMargin: number;
  sideDockSafeVerticalInset: number;
}

export interface SnackbarLayoutMetrics {
  alignContent: Alignment;
  mirrorActionLeft: boolean;
  widthVp: number;
  marginLeft: number;
  marginRight: number;
  bottomMargin: number;
  padLeft: number;
  padRight: number;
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
const EDGES_NONE: Array<SafeAreaEdge> = [];
const EDGES_TOP: Array<SafeAreaEdge> = [SafeAreaEdge.TOP];
const EDGES_BOTTOM: Array<SafeAreaEdge> = [SafeAreaEdge.BOTTOM];
const EDGES_TOP_BOTTOM: Array<SafeAreaEdge> = [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM];
const GRID_COL_TEMPLATES: Array<string> = [
  '1fr', '1fr 1fr', '1fr 1fr 1fr', '1fr 1fr 1fr 1fr', '1fr 1fr 1fr 1fr 1fr', '1fr 1fr 1fr 1fr 1fr 1fr'
];

export function createDefaultWindowSafeInsets(): WindowSafeInsets {
  return {
    sysTop: 0, sysBottom: 0, sysLeft: 0, sysRight: 0,
    indicatorBottom: 0, cutoutTop: 0, cutoutLeft: 0, cutoutRight: 0,
    safeTop: 0, safeBottom: 0, safeLeft: 0, safeRight: 0,
    navMode: 'none', isPortraitThreeButton: false, isMultiWindow: false
  };
}

export function buildWindowSafeInsets(
  sysTop: number, sysBottom: number, sysLeft: number, sysRight: number,
  indicatorBottom: number, cutoutTop: number, cutoutLeft: number, cutoutRight: number,
  isMultiWindow: boolean
): WindowSafeInsets {
  const sTop = Math.max(0, Math.round(sysTop));
  const sBot = Math.max(0, Math.round(sysBottom));
  const sLeft = Math.max(0, Math.round(sysLeft));
  const sRight = Math.max(0, Math.round(sysRight));
  const indBot = Math.max(0, Math.round(indicatorBottom));
  const cTop = Math.max(0, Math.round(cutoutTop));
  const cLeft = Math.max(0, Math.round(cutoutLeft));
  const cRight = Math.max(0, Math.round(cutoutRight));
  const isThreeBtn = sBot > 0 || sLeft > 0 || sRight > 0;
  const navMode: SystemNavMode = isThreeBtn ? 'three_button' : (indBot > 0 ? 'gesture' : 'none');
  return {
    sysTop: sTop, sysBottom: sBot, sysLeft: sLeft, sysRight: sRight,
    indicatorBottom: sBot > 0 ? 0 : indBot,
    cutoutTop: cTop, cutoutLeft: cLeft, cutoutRight: cRight,
    safeTop: Math.max(sTop, cTop),
    safeBottom: Math.max(sBot, indBot),
    // ArkUI natively indents TYPE_SYSTEM left/right (landscape side 3-button nav);
    // only compensate for extra TYPE_CUTOUT overhang beyond native system insets.
    safeLeft: Math.max(0, cLeft - sLeft),
    safeRight: Math.max(0, cRight - sRight),
    navMode,
    isPortraitThreeButton: sBot > 0,
    isMultiWindow
  };
}

export function windowSafeInsetsEqual(a: WindowSafeInsets, b: WindowSafeInsets): boolean {
  return a.sysTop === b.sysTop && a.sysBottom === b.sysBottom && a.sysLeft === b.sysLeft && a.sysRight === b.sysRight &&
    a.indicatorBottom === b.indicatorBottom && a.cutoutTop === b.cutoutTop && a.cutoutLeft === b.cutoutLeft &&
    a.cutoutRight === b.cutoutRight && a.isMultiWindow === b.isMultiWindow;
}

export function resolveWidthBreakpoint(wVp: number): WidthBreakpoint {
  return wVp < 320 ? 'xs' : (wVp < 600 ? 'sm' : (wVp < 840 ? 'md' : 'lg'));
}

export function classifyFormFactor(wVp: number, hVp: number, isHalfFolded: boolean): ScreenFormFactor {
  if (wVp <= 0 || hVp <= 0) { return 'compact_phone'; }
  const ratio = hVp / wVp;
  if (wVp < 520 && hVp <= 480 && ratio >= 0.72 && ratio <= 1.40) { return 'cover_square'; }
  if (wVp >= 480 && hVp < 500 && ratio < 0.95) { return 'phone_landscape'; }
  if (wVp >= 840) { return 'tablet_wide'; }
  if (isHalfFolded && wVp >= 600) { return 'fold_half'; }
  if (wVp >= 600) { return 'fold_expanded'; }
  return ratio <= 1.86 ? 'wide_phone' : 'compact_phone';
}

export function resolveLayoutMetrics(wVp: number, hVp: number, formFactor: ScreenFormFactor): LayoutMetrics {
  const safeW = wVp > 0 ? wVp : 380;
  const safeH = hVp > 0 ? hVp : 800;
  const s = FORM_FACTOR_SPECS[formFactor] ?? FORM_FACTOR_SPECS['compact_phone'];
  return {
    widthVp: safeW, heightVp: safeH, widthBp: resolveWidthBreakpoint(safeW), formFactor, isCompactHeight: s.compactH || safeH < 480,
    toolbarHeight: s.tbH, toolbarBtnSize: s.tbBtn, floatingBarMaxWidth: s.floatW, floatingBarSideAnchor: s.sideAnchor,
    ntpColumns: s.ntpCols, ntpMaxWidth: s.ntpW, ntpTopSpacer: s.ntpTop, ntpIconSize: s.ntpIcon, ntpLogoSize: s.ntpLogo,
    tabGridColumns: s.tabCols, tabCardHeight: s.tabH, settingsMaxWidth: s.setW, uaCardWidthPct: s.uaPct,
    sheetMaxWidth: s.sheetW, overflowMenuWidth: s.menuW, horizontalPadding: s.hPad
  };
}

export function layoutMetricsEqual(a: LayoutMetrics, b: LayoutMetrics): boolean {
  return a.formFactor === b.formFactor && a.widthBp === b.widthBp && a.isCompactHeight === b.isCompactHeight &&
    Math.round(a.widthVp) === Math.round(b.widthVp) && Math.round(a.heightVp) === Math.round(b.heightVp);
}

export function createDefaultLayoutMetrics(): LayoutMetrics { return resolveLayoutMetrics(380, 800, 'compact_phone'); }

// Pure window-geometry immersion rule: wide phones / square covers / landscape phones stay top-immersive;
// tall candybar phones, folded narrow outer screens, expanded foldables/tablets (with top multi-window handle),
// and split/floating windows avoid the top status/window bar cleanly.
export function isSideFloatingSupported(formFactor: ScreenFormFactor): boolean {
  return formFactor === 'wide_phone' || formFactor === 'fold_expanded' || formFactor === 'fold_half' || formFactor === 'tablet_wide';
}

// Unified Safari-style status-bar color fusion rule (1A):
// Web content never invades the system status bar during normal browsing (ensuring top web controls are always
// 100% clickable across compact, wide, foldable, and tablet screens); instead the status bar background seamlessly
// fuses with the active page's live top color while only fullscreen video expands into the status bar.
export function shouldImmersiveTopForFormFactor(_formFactor: ScreenFormFactor, _isMultiWindow: boolean): boolean {
  return false;
}

export function resolveBrowserViewportMetrics(
  layout: LayoutMetrics,
  insets: WindowSafeInsets,
  toolbarPosition: ToolbarPosition,
  autoHideToolbar: boolean,
  isToolbarVisible: boolean,
  activeIsNewTab: boolean,
  isFullScreenVideo: boolean,
  showFindBar: boolean,
  sideFloatingToolbar: boolean = false,
  isElementPickerActive: boolean = false
): BrowserViewportMetrics {
  const effectiveToolbarPosition: ToolbarPosition =
    ((sideFloatingToolbar || toolbarPosition === ToolbarPosition.SIDE_FLOATING) && isSideFloatingSupported(layout.formFactor))
      ? ToolbarPosition.SIDE_FLOATING
      : (toolbarPosition === ToolbarPosition.SIDE_FLOATING ? ToolbarPosition.BOTTOM : toolbarPosition);
  const isSideDock = effectiveToolbarPosition === ToolbarPosition.SIDE_FLOATING;
  const effectiveToolbarVisible = !isFullScreenVideo && !showFindBar && !isElementPickerActive && (isToolbarVisible || activeIsNewTab || !autoHideToolbar);
  const fixedToolbarHeight = Math.max(46, layout.toolbarHeight - 4);
  const floatingCapHeight = layout.toolbarHeight + 6;
  const floatingBottomPad = insets.navMode === 'gesture' ? 4 : 8;
  const toolbarExpandBottom = effectiveToolbarPosition === ToolbarPosition.BOTTOM_FIXED && !insets.isPortraitThreeButton;

  const shouldExpandWebTop = isFullScreenVideo;

  let shouldExpandWebBottom = false;
  if (isFullScreenVideo) {
    shouldExpandWebBottom = true;
  } else if (insets.isPortraitThreeButton) {
    shouldExpandWebBottom = false;
  } else if (effectiveToolbarPosition === ToolbarPosition.BOTTOM_FIXED) {
    shouldExpandWebBottom = !effectiveToolbarVisible;
  } else {
    shouldExpandWebBottom = true;
  }

  const webSafeAreaEdges: Array<SafeAreaEdge> = shouldExpandWebTop
    ? (shouldExpandWebBottom ? EDGES_TOP_BOTTOM : EDGES_TOP)
    : (shouldExpandWebBottom ? EDGES_BOTTOM : EDGES_NONE);

  // FindInPageBar is a true floating glass pill overlaid on top of the webpage — never shrink/push the web viewport
  const findBarClearance = 58;
  const webPadTop = (!isFullScreenVideo && effectiveToolbarPosition === ToolbarPosition.TOP && effectiveToolbarVisible)
    ? layout.toolbarHeight
    : 0;

  const webPadBottom = (!isFullScreenVideo && !activeIsNewTab && effectiveToolbarPosition === ToolbarPosition.BOTTOM_FIXED && effectiveToolbarVisible)
    ? fixedToolbarHeight : 0;

  const toolbarTopBelowSafe = isFullScreenVideo ? 0 : (effectiveToolbarPosition === ToolbarPosition.TOP
    ? (showFindBar ? findBarClearance : (effectiveToolbarVisible ? layout.toolbarHeight : 0))
    : 0);

  let toolbarBottomAboveSafe = 0;
  if (!isFullScreenVideo && isBottomToolbar(effectiveToolbarPosition)) {
    if (showFindBar) {
      toolbarBottomAboveSafe = findBarClearance;
    } else if (effectiveToolbarVisible) {
      toolbarBottomAboveSafe = effectiveToolbarPosition === ToolbarPosition.BOTTOM_FIXED
        ? fixedToolbarHeight
        : (floatingCapHeight + floatingBottomPad);
    }
  } else if (!isFullScreenVideo && isSideDock && showFindBar) {
    toolbarBottomAboveSafe = findBarClearance;
  }

  let toolbarHideTranslateY = 0;
  if (effectiveToolbarPosition === ToolbarPosition.TOP) {
    toolbarHideTranslateY = -(insets.safeTop + layout.toolbarHeight + 8);
  } else if (effectiveToolbarPosition === ToolbarPosition.BOTTOM_FIXED) {
    toolbarHideTranslateY = fixedToolbarHeight + insets.safeBottom + 12;
  } else if (isSideDock) {
    toolbarHideTranslateY = 0;
  } else {
    toolbarHideTranslateY = floatingCapHeight + insets.safeBottom + 16;
  }

  const sheetExpandBottom = !insets.isPortraitThreeButton;
  const listTailPad = 20;
  const sideDockEdgeMargin = 14;
  const sideDockLeftMargin = sideDockEdgeMargin + insets.safeLeft;
  const sideDockRightMargin = sideDockEdgeMargin + insets.safeRight;
  const sideDockSafeVerticalInset = insets.safeTop + insets.safeBottom;

  return {
    effectiveToolbarPosition,
    effectiveToolbarVisible,
    fixedToolbarHeight,
    floatingBottomPad,
    toolbarExpandBottom,
    shouldExpandWebTop,
    shouldExpandWebBottom,
    webSafeAreaEdges,
    webPadTop,
    webPadBottom,
    toolbarTopBelowSafe,
    toolbarBottomAboveSafe,
    menuTopMargin: effectiveToolbarPosition === ToolbarPosition.TOP ? toolbarTopBelowSafe + 8 : 0,
    menuBottomMargin: isBottomToolbar(effectiveToolbarPosition) ? toolbarBottomAboveSafe + 10 : (isSideDock ? 16 : 0),
    menuStartPad: Math.max(10, insets.safeLeft + 6),
    menuEndPad: Math.max(10, insets.safeRight + 6),
    pullRefreshTopOffset: toolbarTopBelowSafe + 10,
    snackbarBottomMargin: toolbarBottomAboveSafe + 14,
    showImmersiveTopScrim: shouldExpandWebTop && !isFullScreenVideo && !activeIsNewTab && insets.safeTop > 0,
    sheetExpandBottom,
    sheetContentBottomPad: listTailPad,
    scrollListExpandBottom: !insets.isPortraitThreeButton,
    scrollListBottomPad: listTailPad,
    tabDockBottomPad: insets.isPortraitThreeButton ? 12 : 10,
    tabGridBottomPad: 84,
    toolbarLeftPad: Math.max(effectiveToolbarPosition === ToolbarPosition.BOTTOM ? 10 : 8, insets.safeLeft),
    toolbarRightPad: Math.max(effectiveToolbarPosition === ToolbarPosition.BOTTOM ? 10 : 8, insets.safeRight),
    toolbarHideTranslateY,
    sideDockEdgeMargin,
    sideDockLeftMargin,
    sideDockRightMargin,
    sideDockSafeVerticalInset
  };
}

export function resolveSnackbarLayout(
  layout: LayoutMetrics,
  insets: WindowSafeInsets,
  viewport: BrowserViewportMetrics,
  smartAdaptiveLayout: boolean,
  lockedHand: 'left' | 'right',
  sideDockRatioY: number,
  bottomMargin: number,
  hasBlockingOverlay: boolean,
  sideDockVisible: boolean,
  sideDockHeightVp: number = 212
): SnackbarLayoutMetrics {
  const mirrorActionLeft = smartAdaptiveLayout && lockedHand === 'left';
  const isSideDock = viewport.effectiveToolbarPosition === ToolbarPosition.SIDE_FLOATING;

  let anchor: 'left' | 'right' | 'center' = 'center';
  if (isSideDock && !hasBlockingOverlay) {
    anchor = mirrorActionLeft ? 'left' : 'right';
  } else if (layout.floatingBarSideAnchor && smartAdaptiveLayout) {
    anchor = mirrorActionLeft ? 'left' : 'right';
  }

  let marginLeft = insets.safeLeft;
  let marginRight = insets.safeRight;

  if (anchor !== 'center') {
    marginLeft = viewport.sideDockLeftMargin;
    marginRight = viewport.sideDockRightMargin;
  }

  // In SIDE_FLOATING mode, avoid overlapping the vertical side dock when it sits near the bottom snackbar band
  if (isSideDock && sideDockVisible && !hasBlockingOverlay) {
    const availH = Math.max(240, layout.heightVp - viewport.sideDockSafeVerticalInset);
    const dockH = Math.max(126, sideDockHeightVp);
    const dockBoxH = dockH + 6;
    const minY = 16;
    const maxY = Math.max(minY, availH - 24 - dockBoxH);
    const clampedRatio = Math.max(SIDE_DOCK_RATIO_MIN, Math.min(SIDE_DOCK_RATIO_MAX, sideDockRatioY));
    const dockTopY = Math.max(minY, Math.min(maxY, Math.round(minY + (maxY - minY) * clampedRatio)));
    const dockBottomFromSafeBottom = availH - (dockTopY + dockH);
    const snackbarTopClearance = bottomMargin + 48 + 10;
    if (dockBottomFromSafeBottom < snackbarTopClearance) {
      const sideDockClearance = 56; // 46vp dock width + 10vp breathing gap
      if (mirrorActionLeft) {
        marginLeft = viewport.sideDockLeftMargin + sideDockClearance;
      } else {
        marginRight = viewport.sideDockRightMargin + sideDockClearance;
      }
    }
  }

  const effectiveLeftGutter = anchor === 'center' ? Math.max(12, insets.safeLeft) : marginLeft;
  const effectiveRightGutter = anchor === 'center' ? Math.max(12, insets.safeRight) : marginRight;
  const availW = Math.max(200, Math.round(layout.widthVp - effectiveLeftGutter - effectiveRightGutter));
  const widthVp = Math.min(Math.round(layout.widthVp * 0.92), layout.sheetMaxWidth, 440, availW);

  return {
    alignContent: anchor === 'left' ? Alignment.BottomStart : (anchor === 'right' ? Alignment.BottomEnd : Alignment.Bottom),
    mirrorActionLeft,
    widthVp,
    marginLeft,
    marginRight,
    bottomMargin,
    padLeft: mirrorActionLeft ? 10 : 16,
    padRight: mirrorActionLeft ? 16 : 10
  };
}

export function buildGridColumnsTemplate(cols: number): string {
  return GRID_COL_TEMPLATES[Math.max(1, Math.min(6, Math.round(cols))) - 1];
}
