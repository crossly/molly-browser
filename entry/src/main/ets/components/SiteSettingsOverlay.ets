import { createDefaultLayoutMetrics, createDefaultWindowSafeInsets, LayoutMetrics, WindowSafeInsets } from '../model/LayoutMetrics';
import {
  BrowserPalette, fastMotion, fireHaptic, fullPageTransition, HAPTIC_TICK, inlineRevealTransition,
  MOTION_MICRO, RADIUS_CARD, RADIUS_ICON_BOX, RADIUS_INPUT
} from '../theme/BrowserTheme';
import {
  BlockedPopupRecord, SITE_PERMISSION_METAS, SitePermissionDecision, SitePermissionEntry,
  SitePermissionManager, SitePermissionMeta, SitePermissionType, SiteSummaryItem
} from '../engine/SitePermissionManager';
import { BottomSheetShell, EmptyStateView, OverlayHeader, SiteFavicon, SwitchSettingRow } from './OverlayPrimitives';

function permissionSymbol(type: SitePermissionType): Resource | undefined {
  if (type === 'popups') { return $r('sys.symbol.checkmark_shield_fill'); }
  if (type === 'autoplay') { return $r('sys.symbol.play_fill'); }
  if (type === 'location') { return $r('sys.symbol.compass'); }
  return undefined;
}

function permissionIcon(type: SitePermissionType): Resource {
  if (type === 'location') { return $r('app.media.ic_globe'); }
  if (type === 'camera' || type === 'screen_capture') { return $r('app.media.ic_video'); }
  if (type === 'microphone' || type === 'midi') { return $r('app.media.ic_volume_on'); }
  if (type === 'sensor') { return $r('app.media.ic_speed'); }
  if (type === 'popups') { return $r('app.media.ic_shield'); }
  if (type === 'autoplay') { return $r('app.media.ic_play'); }
  return $r('app.media.ic_lock');
}

@Component
struct BlockedPopupItemRow {
  @Prop palette: BrowserPalette;
  @Prop @Watch('syncRecord') popupId: string = '';
  @Consume('bpList') @Watch('syncRecord') list: BlockedPopupRecord[];
  @State curRecord: BlockedPopupRecord | null = null;
  onOpenOnce: (record: BlockedPopupRecord) => void = () => {};

  aboutToAppear(): void {
    this.syncRecord();
  }

  private syncRecord(): void {
    for (let i = 0; i < this.list.length; i++) {
      if (this.list[i].id === this.popupId) {
        this.curRecord = this.list[i];
        return;
      }
    }
    this.curRecord = null;
  }

  build() {
    if (this.curRecord !== null) {
      Row({ space: 10 }) {
        Column({ space: 3 }) {
          Row({ space: 6 }) {
            Text(this.curRecord!.targetHost || '新窗口')
              .fontSize(14).fontWeight(FontWeight.Medium).fontColor(this.palette.textPrimary)
              .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
            Text(SitePermissionManager.blockedPopupReasonLabel(this.curRecord!.reason))
              .fontSize(10.5).fontWeight(FontWeight.Medium).fontColor(this.palette.textSecondary)
              .padding({ left: 7, right: 7, top: 2, bottom: 2 }).borderRadius(8)
              .backgroundColor(this.palette.chipBg)
          }.width('100%').alignItems(VerticalAlign.Center)
          Text(this.curRecord!.targetUrl)
            .fontSize(11).fontColor(this.palette.textSecondary)
            .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%')
        }.alignItems(HorizontalAlign.Start).layoutWeight(1)

        Button('打开', { type: ButtonType.Capsule, stateEffect: true })
          .height(30).fontSize(12).fontWeight(FontWeight.Medium)
          .fontColor(this.palette.accent).backgroundColor(this.palette.accentSoftBg)
          .padding({ left: 12, right: 12 })
          .onClick(() => {
            if (this.curRecord !== null) { fireHaptic(HAPTIC_TICK); this.onOpenOnce(this.curRecord); }
          })
      }
      .width('100%').padding({ left: 16, right: 14, top: 11, bottom: 11 }).alignItems(VerticalAlign.Center)
    }
  }
}

@Component
export struct BlockedPopupsSheet {
  @Prop palette: BrowserPalette;
  @Prop layout: LayoutMetrics = createDefaultLayoutMetrics();
  @Prop @Watch('syncSnapshot') sourceUrl: string = '';
  @Prop @Watch('syncSnapshot') isIncognito: boolean = false;
  @Prop @Watch('syncSnapshot') sitePopupDecision: SitePermissionDecision | null = null;
  @Prop @Watch('syncSnapshot') records: BlockedPopupRecord[] = [];
  @Provide('bpList') providedList: BlockedPopupRecord[] = [];

  @State private displaySourceUrl: string = '';
  @State private displayIsIncognito: boolean = false;
  @State private displayDecision: SitePermissionDecision | null = null;
  @State private closeSeq: number = 0;

  onDismiss: () => void = () => {};
  onOpenPopupOnce: (record: BlockedPopupRecord) => void = () => {};
  onSetSitePopupPolicy: (decision: SitePermissionDecision | null) => void = () => {};
  onOpenSiteSettings: () => void = () => {};

  aboutToAppear(): void { this.syncSnapshot(); }
  private syncSnapshot(): void {
    // Freeze rendered content once exit animation starts so FIT_CONTENT height never collapses mid-dismiss.
    if (this.closeSeq > 0) { return; }
    this.providedList = this.records.slice();
    this.displaySourceUrl = this.sourceUrl;
    this.displayIsIncognito = this.isIncognito;
    this.displayDecision = this.sitePopupDecision;
  }

  private hostLabel(): string {
    return SitePermissionManager.extractDisplayHost(this.displaySourceUrl) || '当前网站';
  }

  build() {
    BottomSheetShell({
      palette: this.palette,
      maxWidth: this.layout.sheetMaxWidth,
      title: `已拦截弹出式窗口 (${this.providedList.length})`,
      subtitle: this.hostLabel(),
      showCloseButton: true,
      closeSeq: this.closeSeq,
      onDismiss: () => this.onDismiss()
    }) {
      Column({ space: 0 }) {
        // Per-site popup override quick switch
        if (SitePermissionManager.normalizeOrigin(this.displaySourceUrl).length > 0) {
          SwitchSettingRow({
            palette: this.palette,
            icon: $r('app.media.ic_shield'),
            title: this.displayIsIncognito ? '本次无痕允许此站弹窗' : '始终允许此站弹出式窗口',
            sub: this.displayDecision === 'allow'
              ? '已放行此站常规弹窗与重定向（仍受广告规则保护）'
              : '若此站为登录授权或网银页面，可在此为本站放行',
            isOn: this.displayDecision === 'allow',
            onToggle: (isOn: boolean) => {
              if (this.closeSeq > 0) { return; }
              fireHaptic(HAPTIC_TICK);
              this.onSetSitePopupPolicy(isOn ? 'allow' : null);
            }
          })
          Divider().strokeWidth(0.5).color(this.palette.divider)
        }

        if (this.providedList.length === 0) {
          EmptyStateView({
            palette: this.palette,
            icon: $r('app.media.ic_shield'),
            title: '本页暂无待查看的被拦截弹窗',
            subtitle: '当网页尝试弹出新窗口被拦截时，会在此处列出，方便按需单次放行。',
            compact: true
          })
        } else {
          Column() {
            ForEach(this.providedList, (rec: BlockedPopupRecord, idx: number) => {
              Column() {
                if (idx > 0) {
                  Divider().strokeWidth(0.5).color(this.palette.divider).margin({ left: 16, right: 16 })
                }
                BlockedPopupItemRow({
                  palette: this.palette,
                  popupId: rec.id,
                  onOpenOnce: (r: BlockedPopupRecord) => {
                    if (this.closeSeq > 0) { return; }
                    this.closeSeq++;
                    this.onOpenPopupOnce(r);
                  }
                })
              }.width('100%')
            }, (rec: BlockedPopupRecord) => rec.id)
          }.width('100%')
        }

        Divider().strokeWidth(0.5).color(this.palette.divider)
        Row() {
          Text('前往「网站设置」管理所有站点弹窗规则')
            .fontSize(13).fontWeight(FontWeight.Medium).fontColor(this.palette.accent)
        }
        .width('100%').justifyContent(FlexAlign.Center).padding({ top: 13, bottom: 6 })
        .onClick(() => { if (this.closeSeq > 0) { return; } this.closeSeq++; this.onOpenSiteSettings(); })
      }.width('100%')
    }
  }
}

@Component
struct PermissionCategoryRow {
  @Prop palette: BrowserPalette;
  @Prop permType: SitePermissionType = 'location';
  @Consume('spRev') rev: number;
  onSelect: (t: SitePermissionType) => void = () => {};

  private meta(): SitePermissionMeta { return SitePermissionManager.getMeta(this.permType); }
  private defaultText(): string {
    const _r = this.rev;
    return SitePermissionManager.decisionLabel(this.permType, SitePermissionManager.getGlobalDefault(this.permType));
  }
  private countText(): string {
    const _r = this.rev;
    const n = SitePermissionManager.getOverrideCountForType(this.permType);
    return n > 0 ? ` · ${n} 个站点例外` : '';
  }

  build() {
    Row({ space: 12 }) {
      Stack({ alignContent: Alignment.Center }) {
        if (permissionSymbol(this.permType) !== undefined) {
          SymbolGlyph(permissionSymbol(this.permType)!).fontSize(18).fontColor([this.palette.accent])
        } else {
          Image(permissionIcon(this.permType)).width(18).height(18).fillColor(this.palette.accent)
        }
      }.width(36).height(36).borderRadius(RADIUS_ICON_BOX).backgroundColor(this.palette.accentSoftBg)

      Column({ space: 2 }) {
        Text(this.meta().label).fontSize(15).fontWeight(FontWeight.Medium).fontColor(this.palette.textPrimary)
        Text(`${this.defaultText()}${this.countText()}`)
          .fontSize(12).fontColor(this.palette.textSecondary).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
      }.alignItems(HorizontalAlign.Start).layoutWeight(1)

      SymbolGlyph($r('sys.symbol.chevron_right')).fontSize(15).fontColor([this.palette.textSecondary])
    }
    .width('100%').padding({ left: 14, right: 14, top: 12, bottom: 12 }).alignItems(VerticalAlign.Center)
    .onClick(() => this.onSelect(this.permType))
  }
}

@Component
struct PermissionSiteOverrideRow {
  @Prop palette: BrowserPalette;
  @Prop entryOrigin: string = '';
  @Prop permType: SitePermissionType = 'location';
  @Consume('spRev') rev: number;
  onChangeDecision: (origin: string, decision: SitePermissionDecision | null) => void = () => {};

  private currentDecision(): SitePermissionDecision | null {
    const _r = this.rev;
    return SitePermissionManager.getSiteOverride(this.entryOrigin, this.permType, false);
  }

  private cycleDecision(): void {
    const meta = SitePermissionManager.getMeta(this.permType);
    const cur = this.currentDecision();
    const opts = meta.siteOptions;
    if (opts.length === 0) { return; }
    const idx = cur !== null ? opts.indexOf(cur) : -1;
    let next = opts[(idx + 1) % opts.length];
    if (next === 'allow' && !SitePermissionManager.canRememberAllow(this.entryOrigin, this.permType, false)) {
      next = 'block';
    }
    fireHaptic(HAPTIC_TICK);
    this.onChangeDecision(this.entryOrigin, next);
  }

  build() {
    Row({ space: 10 }) {
      SiteFavicon({
        palette: this.palette, url: this.entryOrigin, title: SitePermissionManager.extractDisplayHost(this.entryOrigin),
        isIncognito: false, boxSize: 32, iconSize: 18, radius: 9
      })
      Column({ space: 2 }) {
        Text(SitePermissionManager.extractDisplayHost(this.entryOrigin))
          .fontSize(14).fontWeight(FontWeight.Medium).fontColor(this.palette.textPrimary)
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(this.entryOrigin).fontSize(11).fontColor(this.palette.textSecondary)
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
      }.alignItems(HorizontalAlign.Start).layoutWeight(1)

      Text(SitePermissionManager.siteDecisionBadge(this.permType, this.currentDecision()))
        .fontSize(12).fontWeight(FontWeight.Medium)
        .fontColor(this.currentDecision() === 'allow' ? this.palette.success : (this.currentDecision() === 'block' ? this.palette.danger : this.palette.accent))
        .padding({ left: 10, right: 10, top: 5, bottom: 5 }).borderRadius(12)
        .backgroundColor(this.currentDecision() === 'allow' ? this.palette.successSoftBg : (this.currentDecision() === 'block' ? this.palette.dangerSoftBg : this.palette.accentSoftBg))
        .onClick(() => this.cycleDecision())

      Stack({ alignContent: Alignment.Center }) {
        SymbolGlyph($r('sys.symbol.xmark')).fontSize(14).fontColor([this.palette.textSecondary])
      }.width(34).height(34).borderRadius(17).backgroundColor(this.palette.chipBg)
        .onClick(() => { fireHaptic(HAPTIC_TICK); this.onChangeDecision(this.entryOrigin, null); })
    }
    .width('100%').padding({ left: 14, right: 12, top: 10, bottom: 10 }).alignItems(VerticalAlign.Center)
  }
}

@Component
struct SiteDetailPermissionRow {
  @Prop palette: BrowserPalette;
  @Prop origin: string = '';
  @Prop permType: SitePermissionType = 'location';
  @Consume('spRev') rev: number;
  onChangeDecision: (type: SitePermissionType, decision: SitePermissionDecision | null) => void = () => {};

  private meta(): SitePermissionMeta { return SitePermissionManager.getMeta(this.permType); }
  private overrideVal(): SitePermissionDecision | null {
    const _r = this.rev;
    return SitePermissionManager.getSiteOverride(this.origin, this.permType, false);
  }
  private subLabel(): string {
    const ov = this.overrideVal();
    if (ov !== null) {
      return `已自定义：${SitePermissionManager.siteDecisionBadge(this.permType, ov)}`;
    }
    const _r = this.rev;
    return `跟随默认（${SitePermissionManager.decisionLabel(this.permType, SitePermissionManager.getGlobalDefault(this.permType))}）`;
  }
  private cycle(): void {
    const meta = this.meta();
    const cur = this.overrideVal();
    const cycle: Array<SitePermissionDecision | null> = [null];
    for (let i = 0; i < meta.siteOptions.length; i++) {
      const candidate = meta.siteOptions[i];
      if (candidate === 'allow' && !SitePermissionManager.canRememberAllow(this.origin, this.permType, false)) { continue; }
      cycle.push(candidate);
    }
    const curIdx = cycle.indexOf(cur);
    const next = cycle[(curIdx + 1) % cycle.length];
    fireHaptic(HAPTIC_TICK);
    this.onChangeDecision(this.permType, next);
  }

  build() {
    Row({ space: 12 }) {
      Stack({ alignContent: Alignment.Center }) {
        if (permissionSymbol(this.permType) !== undefined) {
          SymbolGlyph(permissionSymbol(this.permType)!).fontSize(17).fontColor([this.palette.accent])
        } else {
          Image(permissionIcon(this.permType)).width(17).height(17).fillColor(this.palette.accent)
        }
      }.width(34).height(34).borderRadius(RADIUS_ICON_BOX).backgroundColor(this.palette.accentSoftBg)
      Column({ space: 2 }) {
        Text(this.meta().label).fontSize(14).fontWeight(FontWeight.Medium).fontColor(this.palette.textPrimary)
        Text(this.subLabel()).fontSize(11.5).fontColor(this.palette.textSecondary)
      }.alignItems(HorizontalAlign.Start).layoutWeight(1)

      Text(this.overrideVal() !== null ? SitePermissionManager.siteDecisionBadge(this.permType, this.overrideVal()) : '默认')
        .fontSize(12).fontWeight(FontWeight.Medium)
        .fontColor(this.overrideVal() === 'allow'
          ? this.palette.success
          : (this.overrideVal() === 'block' ? this.palette.danger : this.palette.textPrimary))
        .padding({ left: 10, right: 10, top: 5, bottom: 5 }).borderRadius(12)
        .backgroundColor(this.overrideVal() === 'allow'
          ? this.palette.successSoftBg
          : (this.overrideVal() === 'block' ? this.palette.dangerSoftBg : this.palette.chipBg))
        .onClick(() => this.cycle())
    }.width('100%').padding({ left: 14, right: 14, top: 11, bottom: 11 }).alignItems(VerticalAlign.Center)
  }
}

@Component
export struct SiteSettingsOverlay {
  @StorageProp('windowSafeInsets') windowSafeInsets: WindowSafeInsets = createDefaultWindowSafeInsets();
  @Prop palette: BrowserPalette;
  @Prop layout: LayoutMetrics = createDefaultLayoutMetrics();
  @Prop reducedMotion: boolean = false;
  @Prop initialOrigin: string = '';
  @Prop initialPermissionType: SitePermissionType | '' = '';
  @Prop @Watch('syncRevision') revision: number = 0;

  @Provide('spRev') providedRev: number = 0;
  @State @Watch('resetScrollPosition') activeTab: 'by_perm' | 'by_site' = 'by_perm';
  @State @Watch('onSelectionChanged') selectedPerm: SitePermissionType | '' = '';
  @State @Watch('onSelectionChanged') selectedOrigin: string = '';
  @State isScrolled: boolean = false;
  @State addHostDraft: string = '';
  @State confirmingResetAll: boolean = false;
  @State totalOverrideCount: number = 0;
  @State siteSummaries: SiteSummaryItem[] = [];
  @State selectedPermDefault: SitePermissionDecision = 'ask';
  @State selectedPermEntries: SitePermissionEntry[] = [];
  @State selectedOriginOverrideCount: number = 0;
  private contentScroller: Scroller = new Scroller();

  onDismiss: () => void = () => {};
  onRegisterBack: (handler: (() => boolean) | undefined) => void = () => {};
  onGlobalDefaultChanged: (type: SitePermissionType, decision: SitePermissionDecision) => void = () => {};
  onSiteOverrideChanged: (origin: string, type: SitePermissionType, decision: SitePermissionDecision | null) => void = () => {};
  onResetOrigin: (origin: string) => void = () => {};
  onResetAll: () => void = () => {};

  aboutToAppear(): void {
    if (this.initialOrigin.length > 0) {
      this.activeTab = 'by_site';
      this.selectedOrigin = SitePermissionManager.normalizeOrigin(this.initialOrigin);
    } else if (this.initialPermissionType !== '') {
      this.activeTab = 'by_perm';
      this.selectedPerm = this.initialPermissionType;
    }
    this.syncSnapshots();
    this.onRegisterBack((): boolean => {
      if (this.confirmingResetAll) { this.confirmingResetAll = false; return true; }
      if (this.selectedPerm !== '') { this.selectedPerm = ''; this.addHostDraft = ''; return true; }
      if (this.selectedOrigin.length > 0) { this.selectedOrigin = ''; return true; }
      return false;
    });
  }

  aboutToDisappear(): void { this.onRegisterBack(undefined); }

  private syncRevision(): void { this.syncSnapshots(); }

  private syncScrollState(): void {
    let y = 0;
    try {
      const off = this.contentScroller.currentOffset();
      if (off !== undefined && off !== null) { y = off.yOffset; }
    } catch (_e) {
      y = 0;
    }
    const next = y > 4;
    if (next !== this.isScrolled) { this.isScrolled = next; }
  }

  private resetScrollPosition(): void {
    if (this.isScrolled) { this.isScrolled = false; }
    try { this.contentScroller.scrollTo({ xOffset: 0, yOffset: 0 }); } catch (_e) {}
  }

  private onSelectionChanged(): void {
    this.syncSnapshots();
    this.resetScrollPosition();
  }

  private syncSnapshots(): void {
    this.providedRev = this.revision;
    this.totalOverrideCount = SitePermissionManager.getTotalOverrideCount();
    this.siteSummaries = SitePermissionManager.getAllSiteSummaries(false);
    if (this.selectedPerm !== '') {
      this.selectedPermDefault = SitePermissionManager.getGlobalDefault(this.selectedPerm);
      this.selectedPermEntries = SitePermissionManager.getEntriesForType(this.selectedPerm, false);
    } else {
      this.selectedPermEntries = [];
    }
    if (this.selectedOrigin.length > 0) {
      this.selectedOriginOverrideCount = SitePermissionManager.getEntriesForOrigin(this.selectedOrigin, false).length;
    } else {
      this.selectedOriginOverrideCount = 0;
    }
  }

  private currentTitle(): string {
    if (this.selectedPerm !== '') { return SitePermissionManager.getMeta(this.selectedPerm).label; }
    if (this.selectedOrigin.length > 0) { return SitePermissionManager.extractDisplayHost(this.selectedOrigin); }
    return '网站设置与权限';
  }

  private handleBack(): void {
    if (this.confirmingResetAll) { this.confirmingResetAll = false; return; }
    if (this.selectedPerm !== '') { this.selectedPerm = ''; this.addHostDraft = ''; return; }
    if (this.selectedOrigin.length > 0) { this.selectedOrigin = ''; return; }
    this.onDismiss();
  }

  private submitAddSiteException(decision: SitePermissionDecision): void {
    if (this.selectedPerm === '') { return; }
    let raw = this.addHostDraft.trim();
    if (raw.length === 0) { return; }
    if (raw.indexOf('://') < 0) { raw = `https://${raw}`; }
    const norm = SitePermissionManager.normalizeOrigin(raw);
    if (norm.length === 0) { return; }
    this.addHostDraft = '';
    try { this.getUIContext().getFocusController().clearFocus(); } catch (_e) {}
    fireHaptic(HAPTIC_TICK);
    this.onSiteOverrideChanged(norm, this.selectedPerm, decision);
  }

  private activePerm(): SitePermissionType {
    return this.selectedPerm === '' ? 'location' : this.selectedPerm;
  }

  @Builder
  private PermissionDetailView() {
    Column({ space: 14 }) {
      // 1. Global default policy card
      Column({ space: 10 }) {
        Text('全局默认策略').fontSize(13).fontWeight(FontWeight.Medium).fontColor(this.palette.accent).width('100%')
        Text(SitePermissionManager.getMeta(this.activePerm()).description)
          .fontSize(12.5).lineHeight(18).fontColor(this.palette.textSecondary).width('100%')
        Row({ space: 8 }) {
          ForEach(SitePermissionManager.getMeta(this.activePerm()).globalOptions, (opt: SitePermissionDecision) => {
            Button(SitePermissionManager.decisionLabel(this.activePerm(), opt), { type: ButtonType.Capsule, stateEffect: true })
              .layoutWeight(1).height(38).fontSize(13).fontWeight(FontWeight.Medium)
              .fontColor(this.selectedPermDefault === opt ? this.palette.onAccent : this.palette.textPrimary)
              .backgroundColor(this.selectedPermDefault === opt ? this.palette.accent : this.palette.chipBg)
              .animation(fastMotion(MOTION_MICRO, this.reducedMotion))
              .onClick(() => {
                if (this.selectedPerm !== '' && this.selectedPermDefault !== opt) {
                  fireHaptic(HAPTIC_TICK);
                  this.onGlobalDefaultChanged(this.selectedPerm, opt);
                }
              })
          }, (opt: SitePermissionDecision) => `${this.selectedPerm}_${opt}`)
        }.width('100%')
      }
      .width('100%').padding(16).backgroundColor(this.palette.cardBg).borderRadius(RADIUS_CARD)
      .border({ width: 0.5, color: this.palette.cardBorder })
      .shadow({ radius: 14, color: this.palette.isDark ? '#30000000' : '#0E141016', offsetX: 0, offsetY: 4 })

      // 2. Add site exception card
      Column({ space: 10 }) {
        Text('添加网站例外').fontSize(13).fontWeight(FontWeight.Medium).fontColor(this.palette.textPrimary).width('100%')
        TextInput({ text: this.addHostDraft, placeholder: '输入域名，如 example.com 或 https://...' })
          .height(40).fontSize(13.5).fontColor(this.palette.textPrimary).placeholderColor(this.palette.textSecondary)
          .backgroundColor(this.palette.pageBg).borderRadius(RADIUS_INPUT).padding({ left: 12, right: 12 })
          .onChange((v: string) => { this.addHostDraft = v; })
        Row({ space: 8 }) {
          if (SitePermissionManager.getMeta(this.activePerm()).allowPersistentGrant) {
            Button('添加到允许', { type: ButtonType.Capsule, stateEffect: true })
              .layoutWeight(1).height(36).fontSize(12.5).fontWeight(FontWeight.Medium)
              .fontColor(this.palette.success).backgroundColor(this.palette.successSoftBg)
              .enabled(this.addHostDraft.trim().length > 0)
              .onClick(() => this.submitAddSiteException('allow'))
          }
          Button('添加到禁止', { type: ButtonType.Capsule, stateEffect: true })
            .layoutWeight(1).height(36).fontSize(12.5).fontWeight(FontWeight.Medium)
            .fontColor(this.palette.danger).backgroundColor(this.palette.dangerSoftBg)
            .enabled(this.addHostDraft.trim().length > 0)
            .onClick(() => this.submitAddSiteException('block'))
        }.width('100%')
      }
      .width('100%').padding(16).backgroundColor(this.palette.cardBg).borderRadius(RADIUS_CARD)
      .border({ width: 0.5, color: this.palette.cardBorder })
      .shadow({ radius: 14, color: this.palette.isDark ? '#30000000' : '#0E141016', offsetX: 0, offsetY: 4 })

      // 3. Existing exceptions list
      Column({ space: 6 }) {
        Text(`已配置的网站例外 (${this.selectedPermEntries.length})`)
          .fontSize(13).fontWeight(FontWeight.Medium).fontColor(this.palette.textSecondary).width('100%').padding({ left: 4 })
        if (this.selectedPermEntries.length === 0) {
          Column() {
            EmptyStateView({
              palette: this.palette,
              icon: $r('app.media.ic_lock'),
              title: '暂无单站例外',
              subtitle: '当你在浏览网页时选择「始终允许」或「禁止」，或上方手动添加后，将在此处集中管理。',
              compact: true
            })
          }
          .width('100%').backgroundColor(this.palette.cardBg).borderRadius(RADIUS_CARD)
          .border({ width: 0.5, color: this.palette.cardBorder })
          .shadow({ radius: 14, color: this.palette.isDark ? '#30000000' : '#0E141016', offsetX: 0, offsetY: 4 })
        } else {
          Column() {
            ForEach(this.selectedPermEntries, (entry: SitePermissionEntry, idx: number) => {
              Column() {
                if (idx > 0) { Divider().strokeWidth(0.5).color(this.palette.divider).margin({ left: 56, right: 14 }) }
                PermissionSiteOverrideRow({
                  palette: this.palette,
                  entryOrigin: entry.origin,
                  permType: this.activePerm(),
                  onChangeDecision: (origin: string, d: SitePermissionDecision | null) => {
                    if (this.selectedPerm !== '') { this.onSiteOverrideChanged(origin, this.selectedPerm, d); }
                  }
                })
              }.width('100%')
            }, (entry: SitePermissionEntry) => entry.origin)
          }
          .width('100%').backgroundColor(this.palette.cardBg).borderRadius(RADIUS_CARD).clip(true)
          .border({ width: 0.5, color: this.palette.cardBorder })
          .shadow({ radius: 14, color: this.palette.isDark ? '#30000000' : '#0E141016', offsetX: 0, offsetY: 4 })
        }
      }.width('100%')
    }.width('100%')
  }

  @Builder
  private SiteDetailView() {
    Column({ space: 14 }) {
      Row({ space: 12 }) {
        SiteFavicon({
          palette: this.palette, url: this.selectedOrigin, title: SitePermissionManager.extractDisplayHost(this.selectedOrigin),
          isIncognito: false, boxSize: 40, iconSize: 22, radius: 12
        })
        Column({ space: 2 }) {
          Text(SitePermissionManager.extractDisplayHost(this.selectedOrigin)).fontSize(15).fontWeight(FontWeight.Bold).fontColor(this.palette.textPrimary)
          Text(this.selectedOrigin).fontSize(11.5).fontColor(this.palette.textSecondary).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        }.alignItems(HorizontalAlign.Start).layoutWeight(1)
      }
      .width('100%').padding(14).backgroundColor(this.palette.cardBg).borderRadius(RADIUS_CARD)
      .border({ width: 0.5, color: this.palette.cardBorder })
      .shadow({ radius: 14, color: this.palette.isDark ? '#30000000' : '#0E141016', offsetX: 0, offsetY: 4 })

      Column() {
        ForEach(SITE_PERMISSION_METAS, (meta: SitePermissionMeta, idx: number) => {
          Column() {
            if (idx > 0) { Divider().strokeWidth(0.5).color(this.palette.divider).margin({ left: 60, right: 14 }) }
            SiteDetailPermissionRow({
              palette: this.palette,
              origin: this.selectedOrigin,
              permType: meta.type,
              onChangeDecision: (t: SitePermissionType, next: SitePermissionDecision | null) => this.onSiteOverrideChanged(this.selectedOrigin, t, next)
            })
          }.width('100%')
        }, (meta: SitePermissionMeta) => meta.type)
      }
      .width('100%').backgroundColor(this.palette.cardBg).borderRadius(RADIUS_CARD).clip(true)
      .border({ width: 0.5, color: this.palette.cardBorder })
      .shadow({ radius: 14, color: this.palette.isDark ? '#30000000' : '#0E141016', offsetX: 0, offsetY: 4 })

      if (this.selectedOriginOverrideCount > 0) {
        Button('重置此站所有权限为默认', { type: ButtonType.Capsule, stateEffect: true })
          .width('100%').height(42).fontSize(14).fontWeight(FontWeight.Medium)
          .fontColor(this.palette.danger).backgroundColor(this.palette.dangerSoftBg)
          .onClick(() => {
            fireHaptic(HAPTIC_TICK);
            this.onResetOrigin(this.selectedOrigin);
          })
      }
    }.width('100%')
  }

  build() {
    Stack({ alignContent: Alignment.Top }) {
      Scroll(this.contentScroller) {
        Column({ space: 14 }) {
          if (this.selectedPerm !== '') {
            this.PermissionDetailView()
          } else if (this.selectedOrigin.length > 0) {
            this.SiteDetailView()
          } else {
            // Segment Switcher: 按权限管理 / 按网站管理
            Row({ space: 6 }) {
              Button('按权限管理', { type: ButtonType.Capsule, stateEffect: true })
                .layoutWeight(1).height(36).fontSize(13.5).fontWeight(FontWeight.Medium)
                .fontColor(this.activeTab === 'by_perm' ? this.palette.accent : this.palette.textPrimary)
                .backgroundColor(this.activeTab === 'by_perm' ? this.palette.accentSoftBg : Color.Transparent)
                .border({ width: this.activeTab === 'by_perm' ? 1 : 0, color: this.palette.accent })
                .animation(fastMotion(MOTION_MICRO, this.reducedMotion))
                .onClick(() => { this.activeTab = 'by_perm'; })
              Button(`按网站管理 (${this.siteSummaries.length})`, { type: ButtonType.Capsule, stateEffect: true })
                .layoutWeight(1).height(36).fontSize(13.5).fontWeight(FontWeight.Medium)
                .fontColor(this.activeTab === 'by_site' ? this.palette.accent : this.palette.textPrimary)
                .backgroundColor(this.activeTab === 'by_site' ? this.palette.accentSoftBg : Color.Transparent)
                .border({ width: this.activeTab === 'by_site' ? 1 : 0, color: this.palette.accent })
                .animation(fastMotion(MOTION_MICRO, this.reducedMotion))
                .onClick(() => { this.activeTab = 'by_site'; })
            }
            .width('100%').padding(4).borderRadius(22).backgroundColor(this.palette.cardBg)
            .border({ width: 0.5, color: this.palette.cardBorder })
            .shadow({ radius: 12, color: this.palette.isDark ? '#28000000' : '#0A141016', offsetX: 0, offsetY: 3 })

            if (this.activeTab === 'by_perm') {
              Column() {
                ForEach(SITE_PERMISSION_METAS, (meta: SitePermissionMeta, idx: number) => {
                  Column() {
                    if (idx > 0) { Divider().strokeWidth(0.5).color(this.palette.divider).margin({ left: 62, right: 14 }) }
                    PermissionCategoryRow({
                      palette: this.palette,
                      permType: meta.type,
                      onSelect: (t: SitePermissionType) => { this.selectedPerm = t; }
                    })
                  }.width('100%')
                }, (meta: SitePermissionMeta) => meta.type)
              }
              .width('100%').backgroundColor(this.palette.cardBg).borderRadius(RADIUS_CARD).clip(true)
              .border({ width: 0.5, color: this.palette.cardBorder })
              .shadow({ radius: 14, color: this.palette.isDark ? '#30000000' : '#0E141016', offsetX: 0, offsetY: 4 })
            } else {
              if (this.siteSummaries.length === 0) {
                Column() {
                  EmptyStateView({
                    palette: this.palette,
                    icon: $r('app.media.ic_globe'),
                    title: '尚未保存任何单站权限',
                    subtitle: '当你为某个网站选择「始终允许 / 禁止」权限，或放行弹出式窗口后，网站会出现在这里方便随时修改。',
                    compact: true
                  })
                }
                .width('100%').backgroundColor(this.palette.cardBg).borderRadius(RADIUS_CARD)
                .border({ width: 0.5, color: this.palette.cardBorder })
                .shadow({ radius: 14, color: this.palette.isDark ? '#30000000' : '#0E141016', offsetX: 0, offsetY: 4 })
              } else {
                Column() {
                  ForEach(this.siteSummaries, (site: SiteSummaryItem, idx: number) => {
                    Column() {
                      if (idx > 0) { Divider().strokeWidth(0.5).color(this.palette.divider).margin({ left: 60, right: 14 }) }
                      Row({ space: 12 }) {
                        SiteFavicon({
                          palette: this.palette, url: site.origin, title: site.host,
                          isIncognito: false, boxSize: 36, iconSize: 20, radius: RADIUS_ICON_BOX
                        })
                        Column({ space: 3 }) {
                          Text(site.host).fontSize(14.5).fontWeight(FontWeight.Medium).fontColor(this.palette.textPrimary)
                            .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
                          Text(site.entries.map((e: SitePermissionEntry) =>
                            `${SitePermissionManager.getMeta(e.type).label}:${SitePermissionManager.siteDecisionBadge(e.type, e.decision)}`
                          ).join(' · '))
                            .fontSize(11.5).fontColor(this.palette.textSecondary)
                            .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
                        }.alignItems(HorizontalAlign.Start).layoutWeight(1)
                        SymbolGlyph($r('sys.symbol.chevron_right')).fontSize(15).fontColor([this.palette.textSecondary])
                      }
                      .width('100%').padding({ left: 14, right: 14, top: 12, bottom: 12 }).alignItems(VerticalAlign.Center)
                      .onClick(() => { this.selectedOrigin = site.origin; })
                    }.width('100%')
                  }, (site: SiteSummaryItem) => `${site.origin}_${this.providedRev}`)
                }
                .width('100%').backgroundColor(this.palette.cardBg).borderRadius(RADIUS_CARD).clip(true)
                .border({ width: 0.5, color: this.palette.cardBorder })
                .shadow({ radius: 14, color: this.palette.isDark ? '#30000000' : '#0E141016', offsetX: 0, offsetY: 4 })
              }
            }

            // Reset all persistent site overrides (with secondary confirmation)
            if (this.totalOverrideCount > 0) {
              if (this.confirmingResetAll) {
                Column({ space: 10 }) {
                  Text('重置所有网站权限？').fontSize(14.5).fontWeight(FontWeight.Bold).fontColor(this.palette.textPrimary).width('100%')
                  Text(`将清除已保存的 ${this.totalOverrideCount} 条单站权限与弹窗例外，恢复跟随全局默认设置。`)
                    .fontSize(12.5).lineHeight(18).fontColor(this.palette.textSecondary).width('100%')
                  Row({ space: 10 }) {
                    Button('取消', { type: ButtonType.Capsule, stateEffect: true })
                      .layoutWeight(1).height(38).fontSize(13.5).fontColor(this.palette.textPrimary).backgroundColor(this.palette.chipBg)
                      .onClick(() => { this.confirmingResetAll = false; })
                    Button('确认重置', { type: ButtonType.Capsule, stateEffect: true })
                      .layoutWeight(1).height(38).fontSize(13.5).fontWeight(FontWeight.Medium)
                      .fontColor(this.palette.onDanger).backgroundColor(this.palette.danger)
                      .onClick(() => { this.confirmingResetAll = false; fireHaptic(HAPTIC_TICK); this.onResetAll(); })
                  }.width('100%')
                }
                .width('100%').padding(16).backgroundColor(this.palette.cardBg).borderRadius(RADIUS_CARD)
                .border({ width: 0.8, color: this.palette.danger })
                .shadow({ radius: 14, color: this.palette.isDark ? '#30000000' : '#0E141016', offsetX: 0, offsetY: 4 })
                .transition(inlineRevealTransition(this.reducedMotion))
              } else {
                Button(`重置所有网站权限 (${this.totalOverrideCount})`, { type: ButtonType.Capsule, stateEffect: true })
                  .width('100%').height(42).fontSize(13.5).fontWeight(FontWeight.Medium)
                  .fontColor(this.palette.danger).backgroundColor(this.palette.dangerSoftBg)
                  .onClick(() => { this.confirmingResetAll = true; })
              }
            }
          }
          Blank().height(20)
        }
        .width('100%').constraintSize({ maxWidth: this.layout.settingsMaxWidth })
        .padding({
          left: Math.max(this.layout.horizontalPadding, this.windowSafeInsets.safeLeft),
          right: Math.max(this.layout.horizontalPadding, this.windowSafeInsets.safeRight),
          top: 64
        })
      }
      .width('100%').height('100%').align(Alignment.Top).scrollBar(BarState.Off).edgeEffect(EdgeEffect.Spring)
      .expandSafeArea([SafeAreaType.SYSTEM], this.windowSafeInsets.isPortraitThreeButton ? [SafeAreaEdge.TOP] : [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
      .onDidScroll(() => this.syncScrollState())

      OverlayHeader({
        palette: this.palette,
        title: this.currentTitle(),
        maxWidth: this.layout.settingsMaxWidth,
        translucent: true,
        scrolled: this.isScrolled,
        onClose: () => this.handleBack()
      })
    }
    .width('100%').height('100%').backgroundColor(this.palette.pageBg)
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
    .transition(fullPageTransition())
  }
}
