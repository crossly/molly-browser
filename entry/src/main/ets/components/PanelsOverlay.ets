import { BookmarkItem, BrowserSettings, createDefaultSettings, HistoryItem } from '../model/BrowserTypes';
import { createDefaultLayoutMetrics, LayoutMetrics } from '../model/LayoutMetrics';
import { BrowserPalette } from '../theme/BrowserTheme';
import { UrlHelper } from '../engine/UrlHelper';
import { SettingsPanel } from './SettingsPanel';
import { GripDetectionSource, GripHand, ScreenFormFactor } from '../services/GripAwarenessService';

export enum ActivePanelType { NONE = 'none', BOOKMARKS = 'bookmarks', HISTORY = 'history', SETTINGS = 'settings' }

@Component
export struct PanelsOverlay {
  @Prop palette: BrowserPalette;
  @Prop panelType: ActivePanelType = ActivePanelType.NONE;
  @Prop topAvoidHeight: number = 36;
  @Prop bottomAvoidHeight: number = 16;
  @Prop bookmarks: BookmarkItem[] = [];
  @Prop history: HistoryItem[] = [];
  @Prop settings: BrowserSettings = createDefaultSettings();
  @Prop detectedHand: GripHand = 'right';
  @Prop gripSource: GripDetectionSource = 'default';
  @Prop formFactor: ScreenFormFactor = 'wide_phone';
  @Prop layout: LayoutMetrics = createDefaultLayoutMetrics();

  @State filterText: string = '';
  @State confirmAction: string = '';

  onDismiss: () => void = () => {};
  onOpenUrl: (url: string) => void = () => {};
  onDeleteBookmark: (id: string) => void = () => {};
  onDeleteHistoryItem: (id: string) => void = () => {};
  onClearHistory: () => void = () => {};
  onClearCacheAndCookies: () => void = () => {};
  onCopyUserAgent: (ua: string) => void = () => {};
  onOpenPerformanceCenter: () => void = () => {};
  onOpenPrivacyPolicy: () => void = () => {};
  onUpdateSettings: (next: BrowserSettings) => void = () => {};

  private title(): string {
    return this.panelType === ActivePanelType.BOOKMARKS ? '书签' : (this.panelType === ActivePanelType.HISTORY ? '历史记录' : 'Molly 设置');
  }

  private filteredBookmarks(): BookmarkItem[] {
    const q = this.filterText.trim().toLowerCase();
    return q.length === 0 ? this.bookmarks : this.bookmarks.filter((i: BookmarkItem) => i.title.toLowerCase().includes(q) || i.url.toLowerCase().includes(q));
  }

  private filteredHistory(): HistoryItem[] {
    const q = this.filterText.trim().toLowerCase();
    return q.length === 0 ? this.history : this.history.filter((i: HistoryItem) => i.title.toLowerCase().includes(q) || i.url.toLowerCase().includes(q));
  }

  @Builder
  private SearchBox(ph: string) {
    Row({ space: 8 }) {
      Image($r('app.media.ic_search')).width(16).height(16).fillColor(this.palette.textSecondary).margin({ left: 12 })
      TextInput({ text: this.filterText, placeholder: ph })
        .fontSize(14).fontColor(this.palette.textPrimary).placeholderColor(this.palette.textSecondary)
        .backgroundColor(Color.Transparent).layoutWeight(1).height(38).onChange((v: string) => { this.filterText = v; })
      if (this.filterText.length > 0) {
        Button({ type: ButtonType.Circle, stateEffect: true }) {
          Image($r('app.media.ic_close')).width(15).height(15).fillColor(this.palette.textSecondary)
        }.width(28).height(28).margin({ right: 6 }).backgroundColor(Color.Transparent).onClick(() => { this.filterText = ''; })
      }
    }.width('92%').height(40).borderRadius(20).backgroundColor(this.palette.omniboxBg).margin({ top: 12, bottom: 8 })
  }

  @Builder
  private EmptyBlock(icon: Resource, msg: string) {
    Column({ space: 10 }) {
      Image(icon).width(38).height(38).fillColor(this.palette.textSecondary)
      Text(msg).fontSize(15).fontColor(this.palette.textSecondary)
    }.width('100%').layoutWeight(1).justifyContent(FlexAlign.Center)
  }

  @Builder
  private UrlListRow(title: string, url: string, isBookmark: boolean, onDel: () => void) {
    Row({ space: 12 }) {
      Stack({ alignContent: Alignment.Center }) {
        if (isBookmark) {
          Text(UrlHelper.getMonogram(title, url)).fontSize(14).fontWeight(FontWeight.Bold).fontColor('#FFFFFF')
        } else {
          Image($r('app.media.ic_globe')).width(18).height(18).fillColor(this.palette.textSecondary)
        }
      }.width(36).height(36).borderRadius(18).backgroundColor(isBookmark ? UrlHelper.getAccentForHost(url) : this.palette.chipBg)

      Column({ space: 2 }) {
        Text(title.length > 0 ? title : UrlHelper.formatDisplayHost(url))
          .fontSize(15).fontColor(this.palette.textPrimary).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(url).fontSize(12).fontColor(this.palette.textSecondary).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
      }.alignItems(HorizontalAlign.Start).layoutWeight(1)

      Button({ type: ButtonType.Circle, stateEffect: true }) {
        Image($r('app.media.ic_close')).width(16).height(16).fillColor(this.palette.textSecondary)
      }.width(32).height(32).backgroundColor(Color.Transparent).onClick(() => onDel())
    }.width('100%').padding({ left: 16, right: 12, top: 12, bottom: 12 }).onClick(() => { this.onDismiss(); this.onOpenUrl(url); })
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      Column() {
        Row({ space: 8 }) {
          Button({ type: ButtonType.Circle, stateEffect: true }) {
            Image($r('app.media.ic_back')).width(20).height(20).fillColor(this.palette.iconPrimary)
          }.width(38).height(38).backgroundColor(Color.Transparent).onClick(() => this.onDismiss())
          Text(this.title()).fontSize(19).fontWeight(FontWeight.Bold).fontColor(this.palette.textPrimary).layoutWeight(1)
          if (this.panelType === ActivePanelType.HISTORY && this.history.length > 0) {
            Button('清空').height(32).fontSize(13).fontColor(this.palette.danger).backgroundColor(Color.Transparent)
              .onClick(() => { this.confirmAction = 'clear_history'; })
          }
        }.width('100%').height(54).padding({ left: 8, right: 12 }).alignItems(VerticalAlign.Center)

        Divider().strokeWidth(0.5).color(this.palette.divider)

        if (this.panelType === ActivePanelType.BOOKMARKS) {
          Column() {
            this.SearchBox('搜索书签...')
            if (this.filteredBookmarks().length === 0) { this.EmptyBlock($r('app.media.ic_bookmarks'), '暂无书签') }
            else {
              List() {
                ForEach(this.filteredBookmarks(), (item: BookmarkItem) => {
                  ListItem() { this.UrlListRow(item.title, item.url, true, () => this.onDeleteBookmark(item.id)) }
                }, (i: BookmarkItem) => i.id)
              }.layoutWeight(1).width('100%').padding({ bottom: this.bottomAvoidHeight + 16 })
                .divider({ strokeWidth: 0.5, color: this.palette.divider, startMargin: 64, endMargin: 16 })
            }
          }.layoutWeight(1).width('100%')
        } else if (this.panelType === ActivePanelType.HISTORY) {
          Column() {
            this.SearchBox('搜索历史记录...')
            if (this.filteredHistory().length === 0) { this.EmptyBlock($r('app.media.ic_history'), '暂无浏览历史') }
            else {
              List() {
                ForEach(this.filteredHistory(), (item: HistoryItem) => {
                  ListItem() { this.UrlListRow(item.title, item.url, false, () => this.onDeleteHistoryItem(item.id)) }
                }, (i: HistoryItem) => i.id)
              }.layoutWeight(1).width('100%').padding({ bottom: this.bottomAvoidHeight + 16 })
                .divider({ strokeWidth: 0.5, color: this.palette.divider, startMargin: 64, endMargin: 16 })
            }
          }.layoutWeight(1).width('100%')
        } else if (this.panelType === ActivePanelType.SETTINGS) {
          SettingsPanel({
            palette: this.palette, settings: this.settings, bottomAvoidHeight: this.bottomAvoidHeight,
            detectedHand: this.detectedHand, gripSource: this.gripSource, formFactor: this.formFactor, layout: this.layout,
            onUpdateSettings: (next: BrowserSettings) => this.onUpdateSettings(next),
            onOpenPerformanceCenter: () => { this.onDismiss(); this.onOpenPerformanceCenter(); },
            onOpenPrivacyPolicy: () => { this.onOpenPrivacyPolicy(); },
            onCopyUserAgent: (ua: string) => this.onCopyUserAgent(ua),
            onRequestClearCache: () => { this.confirmAction = 'clear_cache'; }
          })
        }
      }.width('100%').height('100%')

      if (this.confirmAction.length > 0) {
        Column() {
          Column({ space: 14 }) {
            Text(this.confirmAction === 'clear_history' ? '清空所有历史记录？' : '清除缓存与 Cookie？')
              .fontSize(17).fontWeight(FontWeight.Medium).fontColor(this.palette.textPrimary)
            Text(this.confirmAction === 'clear_history' ? '清空后将无法恢复已保存的浏览历史记录。' : '将清除所有网页磁盘缓存与网站 Cookie，已登录网站需要重新登录。')
              .fontSize(14).lineHeight(20).fontColor(this.palette.textSecondary)
            Row({ space: 10 }) {
              Blank()
              Button('取消').height(36).fontSize(14).fontColor(this.palette.textSecondary).backgroundColor(Color.Transparent)
                .onClick(() => { this.confirmAction = ''; })
              Button('确认清除').height(36).fontSize(14).fontColor('#FFFFFF').backgroundColor(this.palette.danger).borderRadius(18).padding({ left: 16, right: 16 })
                .onClick(() => {
                  const a = this.confirmAction; this.confirmAction = '';
                  if (a === 'clear_history') { this.onClearHistory(); } else { this.onClearCacheAndCookies(); }
                })
            }.width('100%')
          }.width('84%').constraintSize({ maxWidth: 360 }).padding(20).borderRadius(20).backgroundColor(this.palette.surfaceElevated)
            .shadow({ radius: 24, color: this.palette.shadowColor, offsetX: 0, offsetY: 8 })
        }.width('100%').height('100%').justifyContent(FlexAlign.Center).alignItems(HorizontalAlign.Center)
          .backgroundColor(this.palette.scrim).onClick(() => { this.confirmAction = ''; })
      }
    }
    .width('100%').height('100%')
    .backgroundColor(this.palette.pageBg)
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
    .transition(TransitionEffect.OPACITY.animation({ duration: 180, curve: Curve.FastOutSlowIn }))
  }
}
