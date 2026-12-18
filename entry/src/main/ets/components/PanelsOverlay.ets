import { BookmarkItem, BrowserSettings, createDefaultSettings, HistoryItem, OfflinePageItem } from '../model/BrowserTypes';
import { createDefaultLayoutMetrics, LayoutMetrics } from '../model/LayoutMetrics';
import { BrowserPalette, formatShortDateTime, fullPageTransition, getTodayStartMs, resolveHostBadgeColor } from '../theme/BrowserTheme';
import { UrlHelper } from '../engine/UrlHelper';
import { SettingsPanel } from './SettingsPanel';
import { GripDetectionSource, GripHand } from '../services/GripAwarenessService';
import { CircleIconBtn, ConfirmDialog, EmptyStateView, ModalDialogShell, OverlayHeader, SearchFilterBar, TwoFieldDialog } from './OverlayPrimitives';

export enum ActivePanelType { NONE = 'none', BOOKMARKS = 'bookmarks', HISTORY = 'history', OFFLINE = 'offline', SETTINGS = 'settings' }
export type HistoryClearRange = 'hour' | 'today' | 'all';

interface HistoryDateGroup { key: string; label: string; items: HistoryItem[]; }

@Component
export struct PanelsOverlay {
  @Prop palette: BrowserPalette;
  @Prop panelType: ActivePanelType = ActivePanelType.NONE;
  @Prop bottomAvoidHeight: number = 16;
  @Prop bookmarks: BookmarkItem[] = [];
  @Prop history: HistoryItem[] = [];
  @Prop offlinePages: OfflinePageItem[] = [];
  @Prop settings: BrowserSettings = createDefaultSettings();
  @Prop detectedHand: GripHand = 'right';
  @Prop gripSource: GripDetectionSource = 'default';
  @Prop layout: LayoutMetrics = createDefaultLayoutMetrics();

  @State searchQuery: string = '';
  @State confirmAction: string = '';
  @State editingBookmarkId: string = '';
  @State editTitleDraft: string = '';
  @State editUrlDraft: string = '';
  @State pendingDeleteOfflineId: string = '';
  @State pendingDeleteOfflinePath: string = '';
  @State pendingDeleteOfflineTitle: string = '';

  onDismiss: () => void = () => {};
  onRegisterBack: (handler: (() => boolean) | undefined) => void = () => {};
  onOpenUrl: (url: string) => void = () => {};
  onOpenUrlInNewTab: (url: string) => void = () => {};
  onCopyUrl: (url: string) => void = () => {};
  onEditBookmark: (id: string, title: string, url: string) => void = () => {};
  onDeleteBookmark: (id: string) => void = () => {};
  onDeleteHistoryItem: (id: string) => void = () => {};
  onClearHistory: (range: HistoryClearRange) => void = () => {};
  onOpenOfflinePage: (item: OfflinePageItem) => void = () => {};
  onDeleteOfflinePage: (id: string) => void = () => {};
  onClearCacheAndCookies: () => void = () => {};
  onCopyUserAgent: (ua: string) => void = () => {};
  onOpenPerformanceCenter: () => void = () => {};
  onOpenPrivacyPolicy: () => void = () => {};
  onUpdateSettings: (next: BrowserSettings) => void = () => {};

  aboutToAppear(): void { this.onRegisterBack(() => this.handleInternalBack()); }
  aboutToDisappear(): void { this.onRegisterBack(undefined); }

  private clearPendingOfflineDelete(): void {
    this.pendingDeleteOfflineId = '';
    this.pendingDeleteOfflinePath = '';
    this.pendingDeleteOfflineTitle = '';
  }

  private handleInternalBack(): boolean {
    if (this.editingBookmarkId.length > 0) { this.editingBookmarkId = ''; return true; }
    if (this.confirmAction.length > 0) { this.confirmAction = ''; return true; }
    if (this.pendingDeleteOfflinePath.length > 0 || this.pendingDeleteOfflineId.length > 0) { this.clearPendingOfflineDelete(); return true; }
    if (this.searchQuery.length > 0) { this.searchQuery = ''; return true; }
    return false;
  }

  private title(): string {
    if (this.panelType === ActivePanelType.BOOKMARKS) { return '书签'; }
    if (this.panelType === ActivePanelType.HISTORY) { return '历史记录'; }
    if (this.panelType === ActivePanelType.OFFLINE) { return '离线网页'; }
    return 'Molly 设置';
  }

  private isSearching(): boolean { return this.searchQuery.trim().length > 0; }

  private filterItems<T>(items: T[], getTitle: (item: T) => string, getUrl: (item: T) => string): T[] {
    const q = this.searchQuery.trim().toLowerCase();
    if (q.length === 0) { return items; }
    return items.filter((item: T): boolean => {
      const url = getUrl(item);
      return UrlHelper.displayTitle(getTitle(item), url).toLowerCase().includes(q) || url.toLowerCase().includes(q);
    });
  }

  private groupedHistory(): HistoryDateGroup[] {
    const list = this.filterItems(this.history, (i: HistoryItem) => i.title, (i: HistoryItem) => i.url);
    if (list.length === 0) { return []; }
    const todayStart = getTodayStartMs();
    const yesterdayStart = todayStart - 86400000;
    const today: HistoryItem[] = [];
    const yesterday: HistoryItem[] = [];
    const earlier: HistoryItem[] = [];
    for (let i = 0; i < list.length; i++) {
      const it = list[i];
      if (it.visitedAt >= todayStart) { today.push(it); }
      else if (it.visitedAt >= yesterdayStart) { yesterday.push(it); }
      else { earlier.push(it); }
    }
    const groups: HistoryDateGroup[] = [];
    if (today.length > 0) { groups.push({ key: 'today', label: '今天', items: today }); }
    if (yesterday.length > 0) { groups.push({ key: 'yesterday', label: '昨天', items: yesterday }); }
    if (earlier.length > 0) { groups.push({ key: 'earlier', label: '更早', items: earlier }); }
    return groups;
  }

  @Builder
  private HistoryGroupHeader(label: string, count: number) {
    Row() {
      Text(label).fontSize(12.5).fontWeight(FontWeight.Bold).fontColor(this.palette.accent).layoutWeight(1)
      Text(`${count} 条`).fontSize(11).fontColor(this.palette.textSecondary)
    }.width('100%').padding({ left: 16, right: 16, top: 10, bottom: 6 }).backgroundColor(this.palette.pageBg)
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      Column() {
        OverlayHeader({
          palette: this.palette, title: this.title(),
          rightLabel: this.panelType === ActivePanelType.HISTORY && this.history.length > 0 ? '清空' : '',
          rightDanger: true, maxWidth: this.layout.settingsMaxWidth,
          onClose: () => this.onDismiss(), onRightTap: () => { this.confirmAction = 'clear_history'; }
        })

        if (this.panelType === ActivePanelType.BOOKMARKS) {
          Column() {
            SearchFilterBar({ palette: this.palette, value: this.searchQuery, placeholder: '搜索书签...', maxWidth: this.layout.settingsMaxWidth, onChange: (v: string) => { this.searchQuery = v; } })
            if (this.filterItems(this.bookmarks, (i: BookmarkItem) => i.title, (i: BookmarkItem) => i.url).length === 0) {
              EmptyStateView({
                palette: this.palette, icon: this.isSearching() ? $r('app.media.ic_search') : $r('app.media.ic_bookmarks'),
                title: this.isSearching() ? '未找到匹配项' : '暂无书签',
                subtitle: this.isSearching() ? '换个关键词试试' : '浏览网页时点击菜单中的收藏即可添加到此处'
              })
            } else {
              List() {
                ForEach(this.filterItems(this.bookmarks, (i: BookmarkItem) => i.title, (i: BookmarkItem) => i.url), (item: BookmarkItem) => {
                  ListItem() {
                    Row({ space: 10 }) {
                      Stack({ alignContent: Alignment.Center }) {
                        Text(UrlHelper.getMonogram(item.title, item.url)).fontSize(14).fontWeight(FontWeight.Bold).fontColor(this.palette.onAccent)
                      }.width(36).height(36).borderRadius(18).backgroundColor(resolveHostBadgeColor(item.url, this.palette.isDark))
                      Column({ space: 2 }) {
                        Text(UrlHelper.displayTitle(item.title, item.url, item.url)).fontSize(15).fontColor(this.palette.textPrimary).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
                        Text(item.url).fontSize(12).fontColor(this.palette.textSecondary).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
                      }.alignItems(HorizontalAlign.Start).layoutWeight(1)
                      Button('编辑').height(32).fontSize(12).fontWeight(FontWeight.Medium).fontColor(this.palette.accent)
                        .backgroundColor(this.palette.accentSoftBg).borderRadius(16).padding({ left: 12, right: 12 })
                        .onClick(() => { this.editingBookmarkId = item.id; this.editTitleDraft = item.title; this.editUrlDraft = item.url; })
                      CircleIconBtn({ icon: $r('app.media.ic_delete'), iconColor: this.palette.textSecondary, btnSize: 36, iconSize: 16, onTap: () => this.onDeleteBookmark(item.id) })
                    }.width('100%').padding({ left: 16, right: 10, top: 12, bottom: 12 }).alignItems(VerticalAlign.Center)
                      .onClick(() => { this.onDismiss(); this.onOpenUrl(item.url); })
                  }
                }, (i: BookmarkItem) => `${i.id}_${i.title}_${i.url}_${this.palette.isDark}`)
              }.layoutWeight(1).width('100%').constraintSize({ maxWidth: this.layout.settingsMaxWidth })
                .padding({ bottom: this.bottomAvoidHeight + 16 }).divider({ strokeWidth: 0.5, color: this.palette.divider, startMargin: 64, endMargin: 16 })
            }
          }.layoutWeight(1).width('100%').alignItems(HorizontalAlign.Center)
        } else if (this.panelType === ActivePanelType.OFFLINE) {
          Column() {
            SearchFilterBar({ palette: this.palette, value: this.searchQuery, placeholder: '搜索离线网页...', maxWidth: this.layout.settingsMaxWidth, onChange: (v: string) => { this.searchQuery = v; } })
            if (this.filterItems(this.offlinePages, (i: OfflinePageItem) => i.title, (i: OfflinePageItem) => i.url).length === 0) {
              EmptyStateView({
                palette: this.palette, icon: this.isSearching() ? $r('app.media.ic_search') : $r('app.media.ic_download'),
                title: this.isSearching() ? '未找到匹配项' : '暂无离线网页',
                subtitle: this.isSearching() ? '换个关键词试试' : '可在菜单中保存当前网页以便离线阅读'
              })
            } else {
              List() {
                ForEach(this.filterItems(this.offlinePages, (i: OfflinePageItem) => i.title, (i: OfflinePageItem) => i.url), (item: OfflinePageItem) => {
                  ListItem() {
                    Row({ space: 12 }) {
                      Stack({ alignContent: Alignment.Center }) {
                        Image($r('app.media.ic_reader')).width(18).height(18).fillColor(this.palette.accent)
                      }.width(36).height(36).borderRadius(18).backgroundColor(this.palette.accentSoftBg)
                      Column({ space: 2 }) {
                        Text(UrlHelper.displayTitle(item.title, item.url, item.url)).fontSize(15).fontColor(this.palette.textPrimary).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
                        Text(`离线归档 · ${UrlHelper.formatDisplayHost(item.url) || item.url}`)
                          .fontSize(12).fontColor(this.palette.textSecondary).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
                      }.alignItems(HorizontalAlign.Start).layoutWeight(1)
                      CircleIconBtn({
                        icon: $r('app.media.ic_delete'), iconColor: this.palette.textSecondary, btnSize: 36, iconSize: 16,
                        onTap: () => {
                          this.pendingDeleteOfflineId = item.id;
                          this.pendingDeleteOfflinePath = item.filePath.length > 0 ? item.filePath : item.id;
                          this.pendingDeleteOfflineTitle = UrlHelper.displayTitle(item.title, item.url, item.url);
                        }
                      })
                    }.width('100%').padding({ left: 16, right: 10, top: 12, bottom: 12 }).alignItems(VerticalAlign.Center)
                      .onClick(() => { this.onDismiss(); this.onOpenOfflinePage(item); })
                  }
                }, (i: OfflinePageItem) => `${i.id}_${this.palette.isDark}`)
              }.layoutWeight(1).width('100%').constraintSize({ maxWidth: this.layout.settingsMaxWidth })
                .padding({ bottom: this.bottomAvoidHeight + 16 }).divider({ strokeWidth: 0.5, color: this.palette.divider, startMargin: 64, endMargin: 16 })
            }
          }.layoutWeight(1).width('100%').alignItems(HorizontalAlign.Center)
        } else if (this.panelType === ActivePanelType.HISTORY) {
          Column() {
            SearchFilterBar({ palette: this.palette, value: this.searchQuery, placeholder: '搜索历史记录（标题或网址）...', maxWidth: this.layout.settingsMaxWidth, onChange: (v: string) => { this.searchQuery = v; } })
            if (this.groupedHistory().length === 0) {
              EmptyStateView({
                palette: this.palette, icon: this.isSearching() ? $r('app.media.ic_search') : $r('app.media.ic_history'),
                title: this.isSearching() ? '未找到匹配项' : '暂无浏览历史',
                subtitle: this.isSearching() ? '换个关键词试试' : '浏览过的网页会按日期自动记录在这里'
              })
            } else {
              List() {
                ForEach(this.groupedHistory(), (group: HistoryDateGroup) => {
                  ListItemGroup({ header: this.HistoryGroupHeader(group.label, group.items.length) }) {
                    ForEach(group.items, (item: HistoryItem) => {
                      ListItem() {
                        Row({ space: 8 }) {
                          Stack({ alignContent: Alignment.Center }) {
                            Text(UrlHelper.getMonogram(item.title, item.url)).fontSize(13).fontWeight(FontWeight.Bold).fontColor(this.palette.onAccent)
                          }.width(34).height(34).borderRadius(10).backgroundColor(resolveHostBadgeColor(item.url, this.palette.isDark))
                          Column({ space: 2 }) {
                            Text(UrlHelper.displayTitle(item.title, item.url, item.url)).fontSize(14.5).fontWeight(FontWeight.Medium)
                              .fontColor(this.palette.textPrimary).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
                            Text(`${formatShortDateTime(item.visitedAt, group.key === 'today' || group.key === 'yesterday')} · ${UrlHelper.formatDisplayHost(item.url) || item.url}`)
                              .fontSize(11.5).fontColor(this.palette.textSecondary).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
                          }.alignItems(HorizontalAlign.Start).layoutWeight(1)
                          CircleIconBtn({ icon: $r('app.media.ic_add'), iconColor: this.palette.accent, btnBg: this.palette.accentSoftBg, btnSize: 34, iconSize: 16, onTap: () => { this.onDismiss(); this.onOpenUrlInNewTab(item.url); } })
                          CircleIconBtn({ icon: $r('app.media.ic_copy'), iconColor: this.palette.textSecondary, btnSize: 34, iconSize: 15, onTap: () => this.onCopyUrl(item.url) })
                          CircleIconBtn({ icon: $r('app.media.ic_delete'), iconColor: this.palette.textSecondary, btnSize: 36, iconSize: 16, onTap: () => this.onDeleteHistoryItem(item.id) })
                        }.width('100%').padding({ left: 16, right: 8, top: 11, bottom: 11 }).alignItems(VerticalAlign.Center)
                          .onClick(() => { this.onDismiss(); this.onOpenUrl(item.url); })
                      }
                    }, (i: HistoryItem) => `${i.id}_${i.visitedAt}_${this.palette.isDark}`)
                  }
                }, (g: HistoryDateGroup) => `${g.key}_${g.items.length}_${this.palette.isDark}`)
              }.layoutWeight(1).width('100%').constraintSize({ maxWidth: this.layout.settingsMaxWidth })
                .padding({ bottom: this.bottomAvoidHeight + 16 }).sticky(StickyStyle.Header)
                .divider({ strokeWidth: 0.5, color: this.palette.divider, startMargin: 60, endMargin: 16 })
            }
          }.layoutWeight(1).width('100%').alignItems(HorizontalAlign.Center)
        } else if (this.panelType === ActivePanelType.SETTINGS) {
          SettingsPanel({
            palette: this.palette, settings: this.settings, bottomAvoidHeight: this.bottomAvoidHeight,
            detectedHand: this.detectedHand, gripSource: this.gripSource, layout: this.layout,
            onUpdateSettings: (next: BrowserSettings) => this.onUpdateSettings(next),
            onOpenPerformanceCenter: () => { this.onDismiss(); this.onOpenPerformanceCenter(); },
            onOpenPrivacyPolicy: () => { this.onOpenPrivacyPolicy(); },
            onCopyUserAgent: (ua: string) => this.onCopyUserAgent(ua),
            onRequestClearCache: () => { this.confirmAction = 'clear_cache'; }
          })
        }
      }.width('100%').height('100%')

      if (this.editingBookmarkId.length > 0) {
        TwoFieldDialog({
          palette: this.palette, title: '编辑书签', firstPlaceholder: '书签名称', secondPlaceholder: '网址',
          confirmLabel: '保存', initialFirst: this.editTitleDraft, initialSecond: this.editUrlDraft,
          onCancel: () => { this.editingBookmarkId = ''; },
          onSubmit: (first: string, second: string) => {
            const u = second.trim();
            if (u.length === 0) { return; }
            const id = this.editingBookmarkId;
            const t = first.trim();
            this.editingBookmarkId = '';
            this.onEditBookmark(id, t.length > 0 ? t : u, u);
          }
        })
      }

      if (this.confirmAction === 'clear_history') {
        ModalDialogShell({ palette: this.palette, onDismiss: () => { this.confirmAction = ''; } }) {
          Column({ space: 12 }) {
            Text('清除浏览历史').fontSize(17).fontWeight(FontWeight.Bold).fontColor(this.palette.textPrimary).width('100%')
            Text('请选择要清除的历史记录时间范围，清除后不可恢复：').fontSize(14).lineHeight(20).fontColor(this.palette.textSecondary).width('100%')
            Column({ space: 8 }) {
              Button('清除最近 1 小时').width('100%').height(40).fontSize(14).fontColor(this.palette.textPrimary)
                .backgroundColor(this.palette.chipBg).borderRadius(20).onClick(() => { this.confirmAction = ''; this.onClearHistory('hour'); })
              Button('清除今天的记录').width('100%').height(40).fontSize(14).fontColor(this.palette.textPrimary)
                .backgroundColor(this.palette.chipBg).borderRadius(20).onClick(() => { this.confirmAction = ''; this.onClearHistory('today'); })
              Button('清除全部历史记录').width('100%').height(40).fontSize(14).fontWeight(FontWeight.Medium).fontColor(this.palette.onDanger)
                .backgroundColor(this.palette.danger).borderRadius(20).onClick(() => { this.confirmAction = ''; this.onClearHistory('all'); })
              Button('取消').width('100%').height(38).fontSize(14).fontColor(this.palette.textSecondary)
                .backgroundColor(Color.Transparent).onClick(() => { this.confirmAction = ''; })
            }.width('100%')
          }.width('100%').alignItems(HorizontalAlign.Start)
        }
      }

      if (this.confirmAction === 'clear_cache') {
        ConfirmDialog({
          palette: this.palette, title: '清除缓存与 Cookie？',
          message: '将清除所有网页磁盘缓存与网站 Cookie，已登录网站需要重新登录。',
          confirmLabel: '确认清除', danger: true,
          onCancel: () => { this.confirmAction = ''; },
          onConfirm: () => { this.confirmAction = ''; this.onClearCacheAndCookies(); }
        })
      }

      if (this.pendingDeleteOfflinePath.length > 0 || this.pendingDeleteOfflineId.length > 0) {
        ConfirmDialog({
          palette: this.palette, title: '删除离线网页？',
          message: `将永久删除本地离线归档「${this.pendingDeleteOfflineTitle}」，删除后不可恢复。`,
          confirmLabel: '确认删除', danger: true,
          onCancel: () => this.clearPendingOfflineDelete(),
          onConfirm: () => { const id = this.pendingDeleteOfflineId; this.clearPendingOfflineDelete(); this.onDeleteOfflinePage(id); }
        })
      }
    }
    .width('100%').height('100%').backgroundColor(this.palette.pageBg)
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
    .transition(fullPageTransition())
  }
}
