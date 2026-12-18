import { BrowserTab, FabPositionMode, RecentlyClosedTab } from '../model/BrowserTypes';
import { buildGridColumnsTemplate, createDefaultLayoutMetrics, LayoutMetrics } from '../model/LayoutMetrics';
import {
  BrowserPalette, fireHaptic, fullPageTransition, HAPTIC_TICK,
  MOTION_EMPHASIS, MOTION_MICRO, MOTION_STANDARD, RADIUS_CARD, resolveHostBadgeColor
} from '../theme/BrowserTheme';
import { UrlHelper } from '../engine/UrlHelper';
import { GripAwarenessService, GripDetectionSource, GripHand } from '../services/GripAwarenessService';
import { TabPreviewCache } from '../services/TabPreviewCache';
import { CircleIconBtn, ConfirmDialog, EmptyStateView, SearchFilterBar } from './OverlayPrimitives';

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
  private crossedCloseThreshold: boolean = false;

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

  @Builder
  private StatusBadge(label: string, fg: string, bg: string) {
    Text(label).fontSize(9.5).fontWeight(FontWeight.Medium).fontColor(fg)
      .padding({ left: 6, right: 6, top: 2, bottom: 2 }).borderRadius(8).backgroundColor(bg)
  }

  @Builder
  private StatusIconBadge(icon: Resource, label: string, fg: string, bg: string) {
    Row({ space: 3 }) {
      Image(icon).width(10).height(10).fillColor(fg)
      Text(label).fontSize(9.5).fontWeight(FontWeight.Medium).fontColor(fg)
    }.padding({ left: 6, right: 6, top: 2, bottom: 2 }).borderRadius(8).backgroundColor(bg).alignItems(VerticalAlign.Center)
  }

  build() {
    Column() {
      // Compact tab header with live Favicon + title + close button
      Row({ space: 7 }) {
        Stack({ alignContent: Alignment.Center }) {
          if (this.isIncognito) {
            Image($r('app.media.ic_incognito')).width(13).height(13).fillColor(this.palette.accent)
          } else if (this.isNewTab) {
            Image($r('app.media.ic_molly_logo')).width(18).height(18).borderRadius(5).objectFit(ImageFit.Cover)
          } else if (this.hasFavicon()) {
            Image(TabPreviewCache.getFavicon(this.tabId)!).width(16).height(16).borderRadius(4).objectFit(ImageFit.Contain)
          } else {
            Text(UrlHelper.getMonogram(this.title, this.url)).fontSize(11).fontWeight(FontWeight.Bold).fontColor(this.palette.onAccent)
          }
        }.width(22).height(22).borderRadius(6)
          .backgroundColor(this.isIncognito ? this.palette.accentSoftBg
            : (this.isNewTab || this.hasFavicon() ? Color.Transparent : resolveHostBadgeColor(this.url, this.palette.isDark)))

        Text(this.title.length > 0 ? this.title : '新标签页')
          .fontSize(12.5).fontWeight(FontWeight.Medium).fontColor(this.palette.textPrimary)
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)

        CircleIconBtn({ icon: $r('app.media.ic_close'), iconColor: this.palette.textSecondary, btnSize: 32, iconSize: 14, onTap: () => this.onClose() })
      }.width('100%').height(38).padding({ left: 9, right: 4 }).alignItems(VerticalAlign.Center)
        .backgroundColor(this.isActive ? this.palette.accentSoftBg : this.palette.cardBg)

      Divider().strokeWidth(0.5).color(this.palette.divider)

      // Preview Viewport Area
      Stack({ alignContent: Alignment.BottomStart }) {
        if (this.hasLivePreview()) {
          Image(TabPreviewCache.getPreview(this.tabId)!).width('100%').height('100%').objectFit(ImageFit.Cover)
            .interpolation(ImageInterpolation.Medium).backgroundColor(this.palette.pageBg)
          Column().width('100%').height(52)
            .linearGradient({ direction: GradientDirection.Bottom, colors: [['#00000000', 0.0], ['#99000000', 1.0]] })
            .hitTestBehavior(HitTestMode.None)
          Row({ space: 5 }) {
            Text(UrlHelper.formatDisplayHost(this.url)).fontSize(10.5).fontWeight(FontWeight.Medium).fontColor('#F1F3F4')
              .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
            if (this.isActive) { this.StatusBadge('当前', this.palette.onAccent, this.palette.accent) }
            if (this.isSleeping) { this.StatusBadge('休眠', '#A8E6CF', '#991E2924') }
            if (this.isDesktopMode) { this.StatusBadge('桌面', '#D2E3FC', '#991E2A3A') }
            if (this.isMuted) { Image($r('app.media.ic_volume_off')).width(13).height(13).fillColor('#F1F3F4') }
          }.width('100%').padding({ left: 8, right: 8, bottom: 7 }).alignItems(VerticalAlign.Center)
        } else if (this.isNewTab) {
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
              }.width('80%').height(24).padding({ left: 9, right: 9 }).borderRadius(12).backgroundColor(this.palette.omniboxBg).alignItems(VerticalAlign.Center)
            }
            if (this.isActive) { this.StatusBadge('当前', this.palette.accent, this.palette.accentSoftBg) }
          }.width('100%').height('100%').justifyContent(FlexAlign.Center).alignItems(HorizontalAlign.Center)
            .padding({ left: 8, right: 8, bottom: 8 }).backgroundColor(this.palette.pageBg)
        } else if (this.isIncognito) {
          Column({ space: 8 }) {
            Stack({ alignContent: Alignment.Center }) {
              Image($r('app.media.ic_incognito')).width(24).height(24).fillColor(this.palette.accent)
            }.width(46).height(46).borderRadius(23).backgroundColor(this.palette.accentSoftBg)
            Text(UrlHelper.formatDisplayHost(this.url)).fontSize(12).fontWeight(FontWeight.Medium)
              .fontColor(this.palette.textPrimary).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
            Text('无痕页面已隐藏预览').fontSize(10).fontColor(this.palette.textSecondary)
          }.width('100%').height('100%').justifyContent(FlexAlign.Center).alignItems(HorizontalAlign.Center)
            .padding({ left: 10, right: 10, bottom: 8 }).backgroundColor(this.palette.pageBg)
        } else {
          Column({ space: 8 }) {
            Stack({ alignContent: Alignment.Center }) {
              if (this.hasFavicon()) {
                Image(TabPreviewCache.getFavicon(this.tabId)!).width(26).height(26).borderRadius(6).objectFit(ImageFit.Contain)
              } else {
                Text(UrlHelper.getMonogram(this.title, this.url)).fontSize(24).fontWeight(FontWeight.Bold)
                  .fontColor(resolveHostBadgeColor(this.url, this.palette.isDark))
              }
            }.width(48).height(48).borderRadius(24).backgroundColor(this.palette.chipBg)
            Text(UrlHelper.formatDisplayHost(this.url)).fontSize(11.5).fontColor(this.palette.textSecondary)
              .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
            Row({ space: 5 }) {
              if (this.isActive) { this.StatusBadge('当前', this.palette.accent, this.palette.accentSoftBg) }
              if (this.isSleeping) { this.StatusIconBadge($r('app.media.ic_bolt'), '已休眠', this.palette.success, this.palette.successSoftBg) }
              if (this.isDesktopMode) { this.StatusBadge('桌面版', this.palette.accent, this.palette.accentSoftBg) }
            }
          }.width('100%').height('100%').justifyContent(FlexAlign.Center).alignItems(HorizontalAlign.Center)
            .padding({ left: 10, right: 10, bottom: 10 }).backgroundColor(this.palette.pageBg)
        }
      }.width('100%').layoutWeight(1).clip(true)
    }
    .width('100%').height(this.cardHeight).borderRadius(RADIUS_CARD).backgroundColor(this.palette.cardBg).clip(true)
    .border({ width: this.isActive ? 2.4 : 0.8, color: this.isActive ? this.palette.accent : this.palette.cardBorder })
    .shadow({ radius: this.isActive ? 14 : 6, color: this.palette.shadowColor, offsetX: 0, offsetY: 3 })
    .translate({ x: this.dragX })
    .rotate({ angle: Math.max(-8, Math.min(8, this.dragX * 0.04)) })
    .opacity(Math.max(0.22, 1 - Math.abs(this.dragX) / 185))
    .animation(this.isSwiping ? { duration: 0 } : { duration: MOTION_STANDARD, curve: Curve.FastOutSlowIn })
    .onClick(() => { if (Math.abs(this.dragX) < 6) { this.onSelect(); } })
    .gesture(
      PanGesture({ direction: PanDirection.Horizontal, distance: 12 })
        .onActionStart(() => { this.isSwiping = true; this.crossedCloseThreshold = false; })
        .onActionUpdate((e: GestureEvent) => {
          if (!e) { return; }
          this.dragX = Math.max(-220, Math.min(220, e.offsetX));
          const reached = Math.abs(this.dragX) >= 84;
          if (reached && !this.crossedCloseThreshold) { this.crossedCloseThreshold = true; fireHaptic(HAPTIC_TICK); }
          else if (!reached && this.crossedCloseThreshold) { this.crossedCloseThreshold = false; }
        })
        .onActionEnd((e: GestureEvent) => {
          this.isSwiping = false; this.crossedCloseThreshold = false;
          const dx = e ? e.offsetX : this.dragX;
          if (Math.abs(dx) >= 84) { this.dragX = dx > 0 ? 240 : -240; this.onClose(); }
          else { this.dragX = 0; }
        })
        .onActionCancel(() => { this.isSwiping = false; this.crossedCloseThreshold = false; this.dragX = 0; })
    )
  }
}

@Component
export struct TabSwitcherOverlay {
  @Prop palette: BrowserPalette;
  @Prop bottomAvoidHeight: number = 16;
  @Prop tabs: BrowserTab[] = [];
  @Prop recentlyClosedTabs: RecentlyClosedTab[] = [];
  @Prop activeTabId: string = '';
  @Prop showingIncognito: boolean = false;
  @Prop fabPositionMode: FabPositionMode = FabPositionMode.AUTO_GRIP;
  @Prop effectiveHand: GripHand = 'right';
  @Prop smartAdaptiveLayout: boolean = true;
  @Prop detectionSource: GripDetectionSource = 'default';
  @Prop layout: LayoutMetrics = createDefaultLayoutMetrics();
  @Prop uiRevision: number = 0;

  @State confirmCloseAll: boolean = false;
  @State confirmClearRecent: boolean = false;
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
  onRegisterBack: (handler: (() => boolean) | undefined) => void = () => {};

  aboutToAppear(): void { this.onRegisterBack(() => this.handleInternalBack()); }
  aboutToDisappear(): void { this.onRegisterBack(undefined); }

  private handleInternalBack(): boolean {
    if (this.confirmCloseAll) { this.confirmCloseAll = false; return true; }
    if (this.confirmClearRecent) { this.confirmClearRecent = false; return true; }
    if (this.showRecentlyClosed) { this.showRecentlyClosed = false; return true; }
    if (this.showSearch || this.searchText.length > 0) { this.showSearch = false; this.searchText = ''; return true; }
    return false;
  }

  private isLeftDock(): boolean {
    if (this.fabPositionMode === FabPositionMode.LEFT) { return true; }
    if (this.fabPositionMode === FabPositionMode.RIGHT) { return false; }
    return this.smartAdaptiveLayout && this.effectiveHand === 'left';
  }

  private getGripBadgeText(): string {
    const form = GripAwarenessService.getFormFactorLabel(this.layout.formFactor);
    if (this.fabPositionMode === FabPositionMode.LEFT) { return `${form} · 固定左下角`; }
    if (this.fabPositionMode === FabPositionMode.RIGHT) { return `${form} · 固定右下角`; }
    if (!this.smartAdaptiveLayout) { return `${form} · 默认右下角`; }
    return `${form} · ${GripAwarenessService.getSourceLabel(this.detectionSource)} · ${this.effectiveHand === 'left' ? '左手 · 左下' : '右手 · 右下'}`;
  }

  private cycleFabMode(): void {
    if (this.fabPositionMode === FabPositionMode.AUTO_GRIP) {
      this.onChangeFabMode(this.effectiveHand === 'left' ? FabPositionMode.RIGHT : FabPositionMode.LEFT);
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
        Image($r('app.media.ic_add')).width(22).height(22).fillColor(this.palette.onAccent)
        Text('新建').fontSize(14).fontWeight(FontWeight.Medium).fontColor(this.palette.onAccent)
      }.padding({ left: 16, right: 18 }).alignItems(VerticalAlign.Center)
    }.height(52).borderRadius(26).backgroundColor(this.palette.accent)
      .shadow({ radius: 20, color: this.palette.shadowColor, offsetX: 0, offsetY: 6 })
      .onClick(() => this.onNewTab(this.showingIncognito))
  }

  @Builder
  private GroupSegmentDock() {
    Row({ space: 4 }) {
      Row({ space: 5 }) {
        Text(`${this.getGroupCount(false)}`).fontSize(12).fontWeight(FontWeight.Bold).fontColor(!this.showingIncognito ? this.palette.accent : this.palette.textSecondary)
        Text('标签').fontSize(13).fontWeight(!this.showingIncognito ? FontWeight.Medium : FontWeight.Normal).fontColor(!this.showingIncognito ? this.palette.accent : this.palette.textSecondary)
      }.height(40).padding({ left: 14, right: 14 }).borderRadius(20).backgroundColor(!this.showingIncognito ? this.palette.accentSoftBg : Color.Transparent)
        .animation({ duration: MOTION_MICRO, curve: Curve.FastOutSlowIn }).onClick(() => { this.searchText = ''; this.onSwitchGroup(false); })

      Row({ space: 5 }) {
        Image($r('app.media.ic_incognito')).width(15).height(15).fillColor(this.showingIncognito ? this.palette.accent : this.palette.textSecondary)
        Text(`无痕 ${this.getGroupCount(true)}`).fontSize(13).fontWeight(this.showingIncognito ? FontWeight.Medium : FontWeight.Normal)
          .fontColor(this.showingIncognito ? this.palette.accent : this.palette.textSecondary)
      }.height(40).padding({ left: 12, right: 14 }).borderRadius(20).backgroundColor(this.showingIncognito ? this.palette.accentSoftBg : Color.Transparent)
        .animation({ duration: MOTION_MICRO, curve: Curve.FastOutSlowIn }).onClick(() => { this.searchText = ''; this.onSwitchGroup(true); })

      CircleIconBtn({ icon: $r('app.media.ic_close'), iconColor: this.palette.iconPrimary, btnSize: 40, iconSize: 18, onTap: () => this.onDismiss() })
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
                Image($r('app.media.ic_history')).width(14).height(14).fillColor(this.showRecentlyClosed ? this.palette.accent : this.palette.textSecondary)
                Text(`最近 ${this.recentlyClosedTabs.length}`).fontSize(12).fontColor(this.showRecentlyClosed ? this.palette.accent : this.palette.textSecondary)
              }.padding({ left: 9, right: 10 })
            }.height(34).borderRadius(17).backgroundColor(this.showRecentlyClosed ? this.palette.accentSoftBg : this.palette.chipBg)
              .onClick(() => { this.showRecentlyClosed = !this.showRecentlyClosed; })
          }

          if (this.getGroupCount(this.showingIncognito) >= 2 && this.getGroupCount(this.showingIncognito) < 4) {
            CircleIconBtn({
              icon: $r('app.media.ic_search'), iconColor: this.showSearch ? this.palette.accent : this.palette.iconPrimary,
              btnBg: this.showSearch ? this.palette.accentSoftBg : this.palette.chipBg, btnSize: 34, iconSize: 17,
              onTap: () => { this.showSearch = !this.showSearch; if (!this.showSearch) { this.searchText = ''; } }
            })
          }

          if (this.getGroupCount(this.showingIncognito) > 0) {
            Button({ type: ButtonType.Normal, stateEffect: true }) {
              Row({ space: 4 }) {
                Image($r('app.media.ic_delete')).width(15).height(15).fillColor(this.palette.textSecondary)
                Text('清空').fontSize(12).fontColor(this.palette.textSecondary)
              }.padding({ left: 10, right: 12 })
            }.height(34).borderRadius(17).backgroundColor(this.palette.chipBg).onClick(() => { this.confirmCloseAll = true; })
          }
        }.width('100%').constraintSize({ maxWidth: this.layout.settingsMaxWidth })
          .padding({ left: 16, right: 16, top: 10, bottom: 10 }).alignItems(VerticalAlign.Center)

        if (this.isSearchBarVisible()) {
          SearchFilterBar({
            palette: this.palette, value: this.searchText, placeholder: '搜索已打开的标签页...',
            maxWidth: this.layout.settingsMaxWidth, onChange: (v: string) => { this.searchText = v; }
          })
        }

        Divider().strokeWidth(0.5).color(this.palette.divider)

        if (this.showRecentlyClosed && !this.showingIncognito && this.recentlyClosedTabs.length > 0) {
          Column() {
            Column({ space: 6 }) {
              Row() {
                Text('最近关闭的标签页（点击一键恢复）').fontSize(12).fontWeight(FontWeight.Medium).fontColor(this.palette.textSecondary).layoutWeight(1)
                Text('清空').fontSize(12).fontWeight(FontWeight.Medium).fontColor(this.palette.danger).padding({ left: 8, right: 4, top: 2, bottom: 2 })
                  .onClick(() => {
                    if (this.recentlyClosedTabs.length > 1) { this.confirmClearRecent = true; }
                    else { this.showRecentlyClosed = false; this.onClearRecentlyClosed(); }
                  })
              }.width('100%').padding({ left: 16, right: 16, top: 8 })
              Scroll() {
                Row({ space: 8 }) {
                  ForEach(this.recentlyClosedTabs, (item: RecentlyClosedTab) => {
                    Row({ space: 6 }) {
                      Image($r('app.media.ic_history')).width(13).height(13).fillColor(this.palette.accent)
                      Text(UrlHelper.displayTitle(item.title, item.url, item.url)).fontSize(12).fontColor(this.palette.textPrimary)
                        .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).constraintSize({ maxWidth: 136 })
                    }.padding({ left: 10, right: 12, top: 7, bottom: 7 }).borderRadius(16)
                      .backgroundColor(this.palette.cardBg).border({ width: 0.6, color: this.palette.divider })
                      .onClick(() => { if (this.recentlyClosedTabs.length <= 1) { this.showRecentlyClosed = false; } this.onRestoreClosedTab(item); })
                  }, (item: RecentlyClosedTab) => `${item.id}_${item.closedAt}`)
                }.padding({ left: 14, right: 14, bottom: 10 })
              }.scrollable(ScrollDirection.Horizontal).scrollBar(BarState.Off).width('100%')
            }.width('100%').constraintSize({ maxWidth: this.layout.settingsMaxWidth })
          }.width('100%').alignItems(HorizontalAlign.Center).backgroundColor(this.palette.surfaceElevated)
            .border({ width: { bottom: 0.5 }, color: this.palette.divider }).transition(fullPageTransition())
        }

        if (this.getGroupCount(this.showingIncognito) === 0) {
          Column() {
            EmptyStateView({
              palette: this.palette, icon: this.showingIncognito ? $r('app.media.ic_incognito') : $r('app.media.ic_globe'),
              title: this.showingIncognito ? '暂无无痕标签页' : '暂无打开的标签页',
              subtitle: '点击底部「新建」按钮即可快速打开新窗口'
            })
          }.width('100%').layoutWeight(1).padding({ bottom: 64 })
        } else if (this.getFilteredTabs().length === 0) {
          Column() {
            EmptyStateView({ palette: this.palette, icon: $r('app.media.ic_search'), title: '未找到匹配的标签页', subtitle: '换个关键词试试' })
          }.width('100%').layoutWeight(1).padding({ bottom: 64 })
        } else {
          Grid() {
            ForEach(this.getFilteredTabs(), (tab: BrowserTab) => {
              GridItem() {
                SwipeableTabCard({
                  palette: this.palette, tabId: tab.id, title: tab.title, url: tab.url,
                  isNewTab: tab.isNewTab, isIncognito: tab.isIncognito, isSleeping: tab.isSleeping,
                  isDesktopMode: tab.isDesktopMode, isMuted: tab.isMuted, isActive: tab.id === this.activeTabId,
                  cardHeight: this.layout.tabCardHeight, previewRevision: TabPreviewCache.getRevision(tab.id),
                  onSelect: () => this.onSelectTab(tab.id), onClose: () => this.onCloseTab(tab.id)
                })
              }
            }, (tab: BrowserTab) => `${tab.id}_${tab.title}_${tab.isSleeping}_${tab.isDesktopMode}_${tab.isMuted}_${tab.id === this.activeTabId}_${TabPreviewCache.getRevision(tab.id)}_${this.layout.tabCardHeight}_${this.uiRevision}_${this.palette.isDark}`)
          }.columnsTemplate(buildGridColumnsTemplate(this.layout.tabGridColumns)).columnsGap(12).rowsGap(12)
            .padding({ left: this.layout.horizontalPadding, right: this.layout.horizontalPadding, top: 12, bottom: 96 + Math.max(10, this.bottomAvoidHeight) })
            .layoutWeight(1).width('100%')
        }
      }.width('100%').height('100%').alignItems(HorizontalAlign.Center).backgroundColor(this.palette.pageBg)

      Row({ space: 10 }) {
        if (this.isLeftDock()) {
          this.NewTabFab()
          Blank()
          this.GroupSegmentDock()
        } else {
          this.GroupSegmentDock()
          Blank()
          this.NewTabFab()
        }
      }.width('100%').constraintSize({ maxWidth: this.layout.settingsMaxWidth })
        .padding({ left: 14, right: 14, bottom: Math.max(10, this.bottomAvoidHeight) })
        .alignItems(VerticalAlign.Center).animation({ duration: MOTION_EMPHASIS, curve: Curve.FastOutSlowIn })

      if (this.confirmCloseAll) {
        ConfirmDialog({
          palette: this.palette, title: this.showingIncognito ? '关闭所有无痕标签页？' : '关闭所有标签页？',
          message: this.showingIncognito
            ? `将关闭全部 ${this.getGroupCount(true)} 个无痕标签页，并清除本次无痕会话数据。`
            : `将关闭全部 ${this.getGroupCount(false)} 个标签页，未保存的表单内容将会丢失。`,
          confirmLabel: '确认关闭', danger: true,
          onCancel: () => { this.confirmCloseAll = false; },
          onConfirm: () => { this.confirmCloseAll = false; this.onCloseAllInGroup(this.showingIncognito); }
        })
      }

      if (this.confirmClearRecent) {
        ConfirmDialog({
          palette: this.palette, title: '清空最近关闭的标签页？',
          message: `将清除全部 ${this.recentlyClosedTabs.length} 条最近关闭记录，清除后无法一键恢复。`,
          confirmLabel: '确认清空', danger: true,
          onCancel: () => { this.confirmClearRecent = false; },
          onConfirm: () => { this.confirmClearRecent = false; this.showRecentlyClosed = false; this.onClearRecentlyClosed(); }
        })
      }
    }
    .width('100%').height('100%').backgroundColor(this.palette.pageBg)
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
    .transition(fullPageTransition())
  }
}
