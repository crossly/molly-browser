import { DEFAULT_SHORTCUTS, getSearchEngineLabel, isBottomToolbar, QuickShortcut, resolveSearchEngineOption, SearchEngineId, ToolbarPosition } from '../model/BrowserTypes';
import { buildGridColumnsTemplate, createDefaultLayoutMetrics, LayoutMetrics } from '../model/LayoutMetrics';
import { BrowserPalette, fastMotion, fireHaptic, HAPTIC_LONG_PRESS, MOTION_MICRO, springSnappy } from '../theme/BrowserTheme';
import { I18n, trLang } from '../theme/I18n';
import { SiteFavicon } from './OverlayPrimitives';

@Component
struct ShortcutGridTile {
  @StorageProp('reducedMotion') reducedMotion: boolean = false;
  @Consume('ntpPalette') palette: BrowserPalette;
  @Consume('ntpEditing') isEditing: boolean;
  @Consume('ntpIconSize') iconSize: number;
  shortcut: QuickShortcut = { id: '', title: '', url: '', monogram: '', accentColor: '#2E7D32' };
  onOpen: () => void = () => {};
  onEnterEdit: () => void = () => {};
  onRemove: () => void = () => {};
  @State private pressed: boolean = false;

  build() {
    Stack({ alignContent: Alignment.TopEnd }) {
      Column({ space: 7 }) {
        Stack({ alignContent: Alignment.Center }) {
          SiteFavicon({
            palette: this.palette, url: this.shortcut.url, title: this.shortcut.title,
            monogram: this.shortcut.monogram, accentColor: this.shortcut.accentColor,
            boxSize: this.iconSize, iconSize: Math.round(this.iconSize * 0.56),
            radius: Math.round(this.iconSize / 2)
          })
        }
        .borderRadius(Math.round(this.iconSize / 2))
        .shadow({ radius: 12, color: this.palette.shadowColor, offsetX: 0, offsetY: 3 })
        Text(this.shortcut.title).fontSize(12).fontColor(this.palette.textPrimary)
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .width('100%').padding({ top: 6, bottom: 6 }).alignItems(HorizontalAlign.Center)
      .scale({ x: this.pressed && !this.reducedMotion ? 0.92 : 1, y: this.pressed && !this.reducedMotion ? 0.92 : 1 })
      .animation(springSnappy(this.reducedMotion))
      .onTouch((e: TouchEvent) => {
        if (!e) { return; }
        if (e.type === TouchType.Down) { this.pressed = true; }
        else if (e.type === TouchType.Up || e.type === TouchType.Cancel) { this.pressed = false; }
      })
      .onClick(() => { if (!this.isEditing) { this.onOpen(); } })
      .gesture(LongPressGesture({ repeat: false }).onAction(() => {
        this.pressed = false;
        fireHaptic(HAPTIC_LONG_PRESS);
        this.onEnterEdit();
      }))

      if (this.isEditing) {
        Button({ type: ButtonType.Circle, stateEffect: true }) {
          SymbolGlyph($r('sys.symbol.xmark')).fontSize(11).fontWeight(FontWeight.Bold).fontColor([this.palette.onDanger])
        }
        .width(24).height(24).backgroundColor(this.palette.danger).margin({ top: 0, right: 4 })
        .responseRegion({ x: -4, y: -4, width: 32, height: 32 })
        .transition(TransitionEffect.OPACITY.animation(fastMotion(MOTION_MICRO)))
        .onClick(() => this.onRemove())
      }
    }
  }
}

@Component
export struct NewTabPage {
  @StorageProp('appIsZh') isZh: boolean = I18n.isZh();
  @Prop @Watch('syncProvides') palette: BrowserPalette;
  @Prop isIncognito: boolean = false;
  @Prop searchEngine: SearchEngineId = SearchEngineId.BAIDU;
  @Prop customSearchEngineName: string = '';
  @Prop customSearchEngineTemplate: string = '';
  @Prop toolbarPosition: ToolbarPosition = ToolbarPosition.BOTTOM;
  @Prop shortcuts: QuickShortcut[] = DEFAULT_SHORTCUTS;
  @Prop bottomClearance: number = 60;
  @Prop safeLeft: number = 0;
  @Prop safeRight: number = 0;
  @Prop @Watch('syncProvides') layout: LayoutMetrics = createDefaultLayoutMetrics();
  @State @Watch('syncProvides') isEditingShortcuts: boolean = false;
  @Provide('ntpPalette') ntpPalette: BrowserPalette = this.palette;
  @Provide('ntpEditing') ntpEditing: boolean = false;
  @Provide('ntpIconSize') ntpIconSize: number = 48;
  onSearchBarTap: () => void = () => {};
  onOpenUrl: (url: string) => void = () => {};
  onRequestAddShortcut: () => void = () => {};
  onRemoveShortcut: (id: string) => void = () => {};
  onRegisterBack: (handler: (() => boolean) | undefined) => void = () => {};

  private syncProvides(): void {
    this.ntpPalette = this.palette;
    this.ntpEditing = this.isEditingShortcuts;
    this.ntpIconSize = this.layout.ntpIconSize;
  }

  aboutToAppear(): void {
    this.syncProvides();
    this.onRegisterBack((): boolean => {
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

  private t(zh: string, en: string): string { return trLang(this.isZh, zh, en); }

  private engineLabel(): string {
    return getSearchEngineLabel(resolveSearchEngineOption(this.searchEngine, this.customSearchEngineName, this.customSearchEngineTemplate), this.isZh);
  }

  private getGridHeight(): number {
    const cols = Math.max(1, this.layout.ntpColumns);
    const rowH = this.layout.isCompactHeight ? 78 : 88;
    return Math.max(1, Math.ceil((this.shortcuts.length + 1) / cols)) * rowH;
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
          Blank().height(isBottomToolbar(this.toolbarPosition) ? (this.bottomClearance + 22) : 28)
        }.width('100%').constraintSize({ maxWidth: this.layout.ntpMaxWidth }).alignItems(HorizontalAlign.Center)
          .padding({ left: Math.max(this.layout.horizontalPadding, this.safeLeft), right: Math.max(this.layout.horizontalPadding, this.safeRight) })
      }
      .width('100%').height('100%').align(Alignment.Top).scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
      .backgroundColor(this.palette.pageBg)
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
            .interpolation(ImageInterpolation.High)
            .shadow({ radius: 18, color: this.palette.isDark ? '#3866B8FF' : '#2C185EA8', offsetX: 0, offsetY: 6 })
          Column({ space: 2 }) {
            Text('Molly Browser')
              .fontSize(this.layout.isCompactHeight ? 24 : 28).fontWeight(FontWeight.Bold)
              .fontColor(this.palette.brandTitle)
              .maxLines(1)
            Text(this.t(`ArkWeb 内核 · ${this.engineLabel()}搜索`, `ArkWeb Engine · ${this.engineLabel()} Search`))
              .fontSize(12).fontColor(this.palette.textSecondary)
          }.alignItems(HorizontalAlign.Start)
        }.alignItems(VerticalAlign.Center)
      }.alignItems(HorizontalAlign.Center)

      Row({ space: 10 }) {
        SymbolGlyph($r('sys.symbol.magnifyingglass')).fontSize(19).fontColor([this.palette.textSecondary]).margin({ left: 18 })
        Text(this.t('搜索或输入网址', 'Search or enter URL')).fontSize(this.layout.isCompactHeight ? 14 : 16).fontColor(this.palette.textSecondary).layoutWeight(1)
      }
      .width('100%').height(this.layout.isCompactHeight ? 44 : 52).borderRadius(this.layout.isCompactHeight ? 22 : 26)
      .backgroundColor(this.palette.cardBg)
      .border({ width: 0.8, color: this.palette.cardBorder })
      .shadow({ radius: 18, color: this.palette.shadowColor, offsetX: 0, offsetY: 5 })
      .alignItems(VerticalAlign.Center).onClick(() => this.onSearchBarTap())

      if (this.isEditingShortcuts) {
        Row() {
          Text(this.t('点击右上角 ✕ 可移除快捷方式', 'Tap ✕ to remove shortcuts')).fontSize(12).fontColor(this.palette.textSecondary)
          Blank()
          Button({ type: ButtonType.Capsule, stateEffect: true }) {
            Text(this.t('完成', 'Done')).fontSize(13).fontWeight(FontWeight.Medium).fontColor(this.palette.accent)
          }
          .height(30).padding({ left: 14, right: 14 }).backgroundColor(this.palette.accentSoftBg)
          .onClick(() => { this.isEditingShortcuts = false; })
        }
        .width('100%').padding({ left: 4, right: 4 }).alignItems(VerticalAlign.Center)
        .transition(TransitionEffect.OPACITY.animation(fastMotion(MOTION_MICRO)))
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
              SymbolGlyph($r('sys.symbol.plus')).fontSize(20).fontColor([this.palette.textSecondary])
            }.width(this.layout.ntpIconSize).height(this.layout.ntpIconSize).borderRadius(this.layout.ntpIconSize / 2).backgroundColor(this.palette.chipBg)
              .border({ width: 1, style: BorderStyle.Dashed, color: this.palette.cardBorder })
            Text(this.t('添加', 'Add')).fontSize(12).fontColor(this.palette.textSecondary)
          }
          .width('100%').padding({ top: 6, bottom: 6 }).alignItems(HorizontalAlign.Center)
          .onClick(() => { this.onRequestAddShortcut(); })
        }
      }.columnsTemplate(buildGridColumnsTemplate(this.layout.ntpColumns)).columnsGap(10).rowsGap(10).width('100%').height(this.getGridHeight())
    }.width('100%').alignItems(HorizontalAlign.Center)
  }

  @Builder
  private IncognitoHero() {
    Column({ space: 20 }) {
      Stack({ alignContent: Alignment.Center }) {
        Image($r('app.media.ic_incognito')).width(44).height(44).fillColor(this.palette.accent)
      }.width(78).height(78).borderRadius(39).backgroundColor(this.palette.accentSoftBg)
      Text(this.t('您已进入无痕模式', "You've gone incognito")).fontSize(22).fontWeight(FontWeight.Medium).fontColor(this.palette.textPrimary)
      Text(this.t('在无痕标签页中浏览时，Molly 不会保存您的浏览历史、Cookie 或网站数据。关闭全部无痕标签后将自动清理会话。', "Molly won't save your browsing history, cookies, or site data in incognito tabs. Session data is cleared when all incognito tabs are closed."))
        .fontSize(14).lineHeight(22).fontColor(this.palette.textSecondary).textAlign(TextAlign.Center)
      Row({ space: 10 }) {
        SymbolGlyph($r('sys.symbol.magnifyingglass')).fontSize(18).fontColor([this.palette.textSecondary]).margin({ left: 16 })
        Text(this.t('无痕搜索或输入网址', 'Search privately or enter URL')).fontSize(15).fontColor(this.palette.textSecondary).layoutWeight(1)
      }.width('100%').height(50).borderRadius(25).backgroundColor(this.palette.cardBg)
        .border({ width: 0.8, color: this.palette.cardBorder })
        .shadow({ radius: 16, color: this.palette.shadowColor, offsetX: 0, offsetY: 4 })
        .onClick(() => this.onSearchBarTap())
    }.width('100%').padding({ top: 12 }).alignItems(HorizontalAlign.Center)
  }
}
