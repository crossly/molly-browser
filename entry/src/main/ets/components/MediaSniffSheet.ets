import { MediaSniffer, SniffedMediaItem } from '../engine/MediaSniffer';
import { UrlHelper } from '../engine/UrlHelper';
import { createDefaultLayoutMetrics, LayoutMetrics } from '../model/LayoutMetrics';
import { BrowserPalette, fireHaptic, HAPTIC_TICK, RADIUS_CARD, RADIUS_ICON_BOX } from '../theme/BrowserTheme';
import { I18n, trLang } from '../theme/I18n';
import { BottomSheetShell, CircleIconBtn, EmptyStateView, FilterChipPill } from './OverlayPrimitives';

type MediaFilterMode = 'all' | 'direct' | 'stream';

interface MediaCardEntry {
  item: SniffedMediaItem;
  renderKey: string;
  title: string;
  metaLine: string;
  expired: boolean;
  host: string;
  directDownloadable: boolean;
}

@Component
export struct MediaSniffSheet {
  @StorageProp('appIsZh') @Watch('syncFilter') isZh: boolean = I18n.isZh();
  @Prop palette: BrowserPalette;
  @Prop layout: LayoutMetrics = createDefaultLayoutMetrics();
  @Prop @Watch('syncFilter') items: SniffedMediaItem[] = [];
  @Prop currentPageHost: string = '';
  @Prop reducedMotion: boolean = false;

  onPlay: (item: SniffedMediaItem) => void = () => {};
  onDownload: (item: SniffedMediaItem) => void = () => {};
  onCopyUrl: (url: string) => void = () => {};
  onRescan: () => void = () => {};
  onDismiss: () => void = () => {};

  @State filterMode: MediaFilterMode = 'all';
  @State directCount: number = 0;
  @State streamCount: number = 0;
  @State filteredEntries: MediaCardEntry[] = [];
  @State private closeSeq: number = 0;

  aboutToAppear(): void {
    this.syncFilter();
  }

  private syncFilter(): void {
    let directs = 0;
    let streams = 0;
    for (let i = 0; i < this.items.length; i++) {
      if (MediaSniffer.isStreamKind(this.items[i].kind)) { streams++; }
      else { directs++; }
    }
    this.directCount = directs;
    this.streamCount = streams;
    if (directs === 0 || streams === 0) {
      this.filterMode = 'all';
    }
    this.applyFilter(this.filterMode);
  }

  private applyFilter(mode: MediaFilterMode): void {
    this.filterMode = mode;
    const next: MediaCardEntry[] = [];
    for (let i = 0; i < this.items.length; i++) {
      const item = this.items[i];
      if (mode !== 'all') {
        const isStream = MediaSniffer.isStreamKind(item.kind);
        if (mode === 'stream' ? !isStream : isStream) { continue; }
      }
      const title = MediaSniffer.resolveDisambiguatedTitle(item, this.items, i);
      const metaLine = MediaSniffer.formatMetaLine(item);
      const expired = MediaSniffer.isPossiblyExpired(item);
      const host = UrlHelper.formatDisplayHost(item.url);
      const directDownloadable = MediaSniffer.isDirectDownloadable(item);
      next.push({
        item,
        renderKey: `${item.normalizedKey}|${item.url}|${item.kind}|${title}|${metaLine}|${expired ? 1 : 0}|${item.posterUrl}|${item.isDrmProtected ? 1 : 0}|${directDownloadable ? 1 : 0}`,
        title,
        metaLine,
        expired,
        host,
        directDownloadable
      });
    }
    this.filteredEntries = next;
  }

  private triggerMediaAction(item: SniffedMediaItem, action: (m: SniffedMediaItem) => void): void {
    if (!item.isDrmProtected) {
      if (this.closeSeq > 0) { return; }
      this.closeSeq++;
    }
    fireHaptic(HAPTIC_TICK);
    action(item);
  }

  private t(zh: string, en: string): string { return trLang(this.isZh, zh, en); }

  private subtitleText(): string {
    if (this.items.length === 0) {
      return this.t('暂未检测到媒体，点播网页视频后将自动识别', 'No media detected yet. Play a video on the page to detect it.');
    }
    const hostPrefix = this.currentPageHost.length > 0 ? `${this.currentPageHost} · ` : '';
    return this.t(
      `${hostPrefix}已嗅探到 ${this.items.length} 个资源`,
      `${hostPrefix}${this.items.length} media ${this.items.length === 1 ? 'item' : 'items'} detected`
    );
  }

  private filterChipLabel(mode: MediaFilterMode): string {
    if (mode === 'direct') { return this.t(`直链可下载 (${this.directCount})`, `Direct (${this.directCount})`); }
    if (mode === 'stream') { return this.t(`流媒体播放 (${this.streamCount})`, `Streams (${this.streamCount})`); }
    return this.t(`全部 (${this.items.length})`, `All (${this.items.length})`);
  }

  @Builder private MediaCard(entry: MediaCardEntry) {
    Row({ space: 10 }) {
      Stack({ alignContent: Alignment.Center }) {
        Image(entry.item.kind === 'audio' ? $r('app.media.ic_volume_on') : $r('app.media.ic_video'))
          .width(18).height(18)
          .fillColor(entry.item.isDrmProtected ? this.palette.textSecondary : this.palette.accent)
        if (entry.item.posterUrl.length > 0 && entry.item.kind !== 'audio') {
          Image(entry.item.posterUrl)
            .width('100%').height('100%').objectFit(ImageFit.Cover)
        }
      }
      .width(entry.item.posterUrl.length > 0 && entry.item.kind !== 'audio' ? 52 : 38)
      .height(38).borderRadius(RADIUS_ICON_BOX).clip(true)
      .backgroundColor(entry.item.isDrmProtected ? this.palette.chipBg : this.palette.accentSoftBg)

      Column({ space: 3 }) {
        Text(entry.title)
          .fontSize(14).fontWeight(FontWeight.Medium).fontColor(this.palette.textPrimary)
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        Row({ space: 6 }) {
          Text(entry.metaLine)
            .fontSize(11.5).fontColor(entry.item.isDrmProtected ? this.palette.textSecondary : this.palette.accent)
            .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).flexShrink(1)
          if (entry.expired) {
            Text(this.t('链接可能已过期', 'Link may have expired'))
              .fontSize(10).fontWeight(FontWeight.Medium).fontColor(this.palette.warning)
              .padding({ left: 6, right: 6, top: 1, bottom: 1 }).borderRadius(6).backgroundColor(this.palette.warningSoftBg)
              .maxLines(1).flexShrink(0)
          }
        }.width('100%').alignItems(VerticalAlign.Center)
        Text(entry.host)
          .fontSize(11).fontColor(this.palette.textSecondary).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
      }.alignItems(HorizontalAlign.Start).layoutWeight(1)

      if (entry.item.isDrmProtected) {
        Text(this.t('受保护', 'Protected'))
          .fontSize(11).fontWeight(FontWeight.Medium).fontColor(this.palette.textSecondary)
          .padding({ left: 10, right: 10, top: 6, bottom: 6 }).borderRadius(14).backgroundColor(this.palette.chipBg)
      } else if (entry.directDownloadable) {
        Row({ space: 6 }) {
          CircleIconBtn({
            icon: $r('app.media.ic_play'), iconColor: this.palette.accent,
            btnBg: this.palette.accentSoftBg, btnSize: 34, iconSize: 16,
            onTap: () => this.triggerMediaAction(entry.item, (m: SniffedMediaItem) => this.onPlay(m))
          })
          Button(this.t('下载', 'Download'))
            .height(34).fontSize(12.5).fontWeight(FontWeight.Medium)
            .fontColor(this.palette.onAccent).backgroundColor(this.palette.accent)
            .borderRadius(17).padding({ left: 13, right: 13 })
            .onClick(() => this.triggerMediaAction(entry.item, (m: SniffedMediaItem) => this.onDownload(m)))
          CircleIconBtn({
            icon: $r('app.media.ic_copy'), iconColor: this.palette.iconPrimary,
            btnBg: this.palette.chipBg, btnSize: 34, iconSize: 16,
            onTap: () => this.onCopyUrl(entry.item.url)
          })
        }.alignItems(VerticalAlign.Center)
      } else {
        Row({ space: 6 }) {
          Button(this.t('播放', 'Play'))
            .height(34).fontSize(12.5).fontWeight(FontWeight.Medium)
            .fontColor(this.palette.onAccent).backgroundColor(this.palette.accent)
            .borderRadius(17).padding({ left: 14, right: 14 })
            .onClick(() => this.triggerMediaAction(entry.item, (m: SniffedMediaItem) => this.onPlay(m)))
          CircleIconBtn({
            icon: $r('app.media.ic_copy'), iconColor: this.palette.iconPrimary,
            btnBg: this.palette.chipBg, btnSize: 34, iconSize: 16,
            onTap: () => this.onCopyUrl(entry.item.url)
          })
        }.alignItems(VerticalAlign.Center)
      }
    }
    .width('100%')
    .padding({ left: 12, right: 12, top: 11, bottom: 11 })
    .borderRadius(RADIUS_CARD)
    .backgroundColor(this.palette.cardBg)
    .border({ width: 0.6, color: this.palette.divider })
    .alignItems(VerticalAlign.Center)
  }

  build() {
    BottomSheetShell({
      palette: this.palette,
      maxWidth: this.layout.sheetMaxWidth,
      title: this.t('网页媒体嗅探', 'Web Media Sniffer'),
      subtitle: this.subtitleText(),
      showCloseButton: true,
      closeSeq: this.closeSeq,
      onDismiss: () => this.onDismiss()
    }) {
      Column({ space: 10 }) {
        if (this.directCount > 0 && this.streamCount > 0) {
          Scroll() {
            Row({ space: 8 }) {
              FilterChipPill({
                palette: this.palette,
                label: this.filterChipLabel('all'),
                active: this.filterMode === 'all',
                onTap: () => { fireHaptic(HAPTIC_TICK); this.applyFilter('all'); }
              })
              FilterChipPill({
                palette: this.palette,
                label: this.filterChipLabel('direct'),
                active: this.filterMode === 'direct',
                onTap: () => { fireHaptic(HAPTIC_TICK); this.applyFilter('direct'); }
              })
              FilterChipPill({
                palette: this.palette,
                label: this.filterChipLabel('stream'),
                active: this.filterMode === 'stream',
                onTap: () => { fireHaptic(HAPTIC_TICK); this.applyFilter('stream'); }
              })
            }.padding({ top: 4 })
          }
          .width('100%')
          .scrollable(ScrollDirection.Horizontal)
          .scrollBar(BarState.Off)
          .edgeEffect(EdgeEffect.Spring)
          .align(Alignment.Start)
        }

        if (this.filteredEntries.length === 0) {
          EmptyStateView({
            palette: this.palette,
            icon: $r('app.media.ic_video'),
            title: this.t('当前页面暂未捕获到媒体资源', 'No media detected on this page'),
            subtitle: this.t('请先在网页内点击播放视频，或点击下方「重新扫描」捕获动态加载的流媒体。', 'Play a video on the page first, or tap "Rescan" below to detect dynamically loaded streams.'),
            compact: true
          })
        } else {
          Column({ space: 8 }) {
            ForEach(this.filteredEntries, (entry: MediaCardEntry) => {
              this.MediaCard(entry)
            }, (entry: MediaCardEntry) => entry.renderKey)
          }.width('100%')
        }

        Row({ space: 8 }) {
          Text(this.items.length > 0
            ? this.t('播放时可一键切为悬浮小窗，边看边刷网页', 'Switch to a floating mini-player while browsing')
            : this.t('直链一键下载，流媒体由内置极简播放器硬解播放', 'One-tap download for direct links; built-in player for streams'))
            .fontSize(11.5).fontColor(this.palette.textSecondary).layoutWeight(1).maxLines(2)
          Button({ type: ButtonType.Capsule, stateEffect: true }) {
            Row({ space: 5 }) {
              Image($r('app.media.ic_refresh')).width(13).height(13).fillColor(this.palette.accent)
              Text(this.t('重新扫描', 'Rescan')).fontSize(12).fontWeight(FontWeight.Medium).fontColor(this.palette.accent)
            }
          }
          .height(32).padding({ left: 11, right: 12 }).backgroundColor(this.palette.accentSoftBg)
          .onClick(() => { fireHaptic(HAPTIC_TICK); this.onRescan(); })
        }.width('100%').padding({ top: 4 }).alignItems(VerticalAlign.Center)
      }.width('100%').padding({ left: 16, right: 16, top: 10 })
    }
  }
}
