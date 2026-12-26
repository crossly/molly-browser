import {
  BrowserPalette, fastMotion, fireHaptic, formatShortDateTime, fullPageTransition, HAPTIC_TICK,
  MOTION_MICRO, RADIUS_ICON_BOX, RADIUS_SUBCARD, resolveExtBadgeColor
} from '../theme/BrowserTheme';
import { I18n, trLang } from '../theme/I18n';
import { UrlHelper } from '../engine/UrlHelper';
import { createDefaultLayoutMetrics, createDefaultWindowSafeInsets, LayoutMetrics, WindowSafeInsets } from '../model/LayoutMetrics';
import { DownloadRecord, formatBytes, formatSpeed, getFileExtension } from '../services/DownloadManager';
import { ActionChoiceDialog, ArrayDataSource, CircleIconBtn, ConfirmDialog, EmptyStateView, FilterChipPill, OverlayHeader, SearchFilterBar } from './OverlayPrimitives';

type DownloadFilterTab = 'all' | 'active' | 'completed';

@Component
struct DownloadItemCard {
  @StorageProp('reducedMotion') reducedMotion: boolean = false;
  @StorageProp('appIsZh') isZh: boolean = I18n.isZh();
  @ObjectLink item: DownloadRecord;
  @Consume('dlPalette') palette: BrowserPalette;
  @Consume('dlOpeningGuid') openingGuid: string;
  onOpen: (rec: DownloadRecord) => void = () => {}; onPause: (guid: string) => void = () => {};
  onResume: (guid: string) => void = () => {}; onCancel: (rec: DownloadRecord) => void = () => {};
  onShare: (rec: DownloadRecord) => void = () => {}; onCopyUrl: (url: string) => void = () => {};
  onDelete: (rec: DownloadRecord) => void = () => {};

  private t(zh: string, en: string): string { return trLang(this.isZh, zh, en); }

  private statusSummary(): string {
    const it = this.item;
    const size = it.totalBytes > 0 ? `${formatBytes(it.receivedBytes)} / ${formatBytes(it.totalBytes)}` : formatBytes(it.receivedBytes);
    if (it.state === 'downloading') { return `${size}${it.speedBytesPerSec > 0 ? ` · ${formatSpeed(it.speedBytesPerSec)}` : ''}${it.totalBytes > 0 ? ` · ${it.percent}%` : ''}`; }
    if (it.state === 'paused') { return this.t(`已暂停 · ${size}`, `Paused · ${size}`); }
    if (it.state === 'completed') {
      const doneSize = formatBytes(it.totalBytes > 0 ? it.totalBytes : it.receivedBytes);
      const doneTime = formatShortDateTime(it.createdAt);
      return this.t(`已完成 · ${doneSize} · ${doneTime}`, `Completed · ${doneSize} · ${doneTime}`);
    }
    if (it.state === 'failed') {
      if (it.failReason && it.failReason.length > 0) { return it.failReason; }
      return it.receivedBytes > 0
        ? this.t(`下载失败 · 已接收 ${formatBytes(it.receivedBytes)}`, `Failed · ${formatBytes(it.receivedBytes)} received`)
        : this.t('下载失败 · 点击重试', 'Failed · Tap to retry');
    }
    return this.t('已取消', 'Cancelled');
  }
  private statusColor(): string {
    return this.item.state === 'completed' ? this.palette.success : (this.item.state === 'failed' ? this.palette.danger : (this.item.state === 'downloading' ? this.palette.accent : this.palette.textSecondary));
  }
  private progressValue(): number {
    return Math.max(4, Math.min(100, this.item.percent));
  }

  build() {
    Row({ space: 12 }) {
      Stack({ alignContent: Alignment.Center }) {
        if (this.openingGuid === this.item.guid) { LoadingProgress().width(22).height(22).color(this.palette.onSolidBadge) }
        else { Text(getFileExtension(this.item.fileName)).fontSize(getFileExtension(this.item.fileName).length > 3 ? 10 : 11).fontWeight(FontWeight.Bold).fontColor(this.palette.onSolidBadge).maxLines(1) }
      }.width(42).height(42).borderRadius(12).backgroundColor(resolveExtBadgeColor(getFileExtension(this.item.fileName), this.palette))

      Column({ space: 3 }) {
        Text(this.item.fileName).fontSize(15).fontWeight(FontWeight.Medium).fontColor(this.palette.textPrimary).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        if (UrlHelper.formatDisplayHost(this.item.url).length > 0) {
          Text(UrlHelper.formatDisplayHost(this.item.url)).fontSize(11).fontColor(this.palette.textSecondary).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        if ((this.item.state === 'downloading' || this.item.state === 'paused') && this.item.totalBytes > 0) {
          Progress({ value: this.progressValue(), total: 100, type: ProgressType.Linear })
            .width('100%').height(4)
            .color(this.item.state === 'downloading' ? this.palette.accent : this.palette.textSecondary)
            .backgroundColor(this.palette.chipBg)
            .style({ strokeWidth: 4, enableSmoothEffect: !this.reducedMotion })
            .margin({ top: 2, bottom: 2 })
        }
        Row({ space: 5 }) {
          if (this.item.state === 'downloading' && this.item.totalBytes <= 0) {
            LoadingProgress().width(14).height(14).color(this.palette.accent)
          }
          Text(this.statusSummary()).fontSize(12).fontColor(this.statusColor()).maxLines(this.item.state === 'failed' ? 2 : 1).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
        }.width('100%').alignItems(VerticalAlign.Center)
      }.alignItems(HorizontalAlign.Start).layoutWeight(1)

      Row({ space: 4 }) {
        if (this.item.state === 'downloading' || this.item.state === 'paused') {
          Button(this.item.state === 'downloading' ? this.t('暂停', 'Pause') : this.t('继续', 'Resume')).height(34).fontSize(12).fontWeight(FontWeight.Medium)
            .fontColor(this.item.state === 'downloading' ? this.palette.textPrimary : this.palette.accent)
            .backgroundColor(this.item.state === 'downloading' ? this.palette.chipBg : this.palette.accentSoftBg)
            .borderRadius(17).padding({ left: 12, right: 12 })
            .onClick(() => { if (this.item.state === 'downloading') { this.onPause(this.item.guid); } else { this.onResume(this.item.guid); } })
          CircleIconBtn({ symbol: $r('sys.symbol.xmark'), iconColor: this.palette.textSecondary, btnSize: 36, iconSize: 16, onTap: () => this.onCancel(this.item) })
        } else {
          if (this.item.state === 'completed') {
            CircleIconBtn({ icon: $r('app.media.ic_share'), iconColor: this.palette.accent, btnBg: this.palette.accentSoftBg, btnSize: 36, iconSize: 16, onTap: () => this.onShare(this.item) })
            CircleIconBtn({ symbol: $r('sys.symbol.rectangle_on_rectangle'), iconColor: this.palette.textSecondary, btnSize: 36, iconSize: 16, onTap: () => this.onCopyUrl(this.item.url) })
          } else {
            CircleIconBtn({ symbol: $r('sys.symbol.arrow_clockwise'), iconColor: this.palette.accent, btnBg: this.palette.accentSoftBg, btnSize: 36, iconSize: 16, onTap: () => this.onResume(this.item.guid) })
          }
          CircleIconBtn({ symbol: $r('sys.symbol.trash'), iconColor: this.palette.textSecondary, btnSize: 36, iconSize: 16, onTap: () => this.onDelete(this.item) })
        }
      }.alignItems(VerticalAlign.Center)
    }.width('100%').padding({ left: 16, right: 10, top: 13, bottom: 13 }).alignItems(VerticalAlign.Center)
      .backgroundColor(this.openingGuid === this.item.guid ? this.palette.accentSoftBg : Color.Transparent)
      .animation(fastMotion(MOTION_MICRO)).onClick(() => this.onOpen(this.item))
  }
}

@Component
export struct DownloadsOverlay {
  @StorageProp('windowSafeInsets') windowSafeInsets: WindowSafeInsets = createDefaultWindowSafeInsets();
  @StorageProp('appIsZh') isZh: boolean = I18n.isZh();
  @Prop @Watch('syncPalette') palette: BrowserPalette;
  @Link @Watch('syncView') downloads: DownloadRecord[];
  @Prop usingSystemDownloadDir: boolean = false; @Prop downloadDirLabel: string = '';
  @Prop layout: LayoutMetrics = createDefaultLayoutMetrics();

  @Provide('dlPalette') dlPalette: BrowserPalette = this.palette;
  @Provide('dlOpeningGuid') dlOpeningGuid: string = '';
  @State @Watch('syncView') searchQuery: string = '';
  @State @Watch('onFilterTabChange') filterTab: DownloadFilterTab = 'all';
  @State isScrolled: boolean = false;
  @State activeCount: number = 0; @State completedCount: number = 0; @State hasClearable: boolean = false; @State filteredCount: number = 0;
  @State showClearConfirm: boolean = false; @State pendingDeleteGuid: string = ''; @State pendingDeleteName: string = '';
  @State pendingCancelGuid: string = ''; @State pendingCancelName: string = '';
  private dataSource: ArrayDataSource<DownloadRecord> = new ArrayDataSource<DownloadRecord>();
  private listScroller: Scroller = new Scroller();
  private openTimerId: number = -1;

  onDismiss: () => void = () => {}; onRegisterBack: (handler: (() => boolean) | undefined) => void = () => {};
  onAuthorizeSystemDownloadDir: () => void = () => {}; onOpenFile: (rec: DownloadRecord, done: () => void) => void = () => {};
  onShareFile: (rec: DownloadRecord) => void = () => {}; onCopyUrl: (url: string) => void = () => {};
  onPause: (guid: string) => void = () => {}; onResume: (guid: string) => void = () => {};
  onCancel: (guid: string) => void = () => {}; onDelete: (guid: string, deleteFile: boolean) => void = () => {};
  onClearCompleted: () => void = () => {};

  aboutToAppear(): void { this.syncPalette(); this.syncView(); this.onRegisterBack(() => this.handleInternalBack()); }
  aboutToDisappear(): void { this.clearOpenTimer(); this.onRegisterBack(undefined); }
  private clearOpenTimer(): void {
    if (this.openTimerId !== -1) {
      clearTimeout(this.openTimerId);
      this.openTimerId = -1;
    }
  }
  private syncPalette(): void { this.dlPalette = this.palette; }

  private syncScrollState(): void {
    let y = 0;
    try {
      const off = this.listScroller.currentOffset();
      if (off !== undefined && off !== null) { y = off.yOffset; }
    } catch (_e) {
      y = 0;
    }
    const next = y > 4;
    if (next !== this.isScrolled) { this.isScrolled = next; }
  }

  private onFilterTabChange(): void {
    this.syncView();
    this.isScrolled = false;
    try { this.listScroller.scrollTo({ xOffset: 0, yOffset: 0 }); } catch (_e) {}
  }

  private syncView(): void {
    const q = this.searchQuery.trim().toLowerCase();
    let active = 0; let completed = 0; let clearable = false;
    const filtered: DownloadRecord[] = [];
    for (let i = 0; i < this.downloads.length; i++) {
      const it = this.downloads[i];
      const isAct = it.state === 'downloading' || it.state === 'paused';
      if (isAct) { active++; } else { clearable = true; if (it.state === 'completed') { completed++; } }
      if ((this.filterTab === 'active' && !isAct) || (this.filterTab === 'completed' && it.state !== 'completed')) { continue; }
      if (q.length > 0 && it.fileName.toLowerCase().indexOf(q) < 0 && it.url.toLowerCase().indexOf(q) < 0) { continue; }
      filtered.push(it);
    }
    this.activeCount = active; this.completedCount = completed; this.hasClearable = clearable;
    this.filteredCount = filtered.length; this.dataSource.setData(filtered);
    if (filtered.length === 0 && this.isScrolled) { this.isScrolled = false; }
  }

  private handleInternalBack(): boolean {
    if (this.showClearConfirm) { this.showClearConfirm = false; return true; }
    if (this.pendingDeleteGuid.length > 0) { this.pendingDeleteGuid = ''; return true; }
    if (this.pendingCancelGuid.length > 0) { this.pendingCancelGuid = ''; return true; }
    if (this.searchQuery.length > 0) { this.searchQuery = ''; return true; }
    return false;
  }

  private requestDelete(item: DownloadRecord): void {
    if (item.state === 'completed') { this.pendingDeleteGuid = item.guid; this.pendingDeleteName = item.fileName; }
    else { this.onDelete(item.guid, false); }
  }
  private requestCancel(item: DownloadRecord): void {
    if (item.receivedBytes > 0) { this.pendingCancelGuid = item.guid; this.pendingCancelName = item.fileName; }
    else { this.onCancel(item.guid); }
  }
  private triggerOpenFile(item: DownloadRecord): void {
    if (item.state !== 'completed' || this.dlOpeningGuid === item.guid) { return; }
    fireHaptic(HAPTIC_TICK); const guid = item.guid; this.dlOpeningGuid = guid;
    this.clearOpenTimer();
    const clear = (): void => {
      this.clearOpenTimer();
      if (this.dlOpeningGuid === guid) { this.dlOpeningGuid = ''; }
    };
    this.openTimerId = setTimeout(clear, 900);
    this.onOpenFile(item, clear);
  }
  private t(zh: string, en: string): string { return trLang(this.isZh, zh, en); }
  private resolvedDownloadDirLabel(): string {
    return this.downloadDirLabel.length > 0 ? this.downloadDirLabel : this.t('系统「下载」目录', 'System Downloads folder');
  }
  private emptyTitle(): string {
    return this.searchQuery.trim().length > 0
      ? this.t('未找到匹配的下载项', 'No matching downloads')
      : (this.filterTab === 'active'
        ? this.t('当前没有进行中的下载', 'No active downloads')
        : (this.filterTab === 'completed' ? this.t('暂无已完成的下载', 'No completed downloads') : this.t('暂无下载内容', 'No downloads yet')));
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      Stack({ alignContent: Alignment.Top }) {
        Column() {
          List({ scroller: this.listScroller }) {
            ListItemGroup() {
              ListItem() {
                Column() {
                  Column() {
                    Row({ space: 10 }) {
                      Stack({ alignContent: Alignment.Center }) {
                        SymbolGlyph($r('sys.symbol.arrow_down_to_line')).fontSize(16).fontColor([this.usingSystemDownloadDir ? this.palette.success : this.palette.accent])
                      }.width(34).height(34).borderRadius(RADIUS_ICON_BOX).backgroundColor(this.usingSystemDownloadDir ? this.palette.successSoftBg : this.palette.accentSoftBg)
                      Column({ space: 2 }) {
                        Text(this.usingSystemDownloadDir ? this.t('默认保存至系统「下载」目录', 'Saving to System Downloads') : this.t('保存至系统「下载」目录', 'Save to System Downloads'))
                          .fontSize(13).fontWeight(FontWeight.Medium).fontColor(this.palette.textPrimary).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
                        Text(this.resolvedDownloadDirLabel()).fontSize(11).lineHeight(15).fontColor(this.palette.textSecondary).maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
                      }.alignItems(HorizontalAlign.Start).layoutWeight(1)
                      if (!this.usingSystemDownloadDir) {
                        Button(this.t('一键授权', 'Grant Access')).height(34).fontSize(12).fontWeight(FontWeight.Medium).fontColor(this.palette.onAccent)
                          .backgroundColor(this.palette.accent).borderRadius(17).padding({ left: 13, right: 13 }).onClick(() => this.onAuthorizeSystemDownloadDir())
                      } else {
                        Text(this.t('已就绪', 'Ready')).fontSize(11).fontWeight(FontWeight.Medium).fontColor(this.palette.success).padding({ left: 9, right: 9, top: 4, bottom: 4 }).borderRadius(RADIUS_ICON_BOX).backgroundColor(this.palette.successSoftBg)
                      }
                    }.width('100%').padding({ left: 12, right: 12, top: 10, bottom: 10 })
                      .borderRadius(RADIUS_SUBCARD).backgroundColor(this.palette.cardBg)
                      .border({ width: 0.5, color: this.palette.cardBorder })
                      .shadow({ radius: 12, color: this.palette.isDark ? '#2B000000' : '#0C141016', offsetX: 0, offsetY: 3 })
                      .onClick(() => { if (!this.usingSystemDownloadDir) { this.onAuthorizeSystemDownloadDir(); } })
                  }.width('100%').padding({ left: 16, right: 16, top: 10, bottom: 2 })

                  if (this.downloads.length > 0) {
                    SearchFilterBar({ palette: this.palette, value: this.searchQuery, placeholder: this.t('搜索文件名或来源网址...', 'Search file name or source URL...'), maxWidth: this.layout.settingsMaxWidth, onChange: (v: string) => { this.searchQuery = v; } })
                    Row({ space: 8 }) {
                      FilterChipPill({ palette: this.palette, label: this.t(`全部 ${this.downloads.length}`, `All ${this.downloads.length}`), active: this.filterTab === 'all', onTap: () => { this.filterTab = 'all'; } })
                      FilterChipPill({ palette: this.palette, label: this.t(`进行中 ${this.activeCount}`, `Active ${this.activeCount}`), active: this.filterTab === 'active', onTap: () => { this.filterTab = 'active'; } })
                      FilterChipPill({ palette: this.palette, label: this.t(`已完成 ${this.completedCount}`, `Completed ${this.completedCount}`), active: this.filterTab === 'completed', onTap: () => { this.filterTab = 'completed'; } })
                    }.width('100%').padding({ left: 16, right: 16, top: 2, bottom: 8 }).alignItems(VerticalAlign.Center)
                  }
                }.width('100%').padding({ top: 56 })
              }
            }

            if (this.filteredCount === 0) {
              ListItemGroup() {
                ListItem() {
                  Column() {
                    EmptyStateView({
                      palette: this.palette, icon: this.searchQuery.trim().length > 0 ? $r('app.media.ic_search') : $r('app.media.ic_download'),
                      title: this.emptyTitle(),
                      subtitle: this.searchQuery.trim().length > 0
                        ? this.t('换个关键词试试', 'Try a different keyword')
                        : this.t('从网页下载的文件默认保存至系统「下载」文件夹，支持断点续传、打开与分享', 'Downloaded files are saved to your system Downloads folder with pause, resume, open, and share support')
                    })
                  }.width('100%').height('62%').constraintSize({ minHeight: 260 }).justifyContent(FlexAlign.Center)
                }
              }
            } else {
              ListItemGroup() {
                LazyForEach(this.dataSource, (item: DownloadRecord) => {
                  ListItem() {
                    DownloadItemCard({
                      item: item,
                      onOpen: (rec: DownloadRecord) => this.triggerOpenFile(rec), onPause: (g: string) => this.onPause(g),
                      onResume: (g: string) => this.onResume(g), onCancel: (rec: DownloadRecord) => this.requestCancel(rec),
                      onShare: (rec: DownloadRecord) => this.onShareFile(rec), onCopyUrl: (u: string) => this.onCopyUrl(u),
                      onDelete: (rec: DownloadRecord) => this.requestDelete(rec)
                    })
                  }
                }, (item: DownloadRecord) => item.guid)
              }.divider({ strokeWidth: 0.5, color: this.palette.divider, startMargin: 68, endMargin: 16 })
            }
          }
          .cachedCount(6).width('100%').height('100%').constraintSize({ maxWidth: this.layout.settingsMaxWidth })
          .padding({ left: this.windowSafeInsets.safeLeft, right: this.windowSafeInsets.safeRight }).contentEndOffset(20)
          .edgeEffect(EdgeEffect.Spring)
          .expandSafeArea([SafeAreaType.SYSTEM], this.windowSafeInsets.isPortraitThreeButton ? [SafeAreaEdge.TOP] : [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
          .onDidScroll(() => this.syncScrollState())
        }.width('100%').height('100%').alignItems(HorizontalAlign.Center)

        OverlayHeader({
          palette: this.palette, title: this.t('下载管理', 'Downloads'), badgeText: this.activeCount > 0 ? this.t(`${this.activeCount} 进行中`, `${this.activeCount} active`) : '',
          rightLabel: this.hasClearable ? this.t('清除已完成', 'Clear Finished') : '', rightDanger: true, maxWidth: this.layout.settingsMaxWidth,
          translucent: true, scrolled: this.isScrolled,
          onClose: () => this.onDismiss(), onRightTap: () => { this.showClearConfirm = true; }
        })
      }.width('100%').height('100%').backgroundColor(this.palette.pageBg)
        .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])

      if (this.showClearConfirm) {
        ConfirmDialog({
          palette: this.palette, title: this.t('清除已完成的下载记录？', 'Clear Finished Downloads?'),
          message: this.t('仅移除列表中已完成、失败和已取消的记录，已保存至系统「下载」文件夹的本地文件不会被删除。', 'Removes completed, failed, and cancelled items from this list. Files saved in your system Downloads folder will not be deleted.'),
          confirmLabel: this.t('确认清除', 'Clear'), danger: true,
          onCancel: () => { this.showClearConfirm = false; }, onConfirm: () => { this.showClearConfirm = false; this.onClearCompleted(); }
        })
      }
      if (this.pendingCancelGuid.length > 0) {
        ConfirmDialog({
          palette: this.palette, title: this.t('取消正在下载的文件？', 'Cancel Active Download?'), message: this.t(`「${this.pendingCancelName}」已下载部分数据，取消后将丢弃未完成的进度。`, `"${this.pendingCancelName}" is partially downloaded. Cancelling will discard progress.`),
          confirmLabel: this.t('确认取消', 'Cancel Download'), cancelLabel: this.t('继续下载', 'Keep Downloading'), danger: true,
          onCancel: () => { this.pendingCancelGuid = ''; },
          onConfirm: () => { const g = this.pendingCancelGuid; this.pendingCancelGuid = ''; this.onCancel(g); }
        })
      }
      if (this.pendingDeleteGuid.length > 0) {
        ActionChoiceDialog({
          palette: this.palette, title: this.t('删除下载项', 'Delete Download'), message: this.t(`「${this.pendingDeleteName}」已保存到本地，请选择删除方式：`, `"${this.pendingDeleteName}" is saved locally. Choose how to remove it:`),
          options: [
            { label: this.t('仅移除下载记录（保留本地文件）', 'Remove from list only (keep file)'), onTap: () => { const g = this.pendingDeleteGuid; this.pendingDeleteGuid = ''; this.onDelete(g, false); } },
            { label: this.t('同时删除本地文件', 'Also delete local file'), danger: true, onTap: () => { const g = this.pendingDeleteGuid; this.pendingDeleteGuid = ''; this.onDelete(g, true); } }
          ],
          onCancel: () => { this.pendingDeleteGuid = ''; }
        })
      }
    }.width('100%').height('100%').backgroundColor(this.palette.pageBg)
      .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM]).transition(fullPageTransition())
  }
}
