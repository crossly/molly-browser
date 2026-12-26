import { image } from '@kit.ImageKit';
import { display } from '@kit.ArkUI';
import { deviceInfo } from '@kit.BasicServicesKit';
import { createDefaultWindowSafeInsets, WindowSafeInsets } from '../model/LayoutMetrics';
import {
  BrowserPalette, fastMotion, MOTION_MICRO,
  RADIUS_DIALOG, RADIUS_ICON_BOX, RADIUS_INPUT, RADIUS_POPOVER, resolveHostBadgeColor, springSnappy
} from '../theme/BrowserTheme';
import { applyNativeDialogMaterial, applyNativeSheetMaterial, GlassSurface, glassSurface } from '../theme/GlassMaterial';
import { I18n, trLang } from '../theme/I18n';
import { UrlHelper } from '../engine/UrlHelper';
import { FaviconService } from '../services/FaviconService';
import { TabPreviewCache } from '../services/TabPreviewCache';

export class ArrayDataSource<T> implements IDataSource {
  private items: T[] = [];
  private listeners: DataChangeListener[] = [];
  public totalCount(): number { return this.items.length; }
  public getData(index: number): T { return this.items[index]; }
  public registerDataChangeListener(l: DataChangeListener): void { if (this.listeners.indexOf(l) < 0) { this.listeners.push(l); } }
  public unregisterDataChangeListener(l: DataChangeListener): void { const i = this.listeners.indexOf(l); if (i >= 0) { this.listeners.splice(i, 1); } }
  public setData(next: T[]): void { this.items = next; for (let i = 0; i < this.listeners.length; i++) { this.listeners[i].onDataReloaded(); } }
}

export interface ActionChoiceOption { label: string; danger?: boolean; onTap: () => void; }

@Component
export struct SiteFavicon {
  @StorageProp('faviconRevision') @Watch('syncSource') faviconRevision: number = 0;
  @StorageProp('privacyAccepted') @Watch('syncSource') privacyAccepted: boolean = false;
  @Prop palette: BrowserPalette;
  @Prop @Watch('syncSource') url: string = '';
  @Prop @Watch('syncMonogram') title: string = '';
  @Prop @Watch('syncMonogram') monogram: string = '';
  @Prop accentColor: string = '';
  @Prop boxSize: number = 36;
  @Prop iconSize: number = 22;
  @Prop radius: number = RADIUS_ICON_BOX;
  @Prop @Watch('syncSource') isIncognito: boolean = false;
  @Prop solidMonogramBg: boolean = false;
  @Prop @Watch('syncSource') tabId: string = '';
  @Prop @Watch('syncSource') previewRevision: number = 0;

  @State activeUri: string = '';
  @State imgLoaded: boolean = false;
  @State hasLiveIcon: boolean = false;
  @State liveIconRev: number = 0;
  @State displayLetter: string = 'M';
  private livePixelMap: image.PixelMap | null = null;
  private remoteQueue: string[] = [];
  private remoteIdx: number = 0;
  private isDiskSource: boolean = false;

  aboutToAppear(): void { this.syncMonogram(); this.syncSource(); }
  aboutToDisappear(): void { this.livePixelMap = null; }
  private syncMonogram(): void {
    const next = this.monogram.length > 0 ? this.monogram : UrlHelper.getMonogram(this.title, this.url);
    if (this.displayLetter !== next) { this.displayLetter = next; }
  }
  private syncSource(): void {
    this.syncMonogram();
    const _rev = this.faviconRevision; const _priv = this.privacyAccepted; const _pRev = this.previewRevision;
    const livePm = (_pRev >= 0 && !this.isIncognito && this.tabId.length > 0) ? TabPreviewCache.getFavicon(this.tabId) : null;
    if (livePm !== null) {
      if (this.livePixelMap !== livePm) { this.livePixelMap = livePm; this.liveIconRev++; }
      this.hasLiveIcon = true; this.activeUri = ''; this.imgLoaded = true; return;
    }
    this.livePixelMap = null; if (this.hasLiveIcon) { this.hasLiveIcon = false; }
    if (this.isIncognito || !this.url || this.url.length === 0) { this.activeUri = ''; this.imgLoaded = false; this.remoteQueue = []; return; }
    const disk = FaviconService.getDiskUri(this.url);
    if (disk.length > 0 && _rev >= 0) {
      if (this.activeUri !== disk) { this.isDiskSource = true; this.imgLoaded = false; this.activeUri = disk; }
      return;
    }
    if (_priv) {
      const cands = FaviconService.getRemoteCandidateUrls(this.url);
      this.isDiskSource = false; this.remoteQueue = cands; this.remoteIdx = 0;
      const next = cands.length > 0 ? cands[0] : '';
      if (this.activeUri !== next) { this.imgLoaded = false; this.activeUri = next; }
    } else { this.activeUri = ''; this.imgLoaded = false; }
  }
  private handleError(): void {
    if (!this.isDiskSource && this.activeUri.length > 0) {
      FaviconService.markRemoteFailed(this.activeUri); this.remoteIdx++;
      if (this.remoteIdx < this.remoteQueue.length) { this.imgLoaded = false; this.activeUri = this.remoteQueue[this.remoteIdx]; return; }
    }
    this.imgLoaded = false; this.activeUri = '';
  }
  private isIconVisible(): boolean { return this.imgLoaded || this.hasLiveIcon; }
  private containerBg(): string {
    if (this.isIconVisible()) { return this.palette.iconBoxElevatedBg; }
    return this.solidMonogramBg ? resolveHostBadgeColor(this.url, this.palette.isDark, this.accentColor) : this.palette.chipBg;
  }
  private monogramColor(): string {
    return this.solidMonogramBg ? this.palette.onSolidBadge : resolveHostBadgeColor(this.url, this.palette.isDark, this.accentColor);
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      Text(this.displayLetter)
        .fontSize(this.displayLetter.length > 1 ? Math.max(10, Math.round(this.boxSize * 0.28)) : Math.max(11, Math.round(this.boxSize * 0.42)))
        .fontWeight(FontWeight.Bold).fontColor(this.monogramColor()).opacity(this.isIconVisible() ? 0 : 1)
        .animation(fastMotion(MOTION_MICRO))
      if (this.hasLiveIcon && this.livePixelMap !== null) {
        Image(this.liveIconRev >= 0 ? this.livePixelMap : this.livePixelMap).width(this.iconSize).height(this.iconSize)
          .borderRadius(Math.max(4, Math.round(this.iconSize * 0.22))).objectFit(ImageFit.Contain).interpolation(ImageInterpolation.Medium)
      } else if (this.activeUri.length > 0) {
        Image(this.activeUri).width(this.iconSize).height(this.iconSize)
          .borderRadius(Math.max(4, Math.round(this.iconSize * 0.22))).objectFit(ImageFit.Contain).interpolation(ImageInterpolation.Medium)
          .opacity(this.imgLoaded ? 1 : 0).animation(fastMotion(MOTION_MICRO))
          .onComplete((e) => { if (e && e.width > 0 && e.height > 0) { this.imgLoaded = true; } })
          .onError(() => this.handleError())
      }
    }
    .width(this.boxSize).height(this.boxSize).borderRadius(this.radius).backgroundColor(this.containerBg())
    .animation(fastMotion(MOTION_MICRO))
  }
}

@Component
export struct CircleIconBtn {
  @StorageProp('reducedMotion') reducedMotion: boolean = false;
  @Prop icon?: Resource = undefined;
  @Prop symbol?: Resource = undefined;
  @Prop iconColor: string = '#242428'; @Prop btnBg: string = 'transparent';
  @Prop btnSize: number = 36; @Prop iconSize: number = 18;
  @Prop @Watch('onEnabledChanged') isEnabled: boolean = true;
  @State private pressed: boolean = false;
  onTap: () => void = () => {};

  private onEnabledChanged(): void {
    if (!this.isEnabled && this.pressed) {
      this.pressed = false;
    }
  }

  build() {
    Button({ type: ButtonType.Circle, stateEffect: true }) {
      if (this.symbol !== undefined) {
        SymbolGlyph(this.symbol).fontSize(this.iconSize).fontColor([this.iconColor])
      } else if (this.icon !== undefined) {
        Image(this.icon).width(this.iconSize).height(this.iconSize).fillColor(this.iconColor)
      }
    }.width(this.btnSize).height(this.btnSize).backgroundColor(this.btnBg === 'transparent' ? Color.Transparent : this.btnBg)
      .enabled(this.isEnabled)
      .scale({
        x: this.pressed && this.isEnabled && !this.reducedMotion ? 0.91 : 1,
        y: this.pressed && this.isEnabled && !this.reducedMotion ? 0.91 : 1
      })
      .animation(springSnappy(this.reducedMotion))
      .onTouch((e: TouchEvent) => {
        if (!e) { return; }
        if (e.type === TouchType.Up || e.type === TouchType.Cancel) {
          this.pressed = false;
          return;
        }
        if (e.type === TouchType.Down && this.isEnabled) {
          this.pressed = true;
        }
      })
      .onClick(() => this.onTap())
  }
}

@Component
export struct FilterChipPill {
  @Prop palette: BrowserPalette;
  @Prop label: string = '';
  @Prop active: boolean = false;
  onTap: () => void = () => {};

  build() {
    Text(this.label)
      .fontSize(12.5)
      .fontWeight(this.active ? FontWeight.Medium : FontWeight.Normal)
      .fontColor(this.active ? this.palette.accent : this.palette.textPrimary)
      .padding({ left: 12, right: 12, top: 6, bottom: 6 })
      .borderRadius(15)
      .backgroundColor(this.active ? this.palette.accentSoftBg : this.palette.chipBg)
      .border({ width: this.active ? 0.8 : 0, color: this.palette.accent })
      .animation(fastMotion(MOTION_MICRO))
      .onClick(() => this.onTap())
  }
}

@Component
export struct SectionHeaderRow {
  @Prop palette: BrowserPalette;
  @Prop title: string = '';
  @Prop sub: string = '';
  @Prop topPad: number = 16;

  build() {
    Column({ space: 2 }) {
      Text(this.title).fontSize(13).fontWeight(FontWeight.Medium).fontColor(this.palette.accent)
      if (this.sub.length > 0) {
        Text(this.sub).fontSize(11.5).lineHeight(16).fontColor(this.palette.textSecondary)
      }
    }.width('100%').alignItems(HorizontalAlign.Start).padding({ left: 6, right: 6, top: this.topPad, bottom: 7 })
  }
}

@Component
export struct SwitchSettingRow {
  @Prop palette: BrowserPalette;
  @Prop icon: Resource;
  @Prop title: string = '';
  @Prop sub: string = '';
  @Prop isOn: boolean = false;
  onToggle: (v: boolean) => void = () => {};

  build() {
    Row({ space: 12 }) {
      Stack({ alignContent: Alignment.Center }) {
        Image(this.icon).width(18).height(18).fillColor(this.palette.accent)
      }.width(34).height(34).borderRadius(RADIUS_ICON_BOX)
        .backgroundColor(this.palette.accentSoftBg)
      Column({ space: 2 }) {
        Text(this.title).fontSize(15).fontWeight(FontWeight.Medium).fontColor(this.palette.textPrimary)
        if (this.sub.length > 0) {
          Text(this.sub).fontSize(12).lineHeight(17).fontColor(this.palette.textSecondary)
        }
      }.alignItems(HorizontalAlign.Start).layoutWeight(1)
        .onClick(() => this.onToggle(!this.isOn))
      Toggle({ type: ToggleType.Switch, isOn: this.isOn }).selectedColor(this.palette.accent)
        .onChange((v: boolean) => { if (v !== this.isOn) { this.onToggle(v); } })
    }.width('100%').padding({ left: 14, right: 14, top: 12, bottom: 12 }).alignItems(VerticalAlign.Center)
  }
}

@Component
export struct OverlayHeader {
  @StorageProp('windowSafeInsets') windowSafeInsets: WindowSafeInsets = createDefaultWindowSafeInsets();
  @Prop palette: BrowserPalette; @Prop title: string = ''; @Prop badgeText: string = '';
  @Prop rightLabel: string = ''; @Prop rightDanger: boolean = false; @Prop maxWidth: number = 820;
  @Prop translucent: boolean = false; @Prop scrolled: boolean = false;
  onClose: () => void = () => {}; onRightTap: () => void = () => {};

  build() {
    Column() {
      Row({ space: 8 }) {
        CircleIconBtn({ symbol: $r('sys.symbol.chevron_left'), iconColor: this.palette.iconPrimary, btnSize: 40, iconSize: 20, onTap: () => this.onClose() })
        Text(this.title).fontSize(20).fontWeight(FontWeight.Bold).fontColor(this.palette.textPrimary)
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(this.badgeText.length > 0 ? 0 : 1)
          .flexShrink(1)
        if (this.badgeText.length > 0) {
          Text(this.badgeText).fontSize(11).fontWeight(FontWeight.Medium).fontColor(this.palette.accent)
            .padding({ left: 8, right: 8, top: 3, bottom: 3 }).borderRadius(10).backgroundColor(this.palette.accentSoftBg)
          Blank()
        }
        if (this.rightLabel.length > 0) {
          Button({ type: ButtonType.Capsule, stateEffect: true }) {
            Text(this.rightLabel).fontSize(13).fontWeight(FontWeight.Medium).fontColor(this.rightDanger ? this.palette.danger : this.palette.accent)
          }.height(34).padding({ left: 12, right: 12 }).backgroundColor(this.rightDanger ? this.palette.dangerSoftBg : this.palette.accentSoftBg).onClick(() => this.onRightTap())
        }
      }.width('100%').constraintSize({ maxWidth: this.maxWidth }).height(54)
        .padding({ left: Math.max(8, this.windowSafeInsets.safeLeft), right: Math.max(14, this.windowSafeInsets.safeRight) }).alignItems(VerticalAlign.Center)
      Divider().strokeWidth(0.5).color(this.palette.divider)
        .opacity(this.translucent ? (this.scrolled ? 1 : 0) : 1)
        .animation(fastMotion(MOTION_MICRO))
    }
    .width('100%').alignItems(HorizontalAlign.Center)
    .attributeModifier(this.translucent ? glassSurface(GlassSurface.HEADER_BAR, this.palette) : undefined)
    .expandSafeArea(this.translucent ? [SafeAreaType.SYSTEM] : [], this.translucent ? [SafeAreaEdge.TOP] : [])
  }
}

@Component
export struct SearchFilterBar {
  @StorageProp('appIsZh') isZh: boolean = I18n.isZh();
  @Prop palette: BrowserPalette; @Prop value: string = ''; @Prop placeholder: string = ''; @Prop maxWidth: number = 820;
  onChange: (val: string) => void = () => {};

  private t(zh: string, en: string): string { return trLang(this.isZh, zh, en); }

  build() {
    Column() {
      Row({ space: 8 }) {
        SymbolGlyph($r('sys.symbol.magnifyingglass')).fontSize(16).fontColor([this.palette.textSecondary])
        TextInput({ text: this.value, placeholder: this.placeholder.length > 0 ? this.placeholder : this.t('搜索...', 'Search...') }).layoutWeight(1).height(38).fontSize(14).fontColor(this.palette.textPrimary)
          .placeholderColor(this.palette.textSecondary).caretColor(this.palette.accent).backgroundColor(Color.Transparent).padding(0).onChange((v: string) => this.onChange(v))
        if (this.value.length > 0) {
          CircleIconBtn({ symbol: $r('sys.symbol.xmark'), iconColor: this.palette.textSecondary, btnSize: 34, iconSize: 15, onTap: () => this.onChange('') })
        }
      }.width('100%').height(42).padding({ left: 14, right: 6 })
        .borderRadius(21).backgroundColor(this.palette.omniboxBg).alignItems(VerticalAlign.Center)
    }.width('100%').constraintSize({ maxWidth: this.maxWidth }).padding({ left: 16, right: 16, top: 10, bottom: 6 })
  }
}

@Component
export struct EmptyStateView {
  @Prop palette: BrowserPalette; @Prop icon: Resource; @Prop title: string = ''; @Prop subtitle: string = '';
  @Prop compact: boolean = false; @Prop actionLabel: string = '';
  onAction: () => void = () => {};

  build() {
    Column({ space: this.compact ? 6 : 10 }) {
      if (!this.compact) {
        Stack({ alignContent: Alignment.Center }) {
          Image(this.icon).width(28).height(28).fillColor(this.palette.textSecondary)
        }.width(64).height(64).borderRadius(32).backgroundColor(this.palette.chipBg)
      }
      Text(this.title).fontSize(this.compact ? 14 : 16).fontWeight(FontWeight.Medium).fontColor(this.palette.textPrimary)
        .textAlign(TextAlign.Center)
      if (this.subtitle.length > 0) {
        Text(this.subtitle).fontSize(this.compact ? 12 : 13).fontColor(this.palette.textSecondary)
          .textAlign(TextAlign.Center).padding({ left: this.compact ? 16 : 28, right: this.compact ? 16 : 28 }).lineHeight(this.compact ? 18 : 19)
      }
      if (this.actionLabel.length > 0) {
        Button(this.actionLabel, { type: ButtonType.Capsule, stateEffect: true })
          .height(38).fontSize(14).fontWeight(FontWeight.Medium)
          .fontColor(this.palette.onAccent).backgroundColor(this.palette.accent)
          .padding({ left: 22, right: 22 }).margin({ top: 6 })
          .onClick(() => this.onAction())
      }
    }
    .width('100%')
    .layoutWeight(this.compact ? 0 : 1)
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
    .padding(this.compact ? { top: 24, bottom: 24 } : { bottom: 40 })
  }
}

export function computePopoverMaxHeight(
  windowHeightVp: number,
  safeTop: number,
  safeBottom: number,
  topMargin: number,
  bottomMargin: number
): Length {
  if (windowHeightVp <= 0) {
    return '72%';
  }
  return Math.max(
    180,
    Math.round(windowHeightVp - safeTop - safeBottom - topMargin - bottomMargin - 16)
  );
}

export class NativeDialogHandle {
  private closeFn: (() => void) | null = null;

  public bind(fn: (() => void) | null): void {
    this.closeFn = fn;
  }

  public closeNow(): void {
    const fn = this.closeFn;
    if (fn !== null) {
      fn();
    }
  }
}

@CustomDialog
struct NativeDialogContentHost {
  controller?: CustomDialogController;
  @BuilderParam content: () => void;
  cornerRadius: number = 0;
  clipContent: boolean = false;
  onDidClose: () => void = () => {};

  aboutToDisappear(): void {
    this.onDidClose();
  }

  build() {
    Column() {
      this.content()
    }
    .width('100%')
    .borderRadius(this.cornerRadius)
    .clip(this.clipContent)
  }
}

@Component
struct NativeDialogPresenter {
  @StorageProp('windowWidthVp') @Watch('onGeometryChange') windowWidthVp: number = 0;
  @StorageProp('reducedMotion') @Watch('onHostConfigChanged') reducedMotion: boolean = false;
  @Prop @Watch('onHostConfigChanged') palette: BrowserPalette;
  @Prop tier: 'modal' | 'popover' = 'modal';
  @Prop @Watch('onHostConfigChanged') dialogWidth: number = 360;
  @Prop cornerRadius: number = RADIUS_DIALOG;
  @Prop alignment: DialogAlignment = DialogAlignment.Center;
  @Prop offsetX: number = 0;
  @Prop offsetY: number = 0;
  @Prop autoCancel: boolean = true;
  @Prop dismissOnGeometryChange: boolean = false;
  @Prop @Watch('onGeometryChange') geometryKey: string = '';
  dialogHandle?: NativeDialogHandle = undefined;
  onWillDismiss?: (action: DismissDialogAction) => void = undefined;
  onDismiss: () => void = () => {};
  @BuilderParam content: () => void;

  private dialogController: CustomDialogController | null = null;
  private dismissed: boolean = false;
  private openToken: number = 0;
  private openedConfigKey: string = '';

  @Builder
  private renderDialogContent() {
    this.content()
  }

  private currentConfigKey(): string {
    const widthPart = this.dismissOnGeometryChange ? 0 : this.dialogWidth;
    return `${this.palette.isDark ? 1 : 0}_${this.palette.isIncognito ? 1 : 0}_${this.reducedMotion ? 1 : 0}_${widthPart}`;
  }

  private closeNow(): void {
    if (this.dismissed) { return; }
    const token = this.openToken;
    const ctrl = this.dialogController;
    this.dialogController = null;
    if (ctrl !== null) {
      try { ctrl.close(); } catch (_e) {}
    }
    this.notifyDismissOnce(token);
  }

  private onGeometryChange(): void {
    if (!this.dismissOnGeometryChange || this.dismissed || this.dialogController === null) { return; }
    this.closeNow();
  }

  private onHostConfigChanged(): void {
    if (this.dismissed || this.dialogController === null || !this.palette) { return; }
    const nextKey = this.currentConfigKey();
    if (nextKey === this.openedConfigKey) { return; }
    this.openToken++;
    const prev = this.dialogController;
    this.dialogController = null;
    try { prev.close(); } catch (_e) {}
    this.openDialog();
  }

  private handleWillDismiss(action: DismissDialogAction): void {
    if (this.onWillDismiss !== undefined) {
      this.onWillDismiss(action);
    } else if (this.autoCancel) {
      action.dismiss();
    }
  }

  private openDialog(): void {
    const token = ++this.openToken;
    this.openedConfigKey = this.currentConfigKey();
    const offset: Offset = { dx: this.offsetX, dy: this.offsetY };
    const clipContent = this.tier === 'popover';
    const matOpts: CustomDialogControllerOptions = applyNativeDialogMaterial(
      { builder: (): void => {} },
      this.palette,
      this.tier,
      this.reducedMotion
    );

    let created = false;
    if (deviceInfo.sdkApiVersion >= 26) {
      if (deviceInfo.apiAvailable('26.0.0')) {
        if (matOpts.systemMaterial !== undefined) {
          created = true;
          this.dialogController = new CustomDialogController({
            builder: NativeDialogContentHost({
              content: () => { this.renderDialogContent(); },
              cornerRadius: this.cornerRadius,
              clipContent: clipContent,
              onDidClose: () => this.notifyDismissOnce(token)
            }),
            alignment: this.alignment,
            offset: offset,
            width: this.dialogWidth,
            cornerRadius: this.cornerRadius,
            maskColor: this.palette.scrim,
            autoCancel: this.autoCancel,
            customStyle: false,
            onWillDismiss: (action: DismissDialogAction) => this.handleWillDismiss(action),
            systemMaterial: matOpts.systemMaterial
          });
        }
      }
    }
    if (!created && deviceInfo.sdkApiVersion >= 19) {
      if (deviceInfo.apiAvailable(19)) {
        if (matOpts.backgroundBlurStyleOptions !== undefined) {
          created = true;
          this.dialogController = new CustomDialogController({
            builder: NativeDialogContentHost({
              content: () => { this.renderDialogContent(); },
              cornerRadius: this.cornerRadius,
              clipContent: clipContent,
              onDidClose: () => this.notifyDismissOnce(token)
            }),
            alignment: this.alignment,
            offset: offset,
            width: this.dialogWidth,
            cornerRadius: this.cornerRadius,
            maskColor: this.palette.scrim,
            autoCancel: this.autoCancel,
            customStyle: false,
            onWillDismiss: (action: DismissDialogAction) => this.handleWillDismiss(action),
            backgroundColor: matOpts.backgroundColor,
            backgroundBlurStyle: matOpts.backgroundBlurStyle,
            backgroundBlurStyleOptions: matOpts.backgroundBlurStyleOptions
          });
        }
      }
    }
    if (!created) {
      this.dialogController = new CustomDialogController({
        builder: NativeDialogContentHost({
          content: () => { this.renderDialogContent(); },
          cornerRadius: this.cornerRadius,
          clipContent: clipContent,
          onDidClose: () => this.notifyDismissOnce(token)
        }),
        alignment: this.alignment,
        offset: offset,
        width: this.dialogWidth,
        cornerRadius: this.cornerRadius,
        maskColor: this.palette.scrim,
        autoCancel: this.autoCancel,
        customStyle: false,
        onWillDismiss: (action: DismissDialogAction) => this.handleWillDismiss(action),
        backgroundColor: matOpts.backgroundColor,
        backgroundBlurStyle: matOpts.backgroundBlurStyle
      });
    }

    try {
      this.dialogController?.open();
    } catch (_e) {
      this.notifyDismissOnce(token);
    }
  }

  aboutToAppear(): void {
    this.dismissed = false;
    this.dialogHandle?.bind(() => this.closeNow());
    this.openDialog();
  }

  aboutToDisappear(): void {
    this.dismissed = true;
    this.openToken++;
    this.dialogHandle?.bind(null);
    const ctrl = this.dialogController;
    this.dialogController = null;
    if (ctrl !== null) {
      try { ctrl.close(); } catch (_e) {}
    }
  }

  private notifyDismissOnce(token: number): void {
    if (this.dismissed || token !== this.openToken) { return; }
    this.dismissed = true;
    this.dialogController = null;
    this.onDismiss();
  }

  build() {
    Column().width(0).height(0)
  }
}

@Component
export struct ModalDialogShell {
  @StorageProp('windowWidthVp') windowWidthVp: number = 0;
  @Prop palette: BrowserPalette;
  @Prop maxWidth: number = 380;
  @Prop dismissible: boolean = true;
  onDismiss: () => void = () => {};
  @BuilderParam content: () => void;

  private resolveTargetWidth(): number {
    let vpW = this.windowWidthVp;
    if (vpW <= 0) {
      try {
        const d = display.getDefaultDisplaySync();
        if (d && d.width > 0 && d.densityPixels > 0) {
          vpW = Math.round(d.width / d.densityPixels);
        }
      } catch (_e) {}
    }
    const maxCap = Math.min(this.maxWidth, 400);
    return vpW > 0 ? Math.min(Math.round(vpW * 0.86), maxCap) : Math.min(maxCap, 360);
  }

  build() {
    NativeDialogPresenter({
      palette: this.palette,
      tier: 'modal',
      dialogWidth: this.resolveTargetWidth(),
      cornerRadius: RADIUS_DIALOG,
      alignment: DialogAlignment.Center,
      autoCancel: this.dismissible,
      dismissOnGeometryChange: false,
      onDismiss: () => this.onDismiss()
    }) {
      Scroll() {
        Column() {
          this.content()
        }
        .width('100%')
        .padding(20)
      }
      .width('100%')
      .scrollBar(BarState.Off)
    }
  }
}

@Component
export struct AnchoredPopoverShell {
  @StorageProp('windowHeightVp') windowHeightVp: number = 0;
  @StorageProp('windowSafeInsets') windowSafeInsets: WindowSafeInsets = createDefaultWindowSafeInsets();
  @Prop palette: BrowserPalette;
  @Prop geometryKey: string = '';
  @Prop topMargin: number = 0;
  @Prop bottomMargin: number = 66;
  @Prop dialogWidth: number = 280;
  @Prop alignment: DialogAlignment = DialogAlignment.BottomEnd;
  @Prop offsetX: number = 0;
  @Prop offsetY: number = 0;
  dialogHandle?: NativeDialogHandle = undefined;
  onWillDismiss?: (action: DismissDialogAction) => void = undefined;
  onDismiss: () => void = () => {};
  @BuilderParam content: () => void;

  build() {
    NativeDialogPresenter({
      palette: this.palette,
      tier: 'popover',
      dialogWidth: this.dialogWidth,
      cornerRadius: RADIUS_POPOVER,
      alignment: this.alignment,
      offsetX: this.offsetX,
      offsetY: this.offsetY,
      autoCancel: true,
      dismissOnGeometryChange: true,
      geometryKey: this.geometryKey,
      dialogHandle: this.dialogHandle,
      onWillDismiss: this.onWillDismiss,
      onDismiss: () => this.onDismiss()
    }) {
      Scroll() {
        Column() {
          this.content()
        }
        .width('100%')
      }
      .width('100%')
      .constraintSize({
        maxHeight: computePopoverMaxHeight(
          this.windowHeightVp,
          this.windowSafeInsets.safeTop,
          this.windowSafeInsets.safeBottom,
          this.topMargin,
          this.bottomMargin
        )
      })
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
      .borderRadius(RADIUS_POPOVER)
      .clip(true)
    }
  }
}

@Component
export struct ConfirmDialog {
  @StorageProp('appIsZh') isZh: boolean = I18n.isZh();
  @Prop palette: BrowserPalette; @Prop title: string = ''; @Prop message: string = '';
  @Prop confirmLabel: string = ''; @Prop cancelLabel: string = ''; @Prop danger: boolean = false; @Prop maxWidth: number = 380;
  onCancel: () => void = () => {}; onConfirm: () => void = () => {};
  private acted: boolean = false;

  aboutToAppear(): void { this.acted = false; }
  private t(zh: string, en: string): string { return trLang(this.isZh, zh, en); }
  private runOnce(fn: () => void): void { if (this.acted) { return; } this.acted = true; fn(); }

  build() {
    ModalDialogShell({ palette: this.palette, maxWidth: this.maxWidth, onDismiss: () => this.runOnce(() => this.onCancel()) }) {
      Column({ space: 12 }) {
        Text(this.title).fontSize(17).fontWeight(FontWeight.Bold).fontColor(this.palette.textPrimary).width('100%')
        if (this.message.length > 0) { Text(this.message).fontSize(14).fontColor(this.palette.textSecondary).lineHeight(21).width('100%') }
        Row({ space: 10 }) {
          Button(this.cancelLabel.length > 0 ? this.cancelLabel : this.t('取消', 'Cancel')).layoutWeight(1).height(40).fontSize(14).fontWeight(FontWeight.Medium)
            .fontColor(this.palette.textPrimary).backgroundColor(this.palette.chipBg).borderRadius(20).onClick(() => this.runOnce(() => this.onCancel()))
          Button(this.confirmLabel.length > 0 ? this.confirmLabel : this.t('确定', 'OK')).layoutWeight(1).height(40).fontSize(14).fontWeight(FontWeight.Medium)
            .fontColor(this.danger ? this.palette.onDanger : this.palette.onAccent)
            .backgroundColor(this.danger ? this.palette.danger : this.palette.accent).borderRadius(20).onClick(() => this.runOnce(() => this.onConfirm()))
        }.width('100%').margin({ top: 4 })
      }.width('100%').alignItems(HorizontalAlign.Start)
    }
  }
}

@Component
export struct ActionChoiceDialog {
  @StorageProp('appIsZh') isZh: boolean = I18n.isZh();
  @Prop palette: BrowserPalette; @Prop title: string = ''; @Prop message: string = '';
  @Prop cancelLabel: string = ''; @Prop maxWidth: number = 380;
  @Prop options: ActionChoiceOption[] = []; onCancel: () => void = () => {};
  private acted: boolean = false;

  aboutToAppear(): void { this.acted = false; }
  private t(zh: string, en: string): string { return trLang(this.isZh, zh, en); }
  private runOnce(fn: () => void): void { if (this.acted) { return; } this.acted = true; fn(); }

  build() {
    ModalDialogShell({ palette: this.palette, maxWidth: this.maxWidth, onDismiss: () => this.runOnce(() => this.onCancel()) }) {
      Column({ space: 12 }) {
        Text(this.title).fontSize(17).fontWeight(FontWeight.Bold).fontColor(this.palette.textPrimary).width('100%')
        if (this.message.length > 0) { Text(this.message).fontSize(14).lineHeight(20).fontColor(this.palette.textSecondary).width('100%') }
        Column({ space: 8 }) {
          ForEach(this.options, (opt: ActionChoiceOption) => {
            Button(opt.label).width('100%').height(40).fontSize(14).fontWeight(opt.danger ? FontWeight.Medium : FontWeight.Normal)
              .fontColor(opt.danger ? this.palette.onDanger : this.palette.textPrimary)
              .backgroundColor(opt.danger ? this.palette.danger : this.palette.chipBg).borderRadius(20).onClick(() => this.runOnce(() => opt.onTap()))
          }, (opt: ActionChoiceOption) => opt.label)
          Button(this.cancelLabel.length > 0 ? this.cancelLabel : this.t('取消', 'Cancel')).width('100%').height(38).fontSize(14).fontColor(this.palette.textSecondary)
            .backgroundColor(Color.Transparent).onClick(() => this.runOnce(() => this.onCancel()))
        }.width('100%')
      }.width('100%').alignItems(HorizontalAlign.Start)
    }
  }
}

@Component
export struct TwoFieldDialog {
  @StorageProp('appIsZh') isZh: boolean = I18n.isZh();
  @Prop palette: BrowserPalette; @Prop title: string = ''; @Prop firstPlaceholder: string = '';
  @Prop secondPlaceholder: string = ''; @Prop confirmLabel: string = '';
  @Prop initialFirst: string = ''; @Prop initialSecond: string = ''; @Prop maxWidth: number = 380;
  @Prop httpWarningHint: string = '';
  onCancel: () => void = () => {}; onSubmit: (first: string, second: string) => void = () => {};
  @State firstVal: string = ''; @State secondVal: string = '';
  private acted: boolean = false;

  aboutToAppear(): void { this.acted = false; this.firstVal = this.initialFirst; this.secondVal = this.initialSecond; }
  private t(zh: string, en: string): string { return trLang(this.isZh, zh, en); }
  private runOnce(fn: () => void): void { if (this.acted) { return; } this.acted = true; fn(); }

  build() {
    ModalDialogShell({ palette: this.palette, maxWidth: this.maxWidth, onDismiss: () => this.runOnce(() => this.onCancel()) }) {
      Column({ space: 12 }) {
        Text(this.title).fontSize(17).fontWeight(FontWeight.Bold).fontColor(this.palette.textPrimary).width('100%')
        TextInput({ text: this.firstVal, placeholder: this.firstPlaceholder.length > 0 ? this.firstPlaceholder : this.t('名称', 'Name') }).height(42).fontSize(14)
          .fontColor(this.palette.textPrimary).placeholderColor(this.palette.textSecondary)
          .backgroundColor(this.palette.omniboxBg).borderRadius(RADIUS_INPUT).padding({ left: 12, right: 12 }).onChange((v: string) => { this.firstVal = v; })
        TextInput({ text: this.secondVal, placeholder: this.secondPlaceholder.length > 0 ? this.secondPlaceholder : this.t('网址（如 example.com）', 'URL (e.g. example.com)') }).height(42).fontSize(14)
          .fontColor(this.palette.textPrimary).placeholderColor(this.palette.textSecondary)
          .backgroundColor(this.palette.omniboxBg).borderRadius(RADIUS_INPUT).padding({ left: 12, right: 12 })
          .onChange((v: string) => { this.secondVal = v; }).onSubmit(() => {
            if (this.secondVal.trim().length > 0) { this.runOnce(() => this.onSubmit(this.firstVal, this.secondVal)); }
          })
        if (this.httpWarningHint.length > 0 && this.secondVal.trim().toLowerCase().startsWith('http://')) {
          Text(this.httpWarningHint).fontSize(11.5).lineHeight(16).fontColor(this.palette.warning).width('100%')
        }
        Row({ space: 10 }) {
          Button(this.t('取消', 'Cancel')).layoutWeight(1).height(40).fontSize(14).fontWeight(FontWeight.Medium)
            .fontColor(this.palette.textPrimary).backgroundColor(this.palette.chipBg).borderRadius(20).onClick(() => this.runOnce(() => this.onCancel()))
          Button(this.confirmLabel.length > 0 ? this.confirmLabel : this.t('保存', 'Save')).layoutWeight(1).height(40).fontSize(14).fontWeight(FontWeight.Medium)
            .fontColor(this.palette.onAccent).backgroundColor(this.palette.accent).borderRadius(20).onClick(() => {
              if (this.secondVal.trim().length > 0) { this.runOnce(() => this.onSubmit(this.firstVal, this.secondVal)); }
            })
        }.width('100%').margin({ top: 4 })
      }.width('100%').alignItems(HorizontalAlign.Start)
    }
  }
}

@Component
export struct BottomSheetShell {
  @StorageProp('windowSafeInsets') windowSafeInsets: WindowSafeInsets = createDefaultWindowSafeInsets();
  @StorageProp('windowWidthVp') windowWidthVp: number = 0;
  @StorageProp('reducedMotion') reducedMotion: boolean = false;
  @Prop palette: BrowserPalette; @Prop maxWidth: number = 480;
  @Prop title: string = ''; @Prop subtitle: string = ''; @Prop showCloseButton: boolean = false;
  @Prop @Watch('onCloseSeqChange') closeSeq: number = 0;
  onDismiss: () => void = () => {}; @BuilderParam content: () => void;
  @State private sheetPresented: boolean = false;
  private dismissNotified: boolean = false;

  aboutToAppear(): void {
    this.dismissNotified = false;
    this.sheetPresented = true;
  }

  aboutToDisappear(): void {
    this.sheetPresented = false;
  }

  private onCloseSeqChange(): void {
    if (this.closeSeq > 0) {
      this.sheetPresented = false;
    }
  }

  private notifyDismissOnce(): void {
    if (this.dismissNotified) { return; }
    this.dismissNotified = true;
    this.sheetPresented = false;
    this.onDismiss();
  }

  private hasHeader(): boolean {
    return this.title.length > 0 || this.showCloseButton;
  }

  private resolveSheetWidth(): Dimension {
    return this.windowWidthVp > this.maxWidth ? this.maxWidth : '100%';
  }

  private buildSheetOptions(): SheetOptions {
    const opts: SheetOptions = {
      detents: [SheetSize.FIT_CONTENT, SheetSize.LARGE],
      preferType: SheetType.BOTTOM,
      width: this.resolveSheetWidth(),
      dragBar: true,
      showClose: false,
      maskColor: this.palette.scrim,
      enableOutsideInteractive: false,
      onWillDismiss: (action: DismissSheetAction) => {
        // Let HarmonyOS play the full slide-down exit animation; notifyDismissOnce runs in onDisappear.
        action.dismiss();
      },
      onDisappear: () => {
        this.notifyDismissOnce();
      }
    };
    if (this.hasHeader()) {
      opts.title = () => { this.NativeSheetHeader(); };
    }
    return applyNativeSheetMaterial(opts, this.palette, this.reducedMotion);
  }

  @Builder
  private NativeSheetHeader() {
    // ArkUI OperationColumnNode applies system horizontal margin (16vp on phone) and fixes custom-builder
    // title height at 48vp. Keep inner Row free of duplicate 16vp horizontal padding and total height <= 48vp.
    Column() {
      Row({ space: 10 }) {
        Column({ space: 1 }) {
          if (this.title.length > 0) {
            Text(this.title).fontSize(15.5).lineHeight(20).fontWeight(FontWeight.Bold).fontColor(this.palette.textPrimary)
              .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          }
          if (this.subtitle.length > 0) {
            Text(this.subtitle).fontSize(11.5).lineHeight(15).fontColor(this.palette.textSecondary)
              .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          }
        }.alignItems(HorizontalAlign.Start).layoutWeight(1)
        if (this.showCloseButton) {
          CircleIconBtn({
            icon: $r('app.media.ic_close'), iconColor: this.palette.iconPrimary, btnBg: this.palette.chipBg,
            btnSize: 32, iconSize: 15, onTap: () => { this.sheetPresented = false; }
          })
        }
      }.width('100%').height(46).alignItems(VerticalAlign.Center)
      Divider().strokeWidth(0.5).color(this.palette.divider)
    }
    .width('100%')
    .padding({ left: this.windowSafeInsets.safeLeft, right: this.windowSafeInsets.safeRight })
  }

  @Builder
  private NativeSheetContent() {
    Column() { this.content() }
      .width('100%')
      .padding({ left: this.windowSafeInsets.safeLeft, right: this.windowSafeInsets.safeRight, bottom: 24 })
  }

  build() {
    Stack()
      .width(0).height(0)
      .bindSheet($$this.sheetPresented, this.NativeSheetContent(), this.buildSheetOptions())
  }
}
