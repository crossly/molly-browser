import { deviceInfo } from '@kit.BasicServicesKit';
import { SIDE_DOCK_RATIO_MAX, SIDE_DOCK_RATIO_MIN, ToolbarPosition } from '../model/BrowserTypes';
import {
  ChromeViewportMetrics, createDefaultLayoutMetrics, createDefaultWindowSafeInsets,
  LayoutMetrics, resolveChromeViewportMetrics, WindowSafeInsets
} from '../model/LayoutMetrics';
import {
  BrowserPalette, fastMotion, fireHaptic, HAPTIC_LONG_PRESS, HAPTIC_THRESHOLD, HAPTIC_TICK,
  inlineRevealTransition, isReducedMotion, MOTION_MICRO, MOTION_STANDARD, MOTION_SWIPE_SNAP,
  springSmooth, springSnappy
} from '../theme/BrowserTheme';
import {
  getNativeFloatingBarMaterial, GLASS_SPECULAR_ARC_DARK, GLASS_SPECULAR_ARC_LIGHT,
  GlassSurface, glassSurface, isNativeLiquidGlassSupported
} from '../theme/GlassMaterial';
import { UrlHelper } from '../engine/UrlHelper';
import { GestureController, VerticalGestureIntent } from '../engine/GestureController';
import { GripHand } from '../services/GripAwarenessService';

type GlassBarMode = 'bottom' | 'sideExpanded' | 'sideVertical';

const DEFAULT_VIEWPORT: ChromeViewportMetrics = resolveChromeViewportMetrics(
  createDefaultLayoutMetrics(), createDefaultWindowSafeInsets(), ToolbarPosition.BOTTOM, true, true, true, false, false
);
const TOUCH_SHEEN_LIGHT: Array<[ResourceColor, number]> = [['#44FFFFFF', 0.0], ['#00FFFFFF', 1.0]];
const TOUCH_SHEEN_DARK: Array<[ResourceColor, number]> = [['#24FFFFFF', 0.0], ['#00FFFFFF', 1.0]];

@Component
export struct ChromeToolbar {
  @StorageProp('windowSafeInsets') windowSafeInsets: WindowSafeInsets = createDefaultWindowSafeInsets();
  @Prop palette: BrowserPalette;
  @Prop @Watch('clearTouchSheen') toolbarPosition: ToolbarPosition = ToolbarPosition.BOTTOM;
  @Prop @Watch('clearTouchSheen') isVisible: boolean = true;
  @Prop viewport: ChromeViewportMetrics = DEFAULT_VIEWPORT;
  @Prop reducedMotion: boolean = false;
  @Prop currentUrl: string = '';
  @Prop isNewTab: boolean = true;
  @Prop isLoading: boolean = false;
  @Prop progress: number = 0;
  @Prop canGoBack: boolean = false;
  @Prop canGoForward: boolean = false;
  @Prop tabCount: number = 1;
  @Prop @Watch('onTabAddedPulse') tabAddedPulseSeq: number = 0;
  @Prop isIncognito: boolean = false;
  @Prop isDesktopMode: boolean = false;
  @Prop isReaderMode: boolean = false;
  @Prop isMuted: boolean = false;
  @Prop blockedCount: number = 0;
  @Prop blockedPopupCount: number = 0;
  @Prop sniffedMediaCount: number = 0;
  @Prop activeDownloadCount: number = 0;
  @Prop effectiveHand: GripHand = 'right';
  @Prop smartAdaptiveLayout: boolean = true;
  @Prop layout: LayoutMetrics = createDefaultLayoutMetrics();
  @Prop @Watch('clearTouchSheen') sideExpanded: boolean = false;
  @Prop sideDockRatioY: number = 0.72;
  @Prop @Watch('onCollapsedChanged') collapsed: boolean = false;
  @Prop @Watch('onScrollTopActionChanged') showScrollTopAction: boolean = false;

  @State omniboxDragX: number = 0;
  @State toolbarDragY: number = 0;
  @State isDraggingGesture: boolean = false;
  @State pullSwitcherProgress: number = 0;
  @State pullSwitcherReady: boolean = false;
  @State verticalIntent: VerticalGestureIntent = 'none';
  @State tabCounterPulsing: boolean = false;
  @State sideDragOffsetY: number = 0;
  @State isDraggingSideDock: boolean = false;
  @State sideContainerHeightVp: number = 0;
  @State private bottomHostWidthVp: number = 0;
  @State private touchSheenX: number = 0;
  @State private touchSheenY: number = 0;
  @State private touchSheenActive: boolean = false;
  @State private collapsedPressed: boolean = false;
  @State private collapsedPullY: number = 0;
  private tabPulseTimerId: number = -1;
  private gestureController: GestureController = new GestureController();
  private hapticFired: boolean = false;
  private collapsedPanConsumed: boolean = false;
  private collapsedPanEndAt: number = 0;
  private panBlockClickUntil: number = 0;

  onBack: () => void = () => {};
  onForward: () => void = () => {};
  onBackLongPress: () => void = () => {};
  onForwardLongPress: () => void = () => {};
  onReloadOrStop: () => void = () => {};
  onOmniboxTap: () => void = () => {};
  onSiteInfoTap: () => void = () => {};
  onBlockedPopupTap: () => void = () => {};
  onMediaSniffTap: () => void = () => {};
  onTabSwitcherTap: () => void = () => {};
  onTabCounterLongPress: () => void = () => {};
  onSwipeSwitchTab: (delta: number) => void = () => {};
  onMenuTap: () => void = () => {};
  onToggleSideExpanded: (expanded: boolean) => void = () => {};
  onSideDockRatioYChange: (ratioY: number) => void = () => {};
  onCollapseToCapsule: () => void = () => {};
  onCollapsedTap: () => void = () => {};
  onScrollToTop: () => void = () => {};

  aboutToDisappear(): void {
    if (this.tabPulseTimerId !== -1) { clearTimeout(this.tabPulseTimerId); this.tabPulseTimerId = -1; }
  }
  private onTabAddedPulse(): void {
    if (this.tabAddedPulseSeq <= 0) { return; }
    this.tabCounterPulsing = true;
    if (this.tabPulseTimerId !== -1) { clearTimeout(this.tabPulseTimerId); }
    this.tabPulseTimerId = setTimeout(() => { this.tabPulseTimerId = -1; this.tabCounterPulsing = false; }, this.reducedMotion ? 140 : 400);
  }
  private onCollapsedChanged(): void {
    this.collapsedPressed = false;
    this.collapsedPullY = 0;
    this.collapsedPanConsumed = false;
  }
  private onScrollTopActionChanged(): void {
    this.collapsedPressed = false;
    this.collapsedPullY = 0;
    this.collapsedPanConsumed = false;
  }
  private isPanClickBlocked(): boolean {
    return this.isDraggingGesture || this.isDraggingSideDock || Date.now() < this.panBlockClickUntil;
  }
  private isCollapsedClickBlocked(): boolean {
    if (this.collapsedPanConsumed || Date.now() - this.collapsedPanEndAt < 180) {
      this.collapsedPanConsumed = false;
      return true;
    }
    return false;
  }
  private isScrollTopMorphActive(): boolean {
    return this.showScrollTopAction && !this.isLoading && !this.isNewTab;
  }
  private canShowCollapsedScrollTop(): boolean {
    return this.showScrollTopAction && !this.isNewTab;
  }
  private hasSideDockScrollTop(): boolean {
    return this.showScrollTopAction && !this.isNewTab;
  }
  private collapsedCapsuleShiftY(): number {
    const hitBottomPad = 4;
    const currentVisualGap = this.windowSafeInsets.safeBottom + this.viewport.floatingBottomPad + hitBottomPad;
    // Sit comfortably (~8vp) above the gesture home indicator (or 8vp above 3-button nav) so real-thumb
    // taps never hit the system navigation bar while staying low and unobtrusive over webpage content.
    const targetVisualGap = this.windowSafeInsets.isPortraitThreeButton
      ? this.windowSafeInsets.safeBottom + 8
      : (this.windowSafeInsets.safeBottom > 0 ? 19 : 12);
    return Math.max(0, currentVisualGap - targetVisualGap);
  }
  private collapsedCapsuleScale(): ScaleOptions {
    if (isReducedMotion(this.reducedMotion)) {
      return { x: 1.0, y: 1.0 };
    }
    if (this.collapsedPullY < -1) {
      const p = Math.min(1, Math.abs(this.collapsedPullY) / 14);
      return { x: 1 + p * 0.08, y: 1 + p * 0.06 };
    }
    return this.collapsedPressed ? { x: 0.93, y: 0.93 } : { x: 1.0, y: 1.0 };
  }
  private handleCollapsedTouch(e: TouchEvent): void {
    if (!e) { return; }
    if (e.type === TouchType.Down) {
      this.collapsedPanConsumed = false;
      this.collapsedPressed = true;
    } else if (e.type === TouchType.Up || e.type === TouchType.Cancel) {
      this.collapsedPressed = false;
    }
  }
  private effectivePosition(): ToolbarPosition { return this.viewport.effectiveToolbarPosition; }
  private capsuleHeight(): number { return this.layout.toolbarHeight + 6; }
  private capsuleRadius(): number { return this.capsuleHeight() / 2; }
  private isFloatingGlassMode(): boolean {
    const pos = this.effectivePosition();
    return pos === ToolbarPosition.BOTTOM || pos === ToolbarPosition.SIDE_FLOATING;
  }
  private pullReadyAccentTint(): string {
    return this.palette.isIncognito ? '#CCC58AF9' : (this.palette.isDark ? '#CC66B8FF' : '#CC185EA8');
  }
  private shouldMirror(): boolean { return this.smartAdaptiveLayout && this.effectiveHand === 'left'; }
  private floatingBarAlign(): HorizontalAlign {
    return this.layout.floatingBarSideAnchor && this.smartAdaptiveLayout
      ? (this.effectiveHand === 'left' ? HorizontalAlign.Start : HorizontalAlign.End) : HorizontalAlign.Center;
  }
  private sideDockHeight(base: number): number {
    return base
      + (this.hasSideDockScrollTop() ? 42 : 0)
      + (!this.isNewTab && this.sniffedMediaCount > 0 ? 42 : 0)
      + (!this.isNewTab && this.blockedPopupCount > 0 ? 42 : 0);
  }
  private sideDockExactHeight(): number { return this.sideDockHeight(134); }
  private clearTouchSheen(): void { if (this.touchSheenActive) { this.touchSheenActive = false; } }
  private handleCapsuleTouch(e: TouchEvent): void {
    if (!e) { return; }
    if (e.type === TouchType.Up || e.type === TouchType.Cancel || isReducedMotion(this.reducedMotion)) { this.clearTouchSheen(); return; }
    if (e.type === TouchType.Move) { if (this.isDraggingGesture || this.isDraggingSideDock) { this.clearTouchSheen(); } return; }
    if (e.type === TouchType.Down && e.touches && e.touches.length > 0 && !this.isDraggingGesture && !this.isDraggingSideDock) {
      this.touchSheenX = e.touches[0].x;
      this.touchSheenY = e.touches[0].y;
      if (!this.touchSheenActive) { this.touchSheenActive = true; }
    }
  }
  private isPressDeforming(): boolean {
    return this.touchSheenActive && !isReducedMotion(this.reducedMotion) && !this.isDraggingGesture
      && Math.abs(this.toolbarDragY) < 2 && Math.abs(this.omniboxDragX) < 2 && this.pullSwitcherProgress <= 0;
  }
  private fallbackScale(mode: GlassBarMode): ScaleOptions {
    if (mode === 'bottom') {
      if (isReducedMotion(this.reducedMotion)) { return { x: 1.0, y: 1.0 }; }
      if (this.verticalIntent === 'collapse_toolbar') {
        const s = 1 - Math.min(0.08, this.pullSwitcherProgress * 0.08);
        return { x: s, y: s };
      }
      if (this.pullSwitcherReady) { return { x: 1.02, y: 1.02 }; }
      return this.isPressDeforming() ? { x: 1.012, y: 0.992 } : { x: 1.0, y: 1.0 };
    }
    if (mode === 'sideVertical') {
      if (this.sideDockTucked()) { return { x: 0.90, y: 0.90 }; }
      return (!this.isDraggingSideDock && this.touchSheenActive && !isReducedMotion(this.reducedMotion))
        ? { x: 1.015, y: 0.992 } : { x: 1.0, y: 1.0 };
    }
    return (this.touchSheenActive && !isReducedMotion(this.reducedMotion)) ? { x: 1.012, y: 0.992 } : { x: 1.0, y: 1.0 };
  }
  private nativeBottomScale(): ScaleOptions {
    if (isReducedMotion(this.reducedMotion)) { return { x: 1.0, y: 1.0 }; }
    if (this.verticalIntent === 'collapse_toolbar') {
      const s = 1 - Math.min(0.08, this.pullSwitcherProgress * 0.08);
      return { x: s, y: s };
    }
    return this.pullSwitcherReady ? { x: 1.02, y: 1.02 } : { x: 1.0, y: 1.0 };
  }
  private sideDockBounds(expanded: boolean): [number, number] {
    const minY = 16;
    const dockH = expanded ? this.capsuleHeight() : this.sideDockHeight(140);
    const fallbackH = Math.max(240, this.layout.heightVp - this.viewport.sideDockSafeVerticalInset);
    const availH = this.sideContainerHeightVp > 120 ? this.sideContainerHeightVp : fallbackH;
    return [minY, Math.max(minY, availH - 24 - dockH)];
  }
  private sideDockTopY(expanded: boolean): number {
    const b = this.sideDockBounds(expanded);
    const ratio = Math.max(SIDE_DOCK_RATIO_MIN, Math.min(SIDE_DOCK_RATIO_MAX, this.sideDockRatioY));
    return Math.max(b[0], Math.min(b[1], Math.round(b[0] + (b[1] - b[0]) * ratio + (expanded ? 0 : this.sideDragOffsetY))));
  }
  private sideDockTucked(): boolean { return !this.isVisible && !this.sideExpanded && !this.isDraggingSideDock; }
  private sideExpandTransition(): TransitionEffect {
    if (this.reducedMotion) { return TransitionEffect.OPACITY.animation(fastMotion(MOTION_MICRO, true)); }
    return TransitionEffect.OPACITY
      .combine(TransitionEffect.scale({ x: 0.86, y: 0.92, centerX: this.shouldMirror() ? '0%' : '100%', centerY: '50%' }))
      .animation(springSmooth(false));
  }
  private isSecure(): boolean { return !this.isNewTab && !this.isIncognito && UrlHelper.isSecureUrl(this.currentUrl); }
  private isNarrowViewport(): boolean { return this.layout.widthBp === 'xs' || this.layout.widthVp < 360; }
  private getOmniboxLabel(): string {
    return (this.isNewTab || this.currentUrl.length === 0)
      ? (this.isIncognito ? '无痕搜索或输入网址' : '搜索或输入网址') : UrlHelper.formatDisplayHost(this.currentUrl);
  }
  private getLeadingSymbol(): Resource {
    return this.isNewTab ? $r('sys.symbol.magnifyingglass')
      : (UrlHelper.isSecureUrl(this.currentUrl) ? $r('sys.symbol.lock_fill') : $r('sys.symbol.compass'));
  }
  private getTranslateY(): number {
    if (!this.isVisible) { return this.viewport.toolbarHideTranslateY; }
    return this.toolbarDragY * (this.toolbarPosition === ToolbarPosition.BOTTOM ? 0.55 : 0.35);
  }
  private nativeBottomPad(): number { return Math.max(18, this.viewport.floatingBottomPad); }
  private bottomFloatingHostWidth(): number { return this.bottomHostWidthVp > 120 ? this.bottomHostWidthVp : this.layout.widthVp; }
  private bottomFloatingCapWidth(): number {
    return Math.min(this.layout.floatingBarMaxWidth, Math.max(0, this.bottomFloatingHostWidth() - this.viewport.toolbarLeftPad - this.viewport.toolbarRightPad));
  }
  private bottomFloatingCapX(): number {
    const hostW = this.bottomFloatingHostWidth();
    const padL = this.viewport.toolbarLeftPad;
    const padR = this.viewport.toolbarRightPad;
    const capW = this.bottomFloatingCapWidth();
    if (this.layout.floatingBarSideAnchor && this.smartAdaptiveLayout) {
      return this.effectiveHand === 'left' ? padL : Math.max(0, hostW - padR - capW);
    }
    return padL + Math.max(0, (Math.max(0, hostW - padL - padR) - capW) / 2);
  }
  private sideExpandedNativeOffsetX(): number {
    return this.shouldMirror() ? (this.viewport.sideDockLeftMargin - 16) : -(this.viewport.sideDockRightMargin - 16);
  }
  private sideDockNativeOffsetX(): number {
    return (this.sideDockTucked() ? (this.shouldMirror() ? -14 : 14) : 0) + this.sideExpandedNativeOffsetX();
  }
  private nativeShellWidth(mode: GlassBarMode): Length {
    return mode === 'bottom' ? '100%' : (mode === 'sideExpanded' ? this.viewport.sideDockExpandedMaxWidth + 32 : 82);
  }
  private nativeShellHeight(mode: GlassBarMode): number {
    return mode === 'bottom'
      ? this.capsuleHeight() + 14 + this.nativeBottomPad()
      : (mode === 'sideExpanded' ? this.capsuleHeight() : this.sideDockExactHeight()) + 34;
  }
  private nativeShellTranslate(mode: GlassBarMode): TranslateOptions {
    if (mode === 'bottom') { return { x: 0, y: 0 }; }
    return mode === 'sideExpanded'
      ? { x: this.sideExpandedNativeOffsetX(), y: this.sideDockTopY(true) - 14 }
      : { x: this.sideDockNativeOffsetX(), y: this.sideDockTopY(false) - 14 };
  }
  private nativeShellResponseRegion(mode: GlassBarMode): Rectangle {
    if (mode === 'bottom') {
      return this.isVisible
        ? { x: this.bottomFloatingCapX(), y: 14, width: this.bottomFloatingCapWidth(), height: this.capsuleHeight() }
        : { x: 0, y: 0, width: 0, height: 0 };
    }
    return mode === 'sideExpanded'
      ? { x: 16, y: 14, width: this.viewport.sideDockExpandedMaxWidth, height: this.capsuleHeight() }
      : { x: 16, y: 14, width: 50, height: this.sideDockExactHeight() };
  }
  private resetDragState(): void {
    this.isDraggingGesture = false; this.omniboxDragX = 0; this.toolbarDragY = 0;
    this.pullSwitcherProgress = 0; this.pullSwitcherReady = false; this.verticalIntent = 'none'; this.hapticFired = false;
  }
  private handlePanStart(): void { this.clearTouchSheen(); this.resetDragState(); this.isDraggingGesture = true; this.gestureController.onPanStart(this.toolbarPosition); }
  private handlePanUpdate(event: GestureEvent): void {
    if (!event) { return; }
    const res = this.gestureController.onPanUpdate(event.offsetX, event.offsetY, this.toolbarPosition);
    if (this.omniboxDragX !== res.dragOffsetX) { this.omniboxDragX = res.dragOffsetX; }
    if (this.toolbarDragY !== res.dragOffsetY) { this.toolbarDragY = res.dragOffsetY; }
    const intent = this.gestureController.getVerticalIntent();
    if (this.verticalIntent !== intent) {
      this.verticalIntent = intent;
      this.hapticFired = false;
    }
    const progress = intent !== 'none' ? this.gestureController.getTriggerProgress() : 0;
    if (this.pullSwitcherProgress !== progress) { this.pullSwitcherProgress = progress; }
    const ready = intent !== 'none' && progress >= 1;
    if (this.pullSwitcherReady !== ready) { this.pullSwitcherReady = ready; }
    if (ready && !this.hapticFired) { this.hapticFired = true; fireHaptic(HAPTIC_THRESHOLD); }
    else if (!ready && this.hapticFired && progress < 0.78) { this.hapticFired = false; }
  }
  private handlePanEnd(event: GestureEvent): void {
    const res = this.gestureController.onPanEnd(event ? event.offsetX : 0, event ? event.offsetY : 0, this.toolbarPosition, event ? event.velocityY : undefined);
    const hadHaptic = this.hapticFired;
    this.panBlockClickUntil = Date.now() + 220;
    this.resetDragState();
    if (res.action === 'switch_prev_tab') { fireHaptic(HAPTIC_TICK); this.onSwipeSwitchTab(-1); }
    else if (res.action === 'switch_next_tab') { fireHaptic(HAPTIC_TICK); this.onSwipeSwitchTab(1); }
    else if (res.action === 'open_tab_switcher') { if (!hadHaptic) { fireHaptic(HAPTIC_THRESHOLD); } this.onTabSwitcherTap(); }
    else if (res.action === 'collapse_toolbar') { if (!hadHaptic) { fireHaptic(HAPTIC_TICK); } this.onCollapseToCapsule(); }
  }
  private handlePanCancel(): void { this.panBlockClickUntil = Date.now() + 220; this.gestureController.onPanCancel(); this.resetDragState(); }
  private handleSideDockPanStart(): void { this.clearTouchSheen(); this.isDraggingSideDock = true; this.sideDragOffsetY = 0; }
  private handleSideDockPanUpdate(e: GestureEvent): void { if (e) { this.sideDragOffsetY = e.offsetY; } }
  private handleSideDockPanEnd(): void {
    const b = this.sideDockBounds(false);
    const nextRatio = Math.max(SIDE_DOCK_RATIO_MIN, Math.min(SIDE_DOCK_RATIO_MAX, (this.sideDockTopY(false) - b[0]) / Math.max(1, b[1] - b[0])));
    this.panBlockClickUntil = Date.now() + 220;
    this.sideDragOffsetY = 0; this.isDraggingSideDock = false; fireHaptic(HAPTIC_TICK);
    this.onSideDockRatioYChange(nextRatio);
  }
  private handleSideDockPanCancel(): void { this.panBlockClickUntil = Date.now() + 220; this.sideDragOffsetY = 0; this.isDraggingSideDock = false; }
  // NOTE: Do NOT extract PanGesture into helper methods or ternary expressions inside .parallelGesture(...).
  // ArkTS ets-loader only compiles inline gesture literals; helper calls silently emit empty Gesture.create()/pop().
  // Guarded by scripts/check-arkui-gestures.mjs and CI.

  @Builder private PullSwitcherHintPill() {
    if (this.isDraggingGesture && this.verticalIntent !== 'none' && this.pullSwitcherProgress > 0.12) {
      Row({ space: 6 }) {
        SymbolGlyph(this.verticalIntent === 'collapse_toolbar' || this.toolbarPosition === ToolbarPosition.TOP
          ? $r('sys.symbol.chevron_down') : $r('sys.symbol.chevron_up'))
          .fontSize(14).fontWeight(FontWeight.Medium).fontColor([this.pullSwitcherReady ? this.palette.onAccent : this.palette.accent])
        Text(this.verticalIntent === 'collapse_toolbar'
          ? (this.pullSwitcherReady ? '松手收起为胶囊' : '继续下滑收起为胶囊')
          : (this.pullSwitcherReady ? `松手展开标签页 (${this.tabCount})`
            : (this.toolbarPosition === ToolbarPosition.TOP ? '继续下滑展开标签页' : '继续上滑展开标签页')))
          .fontSize(12).fontWeight(FontWeight.Medium).fontColor(this.pullSwitcherReady ? this.palette.onAccent : this.palette.textPrimary)
      }
      .padding({ left: 13, right: 14, top: 6, bottom: 6 }).borderRadius(16)
      .attributeModifier(glassSurface(GlassSurface.FLOATING_PILL, this.palette, {
        tintColor: this.pullSwitcherReady ? this.pullReadyAccentTint() : undefined, shadowRadius: 14
      }))
      .opacity(Math.min(1, this.pullSwitcherProgress * 1.35))
      .scale({ x: this.pullSwitcherReady ? 1.03 : 0.96, y: this.pullSwitcherReady ? 1.03 : 0.96 })
      .translate({ y: this.toolbarPosition === ToolbarPosition.TOP ? 44 : -44 })
      .hitTestBehavior(HitTestMode.None).animation(springSnappy(this.reducedMotion))
    }
  }
  @Builder private NavIconButton(isBack: boolean) {
    Button({ type: ButtonType.Circle, stateEffect: true }) {
      SymbolGlyph(isBack ? $r('sys.symbol.chevron_left') : $r('sys.symbol.chevron_right')).fontSize(19).fontWeight(FontWeight.Medium)
        .fontColor([(isBack ? this.canGoBack : this.canGoForward) ? this.palette.iconPrimary : this.palette.iconDisabled])
    }
    .width(this.layout.toolbarBtnSize).height(this.layout.toolbarBtnSize).backgroundColor(Color.Transparent)
    .enabled(isBack ? this.canGoBack : this.canGoForward)
    .onClick(() => { if (this.isPanClickBlocked()) { return; } if (isBack) { this.onBack(); } else { this.onForward(); } }, 8)
    .gesture(LongPressGesture({ repeat: false, duration: 420 }).onAction(() => {
      this.clearTouchSheen();
      if (isBack ? this.canGoBack : this.canGoForward) { fireHaptic(HAPTIC_LONG_PRESS); if (isBack) { this.onBackLongPress(); } else { this.onForwardLongPress(); } }
    }))
  }
  @Builder private NavButtons() { Row({ space: 2 }) { this.NavIconButton(true); this.NavIconButton(false) } }
  @Builder private TabCounterButton(isVerticalDock: boolean) {
    Button({ type: ButtonType.Circle, stateEffect: true }) {
      Stack({ alignContent: Alignment.Center }) {
        Text(this.tabCount > 99 ? ':D' : `${this.tabCount}`)
          .fontSize(this.tabCount > 99 ? (isVerticalDock ? 9.5 : 10) : (isVerticalDock ? 10.5 : 11)).fontWeight(FontWeight.Bold)
          .fontColor(this.tabCounterPulsing ? this.palette.accent : this.palette.iconPrimary).textAlign(TextAlign.Center)
          .animation(fastMotion(MOTION_MICRO, this.reducedMotion))
      }
      .width(20).height(20).borderRadius(5)
      .backgroundColor(this.tabCounterPulsing ? this.palette.accentSoftBg : Color.Transparent)
      .border({ width: isVerticalDock ? 1.7 : 1.8, color: this.tabCounterPulsing ? this.palette.accent : this.palette.iconPrimary })
      .scale({ x: this.tabCounterPulsing ? 1.24 : 1.0, y: this.tabCounterPulsing ? 1.24 : 1.0 })
      .animation(springSnappy(this.reducedMotion))
    }
    .width(isVerticalDock ? 38 : this.layout.toolbarBtnSize).height(isVerticalDock ? 38 : this.layout.toolbarBtnSize)
    .backgroundColor(Color.Transparent).onClick(() => { if (this.isPanClickBlocked()) { return; } this.onTabSwitcherTap(); }, 8)
    .gesture(LongPressGesture({ repeat: false, duration: 420 }).onAction(() => {
      this.clearTouchSheen(); fireHaptic(HAPTIC_LONG_PRESS); this.onTabCounterLongPress();
    }))
  }
  @Builder private MenuButton(isVerticalDock: boolean) {
    Button({ type: ButtonType.Circle, stateEffect: true }) {
      Stack({ alignContent: Alignment.TopEnd }) {
        SymbolGlyph($r('sys.symbol.dot_grid_1x2')).fontSize(20).fontColor([this.palette.iconPrimary])
        if (this.activeDownloadCount > 0) { Row().width(7).height(7).borderRadius(4).backgroundColor(this.palette.accent).margin({ top: -1, right: -1 }) }
      }
    }
    .width(isVerticalDock ? 38 : this.layout.toolbarBtnSize).height(isVerticalDock ? 38 : this.layout.toolbarBtnSize)
    .backgroundColor(Color.Transparent).onClick(() => { if (this.isPanClickBlocked()) { return; } this.onMenuTap(); }, 8)
  }
  @Builder private StatusBadgeSlot(icon: Resource, iconSize: number, tone: 'accent' | 'success' | 'muted', isSymbol: boolean = true) {
    Stack({ alignContent: Alignment.Center }) {
      if (isSymbol) {
        SymbolGlyph(icon).fontSize(iconSize).fontColor([tone === 'accent' ? this.palette.accent : (tone === 'success' ? this.palette.success : this.palette.textSecondary)])
      } else {
        Image(icon).width(iconSize).height(iconSize).fillColor(tone === 'accent' ? this.palette.accent : (tone === 'success' ? this.palette.success : this.palette.textSecondary))
      }
    }.width(24).height(28).borderRadius(12).onClick(() => { if (this.isPanClickBlocked()) { return; } this.onSiteInfoTap(); }, 8)
  }
  @Builder private OmniboxCountBadge(isPopup: boolean) {
    Row({ space: 2 }) {
      SymbolGlyph(isPopup ? $r('sys.symbol.checkmark_shield_fill') : $r('sys.symbol.play_fill'))
        .fontSize(isPopup ? 12 : 11).fontColor([isPopup ? this.palette.danger : this.palette.accent])
      Text((isPopup ? this.blockedPopupCount : this.sniffedMediaCount) > 9 ? '9+' : `${isPopup ? this.blockedPopupCount : this.sniffedMediaCount}`)
        .fontSize(11).fontWeight(FontWeight.Bold).fontColor(isPopup ? this.palette.danger : this.palette.accent)
    }
    .height(24).padding({ left: 6, right: 7 }).margin({ right: 2 }).borderRadius(12)
    .backgroundColor(isPopup ? this.palette.dangerSoftBg : this.palette.accentSoftBg)
    .alignItems(VerticalAlign.Center).transition(inlineRevealTransition(this.reducedMotion))
    .onClick(() => { if (this.isPanClickBlocked()) { return; } fireHaptic(HAPTIC_TICK); if (isPopup) { this.onBlockedPopupTap(); } else { this.onMediaSniffTap(); } }, 8)
  }
  @Builder private OmniboxPill() {
    Row({ space: 2 }) {
      Stack({ alignContent: Alignment.Center }) {
        if (!this.isNewTab && this.isLoading && this.progress < 100) {
          LoadingProgress().width(17).height(17).color(this.palette.accent)
        } else if (this.isIncognito) {
          Image($r('app.media.ic_incognito')).width(15).height(15).fillColor(this.palette.textSecondary)
        } else {
          SymbolGlyph(this.getLeadingSymbol()).fontSize(15).fontColor([this.isSecure() ? this.palette.success : this.palette.textSecondary])
        }
      }.width(28).height(28).margin({ left: 5 }).borderRadius(14).onClick(() => { if (this.isPanClickBlocked()) { return; } if (this.isNewTab) { this.onOmniboxTap(); } else { this.onSiteInfoTap(); } }, 8)
      Text(this.getOmniboxLabel()).fontSize(14).fontWeight(this.isNewTab ? FontWeight.Normal : FontWeight.Medium)
        .fontColor(this.isNewTab ? this.palette.textSecondary : this.palette.textPrimary).maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1).margin({ left: 2 }).onClick(() => { if (this.isPanClickBlocked()) { return; } this.onOmniboxTap(); }, 8)
      if (!this.isNewTab) {
        if (this.blockedPopupCount > 0) { this.OmniboxCountBadge(true) }
        if (this.sniffedMediaCount > 0) { this.OmniboxCountBadge(false) }
        if (this.isNarrowViewport()) {
          if (this.sniffedMediaCount === 0 && this.blockedPopupCount === 0) {
            if (this.isReaderMode) { this.StatusBadgeSlot($r('sys.symbol.book'), 14, 'accent', true) }
            else if (this.isMuted) { this.StatusBadgeSlot($r('sys.symbol.speaker_slash'), 14, 'muted', true) }
            else if (this.isDesktopMode) { this.StatusBadgeSlot($r('app.media.ic_desktop'), 14, 'accent', false) }
          }
        } else {
          if (this.isReaderMode) { this.StatusBadgeSlot($r('sys.symbol.book'), 14, 'accent', true) }
          else if (this.blockedCount > 0 && this.sniffedMediaCount === 0 && this.blockedPopupCount === 0) {
            this.StatusBadgeSlot($r('sys.symbol.checkmark_shield_fill'), 13, 'success', true)
          }
          if (this.isMuted) { this.StatusBadgeSlot($r('sys.symbol.speaker_slash'), 14, 'muted', true) }
          if (this.isDesktopMode) { this.StatusBadgeSlot($r('app.media.ic_desktop'), 14, 'accent', false) }
        }
        Button({ type: ButtonType.Circle, stateEffect: true }) {
          Stack({ alignContent: Alignment.Center }) {
            SymbolGlyph(this.isLoading ? $r('sys.symbol.xmark') : $r('sys.symbol.arrow_clockwise'))
              .fontSize(16)
              .fontColor([this.palette.iconPrimary])
              .opacity(this.isScrollTopMorphActive() ? 0 : 1)
              .scale({ x: this.isScrollTopMorphActive() ? 0.65 : 1, y: this.isScrollTopMorphActive() ? 0.65 : 1 })
              .animation(fastMotion(MOTION_MICRO, this.reducedMotion))
            SymbolGlyph($r('sys.symbol.arrow_up_to_line'))
              .fontSize(15)
              .fontWeight(FontWeight.Medium)
              .fontColor([this.palette.accent])
              .opacity(this.isScrollTopMorphActive() ? 1 : 0)
              .scale({ x: this.isScrollTopMorphActive() ? 1 : 0.65, y: this.isScrollTopMorphActive() ? 1 : 0.65 })
              .translate({ y: this.isScrollTopMorphActive() ? 0 : 4 })
              .animation(springSnappy(this.reducedMotion))
          }.width(30).height(30)
        }
        .width(30).height(30).margin({ right: 4 })
        .backgroundColor(this.isScrollTopMorphActive() ? this.palette.accentSoftBg : Color.Transparent)
        .animation(fastMotion(MOTION_MICRO, this.reducedMotion))
        .accessibilityText(this.isScrollTopMorphActive() ? '回到顶部' : (this.isLoading ? '停止加载' : '刷新'))
        .onClick(() => {
          if (this.isPanClickBlocked()) { return; }
          if (this.isScrollTopMorphActive()) {
            fireHaptic(HAPTIC_TICK);
            this.onScrollToTop();
          } else {
            this.onReloadOrStop();
          }
        }, 8)
      } else { Blank().width(8) }
    }
    .height(38).layoutWeight(1).borderRadius(19)
    .backgroundColor(this.isFloatingGlassMode() ? this.palette.glassOmniboxBg : this.palette.omniboxBg)
    .border(this.isFloatingGlassMode() ? { width: 0.5, color: this.palette.isDark ? '#18FFFFFF' : '#12141416' } : { width: 0, color: Color.Transparent })
    .alignItems(VerticalAlign.Center).translate({ x: this.omniboxDragX })
    .animation(this.isDraggingGesture ? { duration: 0 } : fastMotion(MOTION_SWIPE_SNAP, this.reducedMotion))
  }
  @Builder private SideCollapseButton() {
    Button({ type: ButtonType.Circle, stateEffect: true }) {
      SymbolGlyph($r('sys.symbol.xmark')).fontSize(14).fontColor([this.palette.textSecondary])
    }.width(32).height(32).backgroundColor(this.palette.chipBg)
      .onClick(() => { this.touchSheenActive = false; fireHaptic(HAPTIC_TICK); this.onToggleSideExpanded(false); })
  }
  @Builder private ToolbarInnerRow(showSideCollapse: boolean) {
    Row({ space: 2 }) {
      if (this.shouldMirror()) {
        if (showSideCollapse) { this.SideCollapseButton() }
        Row({ space: 2 }) { this.MenuButton(false); this.TabCounterButton(false) }
        this.OmniboxPill(); this.NavButtons()
      } else {
        this.NavButtons(); this.OmniboxPill()
        Row({ space: 2 }) { this.TabCounterButton(false); this.MenuButton(false) }
        if (showSideCollapse) { this.SideCollapseButton() }
      }
    }
    .width('100%')
    .height(showSideCollapse || this.effectivePosition() === ToolbarPosition.BOTTOM
      ? this.capsuleHeight()
      : (this.effectivePosition() === ToolbarPosition.BOTTOM_FIXED ? this.viewport.fixedToolbarHeight : this.layout.toolbarHeight))
    .padding({
      left: (showSideCollapse || this.effectivePosition() === ToolbarPosition.BOTTOM) ? 8 : this.viewport.toolbarLeftPad,
      right: (showSideCollapse || this.effectivePosition() === ToolbarPosition.BOTTOM) ? 8 : this.viewport.toolbarRightPad
    })
    .alignItems(VerticalAlign.Center)
  }
  @Builder private TopSpecularArc(w: Length = '100%', h: Length = '40%') {
    Column().width(w).height(h)
      .linearGradient({ direction: GradientDirection.Bottom, colors: this.palette.isDark ? GLASS_SPECULAR_ARC_DARK : GLASS_SPECULAR_ARC_LIGHT })
      .hitTestBehavior(HitTestMode.None)
  }
  @Builder private TouchSheenLayer(isVerticalDock: boolean) {
    Column().width(isVerticalDock ? 50 : '100%').height(isVerticalDock ? this.sideDockExactHeight() : '100%')
      .radialGradient({ center: [this.touchSheenX, this.touchSheenY], radius: isVerticalDock ? 68 : 96, colors: this.palette.isDark ? TOUCH_SHEEN_DARK : TOUCH_SHEEN_LIGHT })
      .opacity(this.touchSheenActive && !isReducedMotion(this.reducedMotion) && !this.isDraggingGesture && !this.isDraggingSideDock ? 1 : 0)
      .animation({ duration: this.touchSheenActive ? 110 : 240, curve: Curve.EaseOut }).hitTestBehavior(HitTestMode.None)
  }
  @Builder private ProgressBarLine() {
    Progress({ value: Math.max(6, Math.min(100, this.progress)), total: 100, type: ProgressType.Linear })
      .width('100%').height(2.5).color(this.palette.progressColor).backgroundColor(Color.Transparent)
      .style({ strokeWidth: 2.5, enableSmoothEffect: !this.reducedMotion })
      .opacity(this.isLoading && this.progress < 100 ? 1 : 0)
      .animation(fastMotion(MOTION_STANDARD, this.reducedMotion)).hitTestBehavior(HitTestMode.None)
  }
  @Builder private CapsuleContent(showSideCollapse: boolean) {
    Stack({ alignContent: Alignment.TopStart }) {
      if (!isNativeLiquidGlassSupported()) { this.TouchSheenLayer(false) }
      this.ToolbarInnerRow(showSideCollapse)
      if (!isNativeLiquidGlassSupported()) { this.TopSpecularArc('100%', '40%') }
      this.ProgressBarLine()
    }.width('100%').height('100%').borderRadius(this.capsuleRadius()).clip(true)
  }
  @Builder private SideDockCountButton(isPopup: boolean) {
    Button({ type: ButtonType.Circle, stateEffect: true }) {
      Stack({ alignContent: Alignment.TopEnd }) {
        Stack({ alignContent: Alignment.Center }) {
          SymbolGlyph(isPopup ? $r('sys.symbol.checkmark_shield_fill') : $r('sys.symbol.play_fill'))
            .fontSize(15).fontColor([isPopup ? this.palette.warning : this.palette.accent])
        }.width(38).height(38)
        Text((isPopup ? this.blockedPopupCount : this.sniffedMediaCount) > 9 ? '9+' : `${isPopup ? this.blockedPopupCount : this.sniffedMediaCount}`)
          .fontSize(9).fontWeight(FontWeight.Bold).fontColor(isPopup ? this.palette.onSolidBadge : this.palette.onAccent)
          .padding({ left: 4, right: 4, top: 1, bottom: 1 }).borderRadius(7).backgroundColor(isPopup ? this.palette.warning : this.palette.accent)
      }.width(38).height(38)
    }
    .width(38).height(38).backgroundColor(isPopup ? this.palette.warningSoftBg : this.palette.accentSoftBg)
    .transition(inlineRevealTransition(this.reducedMotion))
    .onClick(() => { if (this.isPanClickBlocked()) { return; } fireHaptic(HAPTIC_TICK); if (isPopup) { this.onBlockedPopupTap(); } else { this.onMediaSniffTap(); } }, 8)
  }
  @Builder private SideVerticalDockContent() {
    Stack({ alignContent: Alignment.TopStart }) {
      if (!isNativeLiquidGlassSupported()) { this.TouchSheenLayer(true) }
      Column({ space: 4 }) {
        if (this.hasSideDockScrollTop()) {
          Button({ type: ButtonType.Circle, stateEffect: true }) {
            SymbolGlyph($r('sys.symbol.arrow_up_to_line')).fontSize(16).fontWeight(FontWeight.Medium).fontColor([this.palette.accent])
          }
          .width(38).height(38).backgroundColor(this.palette.accentSoftBg)
          .accessibilityText('回到顶部')
          .transition(inlineRevealTransition(this.reducedMotion))
          .onClick(() => { if (this.isPanClickBlocked()) { return; } fireHaptic(HAPTIC_TICK); this.onScrollToTop(); }, 8)
        }
        if (!this.isNewTab && this.sniffedMediaCount > 0) { this.SideDockCountButton(false) }
        if (!this.isNewTab && this.blockedPopupCount > 0) { this.SideDockCountButton(true) }
        Button({ type: ButtonType.Circle, stateEffect: true }) {
          Stack({ alignContent: Alignment.Center }) {
            if (this.isLoading && this.progress < 100) {
              Progress({ value: Math.max(8, this.progress), total: 100, type: ProgressType.Ring })
                .width(38).height(38).color(this.palette.onAccent).backgroundColor('rgba(255,255,255,0.22)')
                .style({ strokeWidth: 2, enableSmoothEffect: !this.reducedMotion })
            }
            if (this.isIncognito) { Image($r('app.media.ic_incognito')).width(17).height(17).fillColor(this.palette.onAccent) }
            else { SymbolGlyph($r('sys.symbol.magnifyingglass')).fontSize(17).fontColor([this.palette.onAccent]) }
          }.width(38).height(38)
        }
        .width(38).height(38).backgroundColor(this.palette.accent)
        .shadow({ radius: 10, color: this.palette.isIncognito ? '#40C58AF9' : (this.palette.isDark ? '#3866B8FF' : '#30185EA8'), offsetX: 0, offsetY: 3 })
        .onClick(() => { if (this.isPanClickBlocked()) { return; } this.touchSheenActive = false; fireHaptic(HAPTIC_TICK); this.onToggleSideExpanded(true); }, 8)
        .gesture(LongPressGesture({ repeat: false, duration: 380 }).onAction(() => {
          this.clearTouchSheen(); fireHaptic(HAPTIC_LONG_PRESS); this.onOmniboxTap();
        }))
        this.TabCounterButton(true)
        this.MenuButton(true)
      }.width(50).padding({ top: 6, bottom: 6 }).alignItems(HorizontalAlign.Center)
      if (!isNativeLiquidGlassSupported()) { this.TopSpecularArc(50, 26) }
    }.width(50).borderRadius(25).clip(true)
  }
  @Builder private NativeGlassTabBarBody(mode: GlassBarMode) {
    if (deviceInfo.apiAvailable('26.0.0')) {
      Column() {
        if (mode === 'sideExpanded') {
          Stack({ alignContent: Alignment.TopStart }) { this.CapsuleContent(true) }
            .width(this.viewport.sideDockExpandedMaxWidth).height(this.capsuleHeight()).borderRadius(this.capsuleRadius())
            .systemMaterial(getNativeFloatingBarMaterial(this.palette, this.reducedMotion, true))
            .hitTestBehavior(HitTestMode.Default)
        } else if (mode === 'bottom') {
          Stack({ alignContent: Alignment.TopStart }) { this.CapsuleContent(false) }
            .width('100%')
            .constraintSize({ maxWidth: this.layout.floatingBarMaxWidth })
            .height(this.capsuleHeight())
            .borderRadius(this.capsuleRadius())
            .systemMaterial(getNativeFloatingBarMaterial(this.palette, this.reducedMotion, true))
            .scale(this.nativeBottomScale())
            .animation(this.isDraggingGesture && this.verticalIntent === 'collapse_toolbar' ? { duration: 0 } : springSnappy(this.reducedMotion))
            .hitTestBehavior(this.isVisible ? HitTestMode.Default : HitTestMode.None)
            .parallelGesture(
              PanGesture({ direction: PanDirection.All, distance: 6 })
                .onActionStart(() => this.handlePanStart())
                .onActionUpdate((e: GestureEvent) => this.handlePanUpdate(e))
                .onActionEnd((e: GestureEvent) => this.handlePanEnd(e))
                .onActionCancel(() => this.handlePanCancel())
            )
        } else {
          Stack({ alignContent: Alignment.TopStart }) { this.SideVerticalDockContent() }
            .width(50)
            .height(this.sideDockExactHeight())
            .borderRadius(25)
            .systemMaterial(getNativeFloatingBarMaterial(this.palette, this.reducedMotion, !this.sideDockTucked()))
            .animation(this.isDraggingSideDock ? { duration: 0 } : springSmooth(this.reducedMotion))
            .hitTestBehavior(HitTestMode.Default)
            .parallelGesture(
              PanGesture({ direction: PanDirection.Vertical, distance: 12 })
                .onActionStart(() => this.handleSideDockPanStart())
                .onActionUpdate((e: GestureEvent) => this.handleSideDockPanUpdate(e))
                .onActionEnd(() => this.handleSideDockPanEnd())
                .onActionCancel(() => this.handleSideDockPanCancel())
            )
        }
      }
      .width('100%').height('100%')
      .justifyContent(mode === 'sideVertical' ? FlexAlign.Center : FlexAlign.Start)
      .alignItems(mode === 'bottom' ? this.floatingBarAlign() : HorizontalAlign.Center)
      .padding(mode === 'bottom'
        ? { left: this.viewport.toolbarLeftPad, right: this.viewport.toolbarRightPad, top: 14, bottom: this.nativeBottomPad() }
        : { left: 16, right: 16, top: 14, bottom: 20 })
      .hitTestBehavior(HitTestMode.None)
    }
  }
  @Builder private NativeGlassTabShell(mode: GlassBarMode) {
    if (deviceInfo.apiAvailable('26.0.0')) {
      Tabs({ barPosition: BarPosition.End }) {
        TabContent() { Column().width(0).height(0).hitTestBehavior(HitTestMode.None) }.tabBar(this.NativeGlassTabBarBody(mode))
      }
      .width(this.nativeShellWidth(mode)).height(this.nativeShellHeight(mode))
      .vertical(false).barOverlap(true).scrollable(false)
      .barHeight(this.nativeShellHeight(mode))
      .barBackgroundColor(Color.Transparent).barBackgroundBlurStyle(BlurStyle.NONE).divider(null).backgroundColor(Color.Transparent)
      .margin({ bottom: mode === 'bottom' ? (this.viewport.floatingBottomPad - this.nativeBottomPad()) : 0 })
      .opacity(mode === 'sideVertical' && this.sideDockTucked() ? 0.42 : 1.0)
      .scale(mode === 'sideVertical' && this.sideDockTucked() ? { x: 0.90, y: 0.90 } : { x: 1.0, y: 1.0 })
      .translate(this.nativeShellTranslate(mode))
      .responseRegion(this.nativeShellResponseRegion(mode))
      .hitTestBehavior(mode === 'bottom' ? (this.isVisible ? HitTestMode.None : HitTestMode.BLOCK_DESCENDANTS) : HitTestMode.None)
      .animation(mode === 'sideVertical' && !this.isDraggingSideDock ? springSmooth(this.reducedMotion) : { duration: 0 })
      .transition(mode === 'sideExpanded' ? this.sideExpandTransition() : TransitionEffect.IDENTITY)
    }
  }
  @Builder private FallbackGlassCard(mode: GlassBarMode) {
    if (mode === 'sideExpanded') {
      Stack({ alignContent: Alignment.TopStart }) { this.CapsuleContent(true) }
        .width(this.viewport.sideDockExpandedMaxWidth).height(this.capsuleHeight()).borderRadius(this.capsuleRadius())
        .attributeModifier(glassSurface(GlassSurface.FLOATING_BAR, this.palette))
        .margin({ left: this.viewport.sideDockLeftMargin, right: this.viewport.sideDockRightMargin })
        .scale(this.fallbackScale('sideExpanded')).animation(springSnappy(this.reducedMotion))
        .translate({ y: this.sideDockTopY(true) })
        .hitTestBehavior(HitTestMode.Default).onTouch((e: TouchEvent) => this.handleCapsuleTouch(e))
        .transition(this.sideExpandTransition())
    } else if (mode === 'bottom') {
      Stack({ alignContent: Alignment.TopStart }) { this.CapsuleContent(false) }
        .width('100%')
        .constraintSize({ maxWidth: this.layout.floatingBarMaxWidth })
        .height(this.capsuleHeight())
        .borderRadius(this.capsuleRadius())
        .attributeModifier(glassSurface(GlassSurface.FLOATING_BAR, this.palette))
        .scale(this.fallbackScale('bottom'))
        .hitTestBehavior(this.isVisible ? HitTestMode.Default : HitTestMode.None)
        .onTouch((e: TouchEvent) => this.handleCapsuleTouch(e))
        .animation(this.isDraggingGesture && this.verticalIntent === 'collapse_toolbar' ? { duration: 0 } : springSnappy(this.reducedMotion))
        .parallelGesture(
          PanGesture({ direction: PanDirection.All, distance: 6 })
            .onActionStart(() => this.handlePanStart())
            .onActionUpdate((e: GestureEvent) => this.handlePanUpdate(e))
            .onActionEnd((e: GestureEvent) => this.handlePanEnd(e))
            .onActionCancel(() => this.handlePanCancel())
        )
    } else {
      Stack({ alignContent: Alignment.TopStart }) { this.SideVerticalDockContent() }
        .width(50)
        .height(this.sideDockExactHeight())
        .borderRadius(25)
        .attributeModifier(glassSurface(GlassSurface.FLOATING_BAR, this.palette, { shadowRadius: this.sideDockTucked() ? 8 : 20 }))
        .margin({ left: this.viewport.sideDockLeftMargin, right: this.viewport.sideDockRightMargin })
        .opacity(this.sideDockTucked() ? 0.42 : 1.0)
        .scale(this.fallbackScale('sideVertical'))
        .translate({ x: this.sideDockTucked() ? (this.shouldMirror() ? -14 : 14) : 0, y: this.sideDockTopY(false) })
        .hitTestBehavior(HitTestMode.Default)
        .onTouch((e: TouchEvent) => this.handleCapsuleTouch(e))
        .animation(this.isDraggingSideDock ? { duration: 0 } : springSmooth(this.reducedMotion))
        .parallelGesture(
          PanGesture({ direction: PanDirection.Vertical, distance: 12 })
            .onActionStart(() => this.handleSideDockPanStart())
            .onActionUpdate((e: GestureEvent) => this.handleSideDockPanUpdate(e))
            .onActionEnd(() => this.handleSideDockPanEnd())
            .onActionCancel(() => this.handleSideDockPanCancel())
        )
    }
  }
  @Builder private FloatingGlassBar(mode: GlassBarMode) {
    if (isNativeLiquidGlassSupported() && deviceInfo.sdkApiVersion >= 26) {
      this.NativeGlassTabShell(mode)
    } else if (mode === 'bottom') {
      Column() { this.FallbackGlassCard('bottom') }
        .width('100%').alignItems(this.floatingBarAlign())
        .padding({ left: this.viewport.toolbarLeftPad, right: this.viewport.toolbarRightPad, bottom: this.viewport.floatingBottomPad })
        .hitTestBehavior(HitTestMode.None)
    } else {
      this.FallbackGlassCard(mode)
    }
  }
  @Builder private CollapsedCapsule() {
    Column() {
      // Visual footprint (44×18vp single / 78×18vp dual-chamber pill hugging bottom nav bar)
      // decoupled from generous invisible touch targets (76×44vp single / two 54×44vp halves dual).
      Stack({ alignContent: Alignment.Bottom }) {
        // Layer 1: Morphing Liquid Glass visual pill (purely visual; touch targets live on Layer 2)
        Stack({ alignContent: Alignment.Center }) {
          Stack({ alignContent: Alignment.TopStart }) {
            this.TopSpecularArc('100%', '48%')
          }.width('100%').height('100%').borderRadius(9).clip(true).hitTestBehavior(HitTestMode.None)
          Row() {
            Stack({ alignContent: Alignment.Center }) {
              SymbolGlyph($r('sys.symbol.chevron_up'))
                .fontSize(11.5)
                .fontWeight(FontWeight.Medium)
                .fontColor([this.palette.iconPrimary])
            }.layoutWeight(1).height('100%')
            if (this.canShowCollapsedScrollTop()) {
              Column()
                .width(0.5).height(9)
                .backgroundColor(this.palette.divider)
                .transition(inlineRevealTransition(this.reducedMotion))
              Stack({ alignContent: Alignment.Center }) {
                SymbolGlyph($r('sys.symbol.arrow_up_to_line'))
                  .fontSize(11.5)
                  .fontWeight(FontWeight.Medium)
                  .fontColor([this.palette.accent])
              }.layoutWeight(1).height('100%')
                .transition(inlineRevealTransition(this.reducedMotion))
            }
          }.width('100%').height('100%').alignItems(VerticalAlign.Center)
        }
        .width(this.canShowCollapsedScrollTop() ? 78 : 44).height(18).borderRadius(9)
        .attributeModifier(glassSurface(GlassSurface.FLOATING_PILL, this.palette, { shadowRadius: 8 }))
        .opacity(this.collapsedPressed || this.collapsedPullY < -1 ? 1.0 : 0.90)
        .scale(this.collapsedCapsuleScale())
        .translate({ y: this.collapsedPullY })
        .animation(this.collapsedPullY < -1 ? { duration: 0 } : springSnappy(this.reducedMotion))
        .hitTestBehavior(HitTestMode.None)

        // Layer 2: Generous invisible touch chambers (76×44vp single; 54×44vp + 54×44vp dual)
        Row() {
          Column()
            .layoutWeight(1).height('100%')
            .backgroundColor(Color.Transparent)
            .accessibilityText('展开工具栏')
            .onTouch((e: TouchEvent) => this.handleCollapsedTouch(e))
            .onClick(() => {
              if (this.isCollapsedClickBlocked()) { return; }
              this.collapsedPressed = false;
              this.collapsedPullY = 0;
              fireHaptic(HAPTIC_TICK);
              this.onCollapsedTap();
            }, 8)
          if (this.canShowCollapsedScrollTop()) {
            Column()
              .layoutWeight(1).height('100%')
              .backgroundColor(Color.Transparent)
              .accessibilityText('回到顶部')
              .onTouch((e: TouchEvent) => this.handleCollapsedTouch(e))
              .onClick(() => {
                if (this.isCollapsedClickBlocked()) { return; }
                this.collapsedPressed = false;
                this.collapsedPullY = 0;
                fireHaptic(HAPTIC_TICK);
                this.onScrollToTop();
              }, 8)
          }
        }.width('100%').height('100%')
      }
      .width(this.canShowCollapsedScrollTop() ? 108 : 76).height(44).padding({ bottom: 4 })
      .backgroundColor(Color.Transparent)
      .hitTestBehavior(HitTestMode.Default)
      .parallelGesture(
        PanGesture({ direction: PanDirection.Up, distance: 8 })
          .onActionStart(() => {
            this.collapsedPanConsumed = true;
          })
          .onActionUpdate((e: GestureEvent) => {
            if (!e) { return; }
            this.collapsedPullY = e.offsetY < 0 ? Math.max(-14, e.offsetY * 0.45) : 0;
          })
          .onActionEnd((e: GestureEvent) => {
            this.collapsedPanEndAt = Date.now();
            const shouldExpand = Boolean(e && (e.offsetY <= -14 || e.velocityY <= -280));
            this.collapsedPressed = false;
            this.collapsedPullY = 0;
            if (shouldExpand) {
              fireHaptic(HAPTIC_TICK);
              this.onCollapsedTap();
            }
          })
          .onActionCancel(() => {
            this.collapsedPanEndAt = Date.now();
            this.collapsedPressed = false;
            this.collapsedPullY = 0;
          })
      )
    }
    .width('100%').alignItems(this.floatingBarAlign())
    .padding({ left: this.viewport.toolbarLeftPad, right: this.viewport.toolbarRightPad, bottom: this.viewport.floatingBottomPad })
    .translate({ y: this.collapsedCapsuleShiftY() })
    .hitTestBehavior(HitTestMode.None)
    .transition(isReducedMotion(this.reducedMotion)
      ? TransitionEffect.OPACITY.animation(fastMotion(MOTION_MICRO, true))
      : TransitionEffect.OPACITY.animation(fastMotion(MOTION_MICRO, false))
        .combine(TransitionEffect.scale({ x: 0.82, y: 0.82 }).animation(springSnappy(false))))
  }
  @Builder private FixedBarContainer(isTop: boolean) {
    Stack({ alignContent: isTop ? Alignment.Bottom : Alignment.Top }) {
      Column() {
        Stack({ alignContent: isTop ? Alignment.BottomStart : Alignment.TopStart }) {
          if (!isTop) { Divider().strokeWidth(0.5).color(this.palette.divider) }
          this.ToolbarInnerRow(false)
          if (isTop) { Divider().strokeWidth(0.5).color(this.palette.divider) }
          this.ProgressBarLine()
        }.width('100%')
      }
      .width('100%').backgroundColor(this.palette.toolbarBg)
      .expandSafeArea([SafeAreaType.SYSTEM], isTop ? [SafeAreaEdge.TOP] : (this.viewport.toolbarExpandBottom ? [SafeAreaEdge.BOTTOM] : []))
      .parallelGesture(
        PanGesture({ direction: PanDirection.All, distance: 6 })
          .onActionStart(() => this.handlePanStart())
          .onActionUpdate((e: GestureEvent) => this.handlePanUpdate(e))
          .onActionEnd((e: GestureEvent) => this.handlePanEnd(e))
          .onActionCancel(() => this.handlePanCancel())
      )
      this.PullSwitcherHintPill()
    }
    .width('100%').translate({ y: this.getTranslateY() }).opacity(this.isVisible ? 1 : 0)
    .hitTestBehavior(this.isVisible ? HitTestMode.Default : HitTestMode.None)
    .animation(this.isDraggingGesture ? { duration: 0 } : springSmooth(this.reducedMotion))
  }

  build() {
    if (this.effectivePosition() === ToolbarPosition.SIDE_FLOATING) {
      Stack({ alignContent: this.shouldMirror() ? Alignment.TopStart : Alignment.TopEnd }) {
        if (this.sideExpanded) { this.FloatingGlassBar('sideExpanded') } else { this.FloatingGlassBar('sideVertical') }
      }
      .width('100%').height('100%')
      .onAreaChange((_o: Area, n: Area) => {
        const h = Number(n.height);
        if (!isNaN(h) && h > 120 && Math.abs(h - this.sideContainerHeightVp) >= 2) { this.sideContainerHeightVp = h; }
      })
      .hitTestBehavior(HitTestMode.None)
    } else if (this.effectivePosition() === ToolbarPosition.TOP) {
      this.FixedBarContainer(true)
    } else if (this.effectivePosition() === ToolbarPosition.BOTTOM_FIXED) {
      this.FixedBarContainer(false)
    } else if (this.collapsed && this.isVisible) {
      this.CollapsedCapsule()
    } else {
      Stack({ alignContent: Alignment.Top }) {
        this.FloatingGlassBar('bottom')
        this.PullSwitcherHintPill()
      }
      .width('100%').translate({ y: this.getTranslateY() })
      .scale({ x: this.isVisible ? 1 : 0.94, y: this.isVisible ? 1 : 0.94 }).opacity(this.isVisible ? 1 : 0)
      .onAreaChange((_o: Area, n: Area) => {
        const w = Number(n.width);
        if (!isNaN(w) && w > 120 && Math.abs(w - this.bottomHostWidthVp) >= 1) { this.bottomHostWidthVp = w; }
      })
      .hitTestBehavior(HitTestMode.None)
      .animation(this.isDraggingGesture ? { duration: 0 } : springSmooth(this.reducedMotion))
    }
  }
}
