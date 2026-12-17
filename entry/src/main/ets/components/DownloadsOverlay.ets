import { BrowserPalette } from '../theme/BrowserTheme';
import { UrlHelper } from '../engine/UrlHelper';
import { DownloadRecord, formatBytes, formatSpeed, getFileExtension } from '../services/DownloadManager';

@Component
export struct DownloadsOverlay {
  @Prop palette: BrowserPalette;
  @Prop topAvoidHeight: number = 36;
  @Prop bottomAvoidHeight: number = 16;
  @Prop downloads: DownloadRecord[] = [];
  @State filterText: string = '';
  @State showClearConfirm: boolean = false;

  onDismiss: () => void = () => {};
  onPause: (guid: string) => void = () => {};
  onResume: (guid: string) => void = () => {};
  onCancel: (guid: string) => void = () => {};
  onDelete: (guid: string) => void = () => {};
  onClearCompleted: () => void = () => {};

  private getFiltered(): DownloadRecord[] {
    const q = this.filterText.trim().toLowerCase();
    return q.length === 0 ? this.downloads : this.downloads.filter((it: DownloadRecord): boolean =>
      it.fileName.toLowerCase().indexOf(q) >= 0 || it.url.toLowerCase().indexOf(q) >= 0);
  }
  private getActiveCount(): number { return this.downloads.filter((d: DownloadRecord): boolean => d.state === 'downloading').length; }
  private hasClearable(): boolean { return this.downloads.some((d: DownloadRecord): boolean => d.state === 'completed' || d.state === 'failed' || d.state === 'canceled'); }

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
      const hh = d.getHours() < 10 ? `0${d.getHours()}` : `${d.getHours()}`;
      const mm = d.getMinutes() < 10 ? `0${d.getMinutes()}` : `${d.getMinutes()}`;
      return `已完成 · ${formatBytes(it.totalBytes > 0 ? it.totalBytes : it.receivedBytes)} · ${hh}:${mm}`;
    }
    return it.state === 'failed' ? (it.receivedBytes > 0 ? `下载失败 · 已接收 ${formatBytes(it.receivedBytes)}` : '下载失败') : '已取消';
  }

  private statusColor(it: DownloadRecord): string {
    if (it.state === 'completed') return this.palette.success;
    if (it.state === 'failed') return this.palette.danger;
    return it.state === 'downloading' ? this.palette.accent : this.palette.textSecondary;
  }

  private progressWidth(it: DownloadRecord): string {
    return it.totalBytes <= 0 ? (it.state === 'downloading' ? '32%' : '0%') : `${Math.max(4, Math.min(100, it.percent))}%`;
  }

  @Builder
  private CircleAction(icon: Resource, size: number, tint: string, bg: ResourceColor, guid: string, kind: string) {
    Button({ type: ButtonType.Circle, stateEffect: true }) {
      Image(icon).width(size).height(size).fillColor(tint)
    }.width(32).height(32).backgroundColor(bg).onClick(() => {
      if (kind === 'cancel') this.onCancel(guid); else if (kind === 'retry') this.onResume(guid); else this.onDelete(guid);
    })
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      Column() {
        Row({ space: 8 }) {
          Button({ type: ButtonType.Circle, stateEffect: true }) {
            Image($r('app.media.ic_back')).width(20).height(20).fillColor(this.palette.iconPrimary)
          }.width(38).height(38).backgroundColor(Color.Transparent).onClick(() => { this.onDismiss(); })

          Row({ space: 8 }) {
            Text('下载内容').fontSize(18).fontWeight(FontWeight.Medium).fontColor(this.palette.textPrimary)
            if (this.getActiveCount() > 0) {
              Text(`${this.getActiveCount()} 进行中`).fontSize(11).fontWeight(FontWeight.Medium).fontColor(this.palette.accent)
                .padding({ left: 8, right: 8, top: 3, bottom: 3 }).borderRadius(10).backgroundColor(this.palette.accentSoftBg)
            }
          }.layoutWeight(1).alignItems(VerticalAlign.Center)

          if (this.hasClearable()) {
            Button('清除已完成').height(32).fontSize(13).fontColor(this.palette.danger).backgroundColor(Color.Transparent)
              .onClick(() => { this.showClearConfirm = true; })
          }
        }.width('100%').height(52).padding({ left: 8, right: 12 }).alignItems(VerticalAlign.Center)

        Divider().strokeWidth(0.5).color(this.palette.divider)

        if (this.downloads.length > 0) {
          Row({ space: 8 }) {
            Image($r('app.media.ic_search')).width(16).height(16).fillColor(this.palette.textSecondary).margin({ left: 12 })
            TextInput({ text: this.filterText, placeholder: '搜索已下载文件...' })
              .fontSize(14).fontColor(this.palette.textPrimary).placeholderColor(this.palette.textSecondary)
              .backgroundColor(Color.Transparent).layoutWeight(1).height(38).onChange((v: string) => { this.filterText = v; })
            if (this.filterText.length > 0) {
              Button({ type: ButtonType.Circle, stateEffect: true }) {
                Image($r('app.media.ic_close')).width(15).height(15).fillColor(this.palette.textSecondary)
              }.width(28).height(28).margin({ right: 6 }).backgroundColor(Color.Transparent).onClick(() => { this.filterText = ''; })
            }
          }.width('92%').height(40).borderRadius(20).backgroundColor(this.palette.omniboxBg).margin({ top: 12, bottom: 8 })
        }

        if (this.getFiltered().length === 0) {
          Column({ space: 12 }) {
            Stack({ alignContent: Alignment.Center }) {
              Image($r('app.media.ic_chevron_down')).width(28).height(28).fillColor(this.palette.textSecondary)
            }.width(64).height(64).borderRadius(32).backgroundColor(this.palette.chipBg)
            Text(this.filterText.trim().length > 0 ? '未找到匹配的下载项' : '暂无下载内容')
              .fontSize(16).fontWeight(FontWeight.Medium).fontColor(this.palette.textPrimary)
            Text(this.filterText.trim().length > 0 ? '试试换一个文件名关键词' : '从网页下载的文件会显示在这里，支持暂停、继续与管理')
              .fontSize(13).lineHeight(19).fontColor(this.palette.textSecondary).textAlign(TextAlign.Center).width('76%')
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

      if (this.showClearConfirm) {
        Column() {
          Column({ space: 14 }) {
            Text('清除已完成的下载记录？').fontSize(17).fontWeight(FontWeight.Medium).fontColor(this.palette.textPrimary)
            Text('将移除列表中已完成、失败和已取消的记录，正在进行的下载任务不受影响。').fontSize(14).lineHeight(20).fontColor(this.palette.textSecondary)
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

      Column({ space: 4 }) {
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
          this.CircleAction($r('app.media.ic_close'), 16, this.palette.textSecondary, Color.Transparent, item.guid, 'cancel')
        } else if (item.state === 'paused') {
          Button('继续').height(30).fontSize(12).fontWeight(FontWeight.Medium).fontColor(this.palette.accent)
            .backgroundColor(this.palette.accentSoftBg).borderRadius(15).padding({ left: 10, right: 10 }).onClick(() => { this.onResume(item.guid); })
          this.CircleAction($r('app.media.ic_close'), 16, this.palette.textSecondary, Color.Transparent, item.guid, 'cancel')
        } else {
          if (item.state === 'failed' || item.state === 'canceled') {
            this.CircleAction($r('app.media.ic_refresh'), 17, this.palette.accent, this.palette.accentSoftBg, item.guid, 'retry')
          }
          this.CircleAction($r('app.media.ic_delete'), 17, this.palette.textSecondary, Color.Transparent, item.guid, 'delete')
        }
      }.alignItems(VerticalAlign.Center)
    }.width('100%').padding({ left: 16, right: 12, top: 13, bottom: 13 }).alignItems(VerticalAlign.Center)
  }
}
