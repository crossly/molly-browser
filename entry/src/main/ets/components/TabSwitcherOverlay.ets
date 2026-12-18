import { BrowserTab, FabPositionMode, RecentlyClosedTab } from '../model/BrowserTypes';
import { buildGridColumnsTemplate, createDefaultLayoutMetrics, LayoutMetrics } from '../model/LayoutMetrics';
import { BrowserPalette } from '../theme/BrowserTheme';
import { UrlHelper } from '../engine/UrlHelper';
import { GripAwarenessService, GripDetectionSource, GripHand, ScreenFormFactor } from '../services/GripAwarenessService';
import { TabPreviewCache } from '../services/TabPreviewCache';

@Component
struct SwipeableTabCard {
  @Prop palette: BrowserPalette;
  @Prop tabId: string = '';
  @Prop title: string = '新标签页';
  @Prop url: string = '';
  @Prop isNewTab: boolean = true;
  @Prop isIncognito: boolean = false;
  @Prop isSleeping: boolean = false;
  @Prop isDesktopMode: boolean = false;
  @Prop isMuted: boolean = false;
  @Prop isActive: boolean = false;
  @Prop cardHeight: number = 220;
  @Prop previewRevision: number = 0;

  @State dragX: number = 0;
  @State isSwiping: boolean = false;

  onSelect: () => void = () => {};
  onClose: () => void = () => {};

  private hasLivePreview(): boolean {
    const _r = this.previewRevision;
    return _r >= 0 && !this.isNewTab && !this.isIncognito && TabPreviewCache.hasPreview(this.tabId);
  }

  private hasFavicon(): boolean {
    const _r = this.previewRevision;
    return _r >= 0 && !this.isIncognito && TabPreviewCache.getFavicon(this.tabId) !== null;
  }

  build() {
    Column() {
      // Chrome-style compact tab header with live Favicon + title + close button
      Row({ space: 7 }) {
        Stack({ alignContent: Alignment.Center }) {
          if (this.isIncognito) {
            Image($r('app.media.ic_incognito')).width(13).height(13).fillColor(this.palette.accent)
          } else if (this.isNewTab) {
            Image($r('app.media.ic_molly_logo')).width(18).height(18).borderRadius(5).objectFit(ImageFit.Cover)
          } else if (this.hasFavicon()) {
            Image(TabPreviewCache.getFavicon(this.tabId)!).width(16).height(16).borderRadius(4).objectFit(ImageFit.Contain)
          } else {
            Text(UrlHelper.getMonogram(this.title, this.url)).fontSize(11).fontWeight(FontWeight.Bold).fontColor('#FFFFFF')
          }
        }
        .width(22).height(22).borderRadius(6)
        .backgroundColor(this.isIncognito ? this.palette.accentSoftBg
          : (this.isNewTab || this.hasFavicon() ? Color.Transparent : UrlHelper.getAccentForHost(this.url)))

        Text(this.title.length > 0 ? this.title : '新标签页')
          .fontSize(12.5).fontWeight(FontWeight.Medium).fontColor(this.palette.textPrimary)
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)

        Button({ type: ButtonType.Circle, stateEffect: true }) {
          Image($r('app.media.ic_close')).width(14).height(14).fillColor(this.palette.textSecondary)
        }.width(28).height(28).backgroundColor(Color.Transparent).onClick(() => this.onClose())
      }
      .width('100%').height(38).padding({ left: 9, right: 5 }).alignItems(VerticalAlign.Center)
      .backgroundColor(this.isActive ? this.palette.accentSoftBg : this.palette.cardBg)

      Divider().strokeWidth(0.5).color(this.palette.divider)

      // Preview Viewport Area
      Stack({ alignContent: Alignment.BottomStart }) {
        if (this.hasLivePreview()) {
          // Real rendered webpage snapshot captured from ArkWeb top viewport (edge-to-edge Cover)
          Image(TabPreviewCache.getPreview(this.tabId)!)
            .width('100%')
            .height('100%')
            .objectFit(ImageFit.Cover)
            .interpolation(ImageInterpolation.Medium)
            .backgroundColor(this.palette.pageBg)

          // Subtle bottom gradient scrim so domain + status pills stay legible on any website
          Column()
            .width('100%').height(52)
            .linearGradient({
              direction: GradientDirection.Bottom,
              colors: [['#00000000', 0.0], ['#99000000', 1.0]]
            })
            .hitTestBehavior(HitTestMode.None)

          Row({ space: 5 }) {
            Text(UrlHelper.formatDisplayHost(this.url))
              .fontSize(10.5).fontWeight(FontWeight.Medium).fontColor('#F1F3F4')
              .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
            if (this.isActive) {
              Text('当前').fontSize(9.5).fontWeight(FontWeight.Medium).fontColor('#FFFFFF')
                .padding({ left: 6, right: 6, top: 2, bottom: 2 }).borderRadius(8).backgroundColor(this.palette.accent)
            }
            if (this.isSleeping) {
              Text('休眠').fontSize(9.5).fontColor('#A8E6CF')
                .padding({ left: 6, right: 6, top: 2, bottom: 2 }).borderRadius(8).backgroundColor('#991E2924')
            }
            if (this.isDesktopMode) {
              Text('桌面').fontSize(9.5).fontColor('#D2E3FC')
                .padding({ left: 6, right: 6, top: 2, bottom: 2 }).borderRadius(8).backgroundColor('#991E2A3A')
            }
            if (this.isMuted) {
              Image($r('app.media.ic_volume_off')).width(13).height(13).fillColor('#F1F3F4')
            }
          }
          .width('100%').padding({ left: 8, right: 8, bottom: 7 }).alignItems(VerticalAlign.Center)
        } else if (this.isNewTab) {
          // Mini Molly New Tab Preview Card
          Column({ space: 8 }) {
            if (this.isIncognito) {
              Stack({ alignContent: Alignment.Center }) {
                Image($r('app.media.ic_incognito')).width(24).height(24).fillColor(this.palette.accent)
              }.width(44).height(44).borderRadius(22).backgroundColor(this.palette.accentSoftBg)
              Text('无痕新标签页').fontSize(12).fontColor(this.palette.textSecondary)
            } else {
              Image($r('app.media.ic_molly_logo')).width(38).height(38).borderRadius(11).objectFit(ImageFit.Cover)
              Row({ space: 5 }) {
                Image($r('app.media.ic_search')).width(11).height(11).fillColor(this.palette.textSecondary)
                Text('搜索或输入网址').fontSize(10).fontColor(this.palette.textSecondary)
              }
              .width('80%').height(24).padding({ left: 9, right: 9 }).borderRadius(12)
              .backgroundColor(this.palette.omniboxBg).alignItems(VerticalAlign.Center)
            }
            if (this.isActive) {
              Text('当前').fontSize(10).fontWeight(FontWeight.Medium).fontColor(this.palette.accent)
                .padding({ left: 7, right: 7, top: 2, bottom: 2 }).borderRadius(9).backgroundColor(this.palette.accentSoftBg)
            }
          }
          .width('100%').height('100%').justifyContent(FlexAlign.Center).alignItems(HorizontalAlign.Center)
          .padding({ left: 8, right: 8, bottom: 8 }).backgroundColor(this.palette.pageBg)
        } else if (this.isIncognito) {
          // Privacy-shielded Incognito card (never exposes thumbnail)
          Column({ space: 8 }) {
            Stack({ alignContent: Alignment.Center }) {
              Image($r('app.media.ic_incognito')).width(24).height(24).fillColor(this.palette.accent)
            }.width(46).height(46).borderRadius(23).backgroundColor(this.palette.accentSoftBg)
            Text(UrlHelper.formatDisplayHost(this.url)).fontSize(12).fontWeight(FontWeight.Medium)
              .fontColor(this.palette.textPrimary).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
            Text('无痕页面已隐藏预览').fontSize(10).fontColor(this.palette.textSecondary)
          }
          .width('100%').height('100%').justifyContent(FlexAlign.Center).alignItems(HorizontalAlign.Center)
          .padding({ left: 10, right: 10, bottom: 8 }).backgroundColor(this.palette.pageBg)
        } else {
          // Fallback card (e.g. restored sleeping tab before first render)
          Column({ space: 8 }) {
            Stack({ alignContent: Alignment.Center }) {
              if (this.hasFavicon()) {
                Image(TabPreviewCache.getFavicon(this.tabId)!).width(26).height(26).borderRadius(6).objectFit(ImageFit.Contain)
              } else {
                Text(UrlHelper.getMonogram(this.title, this.url)).fontSize(24).fontWeight(FontWeight.Bold)
                  .fontColor(UrlHelper.getAccentForHost(this.url))
              }
            }.width(48).height(48).borderRadius(24).backgroundColor(this.palette.chipBg)
            Text(UrlHelper.formatDisplayHost(this.url)).fontSize(11.5)
              .fontColor(this.palette.textSecondary).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
            Row({ space: 5 }) {
              if (this.isActive) {
                Text('当前').fontSize(10).fontWeight(FontWeight.Medium).fontColor(this.palette.accent)
                  .padding({ left: 7, right: 7, top: 2, bottom: 2 }).borderRadius(9).backgroundColor(this.palette.accentSoftBg)
              }
              if (this.isSleeping) {
                Row({ space: 3 }) {
                  Image($r('app.media.ic_bolt')).width(10).height(10).fillColor(this.palette.success)
                  Text('已休眠').fontSize(10).fontColor(this.palette.success)
                }.padding({ left: 7, right: 7, top: 2, bottom: 2 }).borderRadius(9).backgroundColor(this.palette.chipBg)
              }
              if (this.isDesktopMode) {
                Text('桌面版').fontSize(10).fontColor(this.palette.accent)
                  .padding({ left: 7, right: 7, top: 2, bottom: 2 }).borderRadius(9).backgroundColor(this.palette.accentSoftBg)
              }
            }
          }
          .width('100%').height('100%').justifyContent(FlexAlign.Center).alignItems(HorizontalAlign.Center)
          .padding({ left: 10, right: 10, bottom: 10 }).backgroundColor(this.palette.pageBg)
        }
      }
      .width('100%').layoutWeight(1).clip(true)
    }
    .width('100%').height(this.cardHeight).borderRadius(18).backgroundColor(this.palette.cardBg).clip(true)
    .border({ width: this.isActive ? 2.4 : 0.8, color: this.isActive ? this.palette.accent : this.palette.cardBorder })
    .shadow({ radius: this.isActive ? 14 : 6, color: this.palette.shadowColor, offsetX: 0, offsetY: 3 })
    .translate({ x: this.dragX })
    .rotate({ angle: Math.max(-8, Math.min(8, this.dragX * 0.04)) })
    .opacity(Math.max(0.22, 1 - Math.abs(this.dragX) / 185))
    .animation(this.isSwiping ? { duration: 0 } : { duration: 200, curve: Curve.FastOutSlowIn })
    .onClick(() => { if (Math.abs(this.dragX) < 6) { this.onSelect(); } })
    .gesture(
      PanGesture({ direction: PanDirection.Horizontal, distance: 12 })
        .onActionStart(() => { this.isSwiping = true; })
        .onActionUpdate((e: GestureEvent) => {
          if (!e) { return; }
          this.dragX = Math.max(-220, Math.min(220, e.offsetX));
        })
        .onActionEnd((e: GestureEvent) => {
          this.isSwiping = false;
          const dx = e ? e.offsetX : this.dragX;
          if (Math.abs(dx) >= 84) {
            this.dragX = dx > 0 ? 240 : -240;
            this.onClose();
          } else {
            this.dragX = 0;
          }
        })
        .onActionCancel(() => { this.isSwiping = false; this.dragX = 0; })
    )
  }
}

@Component
export struct TabSwitcherOverlay {
  @Prop palette: BrowserPalette;
  @Prop topAvoidHeight: number = 36;
  @Prop bottomAvoidHeight: number = 16;
  @Prop tabs: BrowserTab[] = [];
  @Prop recentlyClosedTabs: RecentlyClosedTab[] = [];
  @Prop activeTabId: string = '';
  @Prop showingIncognito: boolean = false;
  @Prop fabPositionMode: FabPositionMode = FabPositionMode.AUTO_GRIP;
  @Prop detectedHand: GripHand = 'right';
  @Prop detectionSource: GripDetectionSource = 'default';
  @Prop formFactor: ScreenFormFactor = 'wide_phone';
  @Prop isFoldExpanded: boolean = false;
  @Prop layout: LayoutMetrics = createDefaultLayoutMetrics();
  @Prop uiRevision: number = 0;

  @State confirmCloseAll: boolean = false;
  @State showSearch: boolean = false;
  @State showRecentlyClosed: boolean = false;
  @State searchText: string = '';

  onSelectTab: (tabId: string) => void = () => {};
  onCloseTab: (tabId: string) => void = () => {};
  onNewTab: (incognito: boolean) => void = () => {};
  onCloseAllInGroup: (incognito: boolean) => void = () => {};
  onSwitchGroup: (incognito: boolean) => void = () => {};
  onChangeFabMode: (mode: FabPositionMode) => void = () => {};
  onRestoreClosedTab: (item: RecentlyClosedTab) => void = () => {};
  onClearRecentlyClosed: () => void = () => {};
  onDismiss: () => void = () => {};

  private getEffectiveHand(): GripHand {
    if (this.fabPositionMode === FabPositionMode.LEFT) { return 'left'; }
    return this.fabPositionMode === FabPositionMode.RIGHT ? 'right' : this.detectedHand;
  }

  private getGripBadgeText(): string {
    const form = GripAwarenessService.getFormFactorLabel(this.formFactor);
    if (this.fabPositionMode === FabPositionMode.LEFT) { return `${form} · 固定左下角`; }
    if (this.fabPositionMode === FabPositionMode.RIGHT) { return `${form} · 固定右下角`; }
    return `${form} · ${GripAwarenessService.getSourceLabel(this.detectionSource)} · ${this.detectedHand === 'left' ? '左手 · 左下' : '右手 · 右下'}`;
  }

  private cycleFabMode(): void {
    if (this.fabPositionMode === FabPositionMode.AUTO_GRIP) {
      this.onChangeFabMode(this.detectedHand === 'left' ? FabPositionMode.RIGHT : FabPositionMode.LEFT);
    } else {
      this.onChangeFabMode(this.fabPositionMode === FabPositionMode.LEFT ? FabPositionMode.RIGHT : FabPositionMode.AUTO_GRIP);
    }
  }

  private getFilteredTabs(): BrowserTab[] {
    const _rev = this.uiRevision;
    const q = this.searchText.trim().toLowerCase();
    const res: BrowserTab[] = [];
    for (let i = 0; i < this.tabs.length; i++) {
      const t = this.tabs[i];
      if (t.isIncognito !== this.showingIncognito) { continue; }
      if (q.length > 0 && t.title.toLowerCase().indexOf(q) < 0 && t.url.toLowerCase().indexOf(q) < 0) { continue; }
      res.push(t);
    }
    return _rev >= 0 ? res : res;
  }

  private getGroupCount(incognito: boolean): number {
    let n = 0;
    for (let i = 0; i < this.tabs.length; i++) { if (this.tabs[i].isIncognito === incognito) { n++; } }
    return n;
  }

  private isSearchBarVisible(): boolean {
    return this.showSearch || this.getGroupCount(this.showingIncognito) >= 4;
  }

  @Builder
  private NewTabFab() {
    Button({ type: ButtonType.Normal, stateEffect: true }) {
      Row({ space: 6 }) {
        Image($r('app.media.ic_add')).width(22).height(22).fillColor('#FFFFFF')
        Text('新建').fontSize(14).fontWeight(FontWeight.Medium).fontColor('#FFFFFF')
      }.padding({ left: 16, right: 18 }).alignItems(VerticalAlign.Center)
    }.height(52).borderRadius(26).backgroundColor(this.palette.accent)
      .shadow({ radius: 20, color: this.palette.shadowColor, offsetX: 0, offsetY: 6 })
      .onClick(() => this.onNewTab(this.showingIncognito))
  }

  @Builder
  private GroupSegmentDock() {
    Row({ space: 4 }) {
      Row({ space: 5 }) {
        Text(`${this.getGroupCount(false)}`).fontSize(12).fontWeight(FontWeight.Bold)
          .fontColor(!this.showingIncognito ? this.palette.accent : this.palette.textSecondary)
        Text('标签').fontSize(13).fontWeight(!this.showingIncognito ? FontWeight.Medium : FontWeight.Normal)
          .fontColor(!this.showingIncognito ? this.palette.accent : this.palette.textSecondary)
      }.height(40).padding({ left: 14, right: 14 }).borderRadius(20)
        .backgroundColor(!this.showingIncognito ? this.palette.accentSoftBg : Color.Transparent)
        .onClick(() => { this.searchText = ''; this.onSwitchGroup(false); })

      Row({ space: 5 }) {
        Image($r('app.media.ic_incognito')).width(15).height(15).fillColor(this.showingIncognito ? this.palette.accent : this.palette.textSecondary)
        Text(`无痕 ${this.getGroupCount(true)}`).fontSize(13).fontWeight(this.showingIncognito ? FontWeight.Medium : FontWeight.Normal)
          .fontColor(this.showingIncognito ? this.palette.accent : this.palette.textSecondary)
      }.height(40).padding({ left: 12, right: 14 }).borderRadius(20)
        .backgroundColor(this.showingIncognito ? this.palette.accentSoftBg : Color.Transparent)
        .onClick(() => { this.searchText = ''; this.onSwitchGroup(true); })

      Button({ type: ButtonType.Circle, stateEffect: true }) {
        Image($r('app.media.ic_close')).width(18).height(18).fillColor(this.palette.iconPrimary)
      }.width(40).height(40).backgroundColor(Color.Transparent).onClick(() => this.onDismiss())
    }.padding(6).height(52).borderRadius(26).backgroundColor(this.palette.floatingBarBg).backgroundBlurStyle(BlurStyle.Thin)
      .border({ width: 0.8, color: this.palette.floatingBorder }).shadow({ radius: 20, color: this.palette.shadowColor, offsetX: 0, offsetY: 6 })
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column() {
        Row({ space: 8 }) {
          Column({ space: 2 }) {
            Text(this.showingIncognito ? '无痕标签页' : '标签页管理').fontSize(20).fontWeight(FontWeight.Bold).fontColor(this.palette.textPrimary)
            Row({ space: 5 }) {
              Image($r('app.media.ic_bolt')).width(12).height(12).fillColor(this.palette.accent)
              Text(this.getGripBadgeText()).fontSize(11).fontColor(this.palette.textSecondary)
            }.padding({ left: 8, right: 9, top: 3, bottom: 3 }).borderRadius(10).backgroundColor(this.palette.chipBg).onClick(() => this.cycleFabMode())
          }.alignItems(HorizontalAlign.Start).layoutWeight(1)

          if (!this.showingIncognito && this.recentlyClosedTabs.length > 0) {
            Button({ type: ButtonType.Normal, stateEffect: true }) {
              Row({ space: 4 }) {
                Image($r('app.media.ic_history')).width(14).height(14)
                  .fillColor(this.showRecentlyClosed ? this.palette.accent : this.palette.textSecondary)
                Text(`最近 ${this.recentlyClosedTabs.length}`).fontSize(12)
                  .fontColor(this.showRecentlyClosed ? this.palette.accent : this.palette.textSecondary)
              }.padding({ left: 9, right: 10 })
            }.height(34).borderRadius(17)
              .backgroundColor(this.showRecentlyClosed ? this.palette.accentSoftBg : this.palette.chipBg)
              .onClick(() => { this.showRecentlyClosed = !this.showRecentlyClosed; })
          }

          if (this.getGroupCount(this.showingIncognito) >= 2 && this.getGroupCount(this.showingIncognito) < 4) {
            Button({ type: ButtonType.Circle, stateEffect: true }) {
              Image($r('app.media.ic_search')).width(17).height(17)
                .fillColor(this.showSearch ? this.palette.accent : this.palette.iconPrimary)
            }.width(34).height(34).backgroundColor(this.showSearch ? this.palette.accentSoftBg : this.palette.chipBg)
              .onClick(() => { this.showSearch = !this.showSearch; if (!this.showSearch) { this.searchText = ''; } })
          }

          if (this.getGroupCount(this.showingIncognito) > 0) {
            Button({ type: ButtonType.Normal, stateEffect: true }) {
              Row({ space: 4 }) {
                Image($r('app.media.ic_delete')).width(15).height(15).fillColor(this.palette.textSecondary)
                Text('清空').fontSize(12).fontColor(this.palette.textSecondary)
              }.padding({ left: 10, right: 12 })
            }.height(34).borderRadius(17).backgroundColor(this.palette.chipBg).onClick(() => { this.confirmCloseAll = true; })
          }
        }.width('100%').padding({ left: 16, right: 16, top: 10, bottom: 10 }).alignItems(VerticalAlign.Center)

        if (this.isSearchBarVisible()) {
          Row({ space: 8 }) {
            Image($r('app.media.ic_search')).width(15).height(15).fillColor(this.palette.textSecondary).margin({ left: 12 })
            TextInput({ text: this.searchText, placeholder: '搜索已打开的标签页...' })
              .fontSize(13.5).fontColor(this.palette.textPrimary).placeholderColor(this.palette.textSecondary)
              .backgroundColor(Color.Transparent).layoutWeight(1).height(36)
              .onChange((v: string) => { this.searchText = v; })
            if (this.searchText.length > 0) {
              Button({ type: ButtonType.Circle, stateEffect: true }) {
                Image($r('app.media.ic_close')).width(14).height(14).fillColor(this.palette.textSecondary)
              }.width(26).height(26).margin({ right: 6 }).backgroundColor(Color.Transparent).onClick(() => { this.searchText = ''; })
            }
          }
          .width('92%').height(38).borderRadius(19).backgroundColor(this.palette.omniboxBg).margin({ bottom: 10 })
        }

        Divider().strokeWidth(0.5).color(this.palette.divider)

        if (this.showRecentlyClosed && !this.showingIncognito && this.recentlyClosedTabs.length > 0) {
          Column({ space: 6 }) {
            Row() {
              Text('最近关闭的标签页（点击一键恢复）').fontSize(12).fontWeight(FontWeight.Medium).fontColor(this.palette.textSecondary).layoutWeight(1)
              Text('清空').fontSize(12).fontColor(this.palette.danger)
                .onClick(() => { this.showRecentlyClosed = false; this.onClearRecentlyClosed(); })
            }.width('100%').padding({ left: 16, right: 16, top: 8 })
            Scroll() {
              Row({ space: 8 }) {
                ForEach(this.recentlyClosedTabs, (item: RecentlyClosedTab) => {
                  Row({ space: 6 }) {
                    Image($r('app.media.ic_history')).width(13).height(13).fillColor(this.palette.accent)
                    Text(item.title.length > 0 ? item.title : UrlHelper.formatDisplayHost(item.url))
                      .fontSize(12).fontColor(this.palette.textPrimary).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
                      .constraintSize({ maxWidth: 136 })
                  }
                  .padding({ left: 10, right: 12, top: 7, bottom: 7 }).borderRadius(16)
                  .backgroundColor(this.palette.cardBg).border({ width: 0.6, color: this.palette.divider })
                  .onClick(() => {
                    if (this.recentlyClosedTabs.length <= 1) { this.showRecentlyClosed = false; }
                    this.onRestoreClosedTab(item);
                  })
                }, (item: RecentlyClosedTab) => `${item.id}_${item.closedAt}`)
              }.padding({ left: 14, right: 14, bottom: 10 })
            }.scrollable(ScrollDirection.Horizontal).scrollBar(BarState.Off).width('100%')
          }.width('100%').backgroundColor(this.palette.surfaceElevated)
            .border({ width: { bottom: 0.5 }, color: this.palette.divider })
        }

        if (this.getGroupCount(this.showingIncognito) === 0) {
          Column({ space: 14 }) {
            Image(this.showingIncognito ? $r('app.media.ic_incognito') : $r('app.media.ic_globe')).width(44).height(44).fillColor(this.palette.textSecondary)
            Text(this.showingIncognito ? '暂无无痕标签页' : '暂无打开的标签页').fontSize(15).fontColor(this.palette.textSecondary)
            Text('点击底部「新建」按钮即可快速打开新窗口').fontSize(12).fontColor(this.palette.textSecondary)
          }.width('100%').layoutWeight(1).padding({ bottom: 96 }).justifyContent(FlexAlign.Center).alignItems(HorizontalAlign.Center)
        } else if (this.getFilteredTabs().length === 0) {
          Column({ space: 10 }) {
            Image($r('app.media.ic_search')).width(36).height(36).fillColor(this.palette.textSecondary)
            Text('未找到匹配的标签页').fontSize(14).fontColor(this.palette.textSecondary)
          }.width('100%').layoutWeight(1).padding({ bottom: 96 }).justifyContent(FlexAlign.Center).alignItems(HorizontalAlign.Center)
        } else {
          Grid() {
            ForEach(this.getFilteredTabs(), (tab: BrowserTab) => {
              GridItem() {
                SwipeableTabCard({
                  palette: this.palette,
                  tabId: tab.id,
                  title: tab.title,
                  url: tab.url,
                  isNewTab: tab.isNewTab,
                  isIncognito: tab.isIncognito,
                  isSleeping: tab.isSleeping,
                  isDesktopMode: tab.isDesktopMode,
                  isMuted: tab.isMuted,
                  isActive: tab.id === this.activeTabId,
                  cardHeight: this.layout.tabCardHeight,
                  previewRevision: TabPreviewCache.getRevision(tab.id),
                  onSelect: () => this.onSelectTab(tab.id),
                  onClose: () => this.onCloseTab(tab.id)
                })
              }
            }, (tab: BrowserTab) => `${tab.id}_${tab.title}_${tab.isSleeping}_${tab.isDesktopMode}_${tab.isMuted}_${tab.id === this.activeTabId}_${TabPreviewCache.getRevision(tab.id)}_${this.layout.tabCardHeight}_${this.uiRevision}`)
          }.columnsTemplate(buildGridColumnsTemplate(this.layout.tabGridColumns))
            .columnsGap(12).rowsGap(12)
            .padding({ left: this.layout.horizontalPadding, right: this.layout.horizontalPadding, top: 12, bottom: 112 })
            .layoutWeight(1).width('100%')
        }
      }.width('100%').height('100%').backgroundColor(this.palette.pageBg)

      Row({ space: 10 }) {
        if (this.getEffectiveHand() === 'left') {
          this.NewTabFab()
          Blank()
          this.GroupSegmentDock()
        } else {
          this.GroupSegmentDock()
          Blank()
          this.NewTabFab()
        }
      }.width('100%').padding({ left: 14, right: 14, bottom: 10 }).alignItems(VerticalAlign.Center)
        .animation({ duration: 280, curve: Curve.FastOutSlowIn })

      if (this.confirmCloseAll) {
        Column() {
          Column({ space: 14 }) {
            Text(this.showingIncognito ? '关闭所有无痕标签页？' : '关闭所有标签页？').fontSize(17).fontWeight(FontWeight.Medium).fontColor(this.palette.textPrimary)
            Text(this.showingIncognito
              ? `将关闭全部 ${this.getGroupCount(true)} 个无痕标签页，并清除本次无痕会话数据。`
              : `将关闭全部 ${this.getGroupCount(false)} 个标签页，未保存的表单内容将会丢失。`).fontSize(14).lineHeight(20).fontColor(this.palette.textSecondary)
            Row({ space: 10 }) {
              Blank()
              Button('取消').height(36).fontSize(14).fontColor(this.palette.textSecondary).backgroundColor(Color.Transparent).onClick(() => { this.confirmCloseAll = false; })
              Button('确认关闭').height(36).fontSize(14).fontColor('#FFFFFF').backgroundColor(this.palette.danger).borderRadius(18).padding({ left: 16, right: 16 })
                .onClick(() => { this.confirmCloseAll = false; this.onCloseAllInGroup(this.showingIncognito); })
            }.width('100%')
          }.width('84%').constraintSize({ maxWidth: 360 }).padding(20).borderRadius(20).backgroundColor(this.palette.surfaceElevated)
            .shadow({ radius: 24, color: this.palette.shadowColor, offsetX: 0, offsetY: 8 }).onClick(() => {})
        }.width('100%').height('100%').justifyContent(FlexAlign.Center).alignItems(HorizontalAlign.Center)
          .backgroundColor(this.palette.scrim).onClick(() => { this.confirmCloseAll = false; })
      }
    }
    .width('100%').height('100%')
    .backgroundColor(this.palette.pageBg)
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
    .transition(TransitionEffect.OPACITY.animation({ duration: 180, curve: Curve.FastOutSlowIn }))
  }
}
