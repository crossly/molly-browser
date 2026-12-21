import { createDefaultLayoutMetrics, createDefaultWindowSafeInsets, LayoutMetrics, WindowSafeInsets } from '../model/LayoutMetrics';
import {
  BrowserPalette, fastMotion, fireHaptic, fullPageTransition, HAPTIC_TICK, inlineRevealTransition,
  MOTION_MICRO, RADIUS_CARD, RADIUS_ICON_BOX, RADIUS_INPUT
} from '../theme/BrowserTheme';
import {
  BlockedPopupRecord, SITE_PERMISSION_METAS, SitePermissionDecision, SitePermissionEntry,
  SitePermissionManager, SitePermissionMeta, SitePermissionType, SiteSummaryItem
} from '../engine/SitePermissionManager';
import { ArrayDataSource, BottomSheetShell, EmptyStateView, OverlayHeader, SiteFavicon, SwitchSettingRow } from './OverlayPrimitives';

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
export struct BlockedPopupsSheet {
  @Prop palette: BrowserPalette;
  @Prop layout: LayoutMetrics = createDefaultLayoutMetrics();
  @Prop @Watch('syncSnapshot') sourceUrl: string = '';
  @Prop @Watch('syncSnapshot') isIncognito: boolean = false;
  @Prop @Watch('syncSnapshot') sitePopupDecision: SitePermissionDecision | null = null;
  @Prop @Watch('syncSnapshot') records: BlockedPopupRecord[] = [];

  @State private displayRecords: BlockedPopupRecord[] = [];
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
    this.displayRecords = this.records.slice();
    this.displaySourceUrl = this.sourceUrl;
    this.displayIsIncognito = this.isIncognito;
    this.displayDecision = this.sitePopupDecision;
  }

  private hostLabel(): string {
    return SitePermissionManager.extractDisplayHost(this.displaySourceUrl) || '当前网站';
  }

  @Builder private BlockedPopupItemRow(rec: BlockedPopupRecord) {
    Row({ space: 10 }) {
      Column({ space: 3 }) {
        Row({ space: 6 }) {
          Text(rec.targetHost || '新窗口')
            .fontSize(14).fontWeight(FontWeight.Medium).fontColor(this.palette.textPrimary)
            .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
          Text(SitePermissionManager.blockedPopupReasonLabel(rec.reason))
            .fontSize(10.5).fontWeight(FontWeight.Medium).fontColor(this.palette.textSecondary)
            .padding({ left: 7, right: 7, top: 2, bottom: 2 }).borderRadius(8)
            .backgroundColor(this.palette.chipBg)
        }.width('100%').alignItems(VerticalAlign.Center)
        Text(rec.targetUrl)
          .fontSize(11).fontColor(this.palette.textSecondary)
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%')
      }.alignItems(HorizontalAlign.Start).layoutWeight(1)

      Button('打开', { type: ButtonType.Capsule, stateEffect: true })
        .height(30).fontSize(12).fontWeight(FontWeight.Medium)
        .fontColor(this.palette.accent).backgroundColor(this.palette.accentSoftBg)
        .padding({ left: 12, right: 12 })
        .onClick(() => {
          if (this.closeSeq > 0) { return; }
          fireHaptic(HAPTIC_TICK);
          this.closeSeq++;
          this.onOpenPopupOnce(rec);
        })
    }
    .width('100%').padding({ left: 16, right: 14, top: 11, bottom: 11 }).alignItems(VerticalAlign.Center)
  }

  build() {
    BottomSheetShell({
      palette: this.palette,
      maxWidth: this.layout.sheetMaxWidth,
      title: `已拦截弹出式窗口 (${this.displayRecords.length})`,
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

        if (this.displayRecords.length === 0) {
          EmptyStateView({
            palette: this.palette,
            icon: $r('app.media.ic_shield'),
            title: '本页暂无待查看的被拦截弹窗',
            subtitle: '当网页尝试弹出新窗口被拦截时，会在此处列出，方便按需单次放行。',
            compact: true
          })
        } else {
          Column() {
            ForEach(this.displayRecords, (rec: BlockedPopupRecord, idx: number) => {
              Column() {
                if (idx > 0) {
                  Divider().strokeWidth(0.5).color(this.palette.divider).margin({ left: 16, right: 16 })
                }
                this.BlockedPopupItemRow(rec)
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
export struct SiteSettingsOverlay {
  @StorageProp('windowSafeInsets') windowSafeInsets: WindowSafeInsets = createDefaultWindowSafeInsets();
  @Prop palette: BrowserPalette;
  @Prop layout: LayoutMetrics = createDefaultLayoutMetrics();
  @Prop reducedMotion: boolean = false;
  @Prop initialOrigin: string = '';
  @Prop initialPermissionType: SitePermissionType | '' = '';
  @Prop @Watch('syncRevision') revision: number = 0;

  @State @Watch('resetScrollPosition') activeTab: 'by_perm' | 'by_site' = 'by_perm';
  @State @Watch('onSelectionChanged') selectedPerm: SitePermissionType | '' = '';
  @State @Watch('onSelectionChanged') selectedOrigin: string = '';
  @State isScrolled: boolean = false;
  @State addHostDraft: string = '';
  @State confirmingResetAll: boolean = false;
  @State totalOverrideCount: number = 0;
  @State siteSummariesCount: number = 0;
  @State selectedPermDefault: SitePermissionDecision = 'ask';
  @State selectedPermEntriesCount: number = 0;
  @State selectedOriginOverrideCount: number = 0;

  private siteSummariesDS: ArrayDataSource<SiteSummaryItem> = new ArrayDataSource<SiteSummaryItem>();
  private selectedPermEntriesDS: ArrayDataSource<SitePermissionEntry> = new ArrayDataSource<SitePermissionEntry>();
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
    this.totalOverrideCount = SitePermissionManager.getTotalOverrideCount();
    const summaries = SitePermissionManager.getAllSiteSummaries(false);
    this.siteSummariesCount = summaries.length;
    this.siteSummariesDS.setData(summaries);
    if (this.selectedPerm !== '') {
      this.selectedPermDefault = SitePermissionManager.getGlobalDefault(this.selectedPerm);
      const entries = SitePermissionManager.getEntriesForType(this.selectedPerm, false);
      this.selectedPermEntriesCount = entries.length;
      this.selectedPermEntriesDS.setData(entries);
    } else {
      this.selectedPermEntriesCount = 0;
      this.selectedPermEntriesDS.setData([]);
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

  private permCategorySubtitle(permType: SitePermissionType): string {
    const _r = this.revision;
    const defText = SitePermissionManager.decisionLabel(permType, SitePermissionManager.getGlobalDefault(permType));
    const n = SitePermissionManager.getOverrideCountForType(permType);
    return n > 0 ? `${defText} · ${n} 个站点例外` : defText;
  }

  private currentSiteOverride(origin: string, permType: SitePermissionType): SitePermissionDecision | null {
    const _r = this.revision;
    return SitePermissionManager.getSiteOverride(origin, permType, false);
  }

  private cyclePermSiteOverride(origin: string, permType: SitePermissionType): void {
    const meta = SitePermissionManager.getMeta(permType);
    const cur = this.currentSiteOverride(origin, permType);
    const opts = meta.siteOptions;
    if (opts.length === 0) { return; }
    const idx = cur !== null ? opts.indexOf(cur) : -1;
    let next = opts[(idx + 1) % opts.length];
    if (next === 'allow' && !SitePermissionManager.canRememberAllow(origin, permType, false)) {
      next = 'block';
    }
    fireHaptic(HAPTIC_TICK);
    if (this.selectedPerm !== '') {
      this.onSiteOverrideChanged(origin, this.selectedPerm, next);
    }
  }

  private siteDetailSubLabel(permType: SitePermissionType): string {
    const ov = this.currentSiteOverride(this.selectedOrigin, permType);
    if (ov !== null) {
      return `已自定义：${SitePermissionManager.siteDecisionBadge(permType, ov)}`;
    }
    return `跟随默认（${SitePermissionManager.decisionLabel(permType, SitePermissionManager.getGlobalDefault(permType))}）`;
  }

  private cycleSiteDetailPerm(permType: SitePermissionType): void {
    const meta = SitePermissionManager.getMeta(permType);
    const cur = this.currentSiteOverride(this.selectedOrigin, permType);
    const cycle: Array<SitePermissionDecision | null> = [null];
    for (let i = 0; i < meta.siteOptions.length; i++) {
      const candidate = meta.siteOptions[i];
      if (candidate === 'allow' && !SitePermissionManager.canRememberAllow(this.selectedOrigin, permType, false)) { continue; }
      cycle.push(candidate);
    }
    const curIdx = cycle.indexOf(cur);
    const next = cycle[(curIdx + 1) % cycle.length];
    fireHaptic(HAPTIC_TICK);
    this.onSiteOverrideChanged(this.selectedOrigin, permType, next);
  }

  private siteSummaryEntriesText(site: SiteSummaryItem): string {
    return site.entries.map((e: SitePermissionEntry) =>
      `${SitePermissionManager.getMeta(e.type).label}:${SitePermissionManager.siteDecisionBadge(e.type, e.decision)}`
    ).join(' · ');
  }

  @Builder private PermissionCategoryRow(meta: SitePermissionMeta) {
    Row({ space: 12 }) {
      Stack({ alignContent: Alignment.Center }) {
        if (permissionSymbol(meta.type) !== undefined) {
          SymbolGlyph(permissionSymbol(meta.type)!).fontSize(18).fontColor([this.palette.accent])
        } else {
          Image(permissionIcon(meta.type)).width(18).height(18).fillColor(this.palette.accent)
        }
      }.width(36).height(36).borderRadius(RADIUS_ICON_BOX).backgroundColor(this.palette.accentSoftBg)

      Column({ space: 2 }) {
        Text(meta.label).fontSize(15).fontWeight(FontWeight.Medium).fontColor(this.palette.textPrimary)
        Text(this.permCategorySubtitle(meta.type))
          .fontSize(12).fontColor(this.palette.textSecondary).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
      }.alignItems(HorizontalAlign.Start).layoutWeight(1)

      SymbolGlyph($r('sys.symbol.chevron_right')).fontSize(15).fontColor([this.palette.textSecondary])
    }
    .width('100%').padding({ left: 14, right: 14, top: 12, bottom: 12 }).alignItems(VerticalAlign.Center)
    .onClick(() => { this.selectedPerm = meta.type; })
  }

  @Builder private PermissionSiteOverrideRow(entryOrigin: string, permType: SitePermissionType) {
    Row({ space: 10 }) {
      SiteFavicon({
        palette: this.palette, url: entryOrigin, title: SitePermissionManager.extractDisplayHost(entryOrigin),
        isIncognito: false, boxSize: 32, iconSize: 18, radius: 9
      })
      Column({ space: 2 }) {
        Text(SitePermissionManager.extractDisplayHost(entryOrigin))
          .fontSize(14).fontWeight(FontWeight.Medium).fontColor(this.palette.textPrimary)
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(entryOrigin).fontSize(11).fontColor(this.palette.textSecondary)
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
      }.alignItems(HorizontalAlign.Start).layoutWeight(1)

      Text(SitePermissionManager.siteDecisionBadge(permType, this.currentSiteOverride(entryOrigin, permType)))
        .fontSize(12).fontWeight(FontWeight.Medium)
        .fontColor(this.currentSiteOverride(entryOrigin, permType) === 'allow' ? this.palette.success : (this.currentSiteOverride(entryOrigin, permType) === 'block' ? this.palette.danger : this.palette.accent))
        .padding({ left: 10, right: 10, top: 5, bottom: 5 }).borderRadius(12)
        .backgroundColor(this.currentSiteOverride(entryOrigin, permType) === 'allow' ? this.palette.successSoftBg : (this.currentSiteOverride(entryOrigin, permType) === 'block' ? this.palette.dangerSoftBg : this.palette.accentSoftBg))
        .onClick(() => this.cyclePermSiteOverride(entryOrigin, permType))

      Stack({ alignContent: Alignment.Center }) {
        SymbolGlyph($r('sys.symbol.xmark')).fontSize(14).fontColor([this.palette.textSecondary])
      }.width(34).height(34).borderRadius(17).backgroundColor(this.palette.chipBg)
        .onClick(() => {
          fireHaptic(HAPTIC_TICK);
          if (this.selectedPerm !== '') { this.onSiteOverrideChanged(entryOrigin, this.selectedPerm, null); }
        })
    }
    .width('100%').padding({ left: 14, right: 12, top: 10, bottom: 10 }).alignItems(VerticalAlign.Center)
  }

  @Builder private SiteDetailPermissionRow(meta: SitePermissionMeta) {
    Row({ space: 12 }) {
      Stack({ alignContent: Alignment.Center }) {
        if (permissionSymbol(meta.type) !== undefined) {
          SymbolGlyph(permissionSymbol(meta.type)!).fontSize(17).fontColor([this.palette.accent])
        } else {
          Image(permissionIcon(meta.type)).width(17).height(17).fillColor(this.palette.accent)
        }
      }.width(34).height(34).borderRadius(RADIUS_ICON_BOX).backgroundColor(this.palette.accentSoftBg)
      Column({ space: 2 }) {
        Text(meta.label).fontSize(14).fontWeight(FontWeight.Medium).fontColor(this.palette.textPrimary)
        Text(this.siteDetailSubLabel(meta.type)).fontSize(11.5).fontColor(this.palette.textSecondary)
      }.alignItems(HorizontalAlign.Start).layoutWeight(1)

      Text(this.currentSiteOverride(this.selectedOrigin, meta.type) !== null
        ? SitePermissionManager.siteDecisionBadge(meta.type, this.currentSiteOverride(this.selectedOrigin, meta.type))
        : '默认')
        .fontSize(12).fontWeight(FontWeight.Medium)
        .fontColor(this.currentSiteOverride(this.selectedOrigin, meta.type) === 'allow'
          ? this.palette.success
          : (this.currentSiteOverride(this.selectedOrigin, meta.type) === 'block' ? this.palette.danger : this.palette.textPrimary))
        .padding({ left: 10, right: 10, top: 5, bottom: 5 }).borderRadius(12)
        .backgroundColor(this.currentSiteOverride(this.selectedOrigin, meta.type) === 'allow'
          ? this.palette.successSoftBg
          : (this.currentSiteOverride(this.selectedOrigin, meta.type) === 'block' ? this.palette.dangerSoftBg : this.palette.chipBg))
        .onClick(() => this.cycleSiteDetailPerm(meta.type))
    }.width('100%').padding({ left: 14, right: 14, top: 11, bottom: 11 }).alignItems(VerticalAlign.Center)
  }

  @Builder private SiteSummaryRow(site: SiteSummaryItem) {
    Row({ space: 12 }) {
      SiteFavicon({
        palette: this.palette, url: site.origin, title: site.host,
        isIncognito: false, boxSize: 36, iconSize: 20, radius: RADIUS_ICON_BOX
      })
      Column({ space: 3 }) {
        Text(site.host).fontSize(14.5).fontWeight(FontWeight.Medium).fontColor(this.palette.textPrimary)
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(this.siteSummaryEntriesText(site))
          .fontSize(11.5).fontColor(this.palette.textSecondary)
          .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
      }.alignItems(HorizontalAlign.Start).layoutWeight(1)
      SymbolGlyph($r('sys.symbol.chevron_right')).fontSize(15).fontColor([this.palette.textSecondary])
    }
    .width('100%').padding({ left: 14, right: 14, top: 12, bottom: 12 }).alignItems(VerticalAlign.Center)
    .onClick(() => { this.selectedOrigin = site.origin; })
  }

  build() {
    Stack({ alignContent: Alignment.Top }) {
      Column() {
        List({ scroller: this.contentScroller }) {
          if (this.selectedPerm !== '') {
            // 1. Global default policy card
            ListItem() {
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
            }.padding({ top: 64 })

            // 2. Add site exception card
            ListItem() {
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
            }.margin({ top: 14 })

            // 3. Existing exceptions list
            ListItem() {
              Text(`已配置的网站例外 (${this.selectedPermEntriesCount})`)
                .fontSize(13).fontWeight(FontWeight.Medium).fontColor(this.palette.textSecondary).width('100%').padding({ left: 4 })
            }.margin({ top: 14 })

            if (this.selectedPermEntriesCount === 0) {
              ListItem() {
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
              }.margin({ top: 6 })
            } else {
              ListItemGroup() {
                LazyForEach(this.selectedPermEntriesDS, (entry: SitePermissionEntry) => {
                  ListItem() {
                    this.PermissionSiteOverrideRow(entry.origin, this.activePerm())
                  }
                }, (entry: SitePermissionEntry) => `${this.selectedPerm}_${entry.origin}`)
              }
              .margin({ top: 6 })
              .divider({ strokeWidth: 0.5, color: this.palette.divider, startMargin: 56, endMargin: 14 })
              .backgroundColor(this.palette.cardBg).borderRadius(RADIUS_CARD).clip(true)
              .border({ width: 0.5, color: this.palette.cardBorder })
              .shadow({ radius: 14, color: this.palette.isDark ? '#30000000' : '#0E141016', offsetX: 0, offsetY: 4 })
            }
          } else if (this.selectedOrigin.length > 0) {
            ListItem() {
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
            }.padding({ top: 64 })

            ListItem() {
              Column() {
                ForEach(SITE_PERMISSION_METAS, (meta: SitePermissionMeta, idx: number) => {
                  Column() {
                    if (idx > 0) { Divider().strokeWidth(0.5).color(this.palette.divider).margin({ left: 60, right: 14 }) }
                    this.SiteDetailPermissionRow(meta)
                  }.width('100%')
                }, (meta: SitePermissionMeta) => meta.type)
              }
              .width('100%').backgroundColor(this.palette.cardBg).borderRadius(RADIUS_CARD).clip(true)
              .border({ width: 0.5, color: this.palette.cardBorder })
              .shadow({ radius: 14, color: this.palette.isDark ? '#30000000' : '#0E141016', offsetX: 0, offsetY: 4 })
            }.margin({ top: 14 })

            if (this.selectedOriginOverrideCount > 0) {
              ListItem() {
                Button('重置此站所有权限为默认', { type: ButtonType.Capsule, stateEffect: true })
                  .width('100%').height(42).fontSize(14).fontWeight(FontWeight.Medium)
                  .fontColor(this.palette.danger).backgroundColor(this.palette.dangerSoftBg)
                  .onClick(() => {
                    fireHaptic(HAPTIC_TICK);
                    this.onResetOrigin(this.selectedOrigin);
                  })
              }.margin({ top: 14 })
            }
          } else {
            // Segment Switcher: 按权限管理 / 按网站管理
            ListItem() {
              Row({ space: 6 }) {
                Button('按权限管理', { type: ButtonType.Capsule, stateEffect: true })
                  .layoutWeight(1).height(36).fontSize(13.5).fontWeight(FontWeight.Medium)
                  .fontColor(this.activeTab === 'by_perm' ? this.palette.accent : this.palette.textPrimary)
                  .backgroundColor(this.activeTab === 'by_perm' ? this.palette.accentSoftBg : Color.Transparent)
                  .border({ width: this.activeTab === 'by_perm' ? 1 : 0, color: this.palette.accent })
                  .animation(fastMotion(MOTION_MICRO, this.reducedMotion))
                  .onClick(() => { this.activeTab = 'by_perm'; })
                Button(`按网站管理 (${this.siteSummariesCount})`, { type: ButtonType.Capsule, stateEffect: true })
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
            }.padding({ top: 64 })

            if (this.activeTab === 'by_perm') {
              ListItem() {
                Column() {
                  ForEach(SITE_PERMISSION_METAS, (meta: SitePermissionMeta, idx: number) => {
                    Column() {
                      if (idx > 0) { Divider().strokeWidth(0.5).color(this.palette.divider).margin({ left: 62, right: 14 }) }
                      this.PermissionCategoryRow(meta)
                    }.width('100%')
                  }, (meta: SitePermissionMeta) => meta.type)
                }
                .width('100%').backgroundColor(this.palette.cardBg).borderRadius(RADIUS_CARD).clip(true)
                .border({ width: 0.5, color: this.palette.cardBorder })
                .shadow({ radius: 14, color: this.palette.isDark ? '#30000000' : '#0E141016', offsetX: 0, offsetY: 4 })
              }.margin({ top: 14 })
            } else {
              if (this.siteSummariesCount === 0) {
                ListItem() {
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
                }.margin({ top: 14 })
              } else {
                ListItemGroup() {
                  LazyForEach(this.siteSummariesDS, (site: SiteSummaryItem) => {
                    ListItem() {
                      this.SiteSummaryRow(site)
                    }
                  }, (site: SiteSummaryItem) => `${site.origin}_${this.revision}`)
                }
                .margin({ top: 14 })
                .divider({ strokeWidth: 0.5, color: this.palette.divider, startMargin: 60, endMargin: 14 })
                .backgroundColor(this.palette.cardBg).borderRadius(RADIUS_CARD).clip(true)
                .border({ width: 0.5, color: this.palette.cardBorder })
                .shadow({ radius: 14, color: this.palette.isDark ? '#30000000' : '#0E141016', offsetX: 0, offsetY: 4 })
              }
            }

            // Reset all persistent site overrides (with secondary confirmation)
            if (this.totalOverrideCount > 0) {
              ListItem() {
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
              }.margin({ top: 14 })
            }
          }
        }
        .cachedCount(6)
        .width('100%').height('100%').constraintSize({ maxWidth: this.layout.settingsMaxWidth })
        .padding({
          left: Math.max(this.layout.horizontalPadding, this.windowSafeInsets.safeLeft),
          right: Math.max(this.layout.horizontalPadding, this.windowSafeInsets.safeRight)
        })
        .contentEndOffset(20)
        .scrollBar(BarState.Off).edgeEffect(EdgeEffect.Spring)
        .expandSafeArea([SafeAreaType.SYSTEM], this.windowSafeInsets.isPortraitThreeButton ? [SafeAreaEdge.TOP] : [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
        .onDidScroll(() => this.syncScrollState())
      }.width('100%').height('100%').alignItems(HorizontalAlign.Center)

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
