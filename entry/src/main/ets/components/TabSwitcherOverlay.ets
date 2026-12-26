import { BrowserTab, countLockedTabsInGroup, RecentlyClosedTab } from '../model/BrowserTypes';
import { buildGridColumnsTemplate, createDefaultLayoutMetrics, createDefaultWindowSafeInsets, LayoutMetrics, WindowSafeInsets } from '../model/LayoutMetrics';
import {
  BrowserPalette, fastMotion, fireHaptic, fullPageTransition, HAPTIC_TICK, inlineRevealTransition,
  MOTION_EMPHASIS, MOTION_MICRO, MOTION_STANDARD, PREVIEW_BADGE_BG, PREVIEW_ON_SCRIM_TEXT,
  PREVIEW_SCRIM_END, PREVIEW_SCRIM_START, RADIUS_CARD
} from '../theme/BrowserTheme';
import { GlassSurface, glassSurface } from '../theme/GlassMaterial';
import { I18n, trLang } from '../theme/I18n';
import { UrlHelper } from '../engine/UrlHelper';
import { GripHand } from '../services/GripAwarenessService';
import { TabPreviewCache } from '../services/TabPreviewCache';
import { ArrayDataSource, CircleIconBtn, ConfirmDialog, EmptyStateView, SearchFilterBar, SiteFavicon } from './OverlayPrimitives';

type BadgeTone = 'accentSolid' | 'accentSoft' | 'scrim' | 'successSoft';

@Component
struct SwipeableTabCard {
  @StorageProp('appIsZh') isZh: boolean = I18n.isZh();
  @Consume('tsPalette') palette: BrowserPalette;
  @Consume('tsUiRevision') uiRevision: number;
  @Consume('tsActiveTabId') activeTabId: string;
  @Consume('tsCardHeight') cardHeight: number;
  tab: BrowserTab = new BrowserTab('', '', false, false);
  @State dragX: number = 0; @State isSwiping: boolean = false;
  private crossedCloseThreshold: boolean = false;
  onSelect: () => void = () => {}; onClose: () => void = () => {};
  onToggleLock: () => void = () => {}; onLockedCloseAttempt: () => void = () => {};

  private t(zh: string, en: string): string { return trLang(this.isZh, zh, en); }
  private curTitle(): string { return this.uiRevision >= 0 ? this.tab.title : this.tab.title; }
  private displayTabTitle(): string {
    if (this.curIsNewTab()) {
      return this.tab.isIncognito ? this.t('无痕标签页', 'Incognito tab') : this.t('新标签页', 'New tab');
    }
    const raw = this.curTitle();
    return raw.length > 0 ? raw : this.t('新标签页', 'New tab');
  }
  private curUrl(): string { return this.uiRevision >= 0 ? this.tab.url : this.tab.url; }
  private curIsNewTab(): boolean { return this.uiRevision >= 0 ? this.tab.isNewTab : this.tab.isNewTab; }
  private curIsSleeping(): boolean { return this.uiRevision >= 0 ? this.tab.isSleeping : this.tab.isSleeping; }
  private curIsDesktop(): boolean { return this.uiRevision >= 0 ? this.tab.isDesktopMode : this.tab.isDesktopMode; }
  private curIsMuted(): boolean { return this.uiRevision >= 0 ? this.tab.isMuted : this.tab.isMuted; }
  private curIsLocked(): boolean { return this.uiRevision >= 0 ? this.tab.isLocked : this.tab.isLocked; }
  private curPreviewRev(): number { return this.uiRevision >= 0 ? TabPreviewCache.getRevision(this.tab.id) : 0; }
  private curIsActive(): boolean { return this.tab.id === this.activeTabId; }
  private hasLivePreview(): boolean { return this.curPreviewRev() >= 0 && !this.curIsNewTab() && !this.tab.isIncognito && TabPreviewCache.hasPreview(this.tab.id); }

  private badgeFg(tone: BadgeTone): string {
    if (tone === 'accentSolid') { return this.palette.onAccent; }
    if (tone === 'scrim') { return PREVIEW_ON_SCRIM_TEXT; }
    if (tone === 'successSoft') { return this.palette.success; }
    return this.palette.accent;
  }

  private badgeBg(tone: BadgeTone): string {
    if (tone === 'accentSolid') { return this.palette.accent; }
    if (tone === 'scrim') { return PREVIEW_BADGE_BG; }
    if (tone === 'successSoft') { return this.palette.successSoftBg; }
    return this.palette.accentSoftBg;
  }

  @Builder private StatusBadge(labelFn: () => string, tone: BadgeTone, symbol?: Resource, icon?: Resource) {
    Row({ space: 3 }) {
      if (symbol !== undefined) {
        SymbolGlyph(symbol).fontSize(10).fontColor([this.badgeFg(tone)])
      } else if (icon !== undefined) {
        Image(icon).width(10).height(10).fillColor(this.badgeFg(tone))
      }
      Text(labelFn()).fontSize(9.5).fontWeight(FontWeight.Medium).fontColor(this.badgeFg(tone))
    }.padding({ left: 6, right: 6, top: 2, bottom: 2 }).borderRadius(8).backgroundColor(this.badgeBg(tone)).alignItems(VerticalAlign.Center)
  }

  build() {
    Column() {
      Row({ space: 5 }) {
        if (this.tab.isIncognito) {
          Stack({ alignContent: Alignment.Center }) { Image($r('app.media.ic_incognito')).width(13).height(13).fillColor(this.palette.accent) }
            .width(22).height(22).borderRadius(6).backgroundColor(this.palette.accentSoftBg)
        } else if (this.curIsNewTab()) {
          Image($r('app.media.ic_molly_logo')).width(20).height(20).borderRadius(5).objectFit(ImageFit.Cover).interpolation(ImageInterpolation.High)
        } else {
          SiteFavicon({ palette: this.palette, url: this.curUrl(), title: this.curTitle(), tabId: this.tab.id, previewRevision: this.curPreviewRev(), boxSize: 22, iconSize: 16, radius: 6, solidMonogramBg: true })
        }
        Text(this.displayTabTitle()).fontSize(12.5).fontWeight(FontWeight.Medium).fontColor(this.palette.textPrimary)
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
        if (this.curIsLocked()) {
          CircleIconBtn({ symbol: $r('sys.symbol.lock_fill'), iconColor: this.palette.accent, btnBg: this.palette.accentSoftBg, btnSize: 28, iconSize: 13, onTap: () => this.onToggleLock() })
        } else {
          Row({ space: 1 }) {
            CircleIconBtn({ symbol: $r('sys.symbol.lock_open_fill'), iconColor: this.palette.textSecondary, btnSize: 26, iconSize: 13, onTap: () => this.onToggleLock() }).opacity(0.65)
            CircleIconBtn({ symbol: $r('sys.symbol.xmark'), iconColor: this.palette.textSecondary, btnSize: 28, iconSize: 14, onTap: () => this.onClose() })
          }.alignItems(VerticalAlign.Center)
        }
      }.width('100%').height(38).padding({ left: 8, right: 4 }).alignItems(VerticalAlign.Center).backgroundColor(this.curIsActive() ? this.palette.accentSoftBg : this.palette.cardBg)

      Divider().strokeWidth(0.5).color(this.palette.divider)

      Stack({ alignContent: Alignment.BottomStart }) {
        if (this.hasLivePreview()) {
          Image(this.curPreviewRev() >= 0 ? TabPreviewCache.getPreview(this.tab.id)! : TabPreviewCache.getPreview(this.tab.id)!)
            .width('100%').height('100%').objectFit(ImageFit.Cover).interpolation(ImageInterpolation.Medium).backgroundColor(this.palette.pageBg)
          Column().width('100%').height(52).linearGradient({ direction: GradientDirection.Bottom, colors: [[PREVIEW_SCRIM_START, 0.0], [PREVIEW_SCRIM_END, 1.0]] }).hitTestBehavior(HitTestMode.None)
          Row({ space: 5 }) {
            Text(UrlHelper.formatDisplayHost(this.curUrl())).fontSize(10.5).fontWeight(FontWeight.Medium).fontColor(PREVIEW_ON_SCRIM_TEXT).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
            if (this.curIsLocked()) { this.StatusBadge(() => this.t('已锁定', 'Locked'), 'scrim', $r('sys.symbol.lock_fill')) }
            if (this.curIsActive()) { this.StatusBadge(() => this.t('当前', 'Active'), 'accentSolid') }
            if (this.curIsSleeping()) { this.StatusBadge(() => this.t('休眠', 'Sleeping'), 'scrim') }
            if (this.curIsDesktop()) { this.StatusBadge(() => this.t('桌面', 'Desktop'), 'scrim') }
            if (this.curIsMuted()) { SymbolGlyph($r('sys.symbol.speaker_slash')).fontSize(13).fontColor([PREVIEW_ON_SCRIM_TEXT]) }
          }.width('100%').padding({ left: 8, right: 8, bottom: 7 }).alignItems(VerticalAlign.Center)
        } else if (this.curIsNewTab()) {
          Column({ space: 8 }) {
            if (this.tab.isIncognito) {
              Stack({ alignContent: Alignment.Center }) { Image($r('app.media.ic_incognito')).width(24).height(24).fillColor(this.palette.accent) }
                .width(44).height(44).borderRadius(22).backgroundColor(this.palette.accentSoftBg)
              Text(this.t('无痕新标签页', 'Incognito new tab')).fontSize(12).fontColor(this.palette.textSecondary)
            } else {
              Image($r('app.media.ic_molly_logo')).width(38).height(38).borderRadius(11).objectFit(ImageFit.Cover).interpolation(ImageInterpolation.High)
              Row({ space: 5 }) {
                SymbolGlyph($r('sys.symbol.magnifyingglass')).fontSize(11).fontColor([this.palette.textSecondary])
                Text(this.t('搜索或输入网址', 'Search or enter URL')).fontSize(10).fontColor(this.palette.textSecondary)
              }.width('80%').height(24).padding({ left: 9, right: 9 }).borderRadius(12).backgroundColor(this.palette.omniboxBg).alignItems(VerticalAlign.Center)
            }
            Row({ space: 5 }) {
              if (this.curIsLocked()) { this.StatusBadge(() => this.t('已锁定', 'Locked'), 'accentSoft', $r('sys.symbol.lock_fill')) }
              if (this.curIsActive()) { this.StatusBadge(() => this.t('当前', 'Active'), 'accentSoft') }
            }
          }.width('100%').height('100%').justifyContent(FlexAlign.Center).alignItems(HorizontalAlign.Center).padding({ left: 8, right: 8, bottom: 8 }).backgroundColor(this.palette.pageBg)
        } else if (this.tab.isIncognito) {
          Column({ space: 8 }) {
            Stack({ alignContent: Alignment.Center }) { Image($r('app.media.ic_incognito')).width(24).height(24).fillColor(this.palette.accent) }
              .width(46).height(46).borderRadius(23).backgroundColor(this.palette.accentSoftBg)
            Text(UrlHelper.formatDisplayHost(this.curUrl())).fontSize(12).fontWeight(FontWeight.Medium).fontColor(this.palette.textPrimary).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
            Text(this.t('无痕页面已隐藏预览', 'Preview hidden in incognito')).fontSize(10).fontColor(this.palette.textSecondary)
            if (this.curIsLocked() || this.curIsActive()) {
              Row({ space: 5 }) {
                if (this.curIsLocked()) { this.StatusBadge(() => this.t('已锁定', 'Locked'), 'accentSoft', $r('sys.symbol.lock_fill')) }
                if (this.curIsActive()) { this.StatusBadge(() => this.t('当前', 'Active'), 'accentSoft') }
              }
            }
          }.width('100%').height('100%').justifyContent(FlexAlign.Center).alignItems(HorizontalAlign.Center).padding({ left: 10, right: 10, bottom: 8 }).backgroundColor(this.palette.pageBg)
        } else {
          Column({ space: 8 }) {
            SiteFavicon({ palette: this.palette, url: this.curUrl(), title: this.curTitle(), tabId: this.tab.id, previewRevision: this.curPreviewRev(), boxSize: 48, iconSize: 28, radius: 14 })
            Text(UrlHelper.formatDisplayHost(this.curUrl())).fontSize(11.5).fontColor(this.palette.textSecondary).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
            Row({ space: 5 }) {
              if (this.curIsLocked()) { this.StatusBadge(() => this.t('已锁定', 'Locked'), 'accentSoft', $r('sys.symbol.lock_fill')) }
              if (this.curIsActive()) { this.StatusBadge(() => this.t('当前', 'Active'), 'accentSoft') }
              if (this.curIsSleeping()) { this.StatusBadge(() => this.t('已休眠', 'Sleeping'), 'successSoft', undefined, $r('app.media.ic_bolt')) }
              if (this.curIsDesktop()) { this.StatusBadge(() => this.t('桌面版', 'Desktop'), 'accentSoft') }
            }
          }.width('100%').height('100%').justifyContent(FlexAlign.Center).alignItems(HorizontalAlign.Center).padding({ left: 10, right: 10, bottom: 10 }).backgroundColor(this.palette.pageBg)
        }
      }.width('100%').layoutWeight(1).clip(true)
    }
    .width('100%').height(this.cardHeight).borderRadius(RADIUS_CARD).backgroundColor(this.palette.cardBg).clip(true)
    .border({ width: this.curIsActive() ? 2.4 : 0.6, color: this.curIsActive() ? this.palette.accent : this.palette.cardBorder })
    .shadow({ radius: this.curIsActive() ? 16 : 14, color: this.palette.isDark ? '#38000000' : '#12141016', offsetX: 0, offsetY: 4 })
    .translate({ x: this.dragX })
    .rotate({ angle: this.curIsLocked() ? 0 : Math.max(-8, Math.min(8, this.dragX * 0.04)) })
    .opacity(this.curIsLocked() ? 1 : Math.max(0.22, 1 - Math.abs(this.dragX) / 185))
    .animation(this.isSwiping ? { duration: 0 } : fastMotion(MOTION_STANDARD))
    .onClick(() => { if (Math.abs(this.dragX) < 6) { this.onSelect(); } })
    .gesture(
      GestureGroup(GestureMode.Exclusive,
        PanGesture({ direction: PanDirection.Horizontal, distance: 12 })
          .onActionStart(() => { this.isSwiping = true; this.crossedCloseThreshold = false; })
          .onActionUpdate((e: GestureEvent) => {
            if (!e) { return; }
            if (this.curIsLocked()) {
              this.dragX = Math.max(-20, Math.min(20, e.offsetX * 0.16));
              if (Math.abs(e.offsetX) >= 56 && !this.crossedCloseThreshold) {
                this.crossedCloseThreshold = true;
                fireHaptic(HAPTIC_TICK);
                this.onLockedCloseAttempt();
              }
              return;
            }
            this.dragX = Math.max(-220, Math.min(220, e.offsetX));
            const reached = Math.abs(this.dragX) >= 84;
            if (reached && !this.crossedCloseThreshold) { this.crossedCloseThreshold = true; fireHaptic(HAPTIC_TICK); }
            else if (!reached && this.crossedCloseThreshold) { this.crossedCloseThreshold = false; }
          })
          .onActionEnd((e: GestureEvent) => {
            this.isSwiping = false; this.crossedCloseThreshold = false;
            if (this.curIsLocked()) { this.dragX = 0; return; }
            const dx = e ? e.offsetX : this.dragX;
            if (Math.abs(dx) >= 84) { this.dragX = dx > 0 ? 240 : -240; this.onClose(); } else { this.dragX = 0; }
          })
          .onActionCancel(() => { this.isSwiping = false; this.crossedCloseThreshold = false; this.dragX = 0; }),
        LongPressGesture({ repeat: false, duration: 420 })
          .onAction(() => { this.onToggleLock(); })
      )
    )
  }
}

@Component
export struct TabSwitcherOverlay {
  @StorageProp('windowSafeInsets') windowSafeInsets: WindowSafeInsets = createDefaultWindowSafeInsets();
  @StorageProp('appIsZh') isZh: boolean = I18n.isZh();
  @Prop @Watch('syncProvides') palette: BrowserPalette;
  @Link @Watch('syncTabs') tabs: BrowserTab[]; @Link recentlyClosedTabs: RecentlyClosedTab[];
  @Prop @Watch('syncProvides') activeTabId: string = ''; @Prop @Watch('syncTabs') showingIncognito: boolean = false;
  @Prop effectiveHand: GripHand = 'right';
  @Prop smartAdaptiveLayout: boolean = true;
  @Prop @Watch('syncProvides') layout: LayoutMetrics = createDefaultLayoutMetrics(); @Prop @Watch('onRevisionChange') uiRevision: number = 0;

  @Provide('tsPalette') tsPalette: BrowserPalette = this.palette;
  @Provide('tsUiRevision') tsUiRevision: number = 0;
  @Provide('tsActiveTabId') tsActiveTabId: string = '';
  @Provide('tsCardHeight') tsCardHeight: number = 220;
  @State normalCount: number = 0; @State incognitoCount: number = 0; @State lockedCountInGroup: number = 0;
  @State filteredCount: number = 0;
  @State confirmCloseAll: boolean = false; @State confirmClearRecent: boolean = false;
  @State showSearch: boolean = false; @State showRecentlyClosed: boolean = false;
  @State @Watch('syncTabs') searchText: string = '';
  @State isScrolled: boolean = false;
  @State headerHeight: number = 68;

  private filteredTabsCache: BrowserTab[] = [];
  private filteredTabsDS: ArrayDataSource<BrowserTab> = new ArrayDataSource<BrowserTab>();
  private gridScroller: Scroller = new Scroller();
  private readonly gridLayoutOptions: GridLayoutOptions = {
    regularSize: [1, 1],
    irregularIndexes: [0]
  };
  private scrollTimerId: number = -1;

  onSelectTab: (tabId: string) => void = () => {}; onCloseTab: (tabId: string) => void = () => {};
  onToggleLockTab: (tabId: string) => void = () => {}; onLockedCloseAttempt: () => void = () => {};
  onNewTab: (incognito: boolean) => void = () => {}; onCloseAllInGroup: (incognito: boolean) => void = () => {};
  onSwitchGroup: (incognito: boolean) => void = () => {};
  onRestoreClosedTab: (item: RecentlyClosedTab) => void = () => {}; onClearRecentlyClosed: () => void = () => {};
  onDismiss: () => void = () => {}; onRegisterBack: (handler: (() => boolean) | undefined) => void = () => {};

  aboutToAppear(): void {
    this.syncProvides();
    this.syncTabs();
    this.headerHeight = (this.showSearch || this.activeGroupCount() >= 4) ? 124 : 68;
    this.onRegisterBack(() => this.handleInternalBack());
  }
  aboutToDisappear(): void {
    if (this.scrollTimerId !== -1) { clearTimeout(this.scrollTimerId); this.scrollTimerId = -1; }
    this.onRegisterBack(undefined);
  }
  private syncScrollState(): void {
    let y = 0;
    try {
      const off = this.gridScroller.currentOffset();
      if (off !== undefined && off !== null) { y = off.yOffset; }
    } catch (_e) {
      y = 0;
    }
    const next = y > 4;
    if (next !== this.isScrolled) { this.isScrolled = next; }
  }
  private scrollToActiveTab(smooth: boolean = false): void {
    if (this.searchText.trim().length > 0 || this.activeTabId.length === 0) { return; }
    const idx = this.filteredTabsCache.findIndex((t: BrowserTab) => t.id === this.activeTabId);
    if (idx < 0) { return; }
    try { this.gridScroller.scrollToIndex(idx + 1, smooth, ScrollAlign.CENTER); } catch (_e) {}
  }
  private scheduleScrollToActive(smooth: boolean = false): void {
    this.scrollToActiveTab(smooth);
    if (this.scrollTimerId !== -1) { clearTimeout(this.scrollTimerId); }
    this.scrollTimerId = setTimeout(() => {
      this.scrollTimerId = -1;
      this.scrollToActiveTab(smooth);
    }, 50);
  }
  private syncProvides(): void {
    this.tsPalette = this.palette; this.tsUiRevision = this.uiRevision;
    this.tsActiveTabId = this.activeTabId; this.tsCardHeight = this.layout.tabCardHeight;
  }
  private onRevisionChange(): void { this.tsUiRevision = this.uiRevision; this.syncTabs(); }

  private isSameTabList(prev: BrowserTab[], next: BrowserTab[]): boolean {
    if (prev.length !== next.length) { return false; }
    for (let i = 0; i < prev.length; i++) {
      if (prev[i] !== next[i] || prev[i].id !== next[i].id) { return false; }
    }
    return true;
  }

  private syncTabs(): void {
    const q = this.searchText.trim().toLowerCase();
    let normal = 0; let incog = 0; const filtered: BrowserTab[] = [];
    for (let i = 0; i < this.tabs.length; i++) {
      const t = this.tabs[i];
      if (t.isIncognito) { incog++; } else { normal++; }
      if (t.isIncognito !== this.showingIncognito) { continue; }
      if (q.length > 0 && t.title.toLowerCase().indexOf(q) < 0 && t.url.toLowerCase().indexOf(q) < 0) { continue; }
      filtered.push(t);
    }
    this.normalCount = normal; this.incognitoCount = incog;
    this.lockedCountInGroup = countLockedTabsInGroup(this.tabs, this.showingIncognito);
    this.filteredCount = filtered.length;
    if (!this.isSameTabList(this.filteredTabsCache, filtered)) {
      this.filteredTabsCache = filtered;
      this.filteredTabsDS.setData(filtered);
    }
    if (filtered.length === 0 && this.isScrolled) { this.isScrolled = false; }
  }

  private t(zh: string, en: string): string { return trLang(this.isZh, zh, en); }
  private activeGroupCount(): number { return this.showingIncognito ? this.incognitoCount : this.normalCount; }
  private closableCountInGroup(): number { return Math.max(0, this.activeGroupCount() - this.lockedCountInGroup); }
  private handleInternalBack(): boolean {
    if (this.confirmCloseAll) { this.confirmCloseAll = false; return true; }
    if (this.confirmClearRecent) { this.confirmClearRecent = false; return true; }
    if (this.showRecentlyClosed) { this.showRecentlyClosed = false; return true; }
    if (this.showSearch || this.searchText.length > 0) { this.showSearch = false; this.searchText = ''; return true; }
    return false;
  }
  private isLeftDock(): boolean {
    return this.smartAdaptiveLayout && this.effectiveHand === 'left';
  }

  @Builder private RecentClosedChip(item: RecentlyClosedTab) {
    Row({ space: 6 }) {
      SiteFavicon({ palette: this.palette, url: item.url, title: item.title, boxSize: 18, iconSize: 13, radius: 5 })
      Text(UrlHelper.displayTitle(item.title, item.url, item.url)).fontSize(12).fontColor(this.palette.textPrimary)
        .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).constraintSize({ maxWidth: 136 })
    }.padding({ left: 10, right: 12, top: 7, bottom: 7 }).borderRadius(16)
      .backgroundColor(this.palette.cardBg).border({ width: 0.5, color: this.palette.cardBorder })
      .onClick(() => {
        if (this.recentlyClosedTabs.length <= 1) { this.showRecentlyClosed = false; }
        this.onRestoreClosedTab(item);
      })
  }

  @Builder private NewTabFab() {
    Button({ type: ButtonType.Normal, stateEffect: true }) {
      Row({ space: 6 }) {
        SymbolGlyph($r('sys.symbol.plus')).fontSize(20).fontColor([this.palette.onAccent])
        Text(this.t('新建', 'New')).fontSize(14).fontWeight(FontWeight.Medium).fontColor(this.palette.onAccent)
      }
        .padding({ left: 16, right: 18 }).alignItems(VerticalAlign.Center)
    }.height(52).borderRadius(26).backgroundColor(this.palette.accent)
      .shadow({ radius: 20, color: this.palette.isIncognito ? '#42C58AF9' : (this.palette.isDark ? '#4266B8FF' : '#36185EA8'), offsetX: 0, offsetY: 6 })
      .onClick(() => this.onNewTab(this.showingIncognito))
  }

  @Builder private GroupSegmentDock() {
    Row({ space: 4 }) {
      Row({ space: 5 }) {
        Text(`${this.normalCount}`).fontSize(12).fontWeight(FontWeight.Bold).fontColor(!this.showingIncognito ? this.palette.accent : this.palette.textSecondary)
        Text(this.t('标签', 'Tabs')).fontSize(13).fontWeight(!this.showingIncognito ? FontWeight.Medium : FontWeight.Normal).fontColor(!this.showingIncognito ? this.palette.accent : this.palette.textSecondary)
      }.height(40).padding({ left: 14, right: 14 }).borderRadius(20).backgroundColor(!this.showingIncognito ? this.palette.accentSoftBg : Color.Transparent)
        .animation(fastMotion(MOTION_MICRO)).onClick(() => { this.searchText = ''; this.isScrolled = false; this.onSwitchGroup(false); this.scheduleScrollToActive(false); })
      Row({ space: 5 }) {
        Image($r('app.media.ic_incognito')).width(15).height(15).fillColor(this.showingIncognito ? this.palette.accent : this.palette.textSecondary)
        Text(this.t(`无痕 ${this.incognitoCount}`, `Incognito ${this.incognitoCount}`)).fontSize(13).fontWeight(this.showingIncognito ? FontWeight.Medium : FontWeight.Normal).fontColor(this.showingIncognito ? this.palette.accent : this.palette.textSecondary)
      }.height(40).padding({ left: 12, right: 14 }).borderRadius(20).backgroundColor(this.showingIncognito ? this.palette.accentSoftBg : Color.Transparent)
        .animation(fastMotion(MOTION_MICRO)).onClick(() => { this.searchText = ''; this.isScrolled = false; this.onSwitchGroup(true); this.scheduleScrollToActive(false); })
      CircleIconBtn({ symbol: $r('sys.symbol.xmark'), iconColor: this.palette.iconPrimary, btnSize: 40, iconSize: 18, onTap: () => this.onDismiss() })
    }.padding(6).height(52).borderRadius(26)
      .attributeModifier(glassSurface(GlassSurface.FLOATING_BAR, this.palette, { shadowRadius: 20 }))
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      Stack({ alignContent: Alignment.Top }) {
        if (this.activeGroupCount() === 0) {
          Column() {
            EmptyStateView({ palette: this.palette, icon: this.showingIncognito ? $r('app.media.ic_incognito') : $r('app.media.ic_globe'), title: this.showingIncognito ? this.t('暂无无痕标签页', 'No incognito tabs') : this.t('暂无打开的标签页', 'No open tabs'), subtitle: this.t('点击底部「新建」按钮即可快速打开新窗口', 'Tap "New" below to open a tab') })
          }.width('100%').height('100%').padding({ top: this.headerHeight, bottom: 64 })
        } else if (this.filteredCount === 0) {
          Column() {
            EmptyStateView({ palette: this.palette, icon: $r('app.media.ic_search'), title: this.t('未找到匹配的标签页', 'No matching tabs'), subtitle: this.t('换个关键词试试', 'Try a different keyword') })
          }.width('100%').height('100%').padding({ top: this.headerHeight, bottom: 64 })
        } else {
          Grid(this.gridScroller, this.gridLayoutOptions) {
            GridItem() {
              Column().width('100%').height(Math.max(0, this.headerHeight - 4))
            }.hitTestBehavior(HitTestMode.None)
            LazyForEach(this.filteredTabsDS, (tab: BrowserTab) => {
              GridItem() {
                SwipeableTabCard({
                  tab: tab,
                  onSelect: () => this.onSelectTab(tab.id), onClose: () => this.onCloseTab(tab.id),
                  onToggleLock: () => this.onToggleLockTab(tab.id), onLockedCloseAttempt: () => this.onLockedCloseAttempt()
                })
              }
            }, (tab: BrowserTab) => tab.id)
          }.columnsTemplate(buildGridColumnsTemplate(this.layout.tabGridColumns)).columnsGap(12).rowsGap(12)
            .cachedCount(4)
            .edgeEffect(EdgeEffect.Spring)
            .onAppear(() => this.scheduleScrollToActive(false))
            .onDidScroll(() => this.syncScrollState())
            .padding({
              left: Math.max(this.layout.horizontalPadding, this.windowSafeInsets.safeLeft),
              right: Math.max(this.layout.horizontalPadding, this.windowSafeInsets.safeRight),
              bottom: 84
            })
            .expandSafeArea([SafeAreaType.SYSTEM], this.windowSafeInsets.isPortraitThreeButton ? [SafeAreaEdge.TOP] : [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
            .width('100%').height('100%')
        }

        Column() {
          Row({ space: 8 }) {
            Column({ space: 2 }) {
              Text(this.showingIncognito ? this.t('无痕标签页', 'Incognito Tabs') : this.t('标签页管理', 'Tabs')).fontSize(20).fontWeight(FontWeight.Bold).fontColor(this.palette.textPrimary)
                .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
              Text(this.showingIncognito
                ? this.t(`共 ${this.incognitoCount} 个无痕标签`, `${this.incognitoCount} ${this.incognitoCount === 1 ? 'incognito tab' : 'incognito tabs'}`)
                : this.t(`共 ${this.normalCount} 个标签${this.lockedCountInGroup > 0 ? ` · 已锁定 ${this.lockedCountInGroup}` : ''}`, `${this.normalCount} ${this.normalCount === 1 ? 'tab' : 'tabs'}${this.lockedCountInGroup > 0 ? ` · ${this.lockedCountInGroup} locked` : ''}`))
                .fontSize(12).fontColor(this.palette.textSecondary)
                .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
            }.alignItems(HorizontalAlign.Start).layoutWeight(1)

            if (!this.showingIncognito && this.recentlyClosedTabs.length > 0) {
              Button({ type: ButtonType.Normal, stateEffect: true }) {
                Row({ space: 4 }) {
                  SymbolGlyph($r('sys.symbol.clock')).fontSize(14).fontColor([this.showRecentlyClosed ? this.palette.accent : this.palette.textSecondary])
                  Text(this.t(`最近 ${this.recentlyClosedTabs.length}`, `Recent ${this.recentlyClosedTabs.length}`)).fontSize(12).fontColor(this.showRecentlyClosed ? this.palette.accent : this.palette.textSecondary)
                }.padding({ left: 9, right: 10 })
              }.height(34).borderRadius(17).backgroundColor(this.showRecentlyClosed ? this.palette.accentSoftBg : this.palette.chipBg)
                .onClick(() => { this.showRecentlyClosed = !this.showRecentlyClosed; })
            }
            if (this.activeGroupCount() >= 2 && this.activeGroupCount() < 4) {
              CircleIconBtn({
                symbol: $r('sys.symbol.magnifyingglass'), iconColor: this.showSearch ? this.palette.accent : this.palette.iconPrimary,
                btnBg: this.showSearch ? this.palette.accentSoftBg : this.palette.chipBg, btnSize: 34, iconSize: 16,
                onTap: () => { this.showSearch = !this.showSearch; if (!this.showSearch) { this.searchText = ''; } }
              })
            }
            if (this.activeGroupCount() > 0) {
              Button({ type: ButtonType.Normal, stateEffect: true }) {
                Row({ space: 4 }) { SymbolGlyph($r('sys.symbol.trash')).fontSize(14).fontColor([this.palette.danger]); Text(this.t('清空', 'Clear')).fontSize(12).fontWeight(FontWeight.Medium).fontColor(this.palette.danger) }.padding({ left: 10, right: 12 })
              }.height(34).borderRadius(17).backgroundColor(this.palette.dangerSoftBg)
                .opacity(this.closableCountInGroup() === 0 ? 0.45 : 1)
                .onClick(() => {
                  if (this.closableCountInGroup() === 0) {
                    this.onCloseAllInGroup(this.showingIncognito);
                  } else {
                    this.confirmCloseAll = true;
                  }
                })
            }
          }.width('100%').constraintSize({ maxWidth: this.layout.settingsMaxWidth }).padding({ left: Math.max(16, this.windowSafeInsets.safeLeft), right: Math.max(16, this.windowSafeInsets.safeRight), top: 10, bottom: 10 }).alignItems(VerticalAlign.Center)

          if (this.showSearch || this.activeGroupCount() >= 4) {
            SearchFilterBar({ palette: this.palette, value: this.searchText, placeholder: this.t('搜索已打开的标签页...', 'Search open tabs...'), maxWidth: this.layout.settingsMaxWidth, onChange: (v: string) => { this.searchText = v; } })
          }

          if (this.showRecentlyClosed && !this.showingIncognito && this.recentlyClosedTabs.length > 0) {
            Column() {
              Divider().strokeWidth(0.5).color(this.palette.divider)
              Column({ space: 6 }) {
                Row() {
                  Text(this.t('最近关闭的标签页（点击一键恢复）', 'Recently closed (tap to reopen)')).fontSize(12).fontWeight(FontWeight.Medium).fontColor(this.palette.textSecondary).layoutWeight(1)
                  Text(this.t('清空', 'Clear')).fontSize(12).fontWeight(FontWeight.Medium).fontColor(this.palette.danger).padding({ left: 8, right: 4, top: 2, bottom: 2 })
                    .onClick(() => { if (this.recentlyClosedTabs.length > 1) { this.confirmClearRecent = true; } else { this.showRecentlyClosed = false; this.onClearRecentlyClosed(); } })
                }.width('100%').padding({ left: 16, right: 16, top: 8 })
                Scroll() {
                  Row({ space: 8 }) {
                    ForEach(this.recentlyClosedTabs, (item: RecentlyClosedTab) => {
                      this.RecentClosedChip(item)
                    }, (item: RecentlyClosedTab) => item.id)
                  }.padding({ left: 14, right: 14, bottom: 10 })
                }.scrollable(ScrollDirection.Horizontal).scrollBar(BarState.Off).edgeEffect(EdgeEffect.Spring).width('100%')
              }.width('100%').constraintSize({ maxWidth: this.layout.settingsMaxWidth })
            }.width('100%').alignItems(HorizontalAlign.Center).transition(inlineRevealTransition())
          }

          Divider().strokeWidth(0.5).color(this.palette.divider)
            .opacity((this.isScrolled || (this.showRecentlyClosed && !this.showingIncognito && this.recentlyClosedTabs.length > 0)) ? 1 : 0)
            .animation(fastMotion(MOTION_MICRO))
        }
        .width('100%').alignItems(HorizontalAlign.Center)
        .attributeModifier(glassSurface(GlassSurface.HEADER_BAR, this.palette))
        .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP])
        .onAreaChange((_oldVal: Area, newVal: Area) => {
          const h = Math.ceil(Number(newVal.height));
          if (!isNaN(h) && h > 0 && Math.abs(h - this.headerHeight) >= 1) {
            this.headerHeight = h;
          }
        })
      }.width('100%').height('100%').backgroundColor(this.palette.pageBg)
        .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])

      Row({ space: 10 }) {
        if (this.isLeftDock()) { this.NewTabFab(); Blank(); this.GroupSegmentDock() }
        else { this.GroupSegmentDock(); Blank(); this.NewTabFab() }
      }.width('100%').constraintSize({ maxWidth: this.layout.settingsMaxWidth })
        .padding({ left: Math.max(14, this.windowSafeInsets.safeLeft), right: Math.max(14, this.windowSafeInsets.safeRight), bottom: this.windowSafeInsets.isPortraitThreeButton ? 12 : 10 })
        .alignItems(VerticalAlign.Center).animation(fastMotion(MOTION_EMPHASIS))

      if (this.confirmCloseAll) {
        ConfirmDialog({
          palette: this.palette,
          title: this.lockedCountInGroup > 0
            ? (this.showingIncognito ? this.t('清空未锁定的无痕标签页？', 'Close unlocked incognito tabs?') : this.t('清空未锁定的标签页？', 'Close unlocked tabs?'))
            : (this.showingIncognito ? this.t('关闭所有无痕标签页？', 'Close all incognito tabs?') : this.t('关闭所有标签页？', 'Close all tabs?')),
          message: this.lockedCountInGroup > 0
            ? (this.showingIncognito
              ? this.t(`将关闭 ${this.closableCountInGroup()} 个未锁定无痕标签页，已锁定的 ${this.lockedCountInGroup} 个标签页将保留。`, `Close ${this.closableCountInGroup()} unlocked incognito tabs? ${this.lockedCountInGroup} locked will be kept.`)
              : this.t(`将关闭 ${this.closableCountInGroup()} 个未锁定标签页，已锁定的 ${this.lockedCountInGroup} 个标签页将保留。`, `Close ${this.closableCountInGroup()} unlocked tabs? ${this.lockedCountInGroup} locked will be kept.`))
            : (this.showingIncognito
              ? this.t(`将关闭全部 ${this.incognitoCount} 个无痕标签页，并清除本次无痕会话数据。`, `All ${this.incognitoCount} incognito tabs and session data will be cleared.`)
              : this.t(`将关闭全部 ${this.normalCount} 个标签页，未保存的表单内容将会丢失。`, `All ${this.normalCount} tabs will be closed. Unsaved form data will be lost.`)),
          confirmLabel: this.t('确认关闭', 'Close'), danger: true,
          onCancel: () => { this.confirmCloseAll = false; }, onConfirm: () => { this.confirmCloseAll = false; this.onCloseAllInGroup(this.showingIncognito); }
        })
      }
      if (this.confirmClearRecent) {
        ConfirmDialog({
          palette: this.palette, title: this.t('清空最近关闭的标签页？', 'Clear recently closed tabs?'),
          message: this.t(`将清除全部 ${this.recentlyClosedTabs.length} 条最近关闭记录，清除后无法一键恢复。`, `This will permanently clear all ${this.recentlyClosedTabs.length} recently closed tabs.`),
          confirmLabel: this.t('确认清空', 'Clear'), danger: true,
          onCancel: () => { this.confirmClearRecent = false; }, onConfirm: () => { this.confirmClearRecent = false; this.showRecentlyClosed = false; this.onClearRecentlyClosed(); }
        })
      }
    }.width('100%').height('100%').backgroundColor(this.palette.pageBg)
      .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM]).transition(fullPageTransition())
  }
}
