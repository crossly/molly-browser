import { BrowserPalette } from '../theme/BrowserTheme';
import { UrlHelper } from '../engine/UrlHelper';
import { DownloadRecord, formatBytes, formatSpeed, getFileExtension } from '../services/DownloadManager';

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
      .onClick(() => this.onTap())
  }
}

@Component
export struct DownloadsOverlay {
  @Prop palette: BrowserPalette;
  @Prop topAvoidHeight: number = 36;
  @Prop bottomAvoidHeight: number = 16;
  @Prop downloads: DownloadRecord[] = [];
  @Prop usingSystemDownloadDir: boolean = false;
  @Prop downloadDirLabel: string = '系统「下载」目录';

  @State filterText: string = '';
  @State filterTab: DownloadFilterTab = 'all';
  @State showClearConfirm: boolean = false;
  @State pendingDeleteGuid: string = '';
  @State pendingDeleteName: string = '';
  @State pendingDeleteCompleted: boolean = false;

  onDismiss: () => void = () => {};
  onAuthorizeSystemDownloadDir: () => void = () => {};
  onOpenFile: (rec: DownloadRecord) => void = () => {};
  onShareFile: (rec: DownloadRecord) => void = () => {};
  onCopyUrl: (url: string) => void = () => {};
  onPause: (guid: string) => void = () => {};
  onResume: (guid: string) => void = () => {};
  onCancel: (guid: string) => void = () => {};
  onDelete: (guid: string, deleteFile: boolean) => void = () => {};
  onClearCompleted: () => void = () => {};

  private getFiltered(): DownloadRecord[] {
    const q = this.filterText.trim().toLowerCase();
    return this.downloads.filter((it: DownloadRecord): boolean => {
      if (this.filterTab === 'active' && it.state !== 'downloading' && it.state !== 'paused') { return false; }
      if (this.filterTab === 'completed' && it.state !== 'completed') { return false; }
      if (q.length === 0) { return true; }
      return it.fileName.toLowerCase().indexOf(q) >= 0 || it.url.toLowerCase().indexOf(q) >= 0;
    });
  }

  private getActiveCount(): number {
    return this.downloads.filter((d: DownloadRecord): boolean => d.state === 'downloading' || d.state === 'paused').length;
  }

  private getCompletedCount(): number {
    return this.downloads.filter((d: DownloadRecord): boolean => d.state === 'completed').length;
  }

  private hasClearable(): boolean {
    return this.downloads.some((d: DownloadRecord): boolean => d.state === 'completed' || d.state === 'failed' || d.state === 'canceled');
  }

  private extColor(ext: string): string {
    if (ext === 'PDF') return '#D93025';
    if ('|ZIP|RAR|7Z|TAR|GZ|'.indexOf(`|${ext}|`) >= 0) return '#E37400';
    if ('|PNG|JPG|JPEG|WEBP|GIF|SVG|'.indexOf(`|${ext}|`) >= 0) return '#188038';
    if ('|MP4|MOV|MKV|WEBM|MP3|WAV|'.indexOf(`|${ext}|`) >= 0) return '#9334E6';
    if ('|APK|HAP|DMG|EXE|'.indexOf(`|${ext}|`) >= 0) return '#008373';
    if ('|DOC|DOCX|XLS|XLSX|PPT|TXT|'.indexOf(`|${ext}|`) >= 0) return '#1A73E8';
    return '#5F6368';
  }

  private statusSummary(it: DownloadRecord): string {
    const size = it.totalBytes > 0 ? `${formatBytes(it.receivedBytes)} / ${formatBytes(it.totalBytes)}` : formatBytes(it.receivedBytes);
    if (it.state === 'downloading') {
      return `${size}${it.speedBytesPerSec > 0 ? ` · ${formatSpeed(it.speedBytesPerSec)}` : ''}${it.totalBytes > 0 ? ` · ${it.percent}%` : ''}`;
    }
    if (it.state === 'paused') return `已暂停 · ${size}`;
    if (it.state === 'completed') {
      const d = new Date(it.createdAt);
      const mm = d.getMonth() + 1;
      const dd = d.getDate();
      const hh = d.getHours() < 10 ? `0${d.getHours()}` : `${d.getHours()}`;
      const min = d.getMinutes() < 10 ? `0${d.getMinutes()}` : `${d.getMinutes()}`;
      return `已完成 · ${formatBytes(it.totalBytes > 0 ? it.totalBytes : it.receivedBytes)} · ${mm}/${dd} ${hh}:${min}`;
    }
    return it.state === 'failed' ? (it.receivedBytes > 0 ? `下载失败 · 已接收 ${formatBytes(it.receivedBytes)}` : '下载失败 · 点击重试') : '已取消';
  }

  private statusColor(it: DownloadRecord): string {
    if (it.state === 'completed') return this.palette.success;
    if (it.state === 'failed') return this.palette.danger;
    return it.state === 'downloading' ? this.palette.accent : this.palette.textSecondary;
  }

  private progressWidth(it: DownloadRecord): string {
    return it.totalBytes <= 0 ? (it.state === 'downloading' ? '32%' : '0%') : `${Math.max(4, Math.min(100, it.percent))}%`;
  }

  private requestDelete(item: DownloadRecord): void {
    if (item.state === 'completed') {
      this.pendingDeleteGuid = item.guid;
      this.pendingDeleteName = item.fileName;
      this.pendingDeleteCompleted = true;
    } else {
      this.onDelete(item.guid, false);
    }
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      Column() {
        // Header
        Row({ space: 8 }) {
          Button({ type: ButtonType.Circle, stateEffect: true }) {
            Image($r('app.media.ic_back')).width(20).height(20).fillColor(this.palette.iconPrimary)
          }.width(38).height(38).backgroundColor(Color.Transparent).onClick(() => { this.onDismiss(); })

          Row({ space: 8 }) {
            Text('下载管理').fontSize(19).fontWeight(FontWeight.Bold).fontColor(this.palette.textPrimary)
            if (this.getActiveCount() > 0) {
              Text(`${this.getActiveCount()} 进行中`).fontSize(11).fontWeight(FontWeight.Medium).fontColor(this.palette.accent)
                .padding({ left: 8, right: 8, top: 3, bottom: 3 }).borderRadius(10).backgroundColor(this.palette.accentSoftBg)
            }
          }.layoutWeight(1).alignItems(VerticalAlign.Center)

          if (this.hasClearable()) {
            Button('清除已完成').height(32).fontSize(13).fontColor(this.palette.danger).backgroundColor(Color.Transparent)
              .onClick(() => { this.showClearConfirm = true; })
          }
        }.width('100%').height(54).padding({ left: 8, right: 12 }).alignItems(VerticalAlign.Center)

        Divider().strokeWidth(0.5).color(this.palette.divider)

        // System Download Folder Status Banner
        Row({ space: 10 }) {
          Stack({ alignContent: Alignment.Center }) {
            Image($r('app.media.ic_download')).width(16).height(16)
              .fillColor(this.usingSystemDownloadDir ? this.palette.success : this.palette.accent)
          }.width(32).height(32).borderRadius(10)
            .backgroundColor(this.usingSystemDownloadDir ? this.palette.chipBg : this.palette.accentSoftBg)

          Column({ space: 2 }) {
            Text(this.usingSystemDownloadDir ? '默认保存至系统「下载」文件夹' : '开启默认保存至系统「下载」文件夹')
              .fontSize(13).fontWeight(FontWeight.Medium).fontColor(this.palette.textPrimary)
            Text(this.downloadDirLabel).fontSize(11).fontColor(this.palette.textSecondary)
              .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          }.alignItems(HorizontalAlign.Start).layoutWeight(1)

          if (!this.usingSystemDownloadDir) {
            Button('一键授权').height(30).fontSize(12).fontWeight(FontWeight.Medium).fontColor('#FFFFFF')
              .backgroundColor(this.palette.accent).borderRadius(15).padding({ left: 12, right: 12 })
              .onClick(() => this.onAuthorizeSystemDownloadDir())
          } else {
            Text('已就绪').fontSize(11).fontWeight(FontWeight.Medium).fontColor(this.palette.success)
              .padding({ left: 8, right: 8, top: 4, bottom: 4 }).borderRadius(10).backgroundColor(this.palette.chipBg)
          }
        }
        .width('92%').padding({ left: 12, right: 12, top: 10, bottom: 10 }).margin({ top: 10, bottom: 6 })
        .borderRadius(16).backgroundColor(this.palette.cardBg).border({ width: 0.6, color: this.palette.divider })
        .onClick(() => { if (!this.usingSystemDownloadDir) { this.onAuthorizeSystemDownloadDir(); } })

        // Search + Status Filter Chips
        if (this.downloads.length > 0) {
          Row({ space: 8 }) {
            Image($r('app.media.ic_search')).width(15).height(15).fillColor(this.palette.textSecondary).margin({ left: 12 })
            TextInput({ text: this.filterText, placeholder: '搜索文件名或来源网址...' })
              .fontSize(14).fontColor(this.palette.textPrimary).placeholderColor(this.palette.textSecondary)
              .backgroundColor(Color.Transparent).layoutWeight(1).height(38).onChange((v: string) => { this.filterText = v; })
            if (this.filterText.length > 0) {
              Button({ type: ButtonType.Circle, stateEffect: true }) {
                Image($r('app.media.ic_close')).width(14).height(14).fillColor(this.palette.textSecondary)
              }.width(28).height(28).margin({ right: 6 }).backgroundColor(Color.Transparent).onClick(() => { this.filterText = ''; })
            }
          }.width('92%').height(38).borderRadius(19).backgroundColor(this.palette.omniboxBg).margin({ top: 4, bottom: 8 })

          Row({ space: 8 }) {
            DownloadFilterPill({ palette: this.palette, label: `全部 ${this.downloads.length}`, active: this.filterTab === 'all', onTap: () => { this.filterTab = 'all'; } })
            DownloadFilterPill({ palette: this.palette, label: `进行中 ${this.getActiveCount()}`, active: this.filterTab === 'active', onTap: () => { this.filterTab = 'active'; } })
            DownloadFilterPill({ palette: this.palette, label: `已完成 ${this.getCompletedCount()}`, active: this.filterTab === 'completed', onTap: () => { this.filterTab = 'completed'; } })
          }.width('92%').margin({ bottom: 8 }).alignItems(VerticalAlign.Center)
        }

        if (this.getFiltered().length === 0) {
          Column({ space: 12 }) {
            Stack({ alignContent: Alignment.Center }) {
              Image($r('app.media.ic_download')).width(28).height(28).fillColor(this.palette.textSecondary)
            }.width(64).height(64).borderRadius(32).backgroundColor(this.palette.chipBg)
            Text(this.filterText.trim().length > 0 ? '未找到匹配的下载项' : (this.filterTab === 'active' ? '当前没有进行中的下载' : '暂无下载内容'))
              .fontSize(16).fontWeight(FontWeight.Medium).fontColor(this.palette.textPrimary)
            Text(this.filterText.trim().length > 0 ? '试试换一个文件名关键词' : '从网页下载的文件默认保存至系统「下载」文件夹，支持断点续传、打开与分享')
              .fontSize(13).lineHeight(19).fontColor(this.palette.textSecondary).textAlign(TextAlign.Center).width('78%')
          }.width('100%').layoutWeight(1).justifyContent(FlexAlign.Center).alignItems(HorizontalAlign.Center).padding({ bottom: this.bottomAvoidHeight + 32 })
        } else {
          List() {
            ForEach(this.getFiltered(), (item: DownloadRecord) => {
              ListItem() { this.DownloadItemRow(item) }
            }, (item: DownloadRecord) => `${item.guid}_${item.state}_${item.percent}_${item.receivedBytes}_${item.speedBytesPerSec}`)
          }.layoutWeight(1).width('100%').padding({ bottom: this.bottomAvoidHeight + 16 })
            .divider({ strokeWidth: 0.5, color: this.palette.divider, startMargin: 68, endMargin: 16 })
        }
      }.width('100%').height('100%').backgroundColor(this.palette.pageBg)

      // Clear Completed Confirm
      if (this.showClearConfirm) {
        Column() {
          Column({ space: 14 }) {
            Text('清除已完成的下载记录？').fontSize(17).fontWeight(FontWeight.Medium).fontColor(this.palette.textPrimary)
            Text('仅移除列表中已完成、失败和已取消的记录，已保存至系统「下载」文件夹的本地文件不会被删除。').fontSize(14).lineHeight(20).fontColor(this.palette.textSecondary)
            Row({ space: 10 }) {
              Blank()
              Button('取消').height(36).fontSize(14).fontColor(this.palette.textSecondary).backgroundColor(Color.Transparent)
                .onClick(() => { this.showClearConfirm = false; })
              Button('确认清除').height(36).fontSize(14).fontColor('#FFFFFF').backgroundColor(this.palette.danger)
                .borderRadius(18).padding({ left: 16, right: 16 }).onClick(() => { this.showClearConfirm = false; this.onClearCompleted(); })
            }.width('100%')
          }
          .width('84%').constraintSize({ maxWidth: 360 }).padding(20).borderRadius(20).backgroundColor(this.palette.surfaceElevated)
          .shadow({ radius: 24, color: this.palette.shadowColor, offsetX: 0, offsetY: 8 }).onClick(() => {})
        }
        .width('100%').height('100%').justifyContent(FlexAlign.Center).alignItems(HorizontalAlign.Center)
        .backgroundColor(this.palette.scrim).onClick(() => { this.showClearConfirm = false; })
      }

      // Single Item Delete Confirm (Record only vs Record + Local File)
      if (this.pendingDeleteGuid.length > 0 && this.pendingDeleteCompleted) {
        Column() {
          Column({ space: 14 }) {
            Text('删除下载项').fontSize(17).fontWeight(FontWeight.Medium).fontColor(this.palette.textPrimary)
            Text(`「${this.pendingDeleteName}」已保存到本地，请选择删除方式：`).fontSize(14).lineHeight(20).fontColor(this.palette.textSecondary)
            Column({ space: 8 }) {
              Button('仅移除下载记录（保留本地文件）').width('100%').height(40).fontSize(14).fontColor(this.palette.textPrimary)
                .backgroundColor(this.palette.chipBg).borderRadius(20)
                .onClick(() => { const g = this.pendingDeleteGuid; this.pendingDeleteGuid = ''; this.onDelete(g, false); })
              Button('同时删除本地文件').width('100%').height(40).fontSize(14).fontWeight(FontWeight.Medium).fontColor('#FFFFFF')
                .backgroundColor(this.palette.danger).borderRadius(20)
                .onClick(() => { const g = this.pendingDeleteGuid; this.pendingDeleteGuid = ''; this.onDelete(g, true); })
              Button('取消').width('100%').height(36).fontSize(14).fontColor(this.palette.textSecondary)
                .backgroundColor(Color.Transparent).onClick(() => { this.pendingDeleteGuid = ''; })
            }.width('100%')
          }
          .width('84%').constraintSize({ maxWidth: 360 }).padding(20).borderRadius(20).backgroundColor(this.palette.surfaceElevated)
          .shadow({ radius: 24, color: this.palette.shadowColor, offsetX: 0, offsetY: 8 }).onClick(() => {})
        }
        .width('100%').height('100%').justifyContent(FlexAlign.Center).alignItems(HorizontalAlign.Center)
        .backgroundColor(this.palette.scrim).onClick(() => { this.pendingDeleteGuid = ''; })
      }
    }
    .width('100%').height('100%')
    .backgroundColor(this.palette.pageBg)
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
    .transition(TransitionEffect.OPACITY.animation({ duration: 180, curve: Curve.FastOutSlowIn }))
  }

  @Builder
  private DownloadItemRow(item: DownloadRecord) {
    Row({ space: 12 }) {
      Stack({ alignContent: Alignment.Center }) {
        Text(getFileExtension(item.fileName)).fontSize(getFileExtension(item.fileName).length > 3 ? 10 : 11)
          .fontWeight(FontWeight.Bold).fontColor('#FFFFFF').maxLines(1)
      }.width(42).height(42).borderRadius(12).backgroundColor(this.extColor(getFileExtension(item.fileName)))

      Column({ space: 3 }) {
        Text(item.fileName).fontSize(15).fontWeight(FontWeight.Medium).fontColor(this.palette.textPrimary)
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        if (UrlHelper.formatDisplayHost(item.url).length > 0) {
          Text(UrlHelper.formatDisplayHost(item.url)).fontSize(11).fontColor(this.palette.textSecondary)
            .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        if (item.state === 'downloading' || item.state === 'paused') {
          Row() {
            Row().width(this.progressWidth(item)).height(4).borderRadius(2)
              .backgroundColor(item.state === 'downloading' ? this.palette.accent : this.palette.textSecondary)
              .animation({ duration: 180, curve: Curve.EaseOut })
          }.width('100%').height(4).borderRadius(2).backgroundColor(this.palette.chipBg).margin({ top: 2, bottom: 2 })
        }
        Text(this.statusSummary(item)).fontSize(12).fontColor(this.statusColor(item))
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
      }.alignItems(HorizontalAlign.Start).layoutWeight(1)

      Row({ space: 4 }) {
        if (item.state === 'downloading') {
          Button('暂停').height(30).fontSize(12).fontWeight(FontWeight.Medium).fontColor(this.palette.textPrimary)
            .backgroundColor(this.palette.chipBg).borderRadius(15).padding({ left: 10, right: 10 }).onClick(() => { this.onPause(item.guid); })
          Button({ type: ButtonType.Circle, stateEffect: true }) {
            Image($r('app.media.ic_close')).width(16).height(16).fillColor(this.palette.textSecondary)
          }.width(32).height(32).backgroundColor(Color.Transparent).onClick(() => this.onCancel(item.guid))
        } else if (item.state === 'paused') {
          Button('继续').height(30).fontSize(12).fontWeight(FontWeight.Medium).fontColor(this.palette.accent)
            .backgroundColor(this.palette.accentSoftBg).borderRadius(15).padding({ left: 10, right: 10 }).onClick(() => { this.onResume(item.guid); })
          Button({ type: ButtonType.Circle, stateEffect: true }) {
            Image($r('app.media.ic_close')).width(16).height(16).fillColor(this.palette.textSecondary)
          }.width(32).height(32).backgroundColor(Color.Transparent).onClick(() => this.onCancel(item.guid))
        } else if (item.state === 'completed') {
          Button({ type: ButtonType.Circle, stateEffect: true }) {
            Image($r('app.media.ic_share')).width(16).height(16).fillColor(this.palette.accent)
          }.width(32).height(32).backgroundColor(this.palette.accentSoftBg).onClick(() => this.onShareFile(item))
          Button({ type: ButtonType.Circle, stateEffect: true }) {
            Image($r('app.media.ic_copy')).width(15).height(15).fillColor(this.palette.textSecondary)
          }.width(30).height(30).backgroundColor(Color.Transparent).onClick(() => this.onCopyUrl(item.url))
          Button({ type: ButtonType.Circle, stateEffect: true }) {
            Image($r('app.media.ic_delete')).width(16).height(16).fillColor(this.palette.textSecondary)
          }.width(30).height(30).backgroundColor(Color.Transparent).onClick(() => this.requestDelete(item))
        } else {
          Button({ type: ButtonType.Circle, stateEffect: true }) {
            Image($r('app.media.ic_refresh')).width(17).height(17).fillColor(this.palette.accent)
          }.width(32).height(32).backgroundColor(this.palette.accentSoftBg).onClick(() => this.onResume(item.guid))
          Button({ type: ButtonType.Circle, stateEffect: true }) {
            Image($r('app.media.ic_delete')).width(16).height(16).fillColor(this.palette.textSecondary)
          }.width(30).height(30).backgroundColor(Color.Transparent).onClick(() => this.requestDelete(item))
        }
      }.alignItems(VerticalAlign.Center)
    }
    .width('100%').padding({ left: 16, right: 10, top: 13, bottom: 13 }).alignItems(VerticalAlign.Center)
    .onClick(() => { if (item.state === 'completed') { this.onOpenFile(item); } })
  }
}
