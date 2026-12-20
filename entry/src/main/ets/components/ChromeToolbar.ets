import { SIDE_DOCK_RATIO_MAX, SIDE_DOCK_RATIO_MIN, ToolbarPosition } from '../model/BrowserTypes';
import {
  ChromeViewportMetrics, createDefaultLayoutMetrics, createDefaultWindowSafeInsets,
  LayoutMetrics, resolveChromeViewportMetrics
} from '../model/LayoutMetrics';
import {
  BrowserPalette, fastMotion, fireHaptic, HAPTIC_LONG_PRESS, HAPTIC_THRESHOLD, HAPTIC_TICK,
  inlineRevealTransition, MOTION_MICRO, MOTION_SHEET, MOTION_STANDARD, MOTION_SWIPE_SNAP
} from '../theme/BrowserTheme';
import { GlassSurface, glassSurface } from '../theme/GlassMaterial';
import { UrlHelper } from '../engine/UrlHelper';
import { GestureController } from '../engine/GestureController';
import { GripHand } from '../services/GripAwarenessService';

const DEFAULT_VIEWPORT: ChromeViewportMetrics = resolveChromeViewportMetrics(
  createDefaultLayoutMetrics(), createDefaultWindowSafeInsets(), ToolbarPosition.BOTTOM, true, true, true, false, false
);

@Component
export struct ChromeToolbar {
  @Prop palette: BrowserPalette;
  @Prop toolbarPosition: ToolbarPosition = ToolbarPosition.BOTTOM;
  @Prop isVisible: boolean = true;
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
  @Prop sideExpanded: boolean = false;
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
    return this.palette.isDark ? '#CC8AB4F8' : '#CC1A73E8';
  }
  private shouldMirror(): boolean { return this.smartAdaptiveLayout && this.effectiveHand === 'left'; }
  private sideDockCollapsedHeight(): number {
    let h = 132;
    if (!this.isNewTab && this.sniffedMediaCount > 0) { h += 42; }
    if (!this.isNewTab && this.blockedPopupCount > 0) { h += 42; }
    return h;
  }
  private sideDockBounds(expanded: boolean): [number, number] {
    const minY = 16;
    const dockH = expanded ? (this.layout.toolbarHeight + 2) : this.sideDockCollapsedHeight();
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
      .animation(fastMotion(MOTION_SHEET, false));
  }
  private isSecure(): boolean { return !this.isNewTab && !this.isIncognito && UrlHelper.isSecureUrl(this.currentUrl); }
  private isNarrowViewport(): boolean { return this.layout.widthBp === 'xs' || this.layout.widthVp < 360; }
  private getOmniboxLabel(): string {
    return (this.isNewTab || this.currentUrl.length === 0)
      ? (this.isIncognito ? '无痕搜索或输入网址' : '搜索或输入网址')
      : UrlHelper.formatDisplayHost(this.currentUrl);
  }
  private getLeadingIcon(): Resource {
    return this.isIncognito
      ? $r('app.media.ic_incognito')
      : (this.isNewTab ? $r('app.media.ic_search') : (UrlHelper.isSecureUrl(this.currentUrl) ? $r('app.media.ic_lock') : $r('app.media.ic_globe')));
  }
  private getTranslateY(): number {
    if (!this.isVisible) { return this.viewport.toolbarHideTranslateY; }
    return this.toolbarDragY * (this.toolbarPosition === ToolbarPosition.BOTTOM ? 0.55 : 0.35);
  }
  private resetDragState(): void {
    this.isDraggingGesture = false; this.omniboxDragX = 0; this.toolbarDragY = 0;
    this.pullSwitcherProgress = 0; this.pullSwitcherReady = false; this.hapticFired = false;
  }
  private handlePanStart(): void { this.resetDragState(); this.isDraggingGesture = true; this.gestureController.onPanStart(this.toolbarPosition); }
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
        Image(this.toolbarPosition === ToolbarPosition.TOP ? $r('app.media.ic_chevron_down') : $r('app.media.ic_chevron_up'))
          .width(14).height(14).fillColor(this.pullSwitcherReady ? this.palette.onAccent : this.palette.accent)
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
      .animation(fastMotion(MOTION_MICRO, this.reducedMotion))
    }
  }

  @Builder private NavButtons() {
    Row({ space: 2 }) {
      Button({ type: ButtonType.Circle, stateEffect: true }) {
        Image($r('app.media.ic_back')).width(20).height(20).fillColor(this.canGoBack ? this.palette.iconPrimary : this.palette.iconDisabled)
      }.width(this.layout.toolbarBtnSize).height(this.layout.toolbarBtnSize).backgroundColor(Color.Transparent).enabled(this.canGoBack).onClick(() => this.onBack())
        .gesture(LongPressGesture({ repeat: false, duration: 420 }).onAction(() => { if (this.canGoBack) { fireHaptic(HAPTIC_LONG_PRESS); this.onBackLongPress(); } }))
      Button({ type: ButtonType.Circle, stateEffect: true }) {
        Image($r('app.media.ic_forward')).width(20).height(20).fillColor(this.canGoForward ? this.palette.iconPrimary : this.palette.iconDisabled)
      }.width(this.layout.toolbarBtnSize).height(this.layout.toolbarBtnSize).backgroundColor(Color.Transparent).enabled(this.canGoForward).onClick(() => this.onForward())
        .gesture(LongPressGesture({ repeat: false, duration: 420 }).onAction(() => { if (this.canGoForward) { fireHaptic(HAPTIC_LONG_PRESS); this.onForwardLongPress(); } }))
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
      .animation(fastMotion(MOTION_STANDARD, this.reducedMotion))
    }.width(this.layout.toolbarBtnSize).height(this.layout.toolbarBtnSize).backgroundColor(Color.Transparent).onClick(() => this.onTabSwitcherTap())
      .gesture(LongPressGesture({ repeat: false, duration: 420 }).onAction(() => { fireHaptic(HAPTIC_LONG_PRESS); this.onTabCounterLongPress(); }))
  }
  @Builder private MenuButton() {
    Button({ type: ButtonType.Circle, stateEffect: true }) {
      Stack({ alignContent: Alignment.TopEnd }) {
        Image($r('app.media.ic_more')).width(20).height(20).fillColor(this.palette.iconPrimary)
        if (this.activeDownloadCount > 0) { Row().width(7).height(7).borderRadius(4).backgroundColor(this.palette.accent).margin({ top: -1, right: -1 }) }
      }
    }.width(this.layout.toolbarBtnSize).height(this.layout.toolbarBtnSize).backgroundColor(Color.Transparent).onClick(() => this.onMenuTap())
  }
  @Builder private StatusBadgeSlot(icon: Resource, iconSize: number, tone: 'accent' | 'success' | 'muted') {
    Stack({ alignContent: Alignment.Center }) {
      Image(icon).width(iconSize).height(iconSize)
        .fillColor(tone === 'accent' ? this.palette.accent : (tone === 'success' ? this.palette.success : this.palette.textSecondary))
    }.width(24).height(28).borderRadius(12).onClick(() => this.onSiteInfoTap())
  }
  @Builder private BlockedPopupBadge() {
    Row({ space: 2 }) {
      Image($r('app.media.ic_shield')).width(11).height(11).fillColor(this.palette.danger)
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
      Image($r('app.media.ic_play')).width(11).height(11).fillColor(this.palette.accent)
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
        Image(this.getLeadingIcon()).width(15).height(15).fillColor(this.isSecure() ? this.palette.success : this.palette.textSecondary)
      }.width(28).height(28).margin({ left: 4 }).borderRadius(14).onClick(() => this.isNewTab ? this.onOmniboxTap() : this.onSiteInfoTap())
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
            if (this.isReaderMode) { this.StatusBadgeSlot($r('app.media.ic_reader'), 14, 'accent') }
            else if (this.isMuted) { this.StatusBadgeSlot($r('app.media.ic_volume_off'), 14, 'muted') }
            else if (this.isDesktopMode) { this.StatusBadgeSlot($r('app.media.ic_desktop'), 14, 'accent') }
          }
        } else {
          if (this.isReaderMode) { this.StatusBadgeSlot($r('app.media.ic_reader'), 14, 'accent') }
          else if (this.blockedCount > 0 && this.sniffedMediaCount === 0 && this.blockedPopupCount === 0) {
            this.StatusBadgeSlot($r('app.media.ic_shield'), 13, 'success')
          }
          if (this.isMuted) { this.StatusBadgeSlot($r('app.media.ic_volume_off'), 14, 'muted') }
          if (this.isDesktopMode) { this.StatusBadgeSlot($r('app.media.ic_desktop'), 14, 'accent') }
        }
        Button({ type: ButtonType.Circle, stateEffect: true }) {
          Image(this.isLoading ? $r('app.media.ic_close') : $r('app.media.ic_refresh')).width(16).height(16).fillColor(this.palette.iconPrimary)
        }.width(30).height(30).margin({ right: 3 }).backgroundColor(Color.Transparent).onClick(() => this.onReloadOrStop())
      } else { Blank().width(8) }
    }.height(36).layoutWeight(1).borderRadius(18)
      .backgroundColor(this.isFloatingGlassMode() ? this.palette.glassOmniboxBg : this.palette.omniboxBg)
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
    .height(this.effectivePosition() === ToolbarPosition.BOTTOM_FIXED ? this.viewport.fixedToolbarHeight : this.layout.toolbarHeight)
    .padding({
      left: this.effectivePosition() === ToolbarPosition.BOTTOM ? 6 : this.viewport.toolbarLeftPad,
      right: this.effectivePosition() === ToolbarPosition.BOTTOM ? 6 : this.viewport.toolbarRightPad
    })
    .alignItems(VerticalAlign.Center)
  }
  @Builder private SideCollapseButton() {
    Button({ type: ButtonType.Circle, stateEffect: true }) {
      Image($r('app.media.ic_close')).width(15).height(15).fillColor(this.palette.textSecondary)
    }
    .width(32).height(32).backgroundColor(this.palette.chipBg)
    .onClick(() => { fireHaptic(HAPTIC_TICK); this.onToggleSideExpanded(false); })
  }
  @Builder private SideExpandedCapsule() {
    Stack({ alignContent: Alignment.TopStart }) {
      Stack({ alignContent: Alignment.TopStart }) {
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
        .width('100%').height(this.layout.toolbarHeight + 2)
        .padding({ left: 8, right: 8 })
        .alignItems(VerticalAlign.Center)
        this.ProgressBarLine()
      }
      .width('100%').height('100%').borderRadius((this.layout.toolbarHeight + 2) / 2).clip(true)
    }
    .width(this.viewport.sideDockExpandedMaxWidth).height(this.layout.toolbarHeight + 2)
    .borderRadius((this.layout.toolbarHeight + 2) / 2)
    .attributeModifier(glassSurface(GlassSurface.FLOATING_BAR, this.palette))
    .margin({ left: this.viewport.sideDockLeftMargin, right: this.viewport.sideDockRightMargin })
    .translate({ y: this.sideDockTopY(true) })
    .hitTestBehavior(HitTestMode.Default)
    .transition(this.sideExpandTransition())
  }
  @Builder private SideVerticalDock() {
    Column({ space: 4 }) {
      // On-demand top slot: Media Sniff button (0 footprint when no media captured)
      if (!this.isNewTab && this.sniffedMediaCount > 0) {
        Button({ type: ButtonType.Circle, stateEffect: true }) {
          Stack({ alignContent: Alignment.TopEnd }) {
            Stack({ alignContent: Alignment.Center }) {
              Image($r('app.media.ic_play')).width(15).height(15).fillColor(this.palette.accent)
            }.width(36).height(36)
            Text(this.sniffedMediaCount > 9 ? '9+' : `${this.sniffedMediaCount}`)
              .fontSize(9).fontWeight(FontWeight.Bold).fontColor(this.palette.onAccent)
              .padding({ left: 4, right: 4, top: 1, bottom: 1 }).borderRadius(7)
              .backgroundColor(this.palette.accent)
          }.width(36).height(36)
        }
        .width(36).height(36).backgroundColor(this.palette.accentSoftBg)
        .transition(inlineRevealTransition(this.reducedMotion))
        .onClick(() => { fireHaptic(HAPTIC_TICK); this.onMediaSniffTap(); })
      }

      // On-demand slot: Blocked Popups indicator (0 footprint when no popup blocked)
      if (!this.isNewTab && this.blockedPopupCount > 0) {
        Button({ type: ButtonType.Circle, stateEffect: true }) {
          Stack({ alignContent: Alignment.TopEnd }) {
            Stack({ alignContent: Alignment.Center }) {
              Image($r('app.media.ic_shield')).width(15).height(15).fillColor(this.palette.warning)
            }.width(36).height(36)
            Text(this.blockedPopupCount > 9 ? '9+' : `${this.blockedPopupCount}`)
              .fontSize(9).fontWeight(FontWeight.Bold).fontColor(this.palette.onSolidBadge)
              .padding({ left: 4, right: 4, top: 1, bottom: 1 }).borderRadius(7)
              .backgroundColor(this.palette.warning)
          }.width(36).height(36)
        }
        .width(36).height(36).backgroundColor(this.palette.warningSoftBg)
        .transition(inlineRevealTransition(this.reducedMotion))
        .onClick(() => { fireHaptic(HAPTIC_TICK); this.onBlockedPopupTap(); })
      }

      // Slot 1: Search / Expand horizontal bar (LongPress -> direct Omnibox)
      Button({ type: ButtonType.Circle, stateEffect: true }) {
        Stack({ alignContent: Alignment.Center }) {
          if (this.isLoading && this.progress < 100) {
            Progress({ value: Math.max(8, this.progress), total: 100, type: ProgressType.Ring })
              .width(36).height(36).color(this.palette.onAccent).backgroundColor('rgba(255,255,255,0.22)')
              .style({ strokeWidth: 2 })
          }
          Image(this.isIncognito ? $r('app.media.ic_incognito') : $r('app.media.ic_search'))
            .width(17).height(17).fillColor(this.palette.onAccent)
        }.width(36).height(36)
      }
      .width(36).height(36).backgroundColor(this.palette.accent)
      .onClick(() => { fireHaptic(HAPTIC_TICK); this.onToggleSideExpanded(true); })
      .gesture(LongPressGesture({ repeat: false, duration: 380 }).onAction(() => {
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
        .width(19).height(19).borderRadius(5)
        .backgroundColor(this.tabCounterPulsing ? this.palette.accentSoftBg : Color.Transparent)
        .border({ width: 1.7, color: this.tabCounterPulsing ? this.palette.accent : this.palette.iconPrimary })
        .scale({ x: this.tabCounterPulsing ? 1.24 : 1.0, y: this.tabCounterPulsing ? 1.24 : 1.0 })
        .animation(fastMotion(MOTION_STANDARD, this.reducedMotion))
      }
      .width(36).height(36).backgroundColor(Color.Transparent)
      .onClick(() => this.onTabSwitcherTap())
      .gesture(LongPressGesture({ repeat: false, duration: 420 }).onAction(() => {
        fireHaptic(HAPTIC_LONG_PRESS);
        this.onTabCounterLongPress();
      }))

      // Slot 3: More Menu (with active download dot)
      Button({ type: ButtonType.Circle, stateEffect: true }) {
        Stack({ alignContent: Alignment.TopEnd }) {
          Image($r('app.media.ic_more')).width(18).height(18).fillColor(this.palette.iconPrimary)
          if (this.activeDownloadCount > 0) {
            Row().width(7).height(7).borderRadius(4).backgroundColor(this.palette.accent).margin({ top: -1, right: -1 })
          }
        }
      }
      .width(36).height(36).backgroundColor(Color.Transparent)
      .onClick(() => this.onMenuTap())
    }
    .width(44).padding({ top: 5, bottom: 5 }).borderRadius(22).alignItems(HorizontalAlign.Center)
    .attributeModifier(glassSurface(GlassSurface.FLOATING_BAR, this.palette, {
      shadowRadius: this.sideDockTucked() ? 8 : 20
    }))
    .margin({ left: this.viewport.sideDockLeftMargin, right: this.viewport.sideDockRightMargin })
    .opacity(this.sideDockTucked() ? 0.42 : 1.0)
    .scale({ x: this.sideDockTucked() ? 0.90 : 1.0, y: this.sideDockTucked() ? 0.90 : 1.0 })
    .translate({
      x: this.sideDockTucked() ? (this.shouldMirror() ? -14 : 14) : 0,
      y: this.sideDockTopY(false)
    })
    .hitTestBehavior(HitTestMode.Default)
    .animation(this.isDraggingSideDock ? { duration: 0 } : fastMotion(MOTION_SHEET, this.reducedMotion))
    .parallelGesture(
      PanGesture({ direction: PanDirection.Vertical, distance: 12 })
        .onActionStart(() => {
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
  @Builder private ProgressBarLine() {
    Row() {
      Row().width(`${Math.max(6, Math.min(100, this.progress))}%`).height(2.5).backgroundColor(this.palette.progressColor)
        .animation(fastMotion(MOTION_MICRO, this.reducedMotion))
    }.width('100%').height(2.5).opacity(this.isLoading && this.progress < 100 ? 1 : 0)
      .animation(fastMotion(MOTION_STANDARD, this.reducedMotion))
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
      .animation(this.isDraggingGesture ? { duration: 0 } : fastMotion(MOTION_SHEET, this.reducedMotion))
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
      .animation(this.isDraggingGesture ? { duration: 0 } : fastMotion(MOTION_SHEET, this.reducedMotion))
    } else {
      Stack({ alignContent: Alignment.Top }) {
        Column() {
          Stack({ alignContent: Alignment.TopStart }) {
            Stack({ alignContent: Alignment.TopStart }) {
              this.ToolbarInnerRow()
              this.ProgressBarLine()
            }
            .width('100%').height('100%').borderRadius((this.layout.toolbarHeight + 2) / 2).clip(true)
          }
          .width('100%').constraintSize({ maxWidth: this.layout.floatingBarMaxWidth }).height(this.layout.toolbarHeight + 2)
          .borderRadius((this.layout.toolbarHeight + 2) / 2)
          .attributeModifier(glassSurface(GlassSurface.FLOATING_BAR, this.palette))
          .scale({ x: this.pullSwitcherReady ? 1.02 : 1, y: this.pullSwitcherReady ? 1.02 : 1 })
          .hitTestBehavior(this.isVisible ? HitTestMode.Default : HitTestMode.None)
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
        this.PullSwitcherHintPill()
      }
      .width('100%').translate({ y: this.getTranslateY() })
      .scale({ x: this.isVisible ? 1 : 0.94, y: this.isVisible ? 1 : 0.94 }).opacity(this.isVisible ? 1 : 0)
      .hitTestBehavior(HitTestMode.None)
      .animation(this.isDraggingGesture ? { duration: 0 } : fastMotion(MOTION_SHEET, this.reducedMotion))
    }
  }
}
