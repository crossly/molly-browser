import { MediaSniffer, SniffedMediaItem } from '../engine/MediaSniffer';
import { UrlHelper } from '../engine/UrlHelper';
import { createDefaultLayoutMetrics, LayoutMetrics } from '../model/LayoutMetrics';
import { BrowserPalette, fireHaptic, HAPTIC_TICK, RADIUS_CARD, RADIUS_ICON_BOX } from '../theme/BrowserTheme';
import { BottomSheetShell, CircleIconBtn, EmptyStateView, FilterChipPill } from './OverlayPrimitives';

type MediaFilterMode = 'all' | 'direct' | 'stream';

@Component
struct SniffedMediaCard {
  @Prop palette: BrowserPalette;
  @Consume('msItems') @Watch('syncItem') allItems: SniffedMediaItem[];
  @Prop @Watch('syncItem') itemKey: string = '';

  @State curItem: SniffedMediaItem | null = null;
  @State curTitle: string = '';
  @State curMetaLine: string = '';
  @State curExpired: boolean = false;
  @State curHost: string = '';
  @State curDirectDownloadable: boolean = false;

  onPlay: (item: SniffedMediaItem) => void = () => {};
  onDownload: (item: SniffedMediaItem) => void = () => {};
  onCopyUrl: (url: string) => void = () => {};

  aboutToAppear(): void {
    this.syncItem();
  }

  private syncItem(): void {
    for (let i = 0; i < this.allItems.length; i++) {
      if (this.allItems[i].normalizedKey === this.itemKey) {
        const found = this.allItems[i];
        this.curItem = found;
        this.curTitle = MediaSniffer.resolveDisambiguatedTitle(found, this.allItems, i);
        this.curMetaLine = MediaSniffer.formatMetaLine(found);
        this.curExpired = MediaSniffer.isPossiblyExpired(found);
        this.curHost = UrlHelper.formatDisplayHost(found.url);
        this.curDirectDownloadable = MediaSniffer.isDirectDownloadable(found);
        return;
      }
    }
    this.curItem = null;
    this.curTitle = '';
    this.curMetaLine = '';
    this.curExpired = false;
    this.curHost = '';
    this.curDirectDownloadable = false;
  }

  build() {
    Column() {
      if (this.curItem !== null) {
        Row({ space: 10 }) {
          Stack({ alignContent: Alignment.Center }) {
            Image(this.curItem!.kind === 'audio' ? $r('app.media.ic_volume_on') : $r('app.media.ic_video'))
              .width(18).height(18)
              .fillColor(this.curItem!.isDrmProtected ? this.palette.textSecondary : this.palette.accent)
            if (this.curItem!.posterUrl.length > 0 && this.curItem!.kind !== 'audio') {
              Image(this.curItem!.posterUrl)
                .width('100%').height('100%').objectFit(ImageFit.Cover)
            }
          }
          .width(this.curItem!.posterUrl.length > 0 && this.curItem!.kind !== 'audio' ? 52 : 38)
          .height(38).borderRadius(RADIUS_ICON_BOX).clip(true)
          .backgroundColor(this.curItem!.isDrmProtected ? this.palette.chipBg : this.palette.accentSoftBg)

          Column({ space: 3 }) {
            Text(this.curTitle)
              .fontSize(14).fontWeight(FontWeight.Medium).fontColor(this.palette.textPrimary)
              .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
            Row({ space: 6 }) {
              Text(this.curMetaLine)
                .fontSize(11.5).fontColor(this.curItem!.isDrmProtected ? this.palette.textSecondary : this.palette.accent)
                .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).flexShrink(1)
              if (this.curExpired) {
                Text('链接可能已过期')
                  .fontSize(10).fontWeight(FontWeight.Medium).fontColor(this.palette.warning)
                  .padding({ left: 6, right: 6, top: 1, bottom: 1 }).borderRadius(6).backgroundColor(this.palette.warningSoftBg)
                  .maxLines(1).flexShrink(0)
              }
            }.width('100%').alignItems(VerticalAlign.Center)
            Text(this.curHost)
              .fontSize(11).fontColor(this.palette.textSecondary).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          }.alignItems(HorizontalAlign.Start).layoutWeight(1)

          if (this.curItem!.isDrmProtected) {
            Text('受保护')
              .fontSize(11).fontWeight(FontWeight.Medium).fontColor(this.palette.textSecondary)
              .padding({ left: 10, right: 10, top: 6, bottom: 6 }).borderRadius(14).backgroundColor(this.palette.chipBg)
          } else if (this.curDirectDownloadable) {
            Row({ space: 6 }) {
              CircleIconBtn({
                icon: $r('app.media.ic_play'), iconColor: this.palette.accent,
                btnBg: this.palette.accentSoftBg, btnSize: 34, iconSize: 16,
                onTap: () => { if (this.curItem !== null) { fireHaptic(HAPTIC_TICK); this.onPlay(this.curItem); } }
              })
              Button('下载')
                .height(34).fontSize(12.5).fontWeight(FontWeight.Medium)
                .fontColor(this.palette.onAccent).backgroundColor(this.palette.accent)
                .borderRadius(17).padding({ left: 13, right: 13 })
                .onClick(() => { if (this.curItem !== null) { fireHaptic(HAPTIC_TICK); this.onDownload(this.curItem); } })
              CircleIconBtn({
                icon: $r('app.media.ic_copy'), iconColor: this.palette.iconPrimary,
                btnBg: this.palette.chipBg, btnSize: 34, iconSize: 16,
                onTap: () => { if (this.curItem !== null) { this.onCopyUrl(this.curItem.url); } }
              })
            }.alignItems(VerticalAlign.Center)
          } else {
            Row({ space: 6 }) {
              Button('播放')
                .height(34).fontSize(12.5).fontWeight(FontWeight.Medium)
                .fontColor(this.palette.onAccent).backgroundColor(this.palette.accent)
                .borderRadius(17).padding({ left: 14, right: 14 })
                .onClick(() => { if (this.curItem !== null) { fireHaptic(HAPTIC_TICK); this.onPlay(this.curItem); } })
              CircleIconBtn({
                icon: $r('app.media.ic_copy'), iconColor: this.palette.iconPrimary,
                btnBg: this.palette.chipBg, btnSize: 34, iconSize: 16,
                onTap: () => { if (this.curItem !== null) { this.onCopyUrl(this.curItem.url); } }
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
    }.width('100%')
  }
}

@Component
export struct MediaSniffSheet {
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

  @Provide('msItems') providedItems: SniffedMediaItem[] = [];
  @State filterMode: MediaFilterMode = 'all';
  @State directCount: number = 0;
  @State streamCount: number = 0;
  @State filteredItems: SniffedMediaItem[] = [];

  aboutToAppear(): void {
    this.syncFilter();
  }

  private syncFilter(): void {
    this.providedItems = this.items.slice();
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
    if (mode === 'all') {
      this.filteredItems = this.items.slice();
      return;
    }
    this.filteredItems = this.items.filter((item: SniffedMediaItem) =>
      mode === 'stream' ? MediaSniffer.isStreamKind(item.kind) : !MediaSniffer.isStreamKind(item.kind)
    );
  }

  private subtitleText(): string {
    if (this.items.length === 0) {
      return '暂未检测到媒体，点播网页视频后将自动识别';
    }
    const hostPrefix = this.currentPageHost.length > 0 ? `${this.currentPageHost} · ` : '';
    return `${hostPrefix}已嗅探到 ${this.items.length} 个资源`;
  }

  private filterChipLabel(mode: MediaFilterMode): string {
    if (mode === 'direct') { return `直链可下载 (${this.directCount})`; }
    if (mode === 'stream') { return `流媒体播放 (${this.streamCount})`; }
    return `全部 (${this.items.length})`;
  }

  @State private closeSeq: number = 0;

  build() {
    BottomSheetShell({
      palette: this.palette,
      maxWidth: this.layout.sheetMaxWidth,
      title: '网页媒体嗅探',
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
          .align(Alignment.Start)
        }

        if (this.filteredItems.length === 0) {
          EmptyStateView({
            palette: this.palette,
            icon: $r('app.media.ic_video'),
            title: '当前页面暂未捕获到媒体资源',
            subtitle: '请先在网页内点击播放视频，或点击下方「重新扫描」捕获动态加载的流媒体。',
            compact: true
          })
        } else {
          Column({ space: 8 }) {
            ForEach(this.filteredItems, (item: SniffedMediaItem) => {
              SniffedMediaCard({
                palette: this.palette,
                itemKey: item.normalizedKey,
                onPlay: (m: SniffedMediaItem) => {
                  if (!m.isDrmProtected) {
                    if (this.closeSeq > 0) { return; }
                    this.closeSeq++;
                  }
                  this.onPlay(m);
                },
                onDownload: (m: SniffedMediaItem) => {
                  if (!m.isDrmProtected) {
                    if (this.closeSeq > 0) { return; }
                    this.closeSeq++;
                  }
                  this.onDownload(m);
                },
                onCopyUrl: (u: string) => this.onCopyUrl(u)
              })
            }, (item: SniffedMediaItem) => item.normalizedKey)
          }.width('100%')
        }

        Row({ space: 8 }) {
          Text(this.items.length > 0 ? '播放时可一键切为悬浮小窗，边看边刷网页' : '直链一键下载，流媒体由内置极简播放器硬解播放')
            .fontSize(11.5).fontColor(this.palette.textSecondary).layoutWeight(1).maxLines(2)
          Button({ type: ButtonType.Capsule, stateEffect: true }) {
            Row({ space: 5 }) {
              Image($r('app.media.ic_refresh')).width(13).height(13).fillColor(this.palette.accent)
              Text('重新扫描').fontSize(12).fontWeight(FontWeight.Medium).fontColor(this.palette.accent)
            }
          }
          .height(32).padding({ left: 11, right: 12 }).backgroundColor(this.palette.accentSoftBg)
          .onClick(() => { fireHaptic(HAPTIC_TICK); this.onRescan(); })
        }.width('100%').padding({ top: 4 }).alignItems(VerticalAlign.Center)
      }.width('100%').padding({ left: 16, right: 16, top: 10 })
    }
  }
}
