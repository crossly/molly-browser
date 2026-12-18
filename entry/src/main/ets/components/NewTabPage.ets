import { DEFAULT_SHORTCUTS, getSearchEngineOption, QuickShortcut, SearchEngineId, ToolbarPosition } from '../model/BrowserTypes';
import { buildGridColumnsTemplate, createDefaultLayoutMetrics, LayoutMetrics } from '../model/LayoutMetrics';
import { BrowserPalette, fireHaptic, HAPTIC_LONG_PRESS, MOTION_MICRO } from '../theme/BrowserTheme';
import { SiteFavicon, TwoFieldDialog } from './OverlayPrimitives';

@Component
struct ShortcutGridTile {
  @Consume('ntpPalette') palette: BrowserPalette;
  @Consume('ntpEditing') isEditing: boolean;
  @Consume('ntpIconSize') iconSize: number;
  shortcut: QuickShortcut = { id: '', title: '', url: '', monogram: '', accentColor: '#2E7D32' };
  onOpen: () => void = () => {};
  onEnterEdit: () => void = () => {};
  onRemove: () => void = () => {};

  build() {
    Stack({ alignContent: Alignment.TopEnd }) {
      Column({ space: 7 }) {
        SiteFavicon({
          palette: this.palette, url: this.shortcut.url, title: this.shortcut.title,
          monogram: this.shortcut.monogram, accentColor: this.shortcut.accentColor,
          boxSize: this.iconSize, iconSize: Math.round(this.iconSize * 0.56),
          radius: Math.round(this.iconSize / 2)
        })
        Text(this.shortcut.title).fontSize(12).fontColor(this.palette.textPrimary)
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .width('100%').padding({ top: 6, bottom: 6 }).alignItems(HorizontalAlign.Center)
      .onClick(() => { if (!this.isEditing) { this.onOpen(); } })
      .gesture(LongPressGesture({ repeat: false }).onAction(() => {
        fireHaptic(HAPTIC_LONG_PRESS);
        this.onEnterEdit();
      }))

      if (this.isEditing) {
        Button({ type: ButtonType.Circle, stateEffect: true }) {
          Image($r('app.media.ic_close')).width(12).height(12).fillColor(this.palette.onDanger)
        }
        .width(24).height(24).backgroundColor(this.palette.danger).margin({ top: 0, right: 4 })
        .transition(TransitionEffect.OPACITY.animation({ duration: MOTION_MICRO, curve: Curve.FastOutSlowIn }))
        .onClick(() => this.onRemove())
      }
    }
  }
}

@Component
export struct NewTabPage {
  @Prop @Watch('syncProvides') palette: BrowserPalette;
  @Prop isIncognito: boolean = false;
  @Prop searchEngine: SearchEngineId = SearchEngineId.BAIDU;
  @Prop toolbarPosition: ToolbarPosition = ToolbarPosition.BOTTOM;
  @Prop autoHideToolbar: boolean = true;
  @Prop shortcuts: QuickShortcut[] = DEFAULT_SHORTCUTS;
  @Prop totalBlockedRequests: number = 0;
  @Prop estimatedMemorySavedMb: number = 0;
  @Prop @Watch('syncProvides') layout: LayoutMetrics = createDefaultLayoutMetrics();
  @State @Watch('syncProvides') isEditingShortcuts: boolean = false;
  @State showAddDialog: boolean = false;
  @Provide('ntpPalette') providedPalette: BrowserPalette = this.palette;
  @Provide('ntpEditing') providedEditing: boolean = false;
  @Provide('ntpIconSize') providedIconSize: number = 48;
  onSearchBarTap: () => void = () => {};
  onOpenUrl: (url: string) => void = () => {};
  onToggleToolbarPosition: () => void = () => {};
  onOpenPerformanceCenter: () => void = () => {};
  onAddShortcut: (title: string, url: string) => void = () => {};
  onRemoveShortcut: (id: string) => void = () => {};
  onRegisterBack: (handler: (() => boolean) | undefined) => void = () => {};

  private syncProvides(): void {
    this.providedPalette = this.palette;
    this.providedEditing = this.isEditingShortcuts;
    this.providedIconSize = this.layout.ntpIconSize;
  }

  aboutToAppear(): void {
    this.syncProvides();
    this.onRegisterBack((): boolean => {
      if (this.showAddDialog) {
        this.showAddDialog = false;
        return true;
      }
      if (this.isEditingShortcuts) {
        this.isEditingShortcuts = false;
        return true;
      }
      return false;
    });
  }

  aboutToDisappear(): void {
    this.onRegisterBack(undefined);
  }

  private getGridHeight(): number {
    const cols = Math.max(1, this.layout.ntpColumns);
    const rowH = this.layout.isCompactHeight ? 78 : 88;
    return Math.max(1, Math.ceil((this.shortcuts.length + 1) / cols)) * rowH;
  }

  private getToolbarHintText(): string {
    if (this.toolbarPosition === ToolbarPosition.BOTTOM) {
      return '底部悬浮工具栏 · 左右滑地址栏切标签 · 点此切顶部';
    }
    const modeLabel = this.autoHideToolbar ? '顶部自动隐藏栏' : '顶部固定工具栏';
    return `${modeLabel} · 左右滑地址栏切标签 · 点此切底部`;
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      Scroll() {
        Column() {
          Blank().height(this.toolbarPosition === ToolbarPosition.TOP ? Math.max(8, this.layout.ntpTopSpacer - 6) : this.layout.ntpTopSpacer)
          if (this.isIncognito) {
            this.IncognitoHero()
          } else {
            this.StandardNewTabHero()
          }
          Blank().height(this.toolbarPosition === ToolbarPosition.BOTTOM ? (this.layout.isCompactHeight ? 68 : 86) : 28)
        }.width('100%').constraintSize({ maxWidth: this.layout.ntpMaxWidth }).alignItems(HorizontalAlign.Center)
          .padding({ left: this.layout.horizontalPadding, right: this.layout.horizontalPadding })
      }
      .width('100%').height('100%').align(Alignment.Top).scrollBar(BarState.Off)
      .backgroundColor(this.palette.pageBg)
      .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])

      if (this.showAddDialog) {
        TwoFieldDialog({
          palette: this.palette,
          title: '添加主页快捷方式',
          firstPlaceholder: '名称（如：豆瓣）',
          secondPlaceholder: '网址（如：https://m.douban.com）',
          confirmLabel: '添加',
          onCancel: () => { this.showAddDialog = false; },
          onSubmit: (title: string, url: string) => {
            const targetUrl = url.trim();
            if (targetUrl.length === 0) { return; }
            this.showAddDialog = false;
            this.onAddShortcut(title.trim().length > 0 ? title.trim() : targetUrl, targetUrl);
          }
        })
      }
    }.width('100%').height('100%')
  }

  @Builder
  private StandardNewTabHero() {
    Column({ space: this.layout.isCompactHeight ? 14 : 22 }) {
      // Original Molly (茉莉) Brand Header — clean, warm, zero third-party trademark resemblance
      Column({ space: 10 }) {
        Row({ space: 12 }) {
          Image($r('app.media.ic_molly_logo'))
            .width(this.layout.ntpLogoSize).height(this.layout.ntpLogoSize).borderRadius(Math.round(this.layout.ntpLogoSize * 0.3)).objectFit(ImageFit.Cover)
            .shadow({ radius: 14, color: this.palette.shadowColor, offsetX: 0, offsetY: 4 })
          Column({ space: 2 }) {
            Text('Molly')
              .fontSize(this.layout.isCompactHeight ? 26 : 34).fontWeight(FontWeight.Bold)
              .fontColor(this.palette.brandTitle)
            Text(`ArkWeb 内核 · ${getSearchEngineOption(this.searchEngine).name}搜索`)
              .fontSize(12).fontColor(this.palette.textSecondary)
          }.alignItems(HorizontalAlign.Start)
        }.alignItems(VerticalAlign.Center)
      }.alignItems(HorizontalAlign.Center)

      Row({ space: 10 }) {
        Image($r('app.media.ic_search')).width(20).height(20).fillColor(this.palette.textSecondary).margin({ left: 16 })
        Text('搜索或输入网址').fontSize(this.layout.isCompactHeight ? 14 : 16).fontColor(this.palette.textSecondary).layoutWeight(1)
      }
      .width('100%').height(this.layout.isCompactHeight ? 42 : 50).borderRadius(this.layout.isCompactHeight ? 21 : 25).backgroundColor(this.palette.omniboxBg)
      .alignItems(VerticalAlign.Center).onClick(() => this.onSearchBarTap())

      if (this.isEditingShortcuts) {
        Row() {
          Text('点击右上角 ✕ 可移除快捷方式').fontSize(12).fontColor(this.palette.textSecondary)
          Blank()
          Button({ type: ButtonType.Capsule, stateEffect: true }) {
            Text('完成').fontSize(13).fontWeight(FontWeight.Medium).fontColor(this.palette.accent)
          }
          .height(30).padding({ left: 14, right: 14 }).backgroundColor(this.palette.accentSoftBg)
          .onClick(() => { this.isEditingShortcuts = false; })
        }
        .width('100%').padding({ left: 4, right: 4 }).alignItems(VerticalAlign.Center)
        .transition(TransitionEffect.OPACITY.animation({ duration: MOTION_MICRO, curve: Curve.FastOutSlowIn }))
      }

      Grid() {
        ForEach(this.shortcuts, (shortcut: QuickShortcut) => {
          GridItem() {
            ShortcutGridTile({
              shortcut: shortcut,
              onOpen: () => this.onOpenUrl(shortcut.url),
              onEnterEdit: () => { this.isEditingShortcuts = true; },
              onRemove: () => this.onRemoveShortcut(shortcut.id)
            })
          }
        }, (item: QuickShortcut) => item.id)

        GridItem() {
          Column({ space: 7 }) {
            Stack({ alignContent: Alignment.Center }) {
              Image($r('app.media.ic_add')).width(20).height(20).fillColor(this.palette.textSecondary)
            }.width(this.layout.ntpIconSize).height(this.layout.ntpIconSize).borderRadius(this.layout.ntpIconSize / 2).backgroundColor(this.palette.chipBg)
              .border({ width: 1, style: BorderStyle.Dashed, color: this.palette.cardBorder })
            Text('添加').fontSize(12).fontColor(this.palette.textSecondary)
          }
          .width('100%').padding({ top: 6, bottom: 6 }).alignItems(HorizontalAlign.Center)
          .onClick(() => { this.showAddDialog = true; })
        }
      }.columnsTemplate(buildGridColumnsTemplate(this.layout.ntpColumns)).columnsGap(10).rowsGap(10).width('100%').height(this.getGridHeight())

      Column({ space: 10 }) {
        Row({ space: 8 }) {
          Image(this.toolbarPosition === ToolbarPosition.BOTTOM ? $r('app.media.ic_dock_bottom') : $r('app.media.ic_dock_top'))
            .width(16).height(16).fillColor(this.palette.accent)
          Text(this.getToolbarHintText())
            .fontSize(12).fontColor(this.palette.textSecondary).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        }.padding({ left: 14, right: 14, top: 8, bottom: 8 }).borderRadius(18).backgroundColor(this.palette.chipBg)
          .onClick(() => this.onToggleToolbarPosition())

        Row({ space: 8 }) {
          Image($r('app.media.ic_shield')).width(15).height(15).fillColor(this.palette.success)
          Text(`内核优化运行中 · 已防护 ${this.totalBlockedRequests} 次追踪 · 约省 ${this.estimatedMemorySavedMb.toFixed(1)} MB`)
            .fontSize(11).fontColor(this.palette.textSecondary)
        }.padding({ left: 12, right: 12, top: 6, bottom: 6 }).borderRadius(14).backgroundColor(this.palette.cardBg)
          .border({ width: 0.5, color: this.palette.divider }).onClick(() => this.onOpenPerformanceCenter())
      }.alignItems(HorizontalAlign.Center)
    }.width('100%').alignItems(HorizontalAlign.Center)
  }

  @Builder
  private IncognitoHero() {
    Column({ space: 20 }) {
      Stack({ alignContent: Alignment.Center }) {
        Image($r('app.media.ic_incognito')).width(44).height(44).fillColor(this.palette.accent)
      }.width(78).height(78).borderRadius(39).backgroundColor(this.palette.accentSoftBg)
      Text('您已进入无痕模式').fontSize(22).fontWeight(FontWeight.Medium).fontColor(this.palette.textPrimary)
      Text('在无痕标签页中浏览时，Molly 不会保存您的浏览历史、Cookie 或网站数据。关闭全部无痕标签后将自动清理会话。')
        .fontSize(14).lineHeight(22).fontColor(this.palette.textSecondary).textAlign(TextAlign.Center)
      Row({ space: 10 }) {
        Image($r('app.media.ic_search')).width(18).height(18).fillColor(this.palette.textSecondary).margin({ left: 16 })
        Text('无痕搜索或输入网址').fontSize(15).fontColor(this.palette.textSecondary).layoutWeight(1)
      }.width('100%').height(48).borderRadius(24).backgroundColor(this.palette.omniboxBg).onClick(() => this.onSearchBarTap())
    }.width('100%').padding({ top: 12 }).alignItems(HorizontalAlign.Center)
  }
}
