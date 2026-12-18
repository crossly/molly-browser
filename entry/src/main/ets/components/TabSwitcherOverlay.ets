import { BrowserTab, FabPositionMode } from '../model/BrowserTypes';
import { buildGridColumnsTemplate, createDefaultLayoutMetrics, LayoutMetrics } from '../model/LayoutMetrics';
import { BrowserPalette } from '../theme/BrowserTheme';
import { UrlHelper } from '../engine/UrlHelper';
import { GripAwarenessService, GripDetectionSource, GripHand, ScreenFormFactor } from '../services/GripAwarenessService';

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
  @Prop isActive: boolean = false;
  @Prop cardHeight: number = 188;

  @State dragX: number = 0;
  @State isSwiping: boolean = false;

  onSelect: () => void = () => {};
  onClose: () => void = () => {};

  build() {
    Column() {
      Row({ space: 6 }) {
        Stack({ alignContent: Alignment.Center }) {
          if (this.isIncognito) {
            Image($r('app.media.ic_incognito')).width(12).height(12).fillColor(this.palette.accent)
          } else {
            Text(UrlHelper.getMonogram(this.title, this.url)).fontSize(11).fontWeight(FontWeight.Bold).fontColor('#FFFFFF')
          }
        }.width(22).height(22).borderRadius(11)
          .backgroundColor(this.isIncognito ? this.palette.accentSoftBg : UrlHelper.getAccentForHost(this.url))
        Text(this.title.length > 0 ? this.title : '新标签页').fontSize(13).fontWeight(FontWeight.Medium)
          .fontColor(this.palette.textPrimary).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
        Button({ type: ButtonType.Circle, stateEffect: true }) {
          Image($r('app.media.ic_close')).width(14).height(14).fillColor(this.palette.textSecondary)
        }.width(28).height(28).backgroundColor(Color.Transparent).onClick(() => this.onClose())
      }.width('100%').height(40).padding({ left: 10, right: 6 }).alignItems(VerticalAlign.Center)

      Column({ space: 8 }) {
        Stack({ alignContent: Alignment.Center }) {
          Text(this.isNewTab ? 'M' : UrlHelper.getMonogram(this.title, this.url)).fontSize(26).fontWeight(FontWeight.Bold)
            .fontColor(this.isNewTab ? this.palette.accent : UrlHelper.getAccentForHost(this.url))
        }.width(50).height(50).borderRadius(25).backgroundColor(this.palette.chipBg)
        Text(this.isNewTab ? '新标签页' : UrlHelper.formatDisplayHost(this.url)).fontSize(12)
          .fontColor(this.palette.textSecondary).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        Row({ space: 6 }) {
          if (this.isActive) {
            Text('当前').fontSize(10).fontWeight(FontWeight.Medium).fontColor(this.palette.accent)
              .padding({ left: 7, right: 7, top: 3, bottom: 3 }).borderRadius(10).backgroundColor(this.palette.accentSoftBg)
          }
          if (this.isSleeping) {
            Row({ space: 3 }) {
              Image($r('app.media.ic_bolt')).width(11).height(11).fillColor(this.palette.success)
              Text('已休眠').fontSize(10).fontColor(this.palette.success)
            }.padding({ left: 7, right: 7, top: 3, bottom: 3 }).borderRadius(10).backgroundColor(this.palette.chipBg)
          }
          if (this.isDesktopMode) {
            Text('桌面版').fontSize(10).fontColor(this.palette.accent)
              .padding({ left: 7, right: 7, top: 3, bottom: 3 }).borderRadius(10).backgroundColor(this.palette.accentSoftBg)
          }
        }
      }.width('100%').layoutWeight(1).justifyContent(FlexAlign.Center).alignItems(HorizontalAlign.Center)
        .padding({ left: 10, right: 10, bottom: 12 }).borderRadius({ bottomLeft: 16, bottomRight: 16 }).backgroundColor(this.palette.pageBg)
    }
    .width('100%').height(this.cardHeight).borderRadius(18).backgroundColor(this.palette.cardBg).clip(true)
    .border({ width: this.isActive ? 2.4 : 0.8, color: this.isActive ? this.palette.accent : this.palette.cardBorder })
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
  @State containerWidthVp: number = 400;
  onSelectTab: (tabId: string) => void = () => {};
  onCloseTab: (tabId: string) => void = () => {};
  onNewTab: (incognito: boolean) => void = () => {};
  onCloseAllInGroup: (incognito: boolean) => void = () => {};
  onSwitchGroup: (incognito: boolean) => void = () => {};
  onChangeFabMode: (mode: FabPositionMode) => void = () => {};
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
    const res: BrowserTab[] = [];
    for (let i = 0; i < this.tabs.length; i++) {
      if (this.tabs[i].isIncognito === this.showingIncognito) { res.push(this.tabs[i]); }
    }
    return _rev >= 0 ? res : res;
  }

  private getGroupCount(incognito: boolean): number {
    let n = 0;
    for (let i = 0; i < this.tabs.length; i++) { if (this.tabs[i].isIncognito === incognito) { n++; } }
    return n;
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
        .backgroundColor(!this.showingIncognito ? this.palette.accentSoftBg : Color.Transparent).onClick(() => this.onSwitchGroup(false))

      Row({ space: 5 }) {
        Image($r('app.media.ic_incognito')).width(15).height(15).fillColor(this.showingIncognito ? this.palette.accent : this.palette.textSecondary)
        Text(`无痕 ${this.getGroupCount(true)}`).fontSize(13).fontWeight(this.showingIncognito ? FontWeight.Medium : FontWeight.Normal)
          .fontColor(this.showingIncognito ? this.palette.accent : this.palette.textSecondary)
      }.height(40).padding({ left: 12, right: 14 }).borderRadius(20)
        .backgroundColor(this.showingIncognito ? this.palette.accentSoftBg : Color.Transparent).onClick(() => this.onSwitchGroup(true))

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
          if (this.getGroupCount(this.showingIncognito) > 0) {
            Button({ type: ButtonType.Normal, stateEffect: true }) {
              Row({ space: 4 }) {
                Image($r('app.media.ic_delete')).width(15).height(15).fillColor(this.palette.textSecondary)
                Text('清空').fontSize(12).fontColor(this.palette.textSecondary)
              }.padding({ left: 10, right: 12 })
            }.height(34).borderRadius(17).backgroundColor(this.palette.chipBg).onClick(() => { this.confirmCloseAll = true; })
          }
        }.width('100%').padding({ left: 16, right: 16, top: 10, bottom: 12 }).alignItems(VerticalAlign.Center)
        Divider().strokeWidth(0.5).color(this.palette.divider)

        if (this.getGroupCount(this.showingIncognito) === 0) {
          Column({ space: 14 }) {
            Image(this.showingIncognito ? $r('app.media.ic_incognito') : $r('app.media.ic_globe')).width(44).height(44).fillColor(this.palette.textSecondary)
            Text(this.showingIncognito ? '暂无无痕标签页' : '暂无打开的标签页').fontSize(15).fontColor(this.palette.textSecondary)
            Text('点击底部「新建」按钮即可快速打开新窗口').fontSize(12).fontColor(this.palette.textSecondary)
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
                  isActive: tab.id === this.activeTabId,
                  cardHeight: this.layout.tabCardHeight,
                  onSelect: () => this.onSelectTab(tab.id),
                  onClose: () => this.onCloseTab(tab.id)
                })
              }
            }, (tab: BrowserTab) => `${tab.id}_${tab.title}_${tab.isSleeping}_${tab.isDesktopMode}_${tab.id === this.activeTabId}_${this.layout.tabCardHeight}_${this.uiRevision}`)
          }.columnsTemplate(buildGridColumnsTemplate(this.layout.tabGridColumns))
            .columnsGap(14).rowsGap(14).padding({ left: this.layout.horizontalPadding, right: this.layout.horizontalPadding, top: 14, bottom: 112 }).layoutWeight(1).width('100%')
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
    .onAreaChange((_oldArea: Area, newArea: Area) => { const w = Number(newArea.width); if (!isNaN(w) && w > 0) { this.containerWidthVp = w; } })
    .backgroundColor(this.palette.pageBg)
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
    .transition(TransitionEffect.OPACITY.animation({ duration: 180, curve: Curve.FastOutSlowIn }))
  }
}
