import { BrowserPalette, fireHaptic, formatShortDateTime, fullPageTransition, HAPTIC_TICK, MOTION_MICRO, MOTION_STANDARD, resolveExtBadgeColor } from '../theme/BrowserTheme';
import { UrlHelper } from '../engine/UrlHelper';
import { createDefaultLayoutMetrics, LayoutMetrics } from '../model/LayoutMetrics';
import { DownloadRecord, formatBytes, formatSpeed, getFileExtension } from '../services/DownloadManager';
import { CircleIconBtn, ConfirmDialog, EmptyStateView, ModalDialogShell, OverlayHeader, SearchFilterBar } from './OverlayPrimitives';

type DownloadFilterTab = 'all' | 'active' | 'completed';

@Component
struct DownloadFilterPill {
  @Prop palette: BrowserPalette;
  @Prop label: string = '';
  @Prop active: boolean = false;
  onTap: () => void = () => {};

  build() {
    Text(this.label)
      .fontSize(12.5).fontWeight(this.active ? FontWeight.Medium : FontWeight.Normal)
      .fontColor(this.active ? this.palette.accent : this.palette.textSecondary)
      .padding({ left: 13, right: 13, top: 6, bottom: 6 }).borderRadius(15)
      .backgroundColor(this.active ? this.palette.accentSoftBg : this.palette.chipBg)
      .border({ width: this.active ? 1 : 0, color: this.palette.accent })
      .animation({ duration: MOTION_MICRO, curve: Curve.FastOutSlowIn })
      .onClick(() => this.onTap())
  }
}

@Component
export struct DownloadsOverlay {
  @Prop palette: BrowserPalette;
  @Prop bottomAvoidHeight: number = 16;
  @Prop downloads: DownloadRecord[] = [];
  @Prop usingSystemDownloadDir: boolean = false;
  @Prop downloadDirLabel: string = '系统「下载」目录';
  @Prop layout: LayoutMetrics = createDefaultLayoutMetrics();

  @State searchQuery: string = '';
  @State filterTab: DownloadFilterTab = 'all';
  @State showClearConfirm: boolean = false;
  @State pendingDeleteGuid: string = '';
  @State pendingDeleteName: string = '';
  @State pendingCancelGuid: string = '';
  @State pendingCancelName: string = '';
  @State openingGuid: string = '';

  onDismiss: () => void = () => {};
  onRegisterBack: (handler: (() => boolean) | undefined) => void = () => {};
  onAuthorizeSystemDownloadDir: () => void = () => {};
  onOpenFile: (rec: DownloadRecord, done: () => void) => void = () => {};
  onShareFile: (rec: DownloadRecord) => void = () => {};
  onCopyUrl: (url: string) => void = () => {};
  onPause: (guid: string) => void = () => {};
  onResume: (guid: string) => void = () => {};
  onCancel: (guid: string) => void = () => {};
  onDelete: (guid: string, deleteFile: boolean) => void = () => {};
  onClearCompleted: () => void = () => {};

  aboutToAppear(): void { this.onRegisterBack(() => this.handleInternalBack()); }
  aboutToDisappear(): void { this.onRegisterBack(undefined); }

  private handleInternalBack(): boolean {
    if (this.showClearConfirm) { this.showClearConfirm = false; return true; }
    if (this.pendingDeleteGuid.length > 0) { this.pendingDeleteGuid = ''; return true; }
    if (this.pendingCancelGuid.length > 0) { this.pendingCancelGuid = ''; return true; }
    if (this.searchQuery.length > 0) { this.searchQuery = ''; return true; }
    return false;
  }

  private getFiltered(): DownloadRecord[] {
    const q = this.searchQuery.trim().toLowerCase();
    return this.downloads.filter((it: DownloadRecord): boolean => {
      if (this.filterTab === 'active' && it.state !== 'downloading' && it.state !== 'paused') { return false; }
      if (this.filterTab === 'completed' && it.state !== 'completed') { return false; }
      return q.length === 0 || it.fileName.toLowerCase().indexOf(q) >= 0 || it.url.toLowerCase().indexOf(q) >= 0;
    });
  }

  private getActiveCount(): number { return this.downloads.filter((d: DownloadRecord): boolean => d.state === 'downloading' || d.state === 'paused').length; }
  private getCompletedCount(): number { return this.downloads.filter((d: DownloadRecord): boolean => d.state === 'completed').length; }
  private hasClearable(): boolean { return this.downloads.some((d: DownloadRecord): boolean => d.state === 'completed' || d.state === 'failed' || d.state === 'canceled'); }

  private statusSummary(it: DownloadRecord): string {
    const size = it.totalBytes > 0 ? `${formatBytes(it.receivedBytes)} / ${formatBytes(it.totalBytes)}` : formatBytes(it.receivedBytes);
    if (it.state === 'downloading') {
      return `${size}${it.speedBytesPerSec > 0 ? ` · ${formatSpeed(it.speedBytesPerSec)}` : ''}${it.totalBytes > 0 ? ` · ${it.percent}%` : ''}`;
    }
    if (it.state === 'paused') { return `已暂停 · ${size}`; }
    if (it.state === 'completed') { return `已完成 · ${formatBytes(it.totalBytes > 0 ? it.totalBytes : it.receivedBytes)} · ${formatShortDateTime(it.createdAt)}`; }
    return it.state === 'failed' ? (it.receivedBytes > 0 ? `下载失败 · 已接收 ${formatBytes(it.receivedBytes)}` : '下载失败 · 点击重试') : '已取消';
  }

  private statusColor(it: DownloadRecord): string {
    if (it.state === 'completed') { return this.palette.success; }
    if (it.state === 'failed') { return this.palette.danger; }
    return it.state === 'downloading' ? this.palette.accent : this.palette.textSecondary;
  }

  private progressWidth(it: DownloadRecord): string {
    return it.totalBytes <= 0 ? (it.state === 'downloading' ? '32%' : '0%') : `${Math.max(4, Math.min(100, it.percent))}%`;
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
    if (item.state !== 'completed' || this.openingGuid === item.guid) { return; }
    fireHaptic(HAPTIC_TICK);
    const guid = item.guid;
    this.openingGuid = guid;
    const clear = (): void => { if (this.openingGuid === guid) { this.openingGuid = ''; } };
    setTimeout(clear, 900);
    this.onOpenFile(item, clear);
  }

  private emptyTitle(): string {
    if (this.searchQuery.trim().length > 0) { return '未找到匹配的下载项'; }
    if (this.filterTab === 'active') { return '当前没有进行中的下载'; }
    return this.filterTab === 'completed' ? '暂无已完成的下载' : '暂无下载内容';
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      Column() {
        OverlayHeader({
          palette: this.palette, title: '下载管理',
          badgeText: this.getActiveCount() > 0 ? `${this.getActiveCount()} 进行中` : '',
          rightLabel: this.hasClearable() ? '清除已完成' : '', rightDanger: true,
          maxWidth: this.layout.settingsMaxWidth,
          onClose: () => this.onDismiss(), onRightTap: () => { this.showClearConfirm = true; }
        })

        // System Download Folder Status Banner
        Row({ space: 10 }) {
          Stack({ alignContent: Alignment.Center }) {
            Image($r('app.media.ic_download')).width(16).height(16)
              .fillColor(this.usingSystemDownloadDir ? this.palette.success : this.palette.accent)
          }.width(34).height(34).borderRadius(10).backgroundColor(this.usingSystemDownloadDir ? this.palette.successSoftBg : this.palette.accentSoftBg)

          Column({ space: 2 }) {
            Text(this.usingSystemDownloadDir ? '默认保存至系统「下载」文件夹' : '开启默认保存至系统「下载」文件夹')
              .fontSize(13).fontWeight(FontWeight.Medium).fontColor(this.palette.textPrimary)
            Text(this.downloadDirLabel).fontSize(11).fontColor(this.palette.textSecondary).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          }.alignItems(HorizontalAlign.Start).layoutWeight(1)

          if (!this.usingSystemDownloadDir) {
            Button('一键授权').height(34).fontSize(12).fontWeight(FontWeight.Medium).fontColor(this.palette.onAccent)
              .backgroundColor(this.palette.accent).borderRadius(17).padding({ left: 13, right: 13 })
              .onClick(() => this.onAuthorizeSystemDownloadDir())
          } else {
            Text('已就绪').fontSize(11).fontWeight(FontWeight.Medium).fontColor(this.palette.success)
              .padding({ left: 9, right: 9, top: 4, bottom: 4 }).borderRadius(10).backgroundColor(this.palette.successSoftBg)
          }
        }
        .width('92%').constraintSize({ maxWidth: this.layout.settingsMaxWidth - 28 })
        .padding({ left: 12, right: 12, top: 10, bottom: 10 }).margin({ top: 10, bottom: 2 })
        .borderRadius(16).backgroundColor(this.palette.cardBg).border({ width: 0.6, color: this.palette.divider })
        .onClick(() => { if (!this.usingSystemDownloadDir) { this.onAuthorizeSystemDownloadDir(); } })

        // Search + Status Filter Chips
        if (this.downloads.length > 0) {
          SearchFilterBar({
            palette: this.palette, value: this.searchQuery, placeholder: '搜索文件名或来源网址...',
            maxWidth: this.layout.settingsMaxWidth, onChange: (v: string) => { this.searchQuery = v; }
          })
          Row({ space: 8 }) {
            DownloadFilterPill({ palette: this.palette, label: `全部 ${this.downloads.length}`, active: this.filterTab === 'all', onTap: () => { this.filterTab = 'all'; } })
            DownloadFilterPill({ palette: this.palette, label: `进行中 ${this.getActiveCount()}`, active: this.filterTab === 'active', onTap: () => { this.filterTab = 'active'; } })
            DownloadFilterPill({ palette: this.palette, label: `已完成 ${this.getCompletedCount()}`, active: this.filterTab === 'completed', onTap: () => { this.filterTab = 'completed'; } })
          }.width('92%').constraintSize({ maxWidth: this.layout.settingsMaxWidth - 28 }).margin({ top: 2, bottom: 8 }).alignItems(VerticalAlign.Center)
        }

        if (this.getFiltered().length === 0) {
          EmptyStateView({
            palette: this.palette,
            icon: this.searchQuery.trim().length > 0 ? $r('app.media.ic_search') : $r('app.media.ic_download'),
            title: this.emptyTitle(),
            subtitle: this.searchQuery.trim().length > 0 ? '换个关键词试试' : '从网页下载的文件默认保存至系统「下载」文件夹，支持断点续传、打开与分享'
          })
        } else {
          List() {
            ForEach(this.getFiltered(), (item: DownloadRecord) => {
              ListItem() { this.DownloadItemRow(item, getFileExtension(item.fileName), UrlHelper.formatDisplayHost(item.url)) }
            }, (item: DownloadRecord) => `${item.guid}_${item.state}_${item.percent}_${item.receivedBytes}_${item.speedBytesPerSec}_${this.openingGuid === item.guid}_${this.palette.isDark}`)
          }.layoutWeight(1).width('100%').constraintSize({ maxWidth: this.layout.settingsMaxWidth })
            .padding({ bottom: this.bottomAvoidHeight + 16 }).divider({ strokeWidth: 0.5, color: this.palette.divider, startMargin: 68, endMargin: 16 })
        }
      }.width('100%').height('100%').alignItems(HorizontalAlign.Center).backgroundColor(this.palette.pageBg)

      if (this.showClearConfirm) {
        ConfirmDialog({
          palette: this.palette, title: '清除已完成的下载记录？',
          message: '仅移除列表中已完成、失败和已取消的记录，已保存至系统「下载」文件夹的本地文件不会被删除。',
          confirmLabel: '确认清除', danger: true,
          onCancel: () => { this.showClearConfirm = false; },
          onConfirm: () => { this.showClearConfirm = false; this.onClearCompleted(); }
        })
      }

      if (this.pendingCancelGuid.length > 0) {
        ConfirmDialog({
          palette: this.palette, title: '取消正在下载的文件？',
          message: `「${this.pendingCancelName}」已下载部分数据，取消后将丢弃未完成的进度。`,
          confirmLabel: '确认取消', cancelLabel: '继续下载', danger: true,
          onCancel: () => { this.pendingCancelGuid = ''; },
          onConfirm: () => { const g = this.pendingCancelGuid; this.pendingCancelGuid = ''; this.onCancel(g); }
        })
      }

      if (this.pendingDeleteGuid.length > 0) {
        ModalDialogShell({ palette: this.palette, onDismiss: () => { this.pendingDeleteGuid = ''; } }) {
          Column({ space: 12 }) {
            Text('删除下载项').fontSize(17).fontWeight(FontWeight.Bold).fontColor(this.palette.textPrimary).width('100%')
            Text(`「${this.pendingDeleteName}」已保存到本地，请选择删除方式：`).fontSize(14).lineHeight(20).fontColor(this.palette.textSecondary).width('100%')
            Column({ space: 8 }) {
              Button('仅移除下载记录（保留本地文件）').width('100%').height(40).fontSize(14).fontColor(this.palette.textPrimary)
                .backgroundColor(this.palette.chipBg).borderRadius(20)
                .onClick(() => { const g = this.pendingDeleteGuid; this.pendingDeleteGuid = ''; this.onDelete(g, false); })
              Button('同时删除本地文件').width('100%').height(40).fontSize(14).fontWeight(FontWeight.Medium).fontColor(this.palette.onDanger)
                .backgroundColor(this.palette.danger).borderRadius(20)
                .onClick(() => { const g = this.pendingDeleteGuid; this.pendingDeleteGuid = ''; this.onDelete(g, true); })
              Button('取消').width('100%').height(38).fontSize(14).fontColor(this.palette.textSecondary)
                .backgroundColor(Color.Transparent).onClick(() => { this.pendingDeleteGuid = ''; })
            }.width('100%')
          }.width('100%').alignItems(HorizontalAlign.Start)
        }
      }
    }
    .width('100%').height('100%').backgroundColor(this.palette.pageBg)
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
    .transition(fullPageTransition())
  }

  @Builder
  private DownloadItemRow(item: DownloadRecord, ext: string, host: string) {
    Row({ space: 12 }) {
      Stack({ alignContent: Alignment.Center }) {
        if (this.openingGuid === item.guid) {
          LoadingProgress().width(22).height(22).color(this.palette.onAccent)
        } else {
          Text(ext).fontSize(ext.length > 3 ? 10 : 11).fontWeight(FontWeight.Bold).fontColor(this.palette.onAccent).maxLines(1)
        }
      }.width(42).height(42).borderRadius(12).backgroundColor(resolveExtBadgeColor(ext, this.palette))

      Column({ space: 3 }) {
        Text(item.fileName).fontSize(15).fontWeight(FontWeight.Medium).fontColor(this.palette.textPrimary).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        if (host.length > 0) {
          Text(host).fontSize(11).fontColor(this.palette.textSecondary).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        if (item.state === 'downloading' || item.state === 'paused') {
          Row() {
            Row().width(this.progressWidth(item)).height(4).borderRadius(2)
              .backgroundColor(item.state === 'downloading' ? this.palette.accent : this.palette.textSecondary)
              .animation({ duration: MOTION_STANDARD, curve: Curve.FastOutSlowIn })
          }.width('100%').height(4).borderRadius(2).backgroundColor(this.palette.chipBg).margin({ top: 2, bottom: 2 })
        }
        Text(this.statusSummary(item)).fontSize(12).fontColor(this.statusColor(item)).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
      }.alignItems(HorizontalAlign.Start).layoutWeight(1)

      Row({ space: 4 }) {
        if (item.state === 'downloading' || item.state === 'paused') {
          Button(item.state === 'downloading' ? '暂停' : '继续')
            .height(34).fontSize(12).fontWeight(FontWeight.Medium)
            .fontColor(item.state === 'downloading' ? this.palette.textPrimary : this.palette.accent)
            .backgroundColor(item.state === 'downloading' ? this.palette.chipBg : this.palette.accentSoftBg)
            .borderRadius(17).padding({ left: 12, right: 12 })
            .onClick(() => { if (item.state === 'downloading') { this.onPause(item.guid); } else { this.onResume(item.guid); } })
          CircleIconBtn({ icon: $r('app.media.ic_close'), iconColor: this.palette.textSecondary, btnSize: 36, iconSize: 16, onTap: () => this.requestCancel(item) })
        } else {
          if (item.state === 'completed') {
            CircleIconBtn({ icon: $r('app.media.ic_share'), iconColor: this.palette.accent, btnBg: this.palette.accentSoftBg, btnSize: 36, iconSize: 16, onTap: () => this.onShareFile(item) })
            CircleIconBtn({ icon: $r('app.media.ic_copy'), iconColor: this.palette.textSecondary, btnSize: 36, iconSize: 16, onTap: () => this.onCopyUrl(item.url) })
          } else {
            CircleIconBtn({ icon: $r('app.media.ic_refresh'), iconColor: this.palette.accent, btnBg: this.palette.accentSoftBg, btnSize: 36, iconSize: 17, onTap: () => this.onResume(item.guid) })
          }
          CircleIconBtn({ icon: $r('app.media.ic_delete'), iconColor: this.palette.textSecondary, btnSize: 36, iconSize: 16, onTap: () => this.requestDelete(item) })
        }
      }.alignItems(VerticalAlign.Center)
    }.width('100%').padding({ left: 16, right: 10, top: 13, bottom: 13 }).alignItems(VerticalAlign.Center)
      .backgroundColor(this.openingGuid === item.guid ? this.palette.accentSoftBg : Color.Transparent)
      .animation({ duration: MOTION_MICRO, curve: Curve.FastOutSlowIn })
      .onClick(() => this.triggerOpenFile(item))
  }
}
