import { isBottomToolbar, ToolbarPosition } from '../model/BrowserTypes';
import { ENABLE_MEDIA_SNIFFER } from 'BuildProfile';
import { mediaSnifferText } from 'entry/ets/channel/MediaChannel';
import { createDefaultLayoutMetrics, LayoutMetrics } from '../model/LayoutMetrics';
import { BrowserPalette, fastMotion, MOTION_MICRO } from '../theme/BrowserTheme';
import { I18n, trLang } from '../theme/I18n';
import { AnchoredPopoverShell, CircleIconBtn, NativeDialogHandle } from './OverlayPrimitives';

@Component
struct OverflowMenuRow {
  @Prop palette: BrowserPalette;
  @Prop icon?: Resource = undefined;
  @Prop symbol?: Resource = undefined;
  @Prop title: string = '';
  @Prop subtitle: string = '';
  @Prop accentIcon: boolean = false;
  onTap: () => void = () => {};

  build() {
    Row({ space: 14 }) {
      Stack({ alignContent: Alignment.Center }) {
        if (this.symbol !== undefined) {
          SymbolGlyph(this.symbol)
            .fontSize(18)
            .fontColor([this.accentIcon ? this.palette.accent : this.palette.iconPrimary])
        } else if (this.icon !== undefined) {
          Image(this.icon)
            .width(20)
            .height(20)
            .fillColor(this.accentIcon ? this.palette.accent : this.palette.iconPrimary)
        }
      }.width(20).height(20)
      Column({ space: 2 }) {
        Text(this.title).fontSize(15).fontWeight(FontWeight.Medium).fontColor(this.palette.textPrimary)
        if (this.subtitle.length > 0) {
          Text(this.subtitle).fontSize(11).fontColor(this.palette.textSecondary).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        }
      }.alignItems(HorizontalAlign.Start).layoutWeight(1)
    }.width('100%').padding({ left: 16, right: 16, top: 11, bottom: 11 }).alignItems(VerticalAlign.Center)
      .onClick(() => this.onTap())
  }
}

@Component
struct OverflowQuickStripButton {
  @Prop palette: BrowserPalette;
  @Prop icon?: Resource = undefined;
  @Prop symbol?: Resource = undefined;
  @Prop active: boolean = false;
  @Prop isEnabled: boolean = true;
  onTap: () => void = () => {};

  build() {
    CircleIconBtn({
      icon: this.icon,
      symbol: this.symbol,
      iconColor: !this.isEnabled ? this.palette.iconDisabled : (this.active ? this.palette.accent : this.palette.iconPrimary),
      btnBg: this.active && this.isEnabled ? this.palette.accentSoftBg : 'transparent',
      btnSize: 38, iconSize: 19, isEnabled: this.isEnabled,
      onTap: () => this.onTap()
    })
  }
}

@Component
export struct OverflowMenu {
  @StorageProp('windowWidthVp') windowWidthVp: number = 0;
  @StorageProp('reducedMotion') reducedMotion: boolean = false;
  @StorageProp('appIsZh') isZh: boolean = I18n.isZh();
  @Prop palette: BrowserPalette;
  @Prop toolbarPosition: ToolbarPosition = ToolbarPosition.BOTTOM;
  @Prop topMargin: number = 0;
  @Prop bottomMargin: number = 66;
  @Prop startPad: number = 10;
  @Prop endPad: number = 10;
  @Prop isNewTab: boolean = true;
  @Prop isBookmarked: boolean = false;
  @Prop isDesktopMode: boolean = false;
  @Prop isReaderMode: boolean = false;
  @Prop activeDownloadCount: number = 0;
  @Prop offlineCount: number = 0;
  @Prop mediaSnifferEnabled: boolean = false;
  @Prop sniffedMediaCount: number = 0;
  @Prop anchorLeft: boolean = false;
  @Prop layout: LayoutMetrics = createDefaultLayoutMetrics();

  onDismiss: () => void = () => {};
  onNewTab: () => void = () => {};
  onNewIncognitoTab: () => void = () => {};
  onToggleBookmark: () => void = () => {};
  onToggleDesktopMode: () => void = () => {};
  onToggleReaderMode: () => void = () => {};
  onAddToSpeedDial: () => void = () => {};
  onReload: () => void = () => {};
  onOpenBookmarks: () => void = () => {};
  onOpenHistory: () => void = () => {};
  onOpenDownloads: () => void = () => {};
  onOpenOfflinePages: () => void = () => {};
  onSaveOfflinePage: () => void = () => {};
  onOpenFindInPage: () => void = () => {};
  onCopyUrl: () => void = () => {};
  onSharePage: () => void = () => {};
  onOpenMediaSniff: () => void = () => {};
  onOpenSettings: () => void = () => {};

  private readonly dialogHandle: NativeDialogHandle = new NativeDialogHandle();
  private closing: boolean = false;

  aboutToAppear(): void {
    this.closing = false;
  }

  private t(zh: string, en: string): string { return trLang(this.isZh, zh, en); }

  private runAction(action: () => void): void {
    if (this.closing) { return; }
    this.closing = true;
    this.dialogHandle.closeNow();
    action();
  }

  private resolveDialogWidth(): number {
    const preferred = this.layout.overflowMenuWidth;
    if (this.windowWidthVp > 24) {
      return Math.min(preferred, Math.round(this.windowWidthVp - 24));
    }
    return preferred;
  }

  private resolveDialogAlignment(): DialogAlignment {
    if (!isBottomToolbar(this.toolbarPosition) && this.toolbarPosition !== ToolbarPosition.SIDE_FLOATING) {
      return this.anchorLeft ? DialogAlignment.TopStart : DialogAlignment.TopEnd;
    }
    return this.anchorLeft ? DialogAlignment.BottomStart : DialogAlignment.BottomEnd;
  }

  private resolveDialogOffsetX(): number {
    const menuWidth = this.resolveDialogWidth();
    const basePad = this.anchorLeft ? this.startPad : this.endPad;
    let horizontalPad = basePad;
    if (this.toolbarPosition === ToolbarPosition.SIDE_FLOATING) {
      // Clear the 46vp side dock (14vp edge margin + 46vp dock).
      const desired = basePad + 60;
      const maxPad = this.windowWidthVp > 0
        ? Math.max(basePad, Math.round(this.windowWidthVp - menuWidth - 12))
        : desired;
      horizontalPad = Math.min(desired, maxPad);
    }
    return this.anchorLeft ? horizontalPad : -horizontalPad;
  }

  private resolveDialogOffsetY(): number {
    const isTop = !isBottomToolbar(this.toolbarPosition) && this.toolbarPosition !== ToolbarPosition.SIDE_FLOATING;
    return isTop ? this.topMargin : -this.bottomMargin;
  }

  build() {
    AnchoredPopoverShell({
      palette: this.palette,
      geometryKey: this.toolbarPosition,
      topMargin: this.topMargin,
      bottomMargin: this.bottomMargin,
      dialogWidth: this.resolveDialogWidth(),
      alignment: this.resolveDialogAlignment(),
      offsetX: this.resolveDialogOffsetX(),
      offsetY: this.resolveDialogOffsetY(),
      dialogHandle: this.dialogHandle,
      onDismiss: () => this.onDismiss()
    }) {
      Row() {
        OverflowQuickStripButton({
          palette: this.palette,
          symbol: this.isBookmarked ? $r('sys.symbol.star_fill') : $r('sys.symbol.star'),
          active: this.isBookmarked, isEnabled: !this.isNewTab,
          onTap: () => this.runAction(() => this.onToggleBookmark())
        })
        OverflowQuickStripButton({
          palette: this.palette,
          icon: $r('app.media.ic_share'),
          active: false, isEnabled: !this.isNewTab,
          onTap: () => this.runAction(() => this.onSharePage())
        })
        OverflowQuickStripButton({
          palette: this.palette,
          symbol: $r('sys.symbol.rectangle_on_rectangle'),
          active: false, isEnabled: !this.isNewTab,
          onTap: () => this.runAction(() => this.onCopyUrl())
        })
        OverflowQuickStripButton({
          palette: this.palette,
          icon: $r('app.media.ic_desktop'),
          active: this.isDesktopMode, isEnabled: !this.isNewTab,
          onTap: () => this.runAction(() => this.onToggleDesktopMode())
        })
        OverflowQuickStripButton({
          palette: this.palette,
          symbol: $r('sys.symbol.arrow_clockwise'),
          active: false, isEnabled: !this.isNewTab,
          onTap: () => this.runAction(() => this.onReload())
        })
      }.width('100%').justifyContent(FlexAlign.SpaceAround)
        .padding({ left: 8, right: 8, top: 8, bottom: 8 }).backgroundColor(this.palette.glassOmniboxBg)
        .animation(fastMotion(MOTION_MICRO, this.reducedMotion))

      Divider().strokeWidth(0.5).color(this.palette.divider)
      OverflowMenuRow({
        palette: this.palette, symbol: $r('sys.symbol.plus'), title: this.t('新标签页', 'New tab'), subtitle: '', accentIcon: false,
        onTap: () => this.runAction(() => this.onNewTab())
      })
      OverflowMenuRow({
        palette: this.palette, icon: $r('app.media.ic_incognito'), title: this.t('新建无痕标签页', 'New incognito tab'), subtitle: '', accentIcon: false,
        onTap: () => this.runAction(() => this.onNewIncognitoTab())
      })

      Divider().strokeWidth(0.5).color(this.palette.divider)
      OverflowMenuRow({
        palette: this.palette, symbol: $r('sys.symbol.bookmark'), title: this.t('书签', 'Bookmarks'), subtitle: '', accentIcon: false,
        onTap: () => this.runAction(() => this.onOpenBookmarks())
      })
      OverflowMenuRow({
        palette: this.palette, symbol: $r('sys.symbol.clock'), title: this.t('历史记录', 'History'), subtitle: '', accentIcon: false,
        onTap: () => this.runAction(() => this.onOpenHistory())
      })
      OverflowMenuRow({
        palette: this.palette, symbol: $r('sys.symbol.arrow_down_circle'), title: this.t('下载内容', 'Downloads'),
        subtitle: this.activeDownloadCount > 0 ? this.t(`${this.activeDownloadCount} 个任务下载中`, `${this.activeDownloadCount} active`) : '',
        accentIcon: this.activeDownloadCount > 0,
        onTap: () => this.runAction(() => this.onOpenDownloads())
      })
      OverflowMenuRow({
        palette: this.palette, symbol: $r('sys.symbol.doc_text'), title: this.t('离线网页', 'Offline pages'),
        subtitle: this.offlineCount > 0 ? this.t(`已保存 ${this.offlineCount} 篇可无网阅读`, `${this.offlineCount} saved for offline reading`) : '',
        accentIcon: false,
        onTap: () => this.runAction(() => this.onOpenOfflinePages())
      })

      if (!this.isNewTab) {
        Divider().strokeWidth(0.5).color(this.palette.divider)
        if (ENABLE_MEDIA_SNIFFER) {
          if (this.mediaSnifferEnabled) {
            OverflowMenuRow({
              palette: this.palette, symbol: $r('sys.symbol.play_fill'), title: mediaSnifferText('overflow_title', 0, this.isZh),
              subtitle: mediaSnifferText('overflow_sub', this.sniffedMediaCount, this.isZh),
              accentIcon: this.sniffedMediaCount > 0,
              onTap: () => this.runAction(() => this.onOpenMediaSniff())
            })
          }
        }
        OverflowMenuRow({
          palette: this.palette, symbol: $r('sys.symbol.book'),
          title: this.isReaderMode ? this.t('退出阅读模式', 'Exit reader mode') : this.t('进入阅读模式', 'Reader mode'),
          subtitle: this.t('提取正文，去除杂乱排版', 'Clean article view without clutter'), accentIcon: this.isReaderMode,
          onTap: () => this.runAction(() => this.onToggleReaderMode())
        })
        OverflowMenuRow({
          palette: this.palette, symbol: $r('sys.symbol.arrow_down_to_line'), title: this.t('保存离线网页', 'Save offline page'),
          subtitle: this.t('归档本页内容，无网也能随时打开', 'Archive page to read without internet'), accentIcon: false,
          onTap: () => this.runAction(() => this.onSaveOfflinePage())
        })
        OverflowMenuRow({
          palette: this.palette, symbol: $r('sys.symbol.magnifyingglass'), title: this.t('在页面中查找', 'Find in page'),
          subtitle: '', accentIcon: false,
          onTap: () => this.runAction(() => this.onOpenFindInPage())
        })
        OverflowMenuRow({
          palette: this.palette, symbol: $r('sys.symbol.plus_square'), title: this.t('添加到主页快捷方式', 'Add to home shortcuts'),
          subtitle: '', accentIcon: false,
          onTap: () => this.runAction(() => this.onAddToSpeedDial())
        })
      }

      Divider().strokeWidth(0.5).color(this.palette.divider)
      OverflowMenuRow({
        palette: this.palette, symbol: $r('sys.symbol.gearshape'), title: this.t('设置', 'Settings'),
        subtitle: '', accentIcon: false,
        onTap: () => this.runAction(() => this.onOpenSettings())
      })
    }
  }
}
