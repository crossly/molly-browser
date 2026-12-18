import { image } from '@kit.ImageKit';
import { createDefaultWindowSafeInsets, WindowSafeInsets } from '../model/LayoutMetrics';
import {
  BrowserPalette, bottomSheetTransition, centerDialogTransition, MOTION_MICRO,
  RADIUS_DIALOG, RADIUS_SHEET_TOP, resolveHostBadgeColor, scrimTransition
} from '../theme/BrowserTheme';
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
  @Prop radius: number = 10;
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
    if (this.isIconVisible()) { return this.palette.isDark ? '#3A3C42' : this.palette.chipBg; }
    return this.solidMonogramBg ? resolveHostBadgeColor(this.url, this.palette.isDark, this.accentColor) : this.palette.chipBg;
  }
  private monogramColor(): string {
    return this.solidMonogramBg ? this.palette.onAccent : resolveHostBadgeColor(this.url, this.palette.isDark, this.accentColor);
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      Text(this.displayLetter)
        .fontSize(this.displayLetter.length > 1 ? Math.max(10, Math.round(this.boxSize * 0.28)) : Math.max(11, Math.round(this.boxSize * 0.42)))
        .fontWeight(FontWeight.Bold).fontColor(this.monogramColor()).opacity(this.isIconVisible() ? 0 : 1)
        .animation({ duration: MOTION_MICRO, curve: Curve.FastOutSlowIn })
      if (this.hasLiveIcon && this.livePixelMap !== null) {
        Image(this.liveIconRev >= 0 ? this.livePixelMap : this.livePixelMap).width(this.iconSize).height(this.iconSize)
          .borderRadius(Math.max(4, Math.round(this.iconSize * 0.22))).objectFit(ImageFit.Contain).interpolation(ImageInterpolation.Medium)
      } else if (this.activeUri.length > 0) {
        Image(this.activeUri).width(this.iconSize).height(this.iconSize)
          .borderRadius(Math.max(4, Math.round(this.iconSize * 0.22))).objectFit(ImageFit.Contain).interpolation(ImageInterpolation.Medium)
          .opacity(this.imgLoaded ? 1 : 0).animation({ duration: MOTION_MICRO, curve: Curve.FastOutSlowIn })
          .onComplete((e) => { if (e && e.width > 0 && e.height > 0) { this.imgLoaded = true; } })
          .onError(() => this.handleError())
      }
    }
    .width(this.boxSize).height(this.boxSize).borderRadius(this.radius).backgroundColor(this.containerBg())
    .animation({ duration: MOTION_MICRO, curve: Curve.FastOutSlowIn })
  }
}

@Component
export struct CircleIconBtn {
  @Prop icon: Resource; @Prop iconColor: string = '#3C4043'; @Prop btnBg: string = 'transparent';
  @Prop btnSize: number = 36; @Prop iconSize: number = 18; @Prop isEnabled: boolean = true;
  onTap: () => void = () => {};

  build() {
    Button({ type: ButtonType.Circle, stateEffect: true }) {
      Image(this.icon).width(this.iconSize).height(this.iconSize).fillColor(this.iconColor)
    }.width(this.btnSize).height(this.btnSize).backgroundColor(this.btnBg === 'transparent' ? Color.Transparent : this.btnBg)
      .enabled(this.isEnabled).onClick(() => this.onTap())
  }
}

@Component
export struct OverlayHeader {
  @StorageProp('windowSafeInsets') windowSafeInsets: WindowSafeInsets = createDefaultWindowSafeInsets();
  @Prop palette: BrowserPalette; @Prop title: string = ''; @Prop badgeText: string = '';
  @Prop rightLabel: string = ''; @Prop rightDanger: boolean = false; @Prop maxWidth: number = 820;
  onClose: () => void = () => {}; onRightTap: () => void = () => {};

  build() {
    Column() {
      Row({ space: 8 }) {
        CircleIconBtn({ icon: $r('app.media.ic_back'), iconColor: this.palette.iconPrimary, btnSize: 40, iconSize: 20, onTap: () => this.onClose() })
        Text(this.title).fontSize(19).fontWeight(FontWeight.Bold).fontColor(this.palette.textPrimary)
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(this.badgeText.length > 0 ? 0 : 1)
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
    }.width('100%').alignItems(HorizontalAlign.Center)
  }
}

@Component
export struct SearchFilterBar {
  @Prop palette: BrowserPalette; @Prop value: string = ''; @Prop placeholder: string = '搜索...'; @Prop maxWidth: number = 820;
  onChange: (val: string) => void = () => {};

  build() {
    Row({ space: 8 }) {
      Image($r('app.media.ic_search')).width(16).height(16).fillColor(this.palette.textSecondary)
      TextInput({ text: this.value, placeholder: this.placeholder }).layoutWeight(1).height(38).fontSize(14).fontColor(this.palette.textPrimary)
        .placeholderColor(this.palette.textSecondary).backgroundColor(Color.Transparent).padding(0).onChange((v: string) => this.onChange(v))
      if (this.value.length > 0) {
        CircleIconBtn({ icon: $r('app.media.ic_close'), iconColor: this.palette.textSecondary, btnSize: 32, iconSize: 15, onTap: () => this.onChange('') })
      }
    }.width('92%').constraintSize({ maxWidth: this.maxWidth - 28 }).height(42).margin({ top: 10, bottom: 6 }).padding({ left: 14, right: 6 })
      .borderRadius(21).backgroundColor(this.palette.omniboxBg).alignItems(VerticalAlign.Center)
  }
}

@Component
export struct EmptyStateView {
  @Prop palette: BrowserPalette; @Prop icon: Resource; @Prop title: string = ''; @Prop subtitle: string = '';

  build() {
    Column({ space: 10 }) {
      Stack({ alignContent: Alignment.Center }) {
        Image(this.icon).width(28).height(28).fillColor(this.palette.textSecondary)
      }.width(64).height(64).borderRadius(32).backgroundColor(this.palette.chipBg)
      Text(this.title).fontSize(16).fontWeight(FontWeight.Medium).fontColor(this.palette.textPrimary)
      if (this.subtitle.length > 0) {
        Text(this.subtitle).fontSize(13).fontColor(this.palette.textSecondary).textAlign(TextAlign.Center).padding({ left: 28, right: 28 }).lineHeight(19)
      }
    }.width('100%').layoutWeight(1).justifyContent(FlexAlign.Center).alignItems(HorizontalAlign.Center).padding({ bottom: 40 })
  }
}

@Component
export struct ModalDialogShell {
  @Prop palette: BrowserPalette; @Prop maxWidth: number = 380; @Prop dismissible: boolean = true;
  onDismiss: () => void = () => {}; @BuilderParam content: () => void;

  build() {
    Stack({ alignContent: Alignment.Center }) {
      Column().width('100%').height('100%').backgroundColor(this.palette.scrim)
        .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
        .transition(scrimTransition()).onClick(() => { if (this.dismissible) { this.onDismiss(); } })
      Column() { this.content() }.width('86%').constraintSize({ maxWidth: Math.min(this.maxWidth, 380) }).padding(20)
        .borderRadius(RADIUS_DIALOG).backgroundColor(this.palette.surfaceElevated).border({ width: 0.6, color: this.palette.divider })
        .shadow({ radius: 28, color: this.palette.shadowColor, offsetX: 0, offsetY: 8 }).transition(centerDialogTransition()).onClick(() => {})
    }.width('100%').height('100%').expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }
}

@Component
export struct ConfirmDialog {
  @Prop palette: BrowserPalette; @Prop title: string = ''; @Prop message: string = '';
  @Prop confirmLabel: string = '确定'; @Prop cancelLabel: string = '取消'; @Prop danger: boolean = false; @Prop maxWidth: number = 380;
  onCancel: () => void = () => {}; onConfirm: () => void = () => {};

  build() {
    ModalDialogShell({ palette: this.palette, maxWidth: this.maxWidth, onDismiss: () => this.onCancel() }) {
      Column({ space: 12 }) {
        Text(this.title).fontSize(17).fontWeight(FontWeight.Bold).fontColor(this.palette.textPrimary).width('100%')
        if (this.message.length > 0) { Text(this.message).fontSize(14).fontColor(this.palette.textSecondary).lineHeight(21).width('100%') }
        Row({ space: 10 }) {
          Button(this.cancelLabel).layoutWeight(1).height(40).fontSize(14).fontWeight(FontWeight.Medium)
            .fontColor(this.palette.textPrimary).backgroundColor(this.palette.chipBg).borderRadius(20).onClick(() => this.onCancel())
          Button(this.confirmLabel).layoutWeight(1).height(40).fontSize(14).fontWeight(FontWeight.Medium)
            .fontColor(this.danger ? this.palette.onDanger : this.palette.onAccent)
            .backgroundColor(this.danger ? this.palette.danger : this.palette.accent).borderRadius(20).onClick(() => this.onConfirm())
        }.width('100%').margin({ top: 4 })
      }.width('100%').alignItems(HorizontalAlign.Start)
    }
  }
}

@Component
export struct ActionChoiceDialog {
  @Prop palette: BrowserPalette; @Prop title: string = ''; @Prop message: string = '';
  @Prop cancelLabel: string = '取消'; @Prop maxWidth: number = 380;
  options: ActionChoiceOption[] = []; onCancel: () => void = () => {};

  build() {
    ModalDialogShell({ palette: this.palette, maxWidth: this.maxWidth, onDismiss: () => this.onCancel() }) {
      Column({ space: 12 }) {
        Text(this.title).fontSize(17).fontWeight(FontWeight.Bold).fontColor(this.palette.textPrimary).width('100%')
        if (this.message.length > 0) { Text(this.message).fontSize(14).lineHeight(20).fontColor(this.palette.textSecondary).width('100%') }
        Column({ space: 8 }) {
          ForEach(this.options, (opt: ActionChoiceOption) => {
            Button(opt.label).width('100%').height(40).fontSize(14).fontWeight(opt.danger ? FontWeight.Medium : FontWeight.Normal)
              .fontColor(opt.danger ? this.palette.onDanger : this.palette.textPrimary)
              .backgroundColor(opt.danger ? this.palette.danger : this.palette.chipBg).borderRadius(20).onClick(() => opt.onTap())
          }, (opt: ActionChoiceOption) => opt.label)
          Button(this.cancelLabel).width('100%').height(38).fontSize(14).fontColor(this.palette.textSecondary)
            .backgroundColor(Color.Transparent).onClick(() => this.onCancel())
        }.width('100%')
      }.width('100%').alignItems(HorizontalAlign.Start)
    }
  }
}

@Component
export struct TwoFieldDialog {
  @Prop palette: BrowserPalette; @Prop title: string = ''; @Prop firstPlaceholder: string = '名称';
  @Prop secondPlaceholder: string = '网址（如 example.com）'; @Prop confirmLabel: string = '保存';
  @Prop initialFirst: string = ''; @Prop initialSecond: string = ''; @Prop maxWidth: number = 380;
  @Prop httpWarningHint: string = '';
  onCancel: () => void = () => {}; onSubmit: (first: string, second: string) => void = () => {};
  @State firstVal: string = ''; @State secondVal: string = '';

  aboutToAppear(): void { this.firstVal = this.initialFirst; this.secondVal = this.initialSecond; }

  build() {
    ModalDialogShell({ palette: this.palette, maxWidth: this.maxWidth, onDismiss: () => this.onCancel() }) {
      Column({ space: 12 }) {
        Text(this.title).fontSize(17).fontWeight(FontWeight.Bold).fontColor(this.palette.textPrimary).width('100%')
        TextInput({ text: this.firstVal, placeholder: this.firstPlaceholder }).height(42).fontSize(14)
          .fontColor(this.palette.textPrimary).placeholderColor(this.palette.textSecondary)
          .backgroundColor(this.palette.omniboxBg).borderRadius(12).padding({ left: 12, right: 12 }).onChange((v: string) => { this.firstVal = v; })
        TextInput({ text: this.secondVal, placeholder: this.secondPlaceholder }).height(42).fontSize(14)
          .fontColor(this.palette.textPrimary).placeholderColor(this.palette.textSecondary)
          .backgroundColor(this.palette.omniboxBg).borderRadius(12).padding({ left: 12, right: 12 })
          .onChange((v: string) => { this.secondVal = v; }).onSubmit(() => this.onSubmit(this.firstVal, this.secondVal))
        if (this.httpWarningHint.length > 0 && this.secondVal.trim().toLowerCase().startsWith('http://')) {
          Text(this.httpWarningHint).fontSize(11.5).lineHeight(16).fontColor(this.palette.accent).width('100%')
        }
        Row({ space: 10 }) {
          Button('取消').layoutWeight(1).height(40).fontSize(14).fontWeight(FontWeight.Medium)
            .fontColor(this.palette.textPrimary).backgroundColor(this.palette.chipBg).borderRadius(20).onClick(() => this.onCancel())
          Button(this.confirmLabel).layoutWeight(1).height(40).fontSize(14).fontWeight(FontWeight.Medium)
            .fontColor(this.palette.onAccent).backgroundColor(this.palette.accent).borderRadius(20).onClick(() => this.onSubmit(this.firstVal, this.secondVal))
        }.width('100%').margin({ top: 4 })
      }.width('100%').alignItems(HorizontalAlign.Start)
    }
  }
}

@Component
export struct BottomSheetShell {
  @StorageProp('windowSafeInsets') windowSafeInsets: WindowSafeInsets = createDefaultWindowSafeInsets();
  @Prop palette: BrowserPalette; @Prop maxWidth: number = 480;
  @Prop title: string = ''; @Prop subtitle: string = ''; @Prop showCloseButton: boolean = false;
  onDismiss: () => void = () => {}; @BuilderParam content: () => void;

  private sheetExpandEdges(): Array<SafeAreaEdge> {
    return this.windowSafeInsets.isPortraitThreeButton ? [] : [SafeAreaEdge.BOTTOM];
  }
  private sheetBottomPad(): number {
    return 20;
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column().width('100%').height('100%').backgroundColor(this.palette.scrim)
        .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM]).transition(scrimTransition()).onClick(() => this.onDismiss())
      Column() {
        Row().width(36).height(4).borderRadius(2).backgroundColor(this.palette.divider).margin({ top: 10, bottom: 6 })
        if (this.title.length > 0 || this.showCloseButton) {
          Row({ space: 10 }) {
            Column({ space: 2 }) {
              if (this.title.length > 0) { Text(this.title).fontSize(16).fontWeight(FontWeight.Bold).fontColor(this.palette.textPrimary).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }) }
              if (this.subtitle.length > 0) { Text(this.subtitle).fontSize(12).fontColor(this.palette.textSecondary).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }) }
            }.alignItems(HorizontalAlign.Start).layoutWeight(1)
            if (this.showCloseButton) {
              CircleIconBtn({ icon: $r('app.media.ic_close'), iconColor: this.palette.iconPrimary, btnBg: this.palette.chipBg, btnSize: 36, iconSize: 16, onTap: () => this.onDismiss() })
            }
          }.width('100%').padding({ left: 18, right: 14, top: 4, bottom: 10 }).alignItems(VerticalAlign.Center)
          Divider().strokeWidth(0.5).color(this.palette.divider)
        }
        Scroll() {
          Column() { this.content() }.width('100%').padding({ bottom: this.sheetBottomPad() })
        }.scrollBar(BarState.Off).width('100%').constraintSize({ maxHeight: '78%' })
      }
      .width('100%').constraintSize({ maxWidth: this.maxWidth })
      .padding({ left: this.windowSafeInsets.safeLeft, right: this.windowSafeInsets.safeRight })
      .backgroundColor(this.palette.surfaceElevated)
      .expandSafeArea([SafeAreaType.SYSTEM], this.sheetExpandEdges())
      .borderRadius({ topLeft: RADIUS_SHEET_TOP, topRight: RADIUS_SHEET_TOP }).border({ width: { top: 0.6, left: 0.6, right: 0.6 }, color: this.palette.divider })
      .shadow({ radius: 28, color: this.palette.shadowColor, offsetX: 0, offsetY: -6 }).transition(bottomSheetTransition()).onClick(() => {})
    }.width('100%').height('100%').expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }
}
