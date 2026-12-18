import { vibrator } from '@kit.SensorServiceKit';
import { ToolbarPosition } from '../model/BrowserTypes';
import { createDefaultLayoutMetrics, LayoutMetrics } from '../model/LayoutMetrics';
import { BrowserPalette } from '../theme/BrowserTheme';
import { UrlHelper } from '../engine/UrlHelper';
import { GestureController } from '../engine/GestureController';
import { GripHand } from '../services/GripAwarenessService';

@Component
export struct ChromeToolbar {
  @Prop palette: BrowserPalette;
  @Prop toolbarPosition: ToolbarPosition = ToolbarPosition.BOTTOM;
  @Prop isVisible: boolean = true;
  @Prop topAvoidHeight: number = 36;
  @Prop bottomAvoidHeight: number = 16;
  @Prop currentUrl: string = '';
  @Prop isNewTab: boolean = true;
  @Prop isLoading: boolean = false;
  @Prop progress: number = 0;
  @Prop canGoBack: boolean = false;
  @Prop canGoForward: boolean = false;
  @Prop tabCount: number = 1;
  @Prop isIncognito: boolean = false;
  @Prop isDesktopMode: boolean = false;
  @Prop isReaderMode: boolean = false;
  @Prop isMuted: boolean = false;
  @Prop blockedCount: number = 0;
  @Prop activeDownloadCount: number = 0;
  @Prop effectiveHand: GripHand = 'right';
  @Prop smartAdaptiveLayout: boolean = true;
  @Prop isFoldExpanded: boolean = false;
  @Prop layout: LayoutMetrics = createDefaultLayoutMetrics();

  @State omniboxDragX: number = 0;
  @State toolbarDragY: number = 0;
  @State isDraggingGesture: boolean = false;
  @State pullSwitcherProgress: number = 0;
  @State pullSwitcherReady: boolean = false;

  private gestureController: GestureController = new GestureController();
  private hapticFired: boolean = false;

  onBack: () => void = () => {};
  onForward: () => void = () => {};
  onBackLongPress: () => void = () => {};
  onForwardLongPress: () => void = () => {};
  onReloadOrStop: () => void = () => {};
  onOmniboxTap: () => void = () => {};
  onSiteInfoTap: () => void = () => {};
  onTabSwitcherTap: () => void = () => {};
  onTabCounterLongPress: () => void = () => {};
  onSwipeSwitchTab: (delta: number) => void = () => {};
  onMenuTap: () => void = () => {};

  private shouldMirror(): boolean { return this.smartAdaptiveLayout && this.effectiveHand === 'left'; }
  private isSecure(): boolean { return !this.isNewTab && !this.isIncognito && UrlHelper.isSecureUrl(this.currentUrl); }
  private getOmniboxLabel(): string {
    return (this.isNewTab || this.currentUrl.length === 0)
      ? (this.isIncognito ? '无痕搜索或输入网址' : '搜索或输入网址')
      : UrlHelper.formatDisplayHost(this.currentUrl);
  }
  private getLeadingIcon(): Resource {
    if (this.isIncognito) { return $r('app.media.ic_incognito'); }
    if (this.isNewTab) { return $r('app.media.ic_search'); }
    return UrlHelper.isSecureUrl(this.currentUrl) ? $r('app.media.ic_lock') : $r('app.media.ic_globe');
  }
  private getTranslateY(): number {
    if (!this.isVisible) {
      return this.toolbarPosition === ToolbarPosition.TOP ? -(this.topAvoidHeight + this.layout.toolbarHeight) : this.bottomAvoidHeight + 92;
    }
    return this.toolbarDragY * (this.toolbarPosition === ToolbarPosition.TOP ? 0.35 : 0.55);
  }

  private fireLightHaptic(): void {
    try { vibrator.startVibration({ type: 'time', duration: 12 }, { id: 0, usage: 'touch' }).catch(() => {}); } catch (_e) {}
  }

  private handlePanStart(): void {
    this.isDraggingGesture = true;
    this.hapticFired = false;
    this.pullSwitcherProgress = 0;
    this.pullSwitcherReady = false;
    this.gestureController.onPanStart(this.toolbarPosition);
  }

  private handlePanUpdate(event: GestureEvent): void {
    if (!event) { return; }
    const res = this.gestureController.onPanUpdate(event.offsetX, event.offsetY, this.toolbarPosition);
    this.omniboxDragX = res.dragOffsetX;
    this.toolbarDragY = res.dragOffsetY;
    const isVertical = this.gestureController.getAxisLock() === 'vertical';
    const progress = isVertical ? this.gestureController.getTriggerProgress() : 0;
    this.pullSwitcherProgress = progress;
    const ready = isVertical && progress >= 1;
    this.pullSwitcherReady = ready;
    if (ready && !this.hapticFired) {
      this.hapticFired = true;
      this.fireLightHaptic();
    } else if (!ready && this.hapticFired && progress < 0.78) {
      this.hapticFired = false;
    }
  }

  private handlePanEnd(event: GestureEvent): void {
    this.isDraggingGesture = false;
    const res = this.gestureController.onPanEnd(
      event ? event.offsetX : 0,
      event ? event.offsetY : 0,
      this.toolbarPosition,
      event ? event.velocityY : undefined
    );
    const hadHaptic = this.hapticFired;
    this.omniboxDragX = 0;
    this.toolbarDragY = 0;
    this.pullSwitcherProgress = 0;
    this.pullSwitcherReady = false;
    this.hapticFired = false;
    if (res.action === 'switch_prev_tab') { this.onSwipeSwitchTab(-1); }
    else if (res.action === 'switch_next_tab') { this.onSwipeSwitchTab(1); }
    else if (res.action === 'open_tab_switcher') {
      if (!hadHaptic) { this.fireLightHaptic(); }
      this.onTabSwitcherTap();
    }
  }

  private handlePanCancel(): void {
    this.isDraggingGesture = false;
    this.gestureController.onPanCancel();
    this.omniboxDragX = 0;
    this.toolbarDragY = 0;
    this.pullSwitcherProgress = 0;
    this.pullSwitcherReady = false;
    this.hapticFired = false;
  }

  @Builder
  private PullSwitcherHintPill() {
    if (this.isDraggingGesture && this.pullSwitcherProgress > 0.12) {
      Row({ space: 6 }) {
        Image(this.toolbarPosition === ToolbarPosition.TOP ? $r('app.media.ic_chevron_down') : $r('app.media.ic_chevron_up'))
          .width(14).height(14)
          .fillColor(this.pullSwitcherReady ? '#FFFFFF' : this.palette.accent)
        Text(this.pullSwitcherReady
          ? `松手展开标签页 (${this.tabCount})`
          : (this.toolbarPosition === ToolbarPosition.TOP ? '继续下滑展开标签页' : '继续上滑展开标签页'))
          .fontSize(12).fontWeight(FontWeight.Medium)
          .fontColor(this.pullSwitcherReady ? '#FFFFFF' : this.palette.textPrimary)
      }
      .padding({ left: 13, right: 14, top: 6, bottom: 6 }).borderRadius(16)
      .backgroundColor(this.pullSwitcherReady ? this.palette.accent : this.palette.floatingBarBg)
      .backgroundBlurStyle(BlurStyle.Thin)
      .border({ width: 0.7, color: this.pullSwitcherReady ? this.palette.accent : this.palette.floatingBorder })
      .shadow({ radius: 14, color: this.palette.shadowColor, offsetX: 0, offsetY: 4 })
      .opacity(Math.min(1, this.pullSwitcherProgress * 1.35))
      .scale({ x: this.pullSwitcherReady ? 1.03 : 0.96, y: this.pullSwitcherReady ? 1.03 : 0.96 })
      .margin({
        top: this.toolbarPosition === ToolbarPosition.TOP ? 8 : 0,
        bottom: this.toolbarPosition === ToolbarPosition.BOTTOM ? 8 : 0
      })
      .animation({ duration: 120, curve: Curve.FastOutSlowIn })
    }
  }

  @Builder
  private NavButtons() {
    Row({ space: 2 }) {
      Button({ type: ButtonType.Circle, stateEffect: true }) {
        Image($r('app.media.ic_back')).width(20).height(20)
          .fillColor(this.canGoBack ? this.palette.iconPrimary : this.palette.iconDisabled)
      }.width(this.layout.toolbarBtnSize).height(this.layout.toolbarBtnSize).backgroundColor(Color.Transparent).enabled(this.canGoBack)
        .onClick(() => this.onBack())
        .gesture(LongPressGesture({ repeat: false, duration: 420 }).onAction(() => { if (this.canGoBack) { this.onBackLongPress(); } }))

      Button({ type: ButtonType.Circle, stateEffect: true }) {
        Image($r('app.media.ic_forward')).width(20).height(20)
          .fillColor(this.canGoForward ? this.palette.iconPrimary : this.palette.iconDisabled)
      }.width(this.layout.toolbarBtnSize).height(this.layout.toolbarBtnSize).backgroundColor(Color.Transparent).enabled(this.canGoForward)
        .onClick(() => this.onForward())
        .gesture(LongPressGesture({ repeat: false, duration: 420 }).onAction(() => { if (this.canGoForward) { this.onForwardLongPress(); } }))
    }
  }

  @Builder
  private TabCounterButton() {
    Button({ type: ButtonType.Circle, stateEffect: true }) {
      Stack({ alignContent: Alignment.Center }) {
        Text(this.tabCount > 99 ? ':D' : `${this.tabCount}`)
          .fontSize(this.tabCount > 99 ? 10 : 11).fontWeight(FontWeight.Bold)
          .fontColor(this.palette.iconPrimary).textAlign(TextAlign.Center)
      }.width(20).height(20).borderRadius(5).border({ width: 1.8, color: this.palette.iconPrimary })
    }.width(this.layout.toolbarBtnSize).height(this.layout.toolbarBtnSize).backgroundColor(Color.Transparent)
      .onClick(() => this.onTabSwitcherTap())
      .gesture(LongPressGesture({ repeat: false, duration: 420 }).onAction(() => this.onTabCounterLongPress()))
  }

  @Builder
  private MenuButton() {
    Button({ type: ButtonType.Circle, stateEffect: true }) {
      Stack({ alignContent: Alignment.TopEnd }) {
        Image($r('app.media.ic_more')).width(20).height(20).fillColor(this.palette.iconPrimary)
        if (this.activeDownloadCount > 0) {
          Row().width(7).height(7).borderRadius(4).backgroundColor(this.palette.accent).margin({ top: -1, right: -1 })
        }
      }
    }.width(this.layout.toolbarBtnSize).height(this.layout.toolbarBtnSize).backgroundColor(Color.Transparent).onClick(() => this.onMenuTap())
  }

  @Builder
  private OmniboxPill() {
    Row({ space: 4 }) {
      Stack({ alignContent: Alignment.Center }) {
        Image(this.getLeadingIcon()).width(15).height(15).fillColor(this.isSecure() ? this.palette.success : this.palette.textSecondary)
      }.width(28).height(28).margin({ left: 4 }).borderRadius(14).onClick(() => this.isNewTab ? this.onOmniboxTap() : this.onSiteInfoTap())

      Text(this.getOmniboxLabel())
        .fontSize(14).fontWeight(this.isNewTab ? FontWeight.Normal : FontWeight.Medium)
        .fontColor(this.isNewTab ? this.palette.textSecondary : this.palette.textPrimary)
        .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1).onClick(() => this.onOmniboxTap())

      if (this.isReaderMode && !this.isNewTab) {
        Image($r('app.media.ic_reader')).width(14).height(14).fillColor(this.palette.accent).onClick(() => this.onSiteInfoTap())
      } else if (this.blockedCount > 0 && !this.isNewTab) {
        Image($r('app.media.ic_shield')).width(13).height(13).fillColor(this.palette.success).onClick(() => this.onSiteInfoTap())
      }
      if (this.isMuted && !this.isNewTab) {
        Image($r('app.media.ic_volume_off')).width(14).height(14).fillColor(this.palette.textSecondary).onClick(() => this.onSiteInfoTap())
      }
      if (this.isDesktopMode && !this.isNewTab) {
        Image($r('app.media.ic_desktop')).width(14).height(14).fillColor(this.palette.accent)
      }
      if (!this.isNewTab) {
        Button({ type: ButtonType.Circle, stateEffect: true }) {
          Image(this.isLoading ? $r('app.media.ic_close') : $r('app.media.ic_refresh')).width(16).height(16).fillColor(this.palette.iconPrimary)
        }.width(30).height(30).margin({ right: 3 }).backgroundColor(Color.Transparent).onClick(() => this.onReloadOrStop())
      } else {
        Blank().width(8)
      }
    }
    .height(38).layoutWeight(1).borderRadius(19).backgroundColor(this.palette.omniboxBg)
    .alignItems(VerticalAlign.Center).translate({ x: this.omniboxDragX })
    .animation(this.isDraggingGesture ? { duration: 0 } : { duration: 200, curve: Curve.FastOutSlowIn })
  }

  @Builder
  private ToolbarInnerRow() {
    Row({ space: 2 }) {
      if (this.shouldMirror()) {
        Row({ space: 2 }) {
          this.MenuButton()
          this.TabCounterButton()
        }
        this.OmniboxPill()
        this.NavButtons()
      } else {
        this.NavButtons()
        this.OmniboxPill()
        Row({ space: 2 }) {
          this.TabCounterButton()
          this.MenuButton()
        }
      }
    }.width('100%').height(this.layout.toolbarHeight).padding({ left: 6, right: 6 }).alignItems(VerticalAlign.Center)
  }

  @Builder
  private ProgressBarLine() {
    Row() {
      Row().width(`${Math.max(6, Math.min(100, this.progress))}%`).height(2.5)
        .backgroundColor(this.palette.progressColor).animation({ duration: 160, curve: Curve.EaseOut })
    }.width('100%').height(2.5).opacity(this.isLoading && this.progress < 100 ? 1 : 0).animation({ duration: 180, curve: Curve.EaseOut })
  }

  build() {
    if (this.toolbarPosition === ToolbarPosition.TOP) {
      Column() {
        Column() {
          Stack({ alignContent: Alignment.BottomStart }) {
            this.ToolbarInnerRow()
            Divider().strokeWidth(0.5).color(this.palette.divider)
            this.ProgressBarLine()
          }.width('100%')
        }
        .width('100%').backgroundColor(this.palette.toolbarBg).expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP])
        .parallelGesture(
          PanGesture({ direction: PanDirection.All, distance: 6 })
            .onActionStart(() => this.handlePanStart())
            .onActionUpdate((e: GestureEvent) => this.handlePanUpdate(e))
            .onActionEnd((e: GestureEvent) => this.handlePanEnd(e))
            .onActionCancel(() => this.handlePanCancel())
        )

        this.PullSwitcherHintPill()
      }
      .width('100%').alignItems(HorizontalAlign.Center)
      .translate({ y: this.getTranslateY() })
      .hitTestBehavior(this.isVisible ? HitTestMode.Default : HitTestMode.None)
      .animation(this.isDraggingGesture ? { duration: 0 } : { duration: 220, curve: Curve.FastOutSlowIn })
    } else {
      Column() {
        this.PullSwitcherHintPill()

        Stack({ alignContent: Alignment.TopStart }) {
          this.ToolbarInnerRow()
          this.ProgressBarLine()
        }
        .width('100%').constraintSize({ maxWidth: this.layout.floatingBarMaxWidth }).height(this.layout.toolbarHeight + 2)
        .borderRadius((this.layout.toolbarHeight + 2) / 2).clip(true).backgroundColor(this.palette.floatingBarBg).backgroundBlurStyle(BlurStyle.Thin)
        .border({ width: 0.8, color: this.palette.floatingBorder }).shadow({ radius: 22, color: this.palette.shadowColor, offsetX: 0, offsetY: 6 })
        .scale({ x: this.pullSwitcherReady ? 1.02 : 1, y: this.pullSwitcherReady ? 1.02 : 1 })
        .parallelGesture(
          PanGesture({ direction: PanDirection.All, distance: 6 })
            .onActionStart(() => this.handlePanStart())
            .onActionUpdate((e: GestureEvent) => this.handlePanUpdate(e))
            .onActionEnd((e: GestureEvent) => this.handlePanEnd(e))
            .onActionCancel(() => this.handlePanCancel())
        )
      }
      .width('100%')
      .alignItems((this.layout.floatingBarSideAnchor || this.isFoldExpanded) && this.smartAdaptiveLayout
        ? (this.effectiveHand === 'left' ? HorizontalAlign.Start : HorizontalAlign.End)
        : HorizontalAlign.Center)
      .padding({ left: 10, right: 10, bottom: 6 }).translate({ y: this.getTranslateY() })
      .scale({ x: this.isVisible ? 1 : 0.94, y: this.isVisible ? 1 : 0.94 })
      .opacity(this.isVisible ? 1 : 0).hitTestBehavior(this.isVisible ? HitTestMode.Default : HitTestMode.None)
      .animation(this.isDraggingGesture ? { duration: 0 } : { duration: 260, curve: Curve.FastOutSlowIn })
    }
  }
}
