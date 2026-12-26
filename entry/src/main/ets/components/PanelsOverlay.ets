import {
  BookmarkItem, BrowserSettings, createDefaultSettings, createDefaultWebDavConfig, HistoryItem, OfflinePageItem,
  WebDavSyncConfig
} from '../model/BrowserTypes';
import { createDefaultLayoutMetrics, createDefaultWindowSafeInsets, LayoutMetrics, WindowSafeInsets } from '../model/LayoutMetrics';
import { BrowserPalette, fastMotion, fireHaptic, formatShortDateTime, fullPageTransition, getTodayStartMs, HAPTIC_TICK, MOTION_MICRO, RADIUS_ICON_BOX, RADIUS_SUBCARD } from '../theme/BrowserTheme';
import { I18n, trLang } from '../theme/I18n';
import { UrlHelper } from '../engine/UrlHelper';
import { SettingsPanel } from './SettingsPanel';
import { BookmarkFolderSummary, BookmarkPortabilityService } from '../services/BookmarkPortabilityService';
import { WebDavSyncService } from '../services/WebDavSyncService';
import { ActionChoiceDialog, ArrayDataSource, CircleIconBtn, ConfirmDialog, EmptyStateView, OverlayHeader, SearchFilterBar, SiteFavicon, TwoFieldDialog } from './OverlayPrimitives';

export enum ActivePanelType { NONE = 'none', BOOKMARKS = 'bookmarks', HISTORY = 'history', OFFLINE = 'offline', SETTINGS = 'settings' }
export type HistoryClearRange = 'hour' | 'today' | 'all';
interface HistoryDateGroup { key: string; label: string; ds: ArrayDataSource<HistoryItem>; }
interface BookmarkBreadcrumb { label: string; path: string; isCurrent: boolean; }
interface BookmarkListEntry {
  kind: 'folder' | 'bookmark';
  key: string;
  folder?: BookmarkFolderSummary;
  bookmark?: BookmarkItem;
}

@Component
export struct PanelsOverlay {
  @StorageProp('windowSafeInsets') windowSafeInsets: WindowSafeInsets = createDefaultWindowSafeInsets();
  @StorageProp('appIsZh') @Watch('rebuildLists') isZh: boolean = I18n.isZh();
  @Prop palette: BrowserPalette;
  @Prop @Watch('onPanelTypeChange') panelType: ActivePanelType = ActivePanelType.NONE;
  @Link @Watch('rebuildLists') bookmarks: BookmarkItem[];
  @Link @Watch('rebuildLists') history: HistoryItem[];
  @Link @Watch('rebuildLists') offlinePages: OfflinePageItem[];
  @Prop settings: BrowserSettings = createDefaultSettings();
  @Prop layout: LayoutMetrics = createDefaultLayoutMetrics();
  @Prop bookmarkPortingMode: '' | 'import' | 'export' = '';
  @Prop adBlockRuleCount: number = 0;
  @Prop sitePermissionOverrideCount: number = 0;
  @Prop webDavConfig: WebDavSyncConfig = createDefaultWebDavConfig();
  @Prop webDavSyncing: boolean = false;

  @State @Watch('onSearchQueryChange') searchQuery: string = '';
  @State private appliedQuery: string = '';
  @State filteredCount: number = 0;
  @State @Watch('onFolderPathChange') currentFolderPath: string = '';
  @State isScrolled: boolean = false;
  @State bookmarkBreadcrumbs: BookmarkBreadcrumb[] = [];
  @State currentFolderChildCount: number = 0;
  @State currentFolderDirectCount: number = 0;
  @State historyGroups: HistoryDateGroup[] = [];
  @State todayCount: number = 0; @State yesterdayCount: number = 0; @State earlierCount: number = 0;
  @State confirmAction: string = ''; @State editingBookmarkId: string = ''; @State editTitleDraft: string = ''; @State editUrlDraft: string = '';
  @State pendingDeleteOfflineId: string = ''; @State pendingDeleteOfflineTitle: string = '';

  private bookmarkEntriesDS: ArrayDataSource<BookmarkListEntry> = new ArrayDataSource<BookmarkListEntry>();
  private offlineDS: ArrayDataSource<OfflinePageItem> = new ArrayDataSource<OfflinePageItem>();
  private todayDS: ArrayDataSource<HistoryItem> = new ArrayDataSource<HistoryItem>();
  private yesterdayDS: ArrayDataSource<HistoryItem> = new ArrayDataSource<HistoryItem>();
  private earlierDS: ArrayDataSource<HistoryItem> = new ArrayDataSource<HistoryItem>();
  private bookmarksScroller: Scroller = new Scroller();
  private offlineScroller: Scroller = new Scroller();
  private historyScroller: Scroller = new Scroller();
  private searchDebounceTimer: number = -1;

  onDismiss: () => void = () => {}; onRegisterBack: (handler: (() => boolean) | undefined) => void = () => {};
  onOpenUrl: (url: string) => void = () => {}; onOpenUrlInNewTab: (url: string) => void = () => {};
  onCopyUrl: (url: string) => void = () => {}; onEditBookmark: (id: string, title: string, url: string) => void = () => {};
  onDeleteBookmark: (id: string) => void = () => {}; onImportBookmarks: () => void = () => {}; onExportBookmarks: () => void = () => {};
  onDeleteHistoryItem: (id: string) => void = () => {};
  onClearHistory: (range: HistoryClearRange) => void = () => {}; onOpenOfflinePage: (item: OfflinePageItem) => void = () => {};
  onDeleteOfflinePage: (id: string) => void = () => {}; onClearCacheAndCookies: () => void = () => {};
  onCopyUserAgent: (ua: string) => void = () => {};
  onOpenAdBlockRules: () => void = () => {};
  onOpenSiteSettings: () => void = () => {};
  onOpenWebDavSync: () => void = () => {};
  onTriggerWebDavSync: () => void = () => {};
  onOpenPrivacyPolicy: () => void = () => {}; onUpdateSettings: (next: BrowserSettings) => void = () => {};

  aboutToAppear(): void { this.rebuildLists(); this.onRegisterBack(() => this.handleInternalBack()); }
  aboutToDisappear(): void { this.clearSearchDebounce(); this.onRegisterBack(undefined); }

  private clearSearchDebounce(): void {
    if (this.searchDebounceTimer !== -1) {
      clearTimeout(this.searchDebounceTimer);
      this.searchDebounceTimer = -1;
    }
  }

  private updateScrolled(scroller: Scroller): void {
    let y = 0;
    try {
      const off = scroller.currentOffset();
      if (off !== undefined && off !== null) { y = off.yOffset; }
    } catch (_e) {
      y = 0;
    }
    const next = y > 4;
    if (next !== this.isScrolled) { this.isScrolled = next; }
  }

  private onSearchQueryChange(): void {
    const nextQ = this.searchQuery.trim().toLowerCase();
    this.clearSearchDebounce();
    if (nextQ === this.appliedQuery) { return; }
    if (nextQ.length === 0) {
      this.appliedQuery = '';
      this.rebuildLists();
      return;
    }
    this.searchDebounceTimer = setTimeout(() => {
      this.searchDebounceTimer = -1;
      const latestQ = this.searchQuery.trim().toLowerCase();
      if (latestQ !== this.appliedQuery) {
        this.appliedQuery = latestQ;
        this.rebuildLists();
      }
    }, 100);
  }

  private onFolderPathChange(): void {
    this.clearSearchDebounce();
    this.rebuildLists();
    this.isScrolled = false;
    try { this.bookmarksScroller.scrollTo({ xOffset: 0, yOffset: 0 }); } catch (_e) {}
  }

  private onPanelTypeChange(): void {
    this.clearSearchDebounce();
    this.isScrolled = false;
    const hadFolder = this.currentFolderPath.length > 0;
    this.appliedQuery = '';
    this.searchQuery = '';
    this.currentFolderPath = '';
    if (!hadFolder) { this.rebuildLists(); }
  }

  private clearPendingOfflineDelete(): void { this.pendingDeleteOfflineId = ''; this.pendingDeleteOfflineTitle = ''; }
  private handleInternalBack(): boolean {
    if (this.editingBookmarkId.length > 0) { this.editingBookmarkId = ''; return true; }
    if (this.confirmAction.length > 0) { this.confirmAction = ''; return true; }
    if (this.pendingDeleteOfflineId.length > 0) { this.clearPendingOfflineDelete(); return true; }
    if (this.searchQuery.length > 0) { this.searchQuery = ''; return true; }
    if (this.panelType === ActivePanelType.BOOKMARKS && this.currentFolderPath.length > 0) {
      this.currentFolderPath = BookmarkPortabilityService.parentFolderPath(this.currentFolderPath);
      return true;
    }
    return false;
  }
  private handleHeaderBack(): void {
    if (this.panelType === ActivePanelType.BOOKMARKS && !this.isSearching() && this.currentFolderPath.length > 0) {
      this.currentFolderPath = BookmarkPortabilityService.parentFolderPath(this.currentFolderPath);
      return;
    }
    this.onDismiss();
  }
  private t(zh: string, en: string): string { return trLang(this.isZh, zh, en); }
  private title(): string {
    if (this.panelType === ActivePanelType.BOOKMARKS) {
      if (!this.isSearching() && this.currentFolderPath.length > 0) {
        const segs = BookmarkPortabilityService.folderSegments(this.currentFolderPath);
        if (segs.length > 0) { return segs[segs.length - 1]; }
      }
      return this.t('书签', 'Bookmarks');
    }
    return this.panelType === ActivePanelType.HISTORY
      ? this.t('历史记录', 'History')
      : (this.panelType === ActivePanelType.OFFLINE ? this.t('离线网页', 'Offline Pages') : this.t('Molly 设置', 'Settings'));
  }
  private isSearching(): boolean { return this.appliedQuery.length > 0; }
  private filterItems<T>(items: T[], q: string, getTitle: (item: T) => string, getUrl: (item: T) => string): T[] {
    if (q.length === 0) { return items; }
    const out: T[] = [];
    for (let i = 0; i < items.length; i++) {
      const it = items[i]; const u = getUrl(it);
      if (UrlHelper.displayTitle(getTitle(it), u).toLowerCase().indexOf(q) >= 0 || u.toLowerCase().indexOf(q) >= 0) { out.push(it); }
    }
    return out;
  }

  private folderSubtitle(folder: BookmarkFolderSummary): string {
    if (folder.subfolderCount > 0) {
      return this.t(
        `${folder.subfolderCount} 个子文件夹 · ${folder.bookmarkCount} 条书签`,
        `${folder.subfolderCount} ${folder.subfolderCount === 1 ? 'folder' : 'folders'} · ${folder.bookmarkCount} ${folder.bookmarkCount === 1 ? 'bookmark' : 'bookmarks'}`
      );
    }
    return this.t(
      `${folder.bookmarkCount} 条书签`,
      `${folder.bookmarkCount} ${folder.bookmarkCount === 1 ? 'bookmark' : 'bookmarks'}`
    );
  }

  private bookmarkSubtitle(item: BookmarkItem, showFolderPath: boolean): string {
    if (showFolderPath && item.folder && item.folder.length > 0) {
      const prettyFolder = BookmarkPortabilityService.formatFolderBreadcrumb(item.folder);
      const host = UrlHelper.formatDisplayHost(item.url) || item.url;
      return prettyFolder.length > 0 ? `${prettyFolder} · ${host}` : host;
    }
    return item.url;
  }

  private bookmarkSummaryText(): string {
    if (this.isSearching()) {
      return this.t(`匹配 ${this.filteredCount} / ${this.bookmarks.length} 条`, `${this.filteredCount} of ${this.bookmarks.length} matches`);
    }
    if (this.currentFolderPath.length > 0) {
      if (this.currentFolderChildCount > 0 && this.currentFolderDirectCount > 0) {
        return this.t(
          `${this.currentFolderChildCount} 个子文件夹 · ${this.currentFolderDirectCount} 条书签`,
          `${this.currentFolderChildCount} ${this.currentFolderChildCount === 1 ? 'folder' : 'folders'} · ${this.currentFolderDirectCount} ${this.currentFolderDirectCount === 1 ? 'bookmark' : 'bookmarks'}`
        );
      }
      if (this.currentFolderChildCount > 0) {
        return this.t(
          `${this.currentFolderChildCount} 个子文件夹`,
          `${this.currentFolderChildCount} ${this.currentFolderChildCount === 1 ? 'folder' : 'folders'}`
        );
      }
      return this.t(
        `当前文件夹 ${this.currentFolderDirectCount} 条书签`,
        `${this.currentFolderDirectCount} ${this.currentFolderDirectCount === 1 ? 'bookmark' : 'bookmarks'} in this folder`
      );
    }
    if (this.currentFolderChildCount > 0) {
      return this.t(
        `${this.currentFolderChildCount} 个文件夹 · 共 ${this.bookmarks.length} 条书签`,
        `${this.currentFolderChildCount} ${this.currentFolderChildCount === 1 ? 'folder' : 'folders'} · ${this.bookmarks.length} ${this.bookmarks.length === 1 ? 'bookmark' : 'bookmarks'} total`
      );
    }
    return this.t(
      `共 ${this.bookmarks.length} 条书签 · 支持通用 HTML`,
      `${this.bookmarks.length} ${this.bookmarks.length === 1 ? 'bookmark' : 'bookmarks'} · HTML import/export`
    );
  }

  private rebuildLists(): void {
    const q = this.appliedQuery;
    if (this.panelType === ActivePanelType.BOOKMARKS) {
      const entries: BookmarkListEntry[] = [];
      if (q.length > 0) {
        for (let i = 0; i < this.bookmarks.length; i++) {
          const it = this.bookmarks[i];
          if (UrlHelper.displayTitle(it.title, it.url).toLowerCase().indexOf(q) >= 0 ||
            it.url.toLowerCase().indexOf(q) >= 0 ||
            (it.folder && it.folder.toLowerCase().indexOf(q) >= 0)) {
            entries.push({ kind: 'bookmark', key: `s_${it.id}_${it.title}_${it.url}_${it.folder || ''}`, bookmark: it });
          }
        }
        this.currentFolderChildCount = 0;
        this.currentFolderDirectCount = entries.length;
        this.bookmarkBreadcrumbs = [];
        this.filteredCount = entries.length;
        this.bookmarkEntriesDS.setData(entries);
        if (this.filteredCount === 0 && this.isScrolled) { this.isScrolled = false; }
        return;
      }

      const normPath = BookmarkPortabilityService.normalizeFolderPath(this.currentFolderPath);
      const view = BookmarkPortabilityService.listFolderContents(this.bookmarks, normPath);
      for (let i = 0; i < view.folders.length; i++) {
        const f = view.folders[i];
        entries.push({
          kind: 'folder',
          key: `f_${f.path}_${f.bookmarkCount}_${f.subfolderCount}`,
          folder: f
        });
      }
      for (let i = 0; i < view.bookmarks.length; i++) {
        const bm = view.bookmarks[i];
        entries.push({
          kind: 'bookmark',
          key: `b_${bm.id}_${bm.title}_${bm.url}_${bm.folder || ''}`,
          bookmark: bm
        });
      }

      const crumbs: BookmarkBreadcrumb[] = [];
      if (normPath.length > 0) {
        const segs = BookmarkPortabilityService.folderSegments(normPath);
        crumbs.push({ label: this.t('全部书签', 'All Bookmarks'), path: '', isCurrent: false });
        let acc = '';
        for (let i = 0; i < segs.length; i++) {
          acc = acc.length > 0 ? `${acc}/${segs[i]}` : segs[i];
          crumbs.push({ label: segs[i], path: acc, isCurrent: i === segs.length - 1 });
        }
      }
      this.bookmarkBreadcrumbs = crumbs;
      this.currentFolderChildCount = view.folders.length;
      this.currentFolderDirectCount = view.bookmarks.length;
      this.filteredCount = entries.length;
      this.bookmarkEntriesDS.setData(entries);
      if (this.filteredCount === 0 && this.isScrolled) { this.isScrolled = false; }
      return;
    }
    if (this.panelType === ActivePanelType.OFFLINE) {
      const list = this.filterItems(this.offlinePages, q, (i: OfflinePageItem) => i.title, (i: OfflinePageItem) => i.url);
      this.filteredCount = list.length; this.offlineDS.setData(list);
      if (this.filteredCount === 0 && this.isScrolled) { this.isScrolled = false; }
      return;
    }
    if (this.panelType === ActivePanelType.HISTORY) {
      const todayStart = getTodayStartMs(); const yesterdayStart = todayStart - 86400000;
      const today: HistoryItem[] = []; const yesterday: HistoryItem[] = []; const earlier: HistoryItem[] = [];
      for (let i = 0; i < this.history.length; i++) {
        const it = this.history[i];
        if (q.length > 0 && UrlHelper.displayTitle(it.title, it.url).toLowerCase().indexOf(q) < 0 && it.url.toLowerCase().indexOf(q) < 0) { continue; }
        if (it.visitedAt >= todayStart) { today.push(it); } else if (it.visitedAt >= yesterdayStart) { yesterday.push(it); } else { earlier.push(it); }
      }
      this.todayDS.setData(today); this.yesterdayDS.setData(yesterday); this.earlierDS.setData(earlier);
      this.todayCount = today.length; this.yesterdayCount = yesterday.length; this.earlierCount = earlier.length;
      const groups: HistoryDateGroup[] = [];
      if (today.length > 0) { groups.push({ key: 'today', label: this.t('今天', 'Today'), ds: this.todayDS }); }
      if (yesterday.length > 0) { groups.push({ key: 'yesterday', label: this.t('昨天', 'Yesterday'), ds: this.yesterdayDS }); }
      if (earlier.length > 0) { groups.push({ key: 'earlier', label: this.t('更早', 'Earlier'), ds: this.earlierDS }); }
      this.historyGroups = groups; this.filteredCount = today.length + yesterday.length + earlier.length;
      if (this.filteredCount === 0 && this.isScrolled) { this.isScrolled = false; }
    }
  }

  private webDavProviderLabel(): string {
    if (this.webDavConfig.preset === 'jianguoyun') { return this.t('坚果云', 'Jianguoyun'); }
    return WebDavSyncService.getProviderDisplayName(this.webDavConfig);
  }

  private webDavRelativeTimeLabel(ts: number): string {
    if (!Number.isFinite(ts) || ts <= 0) { return ''; }
    if (this.isZh) { return WebDavSyncService.formatRelativeSyncTime(ts); }
    const diffSec = Math.max(0, Math.floor((Date.now() - ts) / 1000));
    if (diffSec < 45) { return 'just now'; }
    const diffMin = Math.floor(diffSec / 60);
    if (diffMin < 60) { return `${diffMin}m ago`; }
    const diffHour = Math.floor(diffMin / 60);
    if (diffHour < 24) { return `${diffHour}h ago`; }
    const diffDay = Math.floor(diffHour / 24);
    if (diffDay < 30) { return `${diffDay}d ago`; }
    const d = new Date(ts);
    return `${d.getMonth() + 1}/${d.getDate()}`;
  }

  private webDavStripTitle(): string {
    if (this.webDavSyncing) { return this.t('正在同步 WebDAV 书签...', 'Syncing WebDAV bookmarks...'); }
    if (!this.webDavConfig.enabled) { return this.t('WebDAV 云同步 · 未开启', 'WebDAV Sync · Off'); }
    const provider = this.webDavProviderLabel();
    if (this.webDavConfig.lastError.length > 0) {
      return this.t(`${provider} · 同步失败，点击排查`, `${provider} · Sync failed, tap to fix`);
    }
    const syncTime = this.webDavRelativeTimeLabel(this.webDavConfig.lastSyncAt);
    return this.t(
      syncTime.length > 0 ? `${provider} · ${syncTime}同步` : `${provider} · 尚未同步`,
      syncTime.length > 0 ? `${provider} · Synced ${syncTime}` : `${provider} · Not synced yet`
    );
  }

  private groupCount(key: string): number { return key === 'today' ? this.todayCount : (key === 'yesterday' ? this.yesterdayCount : this.earlierCount); }

  @Builder private HistoryGroupHeader(key: string, label: string) {
    Row() {
      Text(label).fontSize(12.5).fontWeight(FontWeight.Bold).fontColor(this.palette.accent).layoutWeight(1)
      Text(this.t(`${this.groupCount(key)} 条`, `${this.groupCount(key)} ${this.groupCount(key) === 1 ? 'item' : 'items'}`)).fontSize(11).fontColor(this.palette.textSecondary)
    }.width('100%').padding({ left: 16, right: 16, top: 10, bottom: 6 }).backgroundColor(this.palette.pageBg)
  }

  @Builder private BookmarkFolderRow(folder: BookmarkFolderSummary) {
    Row({ space: 10 }) {
      Stack({ alignContent: Alignment.Center }) {
        SymbolGlyph($r('sys.symbol.folder')).fontSize(19).fontColor([this.palette.accent])
      }.width(36).height(36).borderRadius(RADIUS_ICON_BOX).backgroundColor(this.palette.accentSoftBg)

      Column({ space: 2 }) {
        Text(folder.name)
          .fontSize(15).fontWeight(FontWeight.Medium).fontColor(this.palette.textPrimary)
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(this.folderSubtitle(folder))
          .fontSize(12).fontColor(this.palette.textSecondary)
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
      }.alignItems(HorizontalAlign.Start).layoutWeight(1)

      SymbolGlyph($r('sys.symbol.chevron_right')).fontSize(15).fontColor([this.palette.textSecondary])
    }
    .width('100%').padding({ left: 16, right: 14, top: 12, bottom: 12 }).alignItems(VerticalAlign.Center)
    .onClick(() => {
      fireHaptic(HAPTIC_TICK);
      this.currentFolderPath = folder.path;
    })
  }

  @Builder private BookmarkRow(item: BookmarkItem, showFolderPath: boolean) {
    Row({ space: 10 }) {
      SiteFavicon({ palette: this.palette, url: item.url, title: item.title, boxSize: 36, iconSize: 22, radius: RADIUS_ICON_BOX, solidMonogramBg: true })
      Column({ space: 2 }) {
        Text(UrlHelper.displayTitle(item.title, item.url, item.url)).fontSize(15).fontWeight(FontWeight.Medium).fontColor(this.palette.textPrimary).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(this.bookmarkSubtitle(item, showFolderPath)).fontSize(12).fontColor(this.palette.textSecondary).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
      }.alignItems(HorizontalAlign.Start).layoutWeight(1)
      Button(this.t('编辑', 'Edit')).height(32).fontSize(12).fontWeight(FontWeight.Medium).fontColor(this.palette.accent).backgroundColor(this.palette.accentSoftBg).borderRadius(16).padding({ left: 12, right: 12 })
        .onClick(() => { this.editingBookmarkId = item.id; this.editTitleDraft = item.title; this.editUrlDraft = item.url; })
      CircleIconBtn({ symbol: $r('sys.symbol.trash'), iconColor: this.palette.textSecondary, btnSize: 36, iconSize: 16, onTap: () => this.onDeleteBookmark(item.id) })
    }.width('100%').padding({ left: 16, right: 10, top: 12, bottom: 12 }).alignItems(VerticalAlign.Center)
      .onClick(() => { this.onDismiss(); this.onOpenUrl(item.url); })
  }

  @Builder private HistoryRow(item: HistoryItem, timeOnly: boolean) {
    Row({ space: 10 }) {
      SiteFavicon({ palette: this.palette, url: item.url, title: item.title, boxSize: 36, iconSize: 22, radius: RADIUS_ICON_BOX, solidMonogramBg: true })
      Column({ space: 2 }) {
        Text(UrlHelper.displayTitle(item.title, item.url, item.url)).fontSize(15).fontWeight(FontWeight.Medium).fontColor(this.palette.textPrimary).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(`${formatShortDateTime(item.visitedAt, timeOnly)} · ${UrlHelper.formatDisplayHost(item.url) || item.url}`).fontSize(11.5).fontColor(this.palette.textSecondary).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
      }.alignItems(HorizontalAlign.Start).layoutWeight(1)
      CircleIconBtn({ symbol: $r('sys.symbol.plus'), iconColor: this.palette.accent, btnBg: this.palette.accentSoftBg, btnSize: 34, iconSize: 16, onTap: () => { this.onDismiss(); this.onOpenUrlInNewTab(item.url); } })
      CircleIconBtn({ symbol: $r('sys.symbol.rectangle_on_rectangle'), iconColor: this.palette.textSecondary, btnSize: 34, iconSize: 15, onTap: () => this.onCopyUrl(item.url) })
      CircleIconBtn({ symbol: $r('sys.symbol.trash'), iconColor: this.palette.textSecondary, btnSize: 36, iconSize: 16, onTap: () => this.onDeleteHistoryItem(item.id) })
    }.width('100%').padding({ left: 16, right: 8, top: 11, bottom: 11 }).alignItems(VerticalAlign.Center)
      .onClick(() => { this.onDismiss(); this.onOpenUrl(item.url); })
  }

  @Builder private OfflineRow(item: OfflinePageItem) {
    Row({ space: 10 }) {
      SiteFavicon({ palette: this.palette, url: item.url, title: item.title, boxSize: 36, iconSize: 22, radius: RADIUS_ICON_BOX, solidMonogramBg: true })
      Column({ space: 2 }) {
        Text(UrlHelper.displayTitle(item.title, item.url, item.url)).fontSize(15).fontWeight(FontWeight.Medium).fontColor(this.palette.textPrimary).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(this.t(`离线归档 · ${UrlHelper.formatDisplayHost(item.url) || item.url}`, `Saved offline · ${UrlHelper.formatDisplayHost(item.url) || item.url}`)).fontSize(12).fontColor(this.palette.textSecondary).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
      }.alignItems(HorizontalAlign.Start).layoutWeight(1)
      CircleIconBtn({ symbol: $r('sys.symbol.trash'), iconColor: this.palette.textSecondary, btnSize: 36, iconSize: 16, onTap: () => { this.pendingDeleteOfflineId = item.id; this.pendingDeleteOfflineTitle = UrlHelper.displayTitle(item.title, item.url, item.url); } })
    }.width('100%').padding({ left: 16, right: 10, top: 12, bottom: 12 }).alignItems(VerticalAlign.Center)
      .onClick(() => { this.onDismiss(); this.onOpenOfflinePage(item); })
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      Stack({ alignContent: Alignment.Top }) {
        if (this.panelType === ActivePanelType.BOOKMARKS) {
          Column() {
            List({ scroller: this.bookmarksScroller }) {
              ListItemGroup() {
                ListItem() {
                  Column() {
                    SearchFilterBar({ palette: this.palette, value: this.searchQuery, placeholder: this.t('搜索书签、网址或文件夹', 'Search bookmarks, URLs, or folders'), maxWidth: this.layout.settingsMaxWidth, onChange: (v: string) => { this.searchQuery = v; } })

                    if (this.bookmarkBreadcrumbs.length > 0) {
                      Scroll() {
                        Row({ space: 4 }) {
                          ForEach(this.bookmarkBreadcrumbs, (crumb: BookmarkBreadcrumb, idx: number) => {
                            Row({ space: 4 }) {
                              if (idx > 0) {
                                SymbolGlyph($r('sys.symbol.chevron_right')).fontSize(12).fontColor([this.palette.textSecondary])
                              }
                              Text(crumb.label)
                                .fontSize(12.5)
                                .fontWeight(crumb.isCurrent ? FontWeight.Medium : FontWeight.Normal)
                                .fontColor(crumb.isCurrent ? this.palette.accent : this.palette.textPrimary)
                                .padding({ left: 10, right: 10, top: 5, bottom: 5 })
                                .borderRadius(14)
                                .backgroundColor(crumb.isCurrent ? this.palette.accentSoftBg : this.palette.chipBg)
                                .animation(fastMotion(MOTION_MICRO))
                                .onClick(() => {
                                  if (!crumb.isCurrent) {
                                    fireHaptic(HAPTIC_TICK);
                                    this.currentFolderPath = crumb.path;
                                  }
                                })
                            }.alignItems(VerticalAlign.Center)
                          }, (c: BookmarkBreadcrumb) => `${c.path}_${c.isCurrent}`)
                        }.padding({ left: 16, right: 16, bottom: 8 }).alignItems(VerticalAlign.Center)
                      }
                      .scrollable(ScrollDirection.Horizontal).scrollBar(BarState.Off).edgeEffect(EdgeEffect.Spring)
                      .align(Alignment.Start).width('100%')
                    }

                    Row({ space: 8 }) {
                      Text(this.bookmarkSummaryText())
                        .fontSize(12).fontColor(this.palette.textSecondary).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
                      Button(this.bookmarkPortingMode === 'import' ? this.t('导入中...', 'Importing...') : this.t('导入', 'Import'), { type: ButtonType.Capsule, stateEffect: true })
                        .height(30).fontSize(12.5).fontWeight(FontWeight.Medium).fontColor(this.palette.accent).backgroundColor(this.palette.accentSoftBg)
                        .padding({ left: 13, right: 13 }).enabled(this.bookmarkPortingMode.length === 0)
                        .onClick(() => this.onImportBookmarks())
                      if (this.bookmarks.length > 0) {
                        Button(this.bookmarkPortingMode === 'export' ? this.t('导出中...', 'Exporting...') : this.t('导出', 'Export'), { type: ButtonType.Capsule, stateEffect: true })
                          .height(30).fontSize(12.5).fontWeight(FontWeight.Medium).fontColor(this.palette.textPrimary).backgroundColor(this.palette.chipBg)
                          .padding({ left: 13, right: 13 }).enabled(this.bookmarkPortingMode.length === 0)
                          .onClick(() => this.onExportBookmarks())
                      }
                    }.width('100%').padding({ left: 16, right: 16, bottom: 8 }).alignItems(VerticalAlign.Center)

                    Column() {
                      Row({ space: 8 }) {
                        Row({ space: 8 }) {
                          if (this.webDavSyncing) {
                            LoadingProgress().width(15).height(15).color(this.palette.accent)
                          } else {
                            SymbolGlyph(this.webDavConfig.enabled && this.webDavConfig.lastError.length > 0
                              ? $r('sys.symbol.exclamationmark_circle_fill')
                              : $r('sys.symbol.icloud_badge_arrow_2_circlepath'))
                              .fontSize(16)
                              .fontColor([this.webDavConfig.enabled && this.webDavConfig.lastError.length > 0
                                ? this.palette.danger
                                : (this.webDavConfig.enabled ? this.palette.accent : this.palette.textSecondary)])
                          }
                          Text(this.webDavStripTitle())
                            .fontSize(12.5)
                            .fontWeight(FontWeight.Medium)
                            .fontColor(this.webDavConfig.enabled && this.webDavConfig.lastError.length > 0
                              ? this.palette.danger : this.palette.textPrimary)
                            .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
                        }.layoutWeight(1).alignItems(VerticalAlign.Center).onClick(() => { fireHaptic(HAPTIC_TICK); this.onOpenWebDavSync(); })

                        Button(
                          this.webDavSyncing
                            ? this.t('同步中', 'Syncing')
                            : (this.webDavConfig.enabled
                              ? (this.webDavConfig.lastError.length > 0 ? this.t('重试', 'Retry') : this.t('同步', 'Sync'))
                              : this.t('配置', 'Set Up')),
                          { type: ButtonType.Capsule, stateEffect: true }
                        )
                          .height(26).fontSize(11.5).fontWeight(FontWeight.Medium)
                          .fontColor(this.webDavConfig.enabled && this.webDavConfig.lastError.length > 0 ? this.palette.danger : this.palette.accent)
                          .backgroundColor(this.webDavConfig.enabled && this.webDavConfig.lastError.length > 0 ? this.palette.dangerSoftBg : this.palette.accentSoftBg)
                          .padding({ left: 11, right: 11 })
                          .enabled(!this.webDavSyncing)
                          .onClick(() => {
                            fireHaptic(HAPTIC_TICK);
                            if (this.webDavConfig.enabled) { this.onTriggerWebDavSync(); } else { this.onOpenWebDavSync(); }
                          })
                      }
                      .width('100%').padding({ left: 12, right: 10, top: 7, bottom: 7 }).borderRadius(RADIUS_SUBCARD)
                      .backgroundColor(this.palette.cardBg).border({ width: 0.5, color: this.palette.cardBorder })
                      .alignItems(VerticalAlign.Center)
                    }.width('100%').padding({ left: 16, right: 16, bottom: 8 })
                  }.width('100%').padding({ top: 56 })
                }
              }

              if (this.filteredCount === 0) {
                ListItemGroup() {
                  ListItem() {
                    Column() {
                      EmptyStateView({
                        palette: this.palette,
                        icon: this.isSearching() ? $r('app.media.ic_search') : (this.currentFolderPath.length > 0 ? $r('app.media.ic_folder') : $r('app.media.ic_bookmarks')),
                        title: this.isSearching()
                          ? this.t('未找到匹配项', 'No matching results')
                          : (this.currentFolderPath.length > 0 ? this.t('该文件夹暂无书签', 'No bookmarks in this folder') : this.t('暂无书签', 'No bookmarks yet')),
                        subtitle: this.isSearching()
                          ? this.t('换个关键词试试', 'Try a different keyword')
                          : (this.currentFolderPath.length > 0
                            ? this.t('点击上方路径或返回键回到上一级文件夹', 'Tap the breadcrumb above or go back to return to the parent folder')
                            : this.t('浏览网页时点击收藏，或点击上方「导入」迁入通用 HTML 书签', 'Bookmark pages while browsing, or tap "Import" above to import HTML bookmarks'))
                      })
                    }.width('100%').height('62%').constraintSize({ minHeight: 260 }).justifyContent(FlexAlign.Center)
                  }
                }
              } else {
                ListItemGroup() {
                  LazyForEach(this.bookmarkEntriesDS, (entry: BookmarkListEntry) => {
                    ListItem() {
                      if (entry.kind === 'folder' && entry.folder !== undefined) {
                        this.BookmarkFolderRow(entry.folder)
                      } else if (entry.bookmark !== undefined) {
                        this.BookmarkRow(entry.bookmark, this.isSearching())
                      }
                    }
                  }, (e: BookmarkListEntry) => e.key)
                }.divider({ strokeWidth: 0.5, color: this.palette.divider, startMargin: 62, endMargin: 16 })
              }
            }
            .cachedCount(6).width('100%').height('100%').constraintSize({ maxWidth: this.layout.settingsMaxWidth })
            .padding({ left: this.windowSafeInsets.safeLeft, right: this.windowSafeInsets.safeRight }).contentEndOffset(20)
            .edgeEffect(EdgeEffect.Spring)
            .expandSafeArea([SafeAreaType.SYSTEM], this.windowSafeInsets.isPortraitThreeButton ? [SafeAreaEdge.TOP] : [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
            .onDidScroll(() => this.updateScrolled(this.bookmarksScroller))
          }.width('100%').height('100%').alignItems(HorizontalAlign.Center)
        } else if (this.panelType === ActivePanelType.OFFLINE) {
          Column() {
            List({ scroller: this.offlineScroller }) {
              ListItemGroup() {
                ListItem() {
                  Column() {
                    SearchFilterBar({ palette: this.palette, value: this.searchQuery, placeholder: this.t('搜索离线网页...', 'Search offline pages...'), maxWidth: this.layout.settingsMaxWidth, onChange: (v: string) => { this.searchQuery = v; } })
                  }.width('100%').padding({ top: 56 })
                }
              }

              if (this.filteredCount === 0) {
                ListItemGroup() {
                  ListItem() {
                    Column() {
                      EmptyStateView({
                        palette: this.palette,
                        icon: this.isSearching() ? $r('app.media.ic_search') : $r('app.media.ic_download'),
                        title: this.isSearching() ? this.t('未找到匹配项', 'No matching results') : this.t('暂无离线网页', 'No offline pages'),
                        subtitle: this.isSearching() ? this.t('换个关键词试试', 'Try a different keyword') : this.t('可在菜单中保存当前网页以便离线阅读', 'Save webpages from the menu to read them offline')
                      })
                    }.width('100%').height('65%').constraintSize({ minHeight: 260 }).justifyContent(FlexAlign.Center)
                  }
                }
              } else {
                ListItemGroup() {
                  LazyForEach(this.offlineDS, (item: OfflinePageItem) => {
                    ListItem() {
                      this.OfflineRow(item)
                    }
                  }, (i: OfflinePageItem) => i.id)
                }.divider({ strokeWidth: 0.5, color: this.palette.divider, startMargin: 62, endMargin: 16 })
              }
            }
            .cachedCount(6).width('100%').height('100%').constraintSize({ maxWidth: this.layout.settingsMaxWidth })
            .padding({ left: this.windowSafeInsets.safeLeft, right: this.windowSafeInsets.safeRight }).contentEndOffset(20)
            .edgeEffect(EdgeEffect.Spring)
            .expandSafeArea([SafeAreaType.SYSTEM], this.windowSafeInsets.isPortraitThreeButton ? [SafeAreaEdge.TOP] : [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
            .onDidScroll(() => this.updateScrolled(this.offlineScroller))
          }.width('100%').height('100%').alignItems(HorizontalAlign.Center)
        } else if (this.panelType === ActivePanelType.HISTORY) {
          Column() {
            List({ scroller: this.historyScroller }) {
              ListItemGroup() {
                ListItem() {
                  Column() {
                    SearchFilterBar({ palette: this.palette, value: this.searchQuery, placeholder: this.t('搜索历史记录（标题或网址）...', 'Search history by title or URL...'), maxWidth: this.layout.settingsMaxWidth, onChange: (v: string) => { this.searchQuery = v; } })
                  }.width('100%').padding({ top: 56 })
                }
              }

              if (this.historyGroups.length === 0) {
                ListItemGroup() {
                  ListItem() {
                    Column() {
                      EmptyStateView({
                        palette: this.palette,
                        icon: this.isSearching() ? $r('app.media.ic_search') : $r('app.media.ic_history'),
                        title: this.isSearching() ? this.t('未找到匹配项', 'No matching results') : this.t('暂无浏览历史', 'No browsing history'),
                        subtitle: this.isSearching() ? this.t('换个关键词试试', 'Try a different keyword') : this.t('浏览过的网页会按日期自动记录在这里', 'Pages you visit will appear here grouped by date')
                      })
                    }.width('100%').height('65%').constraintSize({ minHeight: 260 }).justifyContent(FlexAlign.Center)
                  }
                }
              } else {
                ForEach(this.historyGroups, (group: HistoryDateGroup) => {
                  ListItemGroup({ header: this.HistoryGroupHeader(group.key, group.label) }) {
                    LazyForEach(group.ds, (item: HistoryItem) => {
                      ListItem() {
                        this.HistoryRow(item, group.key === 'today' || group.key === 'yesterday')
                      }
                    }, (i: HistoryItem) => `${i.id}_${i.visitedAt}`)
                  }.divider({ strokeWidth: 0.5, color: this.palette.divider, startMargin: 62, endMargin: 16 })
                }, (g: HistoryDateGroup) => `${g.key}_${this.isZh ? 1 : 0}`)
              }
            }
            .cachedCount(6).width('100%').height('100%').constraintSize({ maxWidth: this.layout.settingsMaxWidth })
            .padding({ left: this.windowSafeInsets.safeLeft, right: this.windowSafeInsets.safeRight }).contentEndOffset(20)
            .edgeEffect(EdgeEffect.Spring)
            .expandSafeArea([SafeAreaType.SYSTEM], this.windowSafeInsets.isPortraitThreeButton ? [SafeAreaEdge.TOP] : [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
            .onDidScroll(() => this.updateScrolled(this.historyScroller))
          }.width('100%').height('100%').alignItems(HorizontalAlign.Center)
        } else if (this.panelType === ActivePanelType.SETTINGS) {
          SettingsPanel({
            palette: this.palette, settings: this.settings,
            layout: this.layout,
            adBlockRuleCount: this.adBlockRuleCount,
            sitePermissionOverrideCount: this.sitePermissionOverrideCount,
            webDavConfig: this.webDavConfig,
            webDavSyncing: this.webDavSyncing,
            topInset: 56,
            onUpdateSettings: (next: BrowserSettings) => this.onUpdateSettings(next),
            onOpenAdBlockRules: () => { this.onOpenAdBlockRules(); },
            onOpenSiteSettings: () => { this.onOpenSiteSettings(); },
            onOpenWebDavSync: () => { this.onOpenWebDavSync(); },
            onOpenPrivacyPolicy: () => { this.onOpenPrivacyPolicy(); },
            onCopyUserAgent: (ua: string) => this.onCopyUserAgent(ua),
            onRequestClearCache: () => { this.confirmAction = 'clear_cache'; },
            onScrolledChange: (s: boolean) => { if (s !== this.isScrolled) { this.isScrolled = s; } }
          })
        }

        OverlayHeader({
          palette: this.palette, title: this.title(), rightLabel: this.panelType === ActivePanelType.HISTORY && this.history.length > 0 ? this.t('清空', 'Clear') : '',
          rightDanger: true, maxWidth: this.layout.settingsMaxWidth,
          translucent: true, scrolled: this.isScrolled,
          onClose: () => this.handleHeaderBack(), onRightTap: () => { this.confirmAction = 'clear_history'; }
        })
      }.width('100%').height('100%').expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])

      if (this.editingBookmarkId.length > 0) {
        TwoFieldDialog({
          palette: this.palette, title: this.t('编辑书签', 'Edit Bookmark'), firstPlaceholder: this.t('书签名称', 'Bookmark title'), secondPlaceholder: this.t('网址', 'URL'),
          confirmLabel: this.t('保存', 'Save'), initialFirst: this.editTitleDraft, initialSecond: this.editUrlDraft,
          onCancel: () => { this.editingBookmarkId = ''; },
          onSubmit: (first: string, second: string) => {
            const u = second.trim(); if (u.length === 0) { return; }
            const id = this.editingBookmarkId; const t = first.trim(); this.editingBookmarkId = '';
            this.onEditBookmark(id, t.length > 0 ? t : u, u);
          }
        })
      }
      if (this.confirmAction === 'clear_history') {
        ActionChoiceDialog({
          palette: this.palette, title: this.t('清除浏览历史', 'Clear Browsing History'), message: this.t('请选择要清除的历史记录时间范围，清除后不可恢复：', 'Choose a time range to clear. This cannot be undone:'),
          options: [
            { label: this.t('清除最近 1 小时', 'Last hour'), onTap: () => { this.confirmAction = ''; this.onClearHistory('hour'); } },
            { label: this.t('清除今天的记录', 'Today'), onTap: () => { this.confirmAction = ''; this.onClearHistory('today'); } },
            { label: this.t('清除全部历史记录', 'All time'), danger: true, onTap: () => { this.confirmAction = ''; this.onClearHistory('all'); } }
          ],
          onCancel: () => { this.confirmAction = ''; }
        })
      }
      if (this.confirmAction === 'clear_cache') {
        ConfirmDialog({
          palette: this.palette, title: this.t('清除缓存与 Cookie？', 'Clear Cache & Cookies?'), message: this.t('将清除所有网页磁盘缓存与网站 Cookie，已登录网站需要重新登录。', 'This clears cached files and site cookies. You will be signed out of websites.'),
          confirmLabel: this.t('确认清除', 'Clear'), danger: true,
          onCancel: () => { this.confirmAction = ''; }, onConfirm: () => { this.confirmAction = ''; this.onClearCacheAndCookies(); }
        })
      }
      if (this.pendingDeleteOfflineId.length > 0) {
        ConfirmDialog({
          palette: this.palette, title: this.t('删除离线网页？', 'Delete Offline Page?'), message: this.t(`将永久删除本地离线归档「${this.pendingDeleteOfflineTitle}」，删除后不可恢复。`, `Permanently delete the offline archive "${this.pendingDeleteOfflineTitle}"? This cannot be undone.`),
          confirmLabel: this.t('确认删除', 'Delete'), danger: true,
          onCancel: () => this.clearPendingOfflineDelete(),
          onConfirm: () => { const id = this.pendingDeleteOfflineId; this.clearPendingOfflineDelete(); this.onDeleteOfflinePage(id); }
        })
      }
    }.width('100%').height('100%').backgroundColor(this.palette.pageBg)
      .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM]).transition(fullPageTransition())
  }
}
