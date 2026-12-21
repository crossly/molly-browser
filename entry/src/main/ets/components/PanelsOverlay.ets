import { BookmarkItem, BrowserSettings, createDefaultSettings, HistoryItem, OfflinePageItem } from '../model/BrowserTypes';
import { createDefaultLayoutMetrics, createDefaultWindowSafeInsets, LayoutMetrics, WindowSafeInsets } from '../model/LayoutMetrics';
import { BrowserPalette, fastMotion, fireHaptic, formatShortDateTime, fullPageTransition, getTodayStartMs, HAPTIC_TICK, MOTION_MICRO, RADIUS_ICON_BOX } from '../theme/BrowserTheme';
import { UrlHelper } from '../engine/UrlHelper';
import { SettingsPanel } from './SettingsPanel';
import { GripDetectionSource, GripHand } from '../services/GripAwarenessService';
import { BookmarkFolderSummary, BookmarkPortabilityService } from '../services/BookmarkPortabilityService';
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
struct BookmarkFolderRow {
  @Consume('panelPalette') palette: BrowserPalette;
  @Prop folder: BookmarkFolderSummary;
  onOpenFolder: (path: string) => void = () => {};

  private subtitleText(): string {
    if (this.folder.subfolderCount > 0) {
      return `${this.folder.subfolderCount} 个子文件夹 · ${this.folder.bookmarkCount} 条书签`;
    }
    return `${this.folder.bookmarkCount} 条书签`;
  }

  build() {
    Row({ space: 10 }) {
      Stack({ alignContent: Alignment.Center }) {
        SymbolGlyph($r('sys.symbol.folder')).fontSize(19).fontColor([this.palette.accent])
      }.width(36).height(36).borderRadius(RADIUS_ICON_BOX).backgroundColor(this.palette.accentSoftBg)

      Column({ space: 2 }) {
        Text(this.folder.name)
          .fontSize(15).fontWeight(FontWeight.Medium).fontColor(this.palette.textPrimary)
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(this.subtitleText())
          .fontSize(12).fontColor(this.palette.textSecondary)
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
      }.alignItems(HorizontalAlign.Start).layoutWeight(1)

      SymbolGlyph($r('sys.symbol.chevron_right')).fontSize(15).fontColor([this.palette.textSecondary])
    }
    .width('100%').padding({ left: 16, right: 14, top: 12, bottom: 12 }).alignItems(VerticalAlign.Center)
    .onClick(() => {
      fireHaptic(HAPTIC_TICK);
      this.onOpenFolder(this.folder.path);
    })
  }
}

@Component
struct BookmarkRow {
  @Consume('panelPalette') palette: BrowserPalette;
  @Prop item: BookmarkItem;
  @Prop showFolderPath: boolean = false;
  onOpen: (url: string) => void = () => {};
  onEdit: (item: BookmarkItem) => void = () => {};
  onDelete: (id: string) => void = () => {};

  private subtitleText(): string {
    if (this.showFolderPath && this.item.folder && this.item.folder.length > 0) {
      const prettyFolder = BookmarkPortabilityService.formatFolderBreadcrumb(this.item.folder);
      const host = UrlHelper.formatDisplayHost(this.item.url) || this.item.url;
      return prettyFolder.length > 0 ? `${prettyFolder} · ${host}` : host;
    }
    return this.item.url;
  }

  build() {
    Row({ space: 10 }) {
      SiteFavicon({ palette: this.palette, url: this.item.url, title: this.item.title, boxSize: 36, iconSize: 22, radius: RADIUS_ICON_BOX, solidMonogramBg: true })
      Column({ space: 2 }) {
        Text(UrlHelper.displayTitle(this.item.title, this.item.url, this.item.url)).fontSize(15).fontWeight(FontWeight.Medium).fontColor(this.palette.textPrimary).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(this.subtitleText()).fontSize(12).fontColor(this.palette.textSecondary).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
      }.alignItems(HorizontalAlign.Start).layoutWeight(1)
      Button('编辑').height(32).fontSize(12).fontWeight(FontWeight.Medium).fontColor(this.palette.accent).backgroundColor(this.palette.accentSoftBg).borderRadius(16).padding({ left: 12, right: 12 }).onClick(() => this.onEdit(this.item))
      CircleIconBtn({ symbol: $r('sys.symbol.trash'), iconColor: this.palette.textSecondary, btnSize: 36, iconSize: 16, onTap: () => this.onDelete(this.item.id) })
    }.width('100%').padding({ left: 16, right: 10, top: 12, bottom: 12 }).alignItems(VerticalAlign.Center).onClick(() => this.onOpen(this.item.url))
  }
}

@Component
struct HistoryRow {
  @Consume('panelPalette') palette: BrowserPalette; @Prop item: HistoryItem; @Prop timeOnly: boolean = false;
  onOpen: (url: string) => void = () => {}; onOpenNewTab: (url: string) => void = () => {};
  onCopy: (url: string) => void = () => {}; onDelete: (id: string) => void = () => {};
  build() {
    Row({ space: 10 }) {
      SiteFavicon({ palette: this.palette, url: this.item.url, title: this.item.title, boxSize: 36, iconSize: 22, radius: RADIUS_ICON_BOX, solidMonogramBg: true })
      Column({ space: 2 }) {
        Text(UrlHelper.displayTitle(this.item.title, this.item.url, this.item.url)).fontSize(15).fontWeight(FontWeight.Medium).fontColor(this.palette.textPrimary).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(`${formatShortDateTime(this.item.visitedAt, this.timeOnly)} · ${UrlHelper.formatDisplayHost(this.item.url) || this.item.url}`).fontSize(11.5).fontColor(this.palette.textSecondary).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
      }.alignItems(HorizontalAlign.Start).layoutWeight(1)
      CircleIconBtn({ symbol: $r('sys.symbol.plus'), iconColor: this.palette.accent, btnBg: this.palette.accentSoftBg, btnSize: 34, iconSize: 16, onTap: () => this.onOpenNewTab(this.item.url) })
      CircleIconBtn({ symbol: $r('sys.symbol.rectangle_on_rectangle'), iconColor: this.palette.textSecondary, btnSize: 34, iconSize: 15, onTap: () => this.onCopy(this.item.url) })
      CircleIconBtn({ symbol: $r('sys.symbol.trash'), iconColor: this.palette.textSecondary, btnSize: 36, iconSize: 16, onTap: () => this.onDelete(this.item.id) })
    }.width('100%').padding({ left: 16, right: 8, top: 11, bottom: 11 }).alignItems(VerticalAlign.Center).onClick(() => this.onOpen(this.item.url))
  }
}

@Component
struct OfflineRow {
  @Consume('panelPalette') palette: BrowserPalette; @Prop item: OfflinePageItem;
  onOpen: (item: OfflinePageItem) => void = () => {}; onDelete: (item: OfflinePageItem) => void = () => {};
  build() {
    Row({ space: 10 }) {
      SiteFavicon({ palette: this.palette, url: this.item.url, title: this.item.title, boxSize: 36, iconSize: 22, radius: RADIUS_ICON_BOX, solidMonogramBg: true })
      Column({ space: 2 }) {
        Text(UrlHelper.displayTitle(this.item.title, this.item.url, this.item.url)).fontSize(15).fontWeight(FontWeight.Medium).fontColor(this.palette.textPrimary).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(`离线归档 · ${UrlHelper.formatDisplayHost(this.item.url) || this.item.url}`).fontSize(12).fontColor(this.palette.textSecondary).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
      }.alignItems(HorizontalAlign.Start).layoutWeight(1)
      CircleIconBtn({ symbol: $r('sys.symbol.trash'), iconColor: this.palette.textSecondary, btnSize: 36, iconSize: 16, onTap: () => this.onDelete(this.item) })
    }.width('100%').padding({ left: 16, right: 10, top: 12, bottom: 12 }).alignItems(VerticalAlign.Center).onClick(() => this.onOpen(this.item))
  }
}

@Component
export struct PanelsOverlay {
  @StorageProp('windowSafeInsets') windowSafeInsets: WindowSafeInsets = createDefaultWindowSafeInsets();
  @Prop @Watch('syncPalette') palette: BrowserPalette; @Prop @Watch('onPanelTypeChange') panelType: ActivePanelType = ActivePanelType.NONE;
  @Link @Watch('rebuildLists') bookmarks: BookmarkItem[];
  @Link @Watch('rebuildLists') history: HistoryItem[];
  @Link @Watch('rebuildLists') offlinePages: OfflinePageItem[];
  @Prop settings: BrowserSettings = createDefaultSettings(); @Prop detectedHand: GripHand = 'right';
  @Prop gripSource: GripDetectionSource = 'default'; @Prop layout: LayoutMetrics = createDefaultLayoutMetrics();
  @Prop bookmarkPortingMode: '' | 'import' | 'export' = '';
  @Prop adBlockRuleCount: number = 0;
  @Prop sitePermissionOverrideCount: number = 0;

  @Provide('panelPalette') panelPalette: BrowserPalette = this.palette;

  @State @Watch('onSearchQueryChange') searchQuery: string = ''; @State filteredCount: number = 0;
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

  onDismiss: () => void = () => {}; onRegisterBack: (handler: (() => boolean) | undefined) => void = () => {};
  onOpenUrl: (url: string) => void = () => {}; onOpenUrlInNewTab: (url: string) => void = () => {};
  onCopyUrl: (url: string) => void = () => {}; onEditBookmark: (id: string, title: string, url: string) => void = () => {};
  onDeleteBookmark: (id: string) => void = () => {}; onImportBookmarks: () => void = () => {}; onExportBookmarks: () => void = () => {};
  onDeleteHistoryItem: (id: string) => void = () => {};
  onClearHistory: (range: HistoryClearRange) => void = () => {}; onOpenOfflinePage: (item: OfflinePageItem) => void = () => {};
  onDeleteOfflinePage: (id: string) => void = () => {}; onClearCacheAndCookies: () => void = () => {};
  onCopyUserAgent: (ua: string) => void = () => {}; onOpenPerformanceCenter: () => void = () => {};
  onOpenAdBlockRules: () => void = () => {};
  onOpenSiteSettings: () => void = () => {};
  onOpenPrivacyPolicy: () => void = () => {}; onUpdateSettings: (next: BrowserSettings) => void = () => {};

  aboutToAppear(): void { this.syncPalette(); this.rebuildLists(); this.onRegisterBack(() => this.handleInternalBack()); }
  aboutToDisappear(): void { this.onRegisterBack(undefined); }
  private syncPalette(): void { this.panelPalette = this.palette; }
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
    this.rebuildLists();
  }
  private onFolderPathChange(): void {
    this.rebuildLists();
    this.isScrolled = false;
    try { this.bookmarksScroller.scrollTo({ xOffset: 0, yOffset: 0 }); } catch (_e) {}
  }
  private onPanelTypeChange(): void {
    this.isScrolled = false;
    const hadState = this.searchQuery.length > 0 || this.currentFolderPath.length > 0;
    this.searchQuery = '';
    this.currentFolderPath = '';
    if (!hadState) { this.rebuildLists(); }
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
  private title(): string {
    if (this.panelType === ActivePanelType.BOOKMARKS) {
      if (!this.isSearching() && this.currentFolderPath.length > 0) {
        const segs = BookmarkPortabilityService.folderSegments(this.currentFolderPath);
        if (segs.length > 0) { return segs[segs.length - 1]; }
      }
      return '书签';
    }
    return this.panelType === ActivePanelType.HISTORY ? '历史记录' : (this.panelType === ActivePanelType.OFFLINE ? '离线网页' : 'Molly 设置');
  }
  private isSearching(): boolean { return this.searchQuery.trim().length > 0; }
  private filterItems<T>(items: T[], getTitle: (item: T) => string, getUrl: (item: T) => string): T[] {
    const q = this.searchQuery.trim().toLowerCase(); if (q.length === 0) { return items; }
    const out: T[] = [];
    for (let i = 0; i < items.length; i++) {
      const it = items[i]; const u = getUrl(it);
      if (UrlHelper.displayTitle(getTitle(it), u).toLowerCase().indexOf(q) >= 0 || u.toLowerCase().indexOf(q) >= 0) { out.push(it); }
    }
    return out;
  }

  private bookmarkSummaryText(): string {
    if (this.isSearching()) {
      return `匹配 ${this.filteredCount} / ${this.bookmarks.length} 条`;
    }
    if (this.currentFolderPath.length > 0) {
      if (this.currentFolderChildCount > 0 && this.currentFolderDirectCount > 0) {
        return `${this.currentFolderChildCount} 个子文件夹 · ${this.currentFolderDirectCount} 条书签`;
      }
      if (this.currentFolderChildCount > 0) {
        return `${this.currentFolderChildCount} 个子文件夹`;
      }
      return `当前文件夹 ${this.currentFolderDirectCount} 条书签`;
    }
    if (this.currentFolderChildCount > 0) {
      return `${this.currentFolderChildCount} 个文件夹 · 共 ${this.bookmarks.length} 条书签`;
    }
    return `共 ${this.bookmarks.length} 条书签 · 支持通用 HTML`;
  }

  private rebuildLists(): void {
    if (this.panelType === ActivePanelType.BOOKMARKS) {
      const q = this.searchQuery.trim().toLowerCase();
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
        crumbs.push({ label: '全部书签', path: '', isCurrent: false });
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
      const list = this.filterItems(this.offlinePages, (i: OfflinePageItem) => i.title, (i: OfflinePageItem) => i.url);
      this.filteredCount = list.length; this.offlineDS.setData(list);
      if (this.filteredCount === 0 && this.isScrolled) { this.isScrolled = false; }
      return;
    }
    if (this.panelType === ActivePanelType.HISTORY) {
      const q = this.searchQuery.trim().toLowerCase();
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
      if (today.length > 0) { groups.push({ key: 'today', label: '今天', ds: this.todayDS }); }
      if (yesterday.length > 0) { groups.push({ key: 'yesterday', label: '昨天', ds: this.yesterdayDS }); }
      if (earlier.length > 0) { groups.push({ key: 'earlier', label: '更早', ds: this.earlierDS }); }
      this.historyGroups = groups; this.filteredCount = today.length + yesterday.length + earlier.length;
      if (this.filteredCount === 0 && this.isScrolled) { this.isScrolled = false; }
    }
  }

  private groupCount(key: string): number { return key === 'today' ? this.todayCount : (key === 'yesterday' ? this.yesterdayCount : this.earlierCount); }

  @Builder private HistoryGroupHeader(key: string, label: string) {
    Row() {
      Text(label).fontSize(12.5).fontWeight(FontWeight.Bold).fontColor(this.palette.accent).layoutWeight(1)
      Text(`${this.groupCount(key)} 条`).fontSize(11).fontColor(this.palette.textSecondary)
    }.width('100%').padding({ left: 16, right: 16, top: 10, bottom: 6 }).backgroundColor(this.palette.pageBg)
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
                    SearchFilterBar({ palette: this.palette, value: this.searchQuery, placeholder: '搜索书签、网址或文件夹', maxWidth: this.layout.settingsMaxWidth, onChange: (v: string) => { this.searchQuery = v; } })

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
                      Button(this.bookmarkPortingMode === 'import' ? '导入中...' : '导入', { type: ButtonType.Capsule, stateEffect: true })
                        .height(30).fontSize(12.5).fontWeight(FontWeight.Medium).fontColor(this.palette.accent).backgroundColor(this.palette.accentSoftBg)
                        .padding({ left: 13, right: 13 }).enabled(this.bookmarkPortingMode.length === 0)
                        .onClick(() => this.onImportBookmarks())
                      if (this.bookmarks.length > 0) {
                        Button(this.bookmarkPortingMode === 'export' ? '导出中...' : '导出', { type: ButtonType.Capsule, stateEffect: true })
                          .height(30).fontSize(12.5).fontWeight(FontWeight.Medium).fontColor(this.palette.textPrimary).backgroundColor(this.palette.chipBg)
                          .padding({ left: 13, right: 13 }).enabled(this.bookmarkPortingMode.length === 0)
                          .onClick(() => this.onExportBookmarks())
                      }
                    }.width('100%').padding({ left: 16, right: 16, bottom: 8 }).alignItems(VerticalAlign.Center)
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
                        title: this.isSearching() ? '未找到匹配项' : (this.currentFolderPath.length > 0 ? '该文件夹暂无书签' : '暂无书签'),
                        subtitle: this.isSearching() ? '换个关键词试试' : (this.currentFolderPath.length > 0 ? '点击上方路径或返回键回到上一级文件夹' : '浏览网页时点击收藏，或点击上方「导入」迁入通用 HTML 书签')
                      })
                    }.width('100%').height('62%').constraintSize({ minHeight: 260 }).justifyContent(FlexAlign.Center)
                  }
                }
              } else {
                ListItemGroup() {
                  LazyForEach(this.bookmarkEntriesDS, (entry: BookmarkListEntry) => {
                    ListItem() {
                      if (entry.kind === 'folder' && entry.folder !== undefined) {
                        BookmarkFolderRow({
                          folder: entry.folder,
                          onOpenFolder: (path: string) => { this.currentFolderPath = path; }
                        })
                      } else if (entry.bookmark !== undefined) {
                        BookmarkRow({
                          item: entry.bookmark,
                          showFolderPath: this.isSearching(),
                          onOpen: (u: string) => { this.onDismiss(); this.onOpenUrl(u); },
                          onEdit: (bm: BookmarkItem) => { this.editingBookmarkId = bm.id; this.editTitleDraft = bm.title; this.editUrlDraft = bm.url; },
                          onDelete: (id: string) => this.onDeleteBookmark(id)
                        })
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
                    SearchFilterBar({ palette: this.palette, value: this.searchQuery, placeholder: '搜索离线网页...', maxWidth: this.layout.settingsMaxWidth, onChange: (v: string) => { this.searchQuery = v; } })
                  }.width('100%').padding({ top: 56 })
                }
              }

              if (this.filteredCount === 0) {
                ListItemGroup() {
                  ListItem() {
                    Column() {
                      EmptyStateView({ palette: this.palette, icon: this.isSearching() ? $r('app.media.ic_search') : $r('app.media.ic_download'), title: this.isSearching() ? '未找到匹配项' : '暂无离线网页', subtitle: this.isSearching() ? '换个关键词试试' : '可在菜单中保存当前网页以便离线阅读' })
                    }.width('100%').height('65%').constraintSize({ minHeight: 260 }).justifyContent(FlexAlign.Center)
                  }
                }
              } else {
                ListItemGroup() {
                  LazyForEach(this.offlineDS, (item: OfflinePageItem) => {
                    ListItem() {
                      OfflineRow({
                        item: item, onOpen: (it: OfflinePageItem) => { this.onDismiss(); this.onOpenOfflinePage(it); },
                        onDelete: (it: OfflinePageItem) => { this.pendingDeleteOfflineId = it.id; this.pendingDeleteOfflineTitle = UrlHelper.displayTitle(it.title, it.url, it.url); }
                      })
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
                    SearchFilterBar({ palette: this.palette, value: this.searchQuery, placeholder: '搜索历史记录（标题或网址）...', maxWidth: this.layout.settingsMaxWidth, onChange: (v: string) => { this.searchQuery = v; } })
                  }.width('100%').padding({ top: 56 })
                }
              }

              if (this.historyGroups.length === 0) {
                ListItemGroup() {
                  ListItem() {
                    Column() {
                      EmptyStateView({ palette: this.palette, icon: this.isSearching() ? $r('app.media.ic_search') : $r('app.media.ic_history'), title: this.isSearching() ? '未找到匹配项' : '暂无浏览历史', subtitle: this.isSearching() ? '换个关键词试试' : '浏览过的网页会按日期自动记录在这里' })
                    }.width('100%').height('65%').constraintSize({ minHeight: 260 }).justifyContent(FlexAlign.Center)
                  }
                }
              } else {
                ForEach(this.historyGroups, (group: HistoryDateGroup) => {
                  ListItemGroup({ header: this.HistoryGroupHeader(group.key, group.label) }) {
                    LazyForEach(group.ds, (item: HistoryItem) => {
                      ListItem() {
                        HistoryRow({
                          item: item, timeOnly: group.key === 'today' || group.key === 'yesterday',
                          onOpen: (u: string) => { this.onDismiss(); this.onOpenUrl(u); },
                          onOpenNewTab: (u: string) => { this.onDismiss(); this.onOpenUrlInNewTab(u); },
                          onCopy: (u: string) => this.onCopyUrl(u), onDelete: (id: string) => this.onDeleteHistoryItem(id)
                        })
                      }
                    }, (i: HistoryItem) => `${i.id}_${i.visitedAt}`)
                  }.divider({ strokeWidth: 0.5, color: this.palette.divider, startMargin: 62, endMargin: 16 })
                }, (g: HistoryDateGroup) => g.key)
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
            detectedHand: this.detectedHand, gripSource: this.gripSource, layout: this.layout,
            adBlockRuleCount: this.adBlockRuleCount,
            sitePermissionOverrideCount: this.sitePermissionOverrideCount,
            topInset: 56,
            onUpdateSettings: (next: BrowserSettings) => this.onUpdateSettings(next),
            onOpenPerformanceCenter: () => { this.onDismiss(); this.onOpenPerformanceCenter(); },
            onOpenAdBlockRules: () => { this.onOpenAdBlockRules(); },
            onOpenSiteSettings: () => { this.onOpenSiteSettings(); },
            onOpenPrivacyPolicy: () => { this.onOpenPrivacyPolicy(); },
            onCopyUserAgent: (ua: string) => this.onCopyUserAgent(ua),
            onRequestClearCache: () => { this.confirmAction = 'clear_cache'; },
            onScrolledChange: (s: boolean) => { if (s !== this.isScrolled) { this.isScrolled = s; } }
          })
        }

        OverlayHeader({
          palette: this.palette, title: this.title(), rightLabel: this.panelType === ActivePanelType.HISTORY && this.history.length > 0 ? '清空' : '',
          rightDanger: true, maxWidth: this.layout.settingsMaxWidth,
          translucent: true, scrolled: this.isScrolled,
          onClose: () => this.handleHeaderBack(), onRightTap: () => { this.confirmAction = 'clear_history'; }
        })
      }.width('100%').height('100%').expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])

      if (this.editingBookmarkId.length > 0) {
        TwoFieldDialog({
          palette: this.palette, title: '编辑书签', firstPlaceholder: '书签名称', secondPlaceholder: '网址',
          confirmLabel: '保存', initialFirst: this.editTitleDraft, initialSecond: this.editUrlDraft,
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
          palette: this.palette, title: '清除浏览历史', message: '请选择要清除的历史记录时间范围，清除后不可恢复：',
          options: [
            { label: '清除最近 1 小时', onTap: () => { this.confirmAction = ''; this.onClearHistory('hour'); } },
            { label: '清除今天的记录', onTap: () => { this.confirmAction = ''; this.onClearHistory('today'); } },
            { label: '清除全部历史记录', danger: true, onTap: () => { this.confirmAction = ''; this.onClearHistory('all'); } }
          ],
          onCancel: () => { this.confirmAction = ''; }
        })
      }
      if (this.confirmAction === 'clear_cache') {
        ConfirmDialog({
          palette: this.palette, title: '清除缓存与 Cookie？', message: '将清除所有网页磁盘缓存与网站 Cookie，已登录网站需要重新登录。',
          confirmLabel: '确认清除', danger: true,
          onCancel: () => { this.confirmAction = ''; }, onConfirm: () => { this.confirmAction = ''; this.onClearCacheAndCookies(); }
        })
      }
      if (this.pendingDeleteOfflineId.length > 0) {
        ConfirmDialog({
          palette: this.palette, title: '删除离线网页？', message: `将永久删除本地离线归档「${this.pendingDeleteOfflineTitle}」，删除后不可恢复。`,
          confirmLabel: '确认删除', danger: true,
          onCancel: () => this.clearPendingOfflineDelete(),
          onConfirm: () => { const id = this.pendingDeleteOfflineId; this.clearPendingOfflineDelete(); this.onDeleteOfflinePage(id); }
        })
      }
    }.width('100%').height('100%').backgroundColor(this.palette.pageBg)
      .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM]).transition(fullPageTransition())
  }
}
