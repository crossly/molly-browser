import { deviceInfo } from '@kit.BasicServicesKit';
import { SIDE_DOCK_RATIO_MAX, SIDE_DOCK_RATIO_MIN, ToolbarPosition } from '../model/BrowserTypes';
import {
  ChromeViewportMetrics, createDefaultLayoutMetrics, createDefaultWindowSafeInsets,
  LayoutMetrics, resolveChromeViewportMetrics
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
import { GestureController } from '../engine/GestureController';
import { GripHand } from '../services/GripAwarenessService';

const DEFAULT_VIEWPORT: ChromeViewportMetrics = resolveChromeViewportMetrics(
  createDefaultLayoutMetrics(), createDefaultWindowSafeInsets(), ToolbarPosition.BOTTOM, true, true, true, false, false
);

const TOUCH_SHEEN_LIGHT: Array<[ResourceColor, number]> = [
  ['#44FFFFFF', 0.0],
  ['#00FFFFFF', 1.0]
];
const TOUCH_SHEEN_DARK: Array<[ResourceColor, number]> = [
  ['#24FFFFFF', 0.0],
  ['#00FFFFFF', 1.0]
];

@Component
export struct ChromeToolbar {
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

  @State omniboxDragX: number = 0;
  @State toolbarDragY: number = 0;
  @State isDraggingGesture: boolean = false;
  @State pullSwitcherProgress: number = 0;
  @State pullSwitcherReady: boolean = false;
  @State tabCounterPulsing: boolean = false;
  @State sideDragOffsetY: number = 0;
  @State isDraggingSideDock: boolean = false;
  @State sideContainerHeightVp: number = 0;
  @State private bottomHostWidthVp: number = 0;
  @State private touchSheenX: number = 0;
  @State private touchSheenY: number = 0;
  @State private touchSheenActive: boolean = false;
  private tabPulseTimerId: number = -1;
  private gestureController: GestureController = new GestureController();
  private hapticFired: boolean = false;

  aboutToDisappear(): void {
    if (this.tabPulseTimerId !== -1) { clearTimeout(this.tabPulseTimerId); this.tabPulseTimerId = -1; }
  }

  private onTabAddedPulse(): void {
    if (this.tabAddedPulseSeq <= 0) { return; }
    this.tabCounterPulsing = true;
    if (this.tabPulseTimerId !== -1) { clearTimeout(this.tabPulseTimerId); }
    this.tabPulseTimerId = setTimeout(() => {
      this.tabPulseTimerId = -1;
      this.tabCounterPulsing = false;
    }, this.reducedMotion ? 140 : 400);
  }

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

  private effectivePosition(): ToolbarPosition { return this.viewport.effectiveToolbarPosition; }
  private isFloatingGlassMode(): boolean {
    const pos = this.effectivePosition();
    return pos === ToolbarPosition.BOTTOM || pos === ToolbarPosition.SIDE_FLOATING;
  }
  private pullReadyAccentTint(): string {
    if (this.palette.isIncognito) { return '#CCC58AF9'; }
    return this.palette.isDark ? '#CC3CD093' : '#CC0F7650';
  }
  private shouldMirror(): boolean { return this.smartAdaptiveLayout && this.effectiveHand === 'left'; }
  private sideDockCollapsedHeight(): number {
    let h = 140;
    if (!this.isNewTab && this.sniffedMediaCount > 0) { h += 42; }
    if (!this.isNewTab && this.blockedPopupCount > 0) { h += 42; }
    return h;
  }
  private sideDockExactHeight(): number {
    let h = 134;
    if (!this.isNewTab && this.sniffedMediaCount > 0) { h += 42; }
    if (!this.isNewTab && this.blockedPopupCount > 0) { h += 42; }
    return h;
  }
  private clearTouchSheen(): void {
    if (this.touchSheenActive) {
      this.touchSheenActive = false;
    }
  }
  private handleCapsuleTouch(e: TouchEvent): void {
    if (!e) { return; }
    if (e.type === TouchType.Up || e.type === TouchType.Cancel) {
      this.clearTouchSheen();
      return;
    }
    if (isReducedMotion(this.reducedMotion)) {
      this.clearTouchSheen();
      return;
    }
    if (e.type === TouchType.Move && (this.isDraggingGesture || this.isDraggingSideDock)) {
      this.clearTouchSheen();
      return;
    }
    if (e.type === TouchType.Down || e.type === TouchType.Move) {
      if (!e.touches || e.touches.length === 0) { return; }
      const pt = e.touches[0];
      const nx = pt.x;
      const ny = pt.y;
      if (e.type === TouchType.Down) {
        this.touchSheenX = nx;
        this.touchSheenY = ny;
        if (!this.touchSheenActive && !this.isDraggingGesture && !this.isDraggingSideDock) {
          this.touchSheenActive = true;
        }
      } else {
        if (Math.abs(nx - this.touchSheenX) >= 3 || Math.abs(ny - this.touchSheenY) >= 3) {
          this.touchSheenX = nx;
          this.touchSheenY = ny;
        }
        if (!this.touchSheenActive) {
          this.touchSheenActive = true;
        }
      }
    }
  }
  private isPressDeforming(): boolean {
    return this.touchSheenActive
      && !isReducedMotion(this.reducedMotion)
      && !this.isDraggingGesture
      && Math.abs(this.toolbarDragY) < 2
      && Math.abs(this.omniboxDragX) < 2
      && this.pullSwitcherProgress <= 0;
  }
  private floatingBarScaleX(): number {
    if (this.pullSwitcherReady) { return 1.02; }
    return this.isPressDeforming() ? 1.012 : 1.0;
  }
  private floatingBarScaleY(): number {
    if (this.pullSwitcherReady) { return 1.02; }
    return this.isPressDeforming() ? 0.992 : 1.0;
  }
  private sideExpandedScaleX(): number {
    return (this.touchSheenActive && !isReducedMotion(this.reducedMotion)) ? 1.012 : 1.0;
  }
  private sideExpandedScaleY(): number {
    return (this.touchSheenActive && !isReducedMotion(this.reducedMotion)) ? 0.992 : 1.0;
  }
  private sideDockScaleX(): number {
    if (this.sideDockTucked()) { return 0.90; }
    return (!this.isDraggingSideDock && this.touchSheenActive && !isReducedMotion(this.reducedMotion)) ? 1.015 : 1.0;
  }
  private sideDockScaleY(): number {
    if (this.sideDockTucked()) { return 0.90; }
    return (!this.isDraggingSideDock && this.touchSheenActive && !isReducedMotion(this.reducedMotion)) ? 0.992 : 1.0;
  }
  private pressSpringMotion(): AnimateParam {
    return springSnappy(this.reducedMotion);
  }
  private sideDockBounds(expanded: boolean): [number, number] {
    const minY = 16;
    const dockH = expanded ? (this.layout.toolbarHeight + 6) : this.sideDockCollapsedHeight();
    const fallbackH = Math.max(240, this.layout.heightVp - this.viewport.sideDockSafeVerticalInset);
    const availH = this.sideContainerHeightVp > 120 ? this.sideContainerHeightVp : fallbackH;
    const maxY = Math.max(minY, availH - 24 - dockH);
    return [minY, maxY];
  }
  private sideDockTopY(expanded: boolean): number {
    const b = this.sideDockBounds(expanded);
    const minY = b[0];
    const maxY = b[1];
    const ratio = Math.max(SIDE_DOCK_RATIO_MIN, Math.min(SIDE_DOCK_RATIO_MAX, this.sideDockRatioY));
    const base = minY + (maxY - minY) * ratio;
    return Math.max(minY, Math.min(maxY, Math.round(base + (expanded ? 0 : this.sideDragOffsetY))));
  }
  private sideDockTucked(): boolean { return !this.isVisible && !this.sideExpanded && !this.isDraggingSideDock; }
  private sideExpandTransition(): TransitionEffect {
    if (this.reducedMotion) {
      return TransitionEffect.OPACITY.animation(fastMotion(MOTION_MICRO, true));
    }
    return TransitionEffect.OPACITY
      .combine(TransitionEffect.scale({ x: 0.86, y: 0.92, centerX: this.shouldMirror() ? '0%' : '100%', centerY: '50%' }))
      .animation(springSmooth(false));
  }
  private isSecure(): boolean { return !this.isNewTab && !this.isIncognito && UrlHelper.isSecureUrl(this.currentUrl); }
  private isNarrowViewport(): boolean { return this.layout.widthBp === 'xs' || this.layout.widthVp < 360; }
  private getOmniboxLabel(): string {
    return (this.isNewTab || this.currentUrl.length === 0)
      ? (this.isIncognito ? '无痕搜索或输入网址' : '搜索或输入网址')
      : UrlHelper.formatDisplayHost(this.currentUrl);
  }
  private getLeadingSymbol(): Resource {
    if (this.isNewTab) { return $r('sys.symbol.magnifyingglass'); }
    return UrlHelper.isSecureUrl(this.currentUrl) ? $r('sys.symbol.lock_fill') : $r('sys.symbol.compass');
  }
  private getTranslateY(): number {
    if (!this.isVisible) { return this.viewport.toolbarHideTranslateY; }
    return this.toolbarDragY * (this.toolbarPosition === ToolbarPosition.BOTTOM ? 0.55 : 0.35);
  }
  private resetDragState(): void {
    this.isDraggingGesture = false; this.omniboxDragX = 0; this.toolbarDragY = 0;
    this.pullSwitcherProgress = 0; this.pullSwitcherReady = false; this.hapticFired = false;
  }
  private handlePanStart(): void { this.clearTouchSheen(); this.resetDragState(); this.isDraggingGesture = true; this.gestureController.onPanStart(this.toolbarPosition); }
  private handlePanUpdate(event: GestureEvent): void {
    if (!event) { return; }
    const res = this.gestureController.onPanUpdate(event.offsetX, event.offsetY, this.toolbarPosition);
    if (this.omniboxDragX !== res.dragOffsetX) { this.omniboxDragX = res.dragOffsetX; }
    if (this.toolbarDragY !== res.dragOffsetY) { this.toolbarDragY = res.dragOffsetY; }
    const isVertical = this.gestureController.getAxisLock() === 'vertical';
    const progress = isVertical ? this.gestureController.getTriggerProgress() : 0;
    if (this.pullSwitcherProgress !== progress) { this.pullSwitcherProgress = progress; }
    const ready = isVertical && progress >= 1;
    if (this.pullSwitcherReady !== ready) { this.pullSwitcherReady = ready; }
    if (ready && !this.hapticFired) { this.hapticFired = true; fireHaptic(HAPTIC_THRESHOLD); }
    else if (!ready && this.hapticFired && progress < 0.78) { this.hapticFired = false; }
  }
  private handlePanEnd(event: GestureEvent): void {
    const res = this.gestureController.onPanEnd(event ? event.offsetX : 0, event ? event.offsetY : 0, this.toolbarPosition, event ? event.velocityY : undefined);
    const hadHaptic = this.hapticFired; this.resetDragState();
    if (res.action === 'switch_prev_tab') { fireHaptic(HAPTIC_TICK); this.onSwipeSwitchTab(-1); }
    else if (res.action === 'switch_next_tab') { fireHaptic(HAPTIC_TICK); this.onSwipeSwitchTab(1); }
    else if (res.action === 'open_tab_switcher') { if (!hadHaptic) { fireHaptic(HAPTIC_THRESHOLD); } this.onTabSwitcherTap(); }
  }
  private handlePanCancel(): void { this.gestureController.onPanCancel(); this.resetDragState(); }

  // Floating overlay pill — out of document flow so dragging past 12% triggers zero layout shift
  @Builder private PullSwitcherHintPill() {
    if (this.isDraggingGesture && this.pullSwitcherProgress > 0.12) {
      Row({ space: 6 }) {
        SymbolGlyph(this.toolbarPosition === ToolbarPosition.TOP ? $r('sys.symbol.chevron_down') : $r('sys.symbol.chevron_up'))
          .fontSize(14).fontWeight(FontWeight.Medium)
          .fontColor([this.pullSwitcherReady ? this.palette.onAccent : this.palette.accent])
        Text(this.pullSwitcherReady ? `松手展开标签页 (${this.tabCount})` : (this.toolbarPosition === ToolbarPosition.TOP ? '继续下滑展开标签页' : '继续上滑展开标签页'))
          .fontSize(12).fontWeight(FontWeight.Medium).fontColor(this.pullSwitcherReady ? this.palette.onAccent : this.palette.textPrimary)
      }
      .padding({ left: 13, right: 14, top: 6, bottom: 6 }).borderRadius(16)
      .attributeModifier(glassSurface(GlassSurface.FLOATING_PILL, this.palette, {
        tintColor: this.pullSwitcherReady ? this.pullReadyAccentTint() : undefined,
        shadowRadius: 14
      }))
      .opacity(Math.min(1, this.pullSwitcherProgress * 1.35))
      .scale({ x: this.pullSwitcherReady ? 1.03 : 0.96, y: this.pullSwitcherReady ? 1.03 : 0.96 })
      .translate({ y: this.toolbarPosition === ToolbarPosition.TOP ? 44 : -44 })
      .hitTestBehavior(HitTestMode.None)
      .animation(springSnappy(this.reducedMotion))
    }
  }

  @Builder private NavButtons() {
    Row({ space: 2 }) {
      Button({ type: ButtonType.Circle, stateEffect: true }) {
        SymbolGlyph($r('sys.symbol.chevron_left')).fontSize(19).fontWeight(FontWeight.Medium)
          .fontColor([this.canGoBack ? this.palette.iconPrimary : this.palette.iconDisabled])
      }.width(this.layout.toolbarBtnSize).height(this.layout.toolbarBtnSize).backgroundColor(Color.Transparent).enabled(this.canGoBack).onClick(() => this.onBack())
        .gesture(LongPressGesture({ repeat: false, duration: 420 }).onAction(() => { this.clearTouchSheen(); if (this.canGoBack) { fireHaptic(HAPTIC_LONG_PRESS); this.onBackLongPress(); } }))
      Button({ type: ButtonType.Circle, stateEffect: true }) {
        SymbolGlyph($r('sys.symbol.chevron_right')).fontSize(19).fontWeight(FontWeight.Medium)
          .fontColor([this.canGoForward ? this.palette.iconPrimary : this.palette.iconDisabled])
      }.width(this.layout.toolbarBtnSize).height(this.layout.toolbarBtnSize).backgroundColor(Color.Transparent).enabled(this.canGoForward).onClick(() => this.onForward())
        .gesture(LongPressGesture({ repeat: false, duration: 420 }).onAction(() => { this.clearTouchSheen(); if (this.canGoForward) { fireHaptic(HAPTIC_LONG_PRESS); this.onForwardLongPress(); } }))
    }
  }
  @Builder private TabCounterButton() {
    Button({ type: ButtonType.Circle, stateEffect: true }) {
      Stack({ alignContent: Alignment.Center }) {
        Text(this.tabCount > 99 ? ':D' : `${this.tabCount}`)
          .fontSize(this.tabCount > 99 ? 10 : 11).fontWeight(FontWeight.Bold)
          .fontColor(this.tabCounterPulsing ? this.palette.accent : this.palette.iconPrimary)
          .textAlign(TextAlign.Center)
          .animation(fastMotion(MOTION_MICRO, this.reducedMotion))
      }
      .width(20).height(20).borderRadius(5)
      .backgroundColor(this.tabCounterPulsing ? this.palette.accentSoftBg : Color.Transparent)
      .border({ width: 1.8, color: this.tabCounterPulsing ? this.palette.accent : this.palette.iconPrimary })
      .scale({ x: this.tabCounterPulsing ? 1.24 : 1.0, y: this.tabCounterPulsing ? 1.24 : 1.0 })
      .animation(springSnappy(this.reducedMotion))
    }.width(this.layout.toolbarBtnSize).height(this.layout.toolbarBtnSize).backgroundColor(Color.Transparent).onClick(() => this.onTabSwitcherTap())
      .gesture(LongPressGesture({ repeat: false, duration: 420 }).onAction(() => { this.clearTouchSheen(); fireHaptic(HAPTIC_LONG_PRESS); this.onTabCounterLongPress(); }))
  }
  @Builder private MenuButton() {
    Button({ type: ButtonType.Circle, stateEffect: true }) {
      Stack({ alignContent: Alignment.TopEnd }) {
        SymbolGlyph($r('sys.symbol.dot_grid_1x2')).fontSize(20).fontColor([this.palette.iconPrimary])
        if (this.activeDownloadCount > 0) { Row().width(7).height(7).borderRadius(4).backgroundColor(this.palette.accent).margin({ top: -1, right: -1 }) }
      }
    }.width(this.layout.toolbarBtnSize).height(this.layout.toolbarBtnSize).backgroundColor(Color.Transparent).onClick(() => this.onMenuTap())
  }
  @Builder private StatusBadgeSlot(icon: Resource, iconSize: number, tone: 'accent' | 'success' | 'muted', isSymbol: boolean = true) {
    Stack({ alignContent: Alignment.Center }) {
      if (isSymbol) {
        SymbolGlyph(icon).fontSize(iconSize)
          .fontColor([tone === 'accent' ? this.palette.accent : (tone === 'success' ? this.palette.success : this.palette.textSecondary)])
      } else {
        Image(icon).width(iconSize).height(iconSize)
          .fillColor(tone === 'accent' ? this.palette.accent : (tone === 'success' ? this.palette.success : this.palette.textSecondary))
      }
    }.width(24).height(28).borderRadius(12).onClick(() => this.onSiteInfoTap())
  }
  @Builder private BlockedPopupBadge() {
    Row({ space: 2 }) {
      SymbolGlyph($r('sys.symbol.checkmark_shield_fill')).fontSize(12).fontColor([this.palette.danger])
      Text(this.blockedPopupCount > 9 ? '9+' : `${this.blockedPopupCount}`)
        .fontSize(11).fontWeight(FontWeight.Bold).fontColor(this.palette.danger)
    }
    .height(24).padding({ left: 6, right: 7 }).margin({ right: 2 }).borderRadius(12)
    .backgroundColor(this.palette.dangerSoftBg)
    .alignItems(VerticalAlign.Center)
    .transition(inlineRevealTransition(this.reducedMotion))
    .onClick(() => { fireHaptic(HAPTIC_TICK); this.onBlockedPopupTap(); })
  }
  @Builder private MediaSniffBadge() {
    Row({ space: 2 }) {
      SymbolGlyph($r('sys.symbol.play_fill')).fontSize(11).fontColor([this.palette.accent])
      Text(this.sniffedMediaCount > 9 ? '9+' : `${this.sniffedMediaCount}`)
        .fontSize(11).fontWeight(FontWeight.Bold).fontColor(this.palette.accent)
    }
    .height(24).padding({ left: 6, right: 7 }).margin({ right: 2 }).borderRadius(12)
    .backgroundColor(this.palette.accentSoftBg)
    .alignItems(VerticalAlign.Center)
    .transition(inlineRevealTransition(this.reducedMotion))
    .onClick(() => { fireHaptic(HAPTIC_TICK); this.onMediaSniffTap(); })
  }
  @Builder private OmniboxPill() {
    Row({ space: 2 }) {
      Stack({ alignContent: Alignment.Center }) {
        if (!this.isNewTab && this.isLoading && this.progress < 100) {
          LoadingProgress().width(17).height(17).color(this.palette.accent)
        } else if (this.isIncognito) {
          Image($r('app.media.ic_incognito')).width(15).height(15).fillColor(this.palette.textSecondary)
        } else {
          SymbolGlyph(this.getLeadingSymbol()).fontSize(15)
            .fontColor([this.isSecure() ? this.palette.success : this.palette.textSecondary])
        }
      }.width(28).height(28).margin({ left: 5 }).borderRadius(14).onClick(() => this.isNewTab ? this.onOmniboxTap() : this.onSiteInfoTap())
      Text(this.getOmniboxLabel()).fontSize(14).fontWeight(this.isNewTab ? FontWeight.Normal : FontWeight.Medium)
        .fontColor(this.isNewTab ? this.palette.textSecondary : this.palette.textPrimary).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1).margin({ left: 2 }).onClick(() => this.onOmniboxTap())
      if (!this.isNewTab) {
        if (this.blockedPopupCount > 0) {
          this.BlockedPopupBadge()
        }
        if (this.sniffedMediaCount > 0) {
          this.MediaSniffBadge()
        }
        if (this.isNarrowViewport()) {
          // On xs / <360vp viewports show at most 1 highest-priority status badge to preserve >=90vp readable host width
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
          SymbolGlyph(this.isLoading ? $r('sys.symbol.xmark') : $r('sys.symbol.arrow_clockwise'))
            .fontSize(16).fontColor([this.palette.iconPrimary])
        }.width(30).height(30).margin({ right: 4 }).backgroundColor(Color.Transparent).onClick(() => this.onReloadOrStop())
      } else { Blank().width(8) }
    }.height(38).layoutWeight(1).borderRadius(19)
      .backgroundColor(this.isFloatingGlassMode() ? this.palette.glassOmniboxBg : this.palette.omniboxBg)
      .border(this.isFloatingGlassMode()
        ? { width: 0.5, color: this.palette.isDark ? '#18FFFFFF' : '#12141416' }
        : { width: 0, color: Color.Transparent })
      .alignItems(VerticalAlign.Center)
      .translate({ x: this.omniboxDragX })
      .animation(this.isDraggingGesture ? { duration: 0 } : fastMotion(MOTION_SWIPE_SNAP, this.reducedMotion))
  }
  @Builder private ToolbarInnerRow() {
    Row({ space: 2 }) {
      if (this.shouldMirror()) { Row({ space: 2 }) { this.MenuButton(); this.TabCounterButton() }; this.OmniboxPill(); this.NavButtons() }
      else { this.NavButtons(); this.OmniboxPill(); Row({ space: 2 }) { this.TabCounterButton(); this.MenuButton() } }
    }
    .width('100%')
    .height(this.effectivePosition() === ToolbarPosition.BOTTOM_FIXED
      ? this.viewport.fixedToolbarHeight
      : (this.effectivePosition() === ToolbarPosition.BOTTOM ? this.layout.toolbarHeight + 6 : this.layout.toolbarHeight))
    .padding({
      left: this.effectivePosition() === ToolbarPosition.BOTTOM ? 8 : this.viewport.toolbarLeftPad,
      right: this.effectivePosition() === ToolbarPosition.BOTTOM ? 8 : this.viewport.toolbarRightPad
    })
    .alignItems(VerticalAlign.Center)
  }
  @Builder private TopSpecularArc(w: Length = '100%', h: Length = '40%') {
    Column()
      .width(w).height(h)
      .linearGradient({
        direction: GradientDirection.Bottom,
        colors: this.palette.isDark ? GLASS_SPECULAR_ARC_DARK : GLASS_SPECULAR_ARC_LIGHT
      })
      .hitTestBehavior(HitTestMode.None)
  }
  @Builder private TouchSheenLayer(isVerticalDock: boolean) {
    Column()
      .width(isVerticalDock ? 50 : '100%')
      .height(isVerticalDock ? this.sideDockExactHeight() : '100%')
      .radialGradient({
        center: [this.touchSheenX, this.touchSheenY],
        radius: isVerticalDock ? 68 : 96,
        colors: this.palette.isDark ? TOUCH_SHEEN_DARK : TOUCH_SHEEN_LIGHT
      })
      .opacity(this.touchSheenActive && !isReducedMotion(this.reducedMotion) && !this.isDraggingGesture && !this.isDraggingSideDock ? 1 : 0)
      .animation({ duration: this.touchSheenActive ? 110 : 240, curve: Curve.EaseOut })
      .hitTestBehavior(HitTestMode.None)
  }
  @Builder private SideCollapseButton() {
    Button({ type: ButtonType.Circle, stateEffect: true }) {
      SymbolGlyph($r('sys.symbol.xmark')).fontSize(14).fontColor([this.palette.textSecondary])
    }
    .width(32).height(32).backgroundColor(this.palette.chipBg)
    .onClick(() => { this.touchSheenActive = false; fireHaptic(HAPTIC_TICK); this.onToggleSideExpanded(false); })
  }
  @Builder private SideExpandedCapsuleContent() {
    Stack({ alignContent: Alignment.TopStart }) {
      if (!isNativeLiquidGlassSupported()) {
        this.TouchSheenLayer(false)
      }
      Row({ space: 2 }) {
        if (this.shouldMirror()) {
          this.SideCollapseButton()
          this.MenuButton()
          this.TabCounterButton()
          this.OmniboxPill()
          this.NavButtons()
        } else {
          this.NavButtons()
          this.OmniboxPill()
          this.TabCounterButton()
          this.MenuButton()
          this.SideCollapseButton()
        }
      }
      .width('100%').height(this.layout.toolbarHeight + 6)
      .padding({ left: 8, right: 8 })
      .alignItems(VerticalAlign.Center)
      if (!isNativeLiquidGlassSupported()) {
        this.TopSpecularArc('100%', '40%')
      }
      this.ProgressBarLine()
    }
    .width('100%').height('100%').borderRadius((this.layout.toolbarHeight + 6) / 2).clip(true)
  }
  private nativeBottomPad(): number {
    return Math.max(18, this.viewport.floatingBottomPad);
  }
  private bottomFloatingHostWidth(): number {
    return this.bottomHostWidthVp > 120 ? this.bottomHostWidthVp : this.layout.widthVp;
  }
  private bottomFloatingCapWidth(): number {
    const availW = Math.max(0, this.bottomFloatingHostWidth() - this.viewport.toolbarLeftPad - this.viewport.toolbarRightPad);
    return Math.min(this.layout.floatingBarMaxWidth, availW);
  }
  private bottomFloatingCapX(): number {
    const hostW = this.bottomFloatingHostWidth();
    const padL = this.viewport.toolbarLeftPad;
    const padR = this.viewport.toolbarRightPad;
    const capW = this.bottomFloatingCapWidth();
    if (this.layout.floatingBarSideAnchor && this.smartAdaptiveLayout) {
      return this.effectiveHand === 'left' ? padL : Math.max(0, hostW - padR - capW);
    }
    const availW = Math.max(0, hostW - padL - padR);
    return padL + Math.max(0, (availW - capW) / 2);
  }
  private sideExpandedNativeOffsetX(): number {
    return this.shouldMirror()
      ? (this.viewport.sideDockLeftMargin - 16)
      : -(this.viewport.sideDockRightMargin - 16);
  }
  private sideDockNativeOffsetX(): number {
    const tuckX = this.sideDockTucked() ? (this.shouldMirror() ? -14 : 14) : 0;
    const alignX = this.shouldMirror()
      ? (this.viewport.sideDockLeftMargin - 16)
      : -(this.viewport.sideDockRightMargin - 16);
    return tuckX + alignX;
  }
  @Builder private NativeSideExpandedTabBar() {
    if (deviceInfo.apiAvailable('26.0.0')) {
      Column() {
        Stack({ alignContent: Alignment.TopStart }) {
          this.SideExpandedCapsuleContent()
        }
        .width(this.viewport.sideDockExpandedMaxWidth).height(this.layout.toolbarHeight + 6)
        .borderRadius((this.layout.toolbarHeight + 6) / 2)
        .systemMaterial(getNativeFloatingBarMaterial(this.palette, this.reducedMotion, true))
        .hitTestBehavior(HitTestMode.Default)
      }
      .width('100%').height('100%')
      .alignItems(HorizontalAlign.Center)
      .padding({
        left: 16,
        right: 16,
        top: 14,
        bottom: 20
      })
      .hitTestBehavior(HitTestMode.None)
    }
  }
  @Builder private SideExpandedCapsule() {
    if (isNativeLiquidGlassSupported() && deviceInfo.sdkApiVersion >= 26) {
      if (deviceInfo.apiAvailable('26.0.0')) {
        Tabs({ barPosition: BarPosition.End }) {
          TabContent() {
            Column().width(0).height(0).hitTestBehavior(HitTestMode.None)
          }
          .tabBar(this.NativeSideExpandedTabBar())
        }
        .width(this.viewport.sideDockExpandedMaxWidth + 32)
        .height(this.layout.toolbarHeight + 6 + 34)
        .vertical(false)
        .barOverlap(true)
        .scrollable(false)
        .barHeight(this.layout.toolbarHeight + 6 + 34)
        .barBackgroundColor(Color.Transparent)
        .barBackgroundBlurStyle(BlurStyle.NONE)
        .divider(null)
        .backgroundColor(Color.Transparent)
        .translate({
          x: this.sideExpandedNativeOffsetX(),
          y: this.sideDockTopY(true) - 14
        })
        .responseRegion({
          x: 16,
          y: 14,
          width: this.viewport.sideDockExpandedMaxWidth,
          height: this.layout.toolbarHeight + 6
        })
        .hitTestBehavior(HitTestMode.None)
        .transition(this.sideExpandTransition())
      }
    } else {
      Stack({ alignContent: Alignment.TopStart }) {
        this.SideExpandedCapsuleContent()
      }
      .width(this.viewport.sideDockExpandedMaxWidth).height(this.layout.toolbarHeight + 6)
      .borderRadius((this.layout.toolbarHeight + 6) / 2)
      .attributeModifier(glassSurface(GlassSurface.FLOATING_BAR, this.palette))
      .margin({ left: this.viewport.sideDockLeftMargin, right: this.viewport.sideDockRightMargin })
      .scale({ x: this.sideExpandedScaleX(), y: this.sideExpandedScaleY() })
      .animation(this.pressSpringMotion())
      .translate({ y: this.sideDockTopY(true) })
      .hitTestBehavior(HitTestMode.Default)
      .onTouch((e: TouchEvent) => this.handleCapsuleTouch(e))
      .transition(this.sideExpandTransition())
    }
  }
  @Builder private SideVerticalDockContent() {
    Stack({ alignContent: Alignment.TopStart }) {
      if (!isNativeLiquidGlassSupported()) {
        this.TouchSheenLayer(true)
      }
      Column({ space: 4 }) {
        // On-demand top slot: Media Sniff button (0 footprint when no media captured)
        if (!this.isNewTab && this.sniffedMediaCount > 0) {
          Button({ type: ButtonType.Circle, stateEffect: true }) {
            Stack({ alignContent: Alignment.TopEnd }) {
              Stack({ alignContent: Alignment.Center }) {
                SymbolGlyph($r('sys.symbol.play_fill')).fontSize(15).fontColor([this.palette.accent])
              }.width(38).height(38)
              Text(this.sniffedMediaCount > 9 ? '9+' : `${this.sniffedMediaCount}`)
                .fontSize(9).fontWeight(FontWeight.Bold).fontColor(this.palette.onAccent)
                .padding({ left: 4, right: 4, top: 1, bottom: 1 }).borderRadius(7)
                .backgroundColor(this.palette.accent)
            }.width(38).height(38)
          }
          .width(38).height(38).backgroundColor(this.palette.accentSoftBg)
          .transition(inlineRevealTransition(this.reducedMotion))
          .onClick(() => { fireHaptic(HAPTIC_TICK); this.onMediaSniffTap(); })
        }

        // On-demand slot: Blocked Popups indicator (0 footprint when no popup blocked)
        if (!this.isNewTab && this.blockedPopupCount > 0) {
          Button({ type: ButtonType.Circle, stateEffect: true }) {
            Stack({ alignContent: Alignment.TopEnd }) {
              Stack({ alignContent: Alignment.Center }) {
                SymbolGlyph($r('sys.symbol.checkmark_shield_fill')).fontSize(15).fontColor([this.palette.warning])
              }.width(38).height(38)
              Text(this.blockedPopupCount > 9 ? '9+' : `${this.blockedPopupCount}`)
                .fontSize(9).fontWeight(FontWeight.Bold).fontColor(this.palette.onSolidBadge)
                .padding({ left: 4, right: 4, top: 1, bottom: 1 }).borderRadius(7)
                .backgroundColor(this.palette.warning)
            }.width(38).height(38)
          }
          .width(38).height(38).backgroundColor(this.palette.warningSoftBg)
          .transition(inlineRevealTransition(this.reducedMotion))
          .onClick(() => { fireHaptic(HAPTIC_TICK); this.onBlockedPopupTap(); })
        }

        // Slot 1: Search / Expand horizontal bar (LongPress -> direct Omnibox)
        Button({ type: ButtonType.Circle, stateEffect: true }) {
          Stack({ alignContent: Alignment.Center }) {
            if (this.isLoading && this.progress < 100) {
              Progress({ value: Math.max(8, this.progress), total: 100, type: ProgressType.Ring })
                .width(38).height(38).color(this.palette.onAccent).backgroundColor('rgba(255,255,255,0.22)')
                .style({ strokeWidth: 2, enableSmoothEffect: !this.reducedMotion })
            }
            if (this.isIncognito) {
              Image($r('app.media.ic_incognito')).width(17).height(17).fillColor(this.palette.onAccent)
            } else {
              SymbolGlyph($r('sys.symbol.magnifyingglass')).fontSize(17).fontColor([this.palette.onAccent])
            }
          }.width(38).height(38)
        }
        .width(38).height(38).backgroundColor(this.palette.accent)
        .shadow({
          radius: 10,
          color: this.palette.isIncognito ? '#40C58AF9' : (this.palette.isDark ? '#383CD093' : '#300F7650'),
          offsetX: 0,
          offsetY: 3
        })
        .onClick(() => { this.touchSheenActive = false; fireHaptic(HAPTIC_TICK); this.onToggleSideExpanded(true); })
        .gesture(LongPressGesture({ repeat: false, duration: 380 }).onAction(() => {
          this.clearTouchSheen();
          fireHaptic(HAPTIC_LONG_PRESS);
          this.onOmniboxTap();
        }))

        // Slot 2: Tab Counter (Tap -> Tab Switcher, LongPress -> Quick Tab Actions)
        Button({ type: ButtonType.Circle, stateEffect: true }) {
          Stack({ alignContent: Alignment.Center }) {
            Text(this.tabCount > 99 ? ':D' : `${this.tabCount}`)
              .fontSize(this.tabCount > 99 ? 9.5 : 10.5).fontWeight(FontWeight.Bold)
              .fontColor(this.tabCounterPulsing ? this.palette.accent : this.palette.iconPrimary)
              .textAlign(TextAlign.Center)
              .animation(fastMotion(MOTION_MICRO, this.reducedMotion))
          }
          .width(20).height(20).borderRadius(5)
          .backgroundColor(this.tabCounterPulsing ? this.palette.accentSoftBg : Color.Transparent)
          .border({ width: 1.7, color: this.tabCounterPulsing ? this.palette.accent : this.palette.iconPrimary })
          .scale({ x: this.tabCounterPulsing ? 1.24 : 1.0, y: this.tabCounterPulsing ? 1.24 : 1.0 })
          .animation(springSnappy(this.reducedMotion))
        }
        .width(38).height(38).backgroundColor(Color.Transparent)
        .onClick(() => this.onTabSwitcherTap())
        .gesture(LongPressGesture({ repeat: false, duration: 420 }).onAction(() => {
          this.clearTouchSheen();
          fireHaptic(HAPTIC_LONG_PRESS);
          this.onTabCounterLongPress();
        }))

        // Slot 3: More Menu (with active download dot)
        Button({ type: ButtonType.Circle, stateEffect: true }) {
          Stack({ alignContent: Alignment.TopEnd }) {
            SymbolGlyph($r('sys.symbol.dot_grid_1x2')).fontSize(20).fontColor([this.palette.iconPrimary])
            if (this.activeDownloadCount > 0) {
              Row().width(7).height(7).borderRadius(4).backgroundColor(this.palette.accent).margin({ top: -1, right: -1 })
            }
          }
        }
        .width(38).height(38).backgroundColor(Color.Transparent)
        .onClick(() => this.onMenuTap())
      }
      .width(50).padding({ top: 6, bottom: 6 }).alignItems(HorizontalAlign.Center)
      if (!isNativeLiquidGlassSupported()) {
        this.TopSpecularArc(50, 26)
      }
    }
    .width(50).borderRadius(25).clip(true)
  }
  @Builder private NativeSideVerticalTabBar() {
    if (deviceInfo.apiAvailable('26.0.0')) {
      Stack({ alignContent: Alignment.Center }) {
        Stack({ alignContent: Alignment.TopStart }) {
          this.SideVerticalDockContent()
        }
        .width(50).borderRadius(25)
        .systemMaterial(getNativeFloatingBarMaterial(this.palette, this.reducedMotion, !this.sideDockTucked()))
        .hitTestBehavior(HitTestMode.Default)
        .parallelGesture(
          PanGesture({ direction: PanDirection.Vertical, distance: 12 })
            .onActionStart(() => {
              this.clearTouchSheen();
              this.isDraggingSideDock = true;
              this.sideDragOffsetY = 0;
            })
            .onActionUpdate((e: GestureEvent) => {
              if (!e) { return; }
              this.sideDragOffsetY = e.offsetY;
            })
            .onActionEnd(() => {
              const b = this.sideDockBounds(false);
              const span = Math.max(1, b[1] - b[0]);
              const finalY = this.sideDockTopY(false);
              const nextRatio = Math.max(SIDE_DOCK_RATIO_MIN, Math.min(SIDE_DOCK_RATIO_MAX, (finalY - b[0]) / span));
              this.sideDragOffsetY = 0;
              this.isDraggingSideDock = false;
              fireHaptic(HAPTIC_TICK);
              this.onSideDockRatioYChange(nextRatio);
            })
            .onActionCancel(() => {
              this.sideDragOffsetY = 0;
              this.isDraggingSideDock = false;
            })
        )
      }
      .width('100%').height('100%').padding({ left: 16, right: 16, top: 14, bottom: 20 })
      .hitTestBehavior(HitTestMode.None)
    }
  }
  @Builder private SideVerticalDock() {
    if (isNativeLiquidGlassSupported() && deviceInfo.sdkApiVersion >= 26) {
      if (deviceInfo.apiAvailable('26.0.0')) {
        Tabs({ barPosition: BarPosition.End }) {
          TabContent() {
            Column().width(0).height(0).hitTestBehavior(HitTestMode.None)
          }
          .tabBar(this.NativeSideVerticalTabBar())
        }
        .width(50 + 32)
        .height(this.sideDockExactHeight() + 34)
        .vertical(false)
        .barOverlap(true)
        .scrollable(false)
        .barHeight(this.sideDockExactHeight() + 34)
        .barBackgroundColor(Color.Transparent)
        .barBackgroundBlurStyle(BlurStyle.NONE)
        .divider(null)
        .backgroundColor(Color.Transparent)
        .opacity(this.sideDockTucked() ? 0.42 : 1.0)
        .scale({ x: this.sideDockTucked() ? 0.90 : 1.0, y: this.sideDockTucked() ? 0.90 : 1.0 })
        .translate({
          x: this.sideDockNativeOffsetX(),
          y: this.sideDockTopY(false) - 14
        })
        .responseRegion({
          x: 16,
          y: 14,
          width: 50,
          height: this.sideDockExactHeight()
        })
        .hitTestBehavior(HitTestMode.None)
        .animation(this.isDraggingSideDock ? { duration: 0 } : springSmooth(this.reducedMotion))
      }
    } else {
      Stack({ alignContent: Alignment.TopStart }) {
        this.SideVerticalDockContent()
      }
      .width(50).borderRadius(25)
      .attributeModifier(glassSurface(GlassSurface.FLOATING_BAR, this.palette, {
        shadowRadius: this.sideDockTucked() ? 8 : 20
      }))
      .margin({ left: this.viewport.sideDockLeftMargin, right: this.viewport.sideDockRightMargin })
      .opacity(this.sideDockTucked() ? 0.42 : 1.0)
      .scale({ x: this.sideDockScaleX(), y: this.sideDockScaleY() })
      .translate({
        x: this.sideDockTucked() ? (this.shouldMirror() ? -14 : 14) : 0,
        y: this.sideDockTopY(false)
      })
      .hitTestBehavior(HitTestMode.Default)
      .onTouch((e: TouchEvent) => this.handleCapsuleTouch(e))
      .animation(this.isDraggingSideDock ? { duration: 0 } : springSmooth(this.reducedMotion))
      .parallelGesture(
        PanGesture({ direction: PanDirection.Vertical, distance: 12 })
          .onActionStart(() => {
            this.clearTouchSheen();
            this.isDraggingSideDock = true;
            this.sideDragOffsetY = 0;
          })
          .onActionUpdate((e: GestureEvent) => {
            if (!e) { return; }
            this.sideDragOffsetY = e.offsetY;
          })
          .onActionEnd(() => {
            const b = this.sideDockBounds(false);
            const span = Math.max(1, b[1] - b[0]);
            const finalY = this.sideDockTopY(false);
            const nextRatio = Math.max(SIDE_DOCK_RATIO_MIN, Math.min(SIDE_DOCK_RATIO_MAX, (finalY - b[0]) / span));
            this.sideDragOffsetY = 0;
            this.isDraggingSideDock = false;
            fireHaptic(HAPTIC_TICK);
            this.onSideDockRatioYChange(nextRatio);
          })
          .onActionCancel(() => {
            this.sideDragOffsetY = 0;
            this.isDraggingSideDock = false;
          })
      )
    }
  }
  @Builder private NativeBottomFloatingTabBar() {
    if (deviceInfo.apiAvailable('26.0.0')) {
      Column() {
        Stack({ alignContent: Alignment.TopStart }) {
          Stack({ alignContent: Alignment.TopStart }) {
            this.ToolbarInnerRow()
            this.ProgressBarLine()
          }
          .width('100%').height('100%').borderRadius((this.layout.toolbarHeight + 6) / 2).clip(true)
        }
        .width('100%').constraintSize({ maxWidth: this.layout.floatingBarMaxWidth }).height(this.layout.toolbarHeight + 6)
        .borderRadius((this.layout.toolbarHeight + 6) / 2)
        .systemMaterial(getNativeFloatingBarMaterial(this.palette, this.reducedMotion, true))
        .scale({ x: this.pullSwitcherReady ? 1.02 : 1.0, y: this.pullSwitcherReady ? 1.02 : 1.0 })
        .animation(this.pressSpringMotion())
        .hitTestBehavior(this.isVisible ? HitTestMode.Default : HitTestMode.None)
        .parallelGesture(
          PanGesture({ direction: PanDirection.All, distance: 6 })
            .onActionStart(() => this.handlePanStart())
            .onActionUpdate((e: GestureEvent) => this.handlePanUpdate(e))
            .onActionEnd((e: GestureEvent) => this.handlePanEnd(e))
            .onActionCancel(() => this.handlePanCancel())
        )
      }
      .width('100%').height('100%')
      .alignItems(this.layout.floatingBarSideAnchor && this.smartAdaptiveLayout ? (this.effectiveHand === 'left' ? HorizontalAlign.Start : HorizontalAlign.End) : HorizontalAlign.Center)
      .padding({
        left: this.viewport.toolbarLeftPad,
        right: this.viewport.toolbarRightPad,
        top: 14,
        bottom: this.nativeBottomPad()
      })
      .hitTestBehavior(HitTestMode.None)
    }
  }
  @Builder private ProgressBarLine() {
    Progress({ value: Math.max(6, Math.min(100, this.progress)), total: 100, type: ProgressType.Linear })
      .width('100%').height(2.5)
      .color(this.palette.progressColor)
      .backgroundColor(Color.Transparent)
      .style({ strokeWidth: 2.5, enableSmoothEffect: !this.reducedMotion })
      .opacity(this.isLoading && this.progress < 100 ? 1 : 0)
      .animation(fastMotion(MOTION_STANDARD, this.reducedMotion))
      .hitTestBehavior(HitTestMode.None)
  }

  build() {
    if (this.effectivePosition() === ToolbarPosition.SIDE_FLOATING) {
      Stack({ alignContent: this.shouldMirror() ? Alignment.TopStart : Alignment.TopEnd }) {
        if (this.sideExpanded) {
          this.SideExpandedCapsule()
        } else {
          this.SideVerticalDock()
        }
      }
      .width('100%').height('100%')
      .onAreaChange((_o: Area, n: Area) => {
        const h = Number(n.height);
        if (!isNaN(h) && h > 120 && Math.abs(h - this.sideContainerHeightVp) >= 2) {
          this.sideContainerHeightVp = h;
        }
      })
      .hitTestBehavior(HitTestMode.None)
    } else if (this.effectivePosition() === ToolbarPosition.TOP) {
      Stack({ alignContent: Alignment.Bottom }) {
        Column() {
          Stack({ alignContent: Alignment.BottomStart }) {
            this.ToolbarInnerRow()
            Divider().strokeWidth(0.5).color(this.palette.divider)
            this.ProgressBarLine()
          }.width('100%')
        }
        .width('100%').backgroundColor(this.palette.toolbarBg)
        .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP])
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
    } else if (this.effectivePosition() === ToolbarPosition.BOTTOM_FIXED) {
      Stack({ alignContent: Alignment.Top }) {
        Column() {
          Stack({ alignContent: Alignment.TopStart }) {
            Divider().strokeWidth(0.5).color(this.palette.divider)
            this.ToolbarInnerRow()
            this.ProgressBarLine()
          }.width('100%')
        }
        .width('100%').backgroundColor(this.palette.toolbarBg)
        .expandSafeArea([SafeAreaType.SYSTEM], this.viewport.toolbarExpandBottom ? [SafeAreaEdge.BOTTOM] : [])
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
    } else {
      Stack({ alignContent: Alignment.Top }) {
        if (isNativeLiquidGlassSupported() && deviceInfo.sdkApiVersion >= 26) {
          if (deviceInfo.apiAvailable('26.0.0')) {
            Tabs({ barPosition: BarPosition.End }) {
              TabContent() {
                Column().width(0).height(0).hitTestBehavior(HitTestMode.None)
              }
              .tabBar(this.NativeBottomFloatingTabBar())
            }
            .width('100%')
            .height(this.layout.toolbarHeight + 6 + 14 + this.nativeBottomPad())
            .vertical(false)
            .barOverlap(true)
            .scrollable(false)
            .barHeight(this.layout.toolbarHeight + 6 + 14 + this.nativeBottomPad())
            .barBackgroundColor(Color.Transparent)
            .barBackgroundBlurStyle(BlurStyle.NONE)
            .divider(null)
            .backgroundColor(Color.Transparent)
            .margin({ bottom: this.viewport.floatingBottomPad - this.nativeBottomPad() })
            .responseRegion(this.isVisible
              ? {
                  x: this.bottomFloatingCapX(),
                  y: 14,
                  width: this.bottomFloatingCapWidth(),
                  height: this.layout.toolbarHeight + 6
                }
              : { x: 0, y: 0, width: 0, height: 0 })
            .hitTestBehavior(this.isVisible ? HitTestMode.None : HitTestMode.BLOCK_DESCENDANTS)
          }
        } else {
          Column() {
            Stack({ alignContent: Alignment.TopStart }) {
              Stack({ alignContent: Alignment.TopStart }) {
                this.TouchSheenLayer(false)
                this.ToolbarInnerRow()
                this.TopSpecularArc('100%', '40%')
                this.ProgressBarLine()
              }
              .width('100%').height('100%').borderRadius((this.layout.toolbarHeight + 6) / 2).clip(true)
            }
            .width('100%').constraintSize({ maxWidth: this.layout.floatingBarMaxWidth }).height(this.layout.toolbarHeight + 6)
            .borderRadius((this.layout.toolbarHeight + 6) / 2)
            .attributeModifier(glassSurface(GlassSurface.FLOATING_BAR, this.palette))
            .scale({ x: this.floatingBarScaleX(), y: this.floatingBarScaleY() })
            .animation(this.pressSpringMotion())
            .hitTestBehavior(this.isVisible ? HitTestMode.Default : HitTestMode.None)
            .onTouch((e: TouchEvent) => this.handleCapsuleTouch(e))
            .parallelGesture(
              PanGesture({ direction: PanDirection.All, distance: 6 })
                .onActionStart(() => this.handlePanStart())
                .onActionUpdate((e: GestureEvent) => this.handlePanUpdate(e))
                .onActionEnd((e: GestureEvent) => this.handlePanEnd(e))
                .onActionCancel(() => this.handlePanCancel())
            )
          }
          .width('100%')
          .alignItems(this.layout.floatingBarSideAnchor && this.smartAdaptiveLayout ? (this.effectiveHand === 'left' ? HorizontalAlign.Start : HorizontalAlign.End) : HorizontalAlign.Center)
          .padding({ left: this.viewport.toolbarLeftPad, right: this.viewport.toolbarRightPad, bottom: this.viewport.floatingBottomPad })
          .hitTestBehavior(HitTestMode.None)
        }
        this.PullSwitcherHintPill()
      }
      .width('100%').translate({ y: this.getTranslateY() })
      .scale({ x: this.isVisible ? 1 : 0.94, y: this.isVisible ? 1 : 0.94 }).opacity(this.isVisible ? 1 : 0)
      .onAreaChange((_o: Area, n: Area) => {
        const w = Number(n.width);
        if (!isNaN(w) && w > 120 && Math.abs(w - this.bottomHostWidthVp) >= 1) {
          this.bottomHostWidthVp = w;
        }
      })
      .hitTestBehavior(HitTestMode.None)
      .animation(this.isDraggingGesture ? { duration: 0 } : springSmooth(this.reducedMotion))
    }
  }
}
