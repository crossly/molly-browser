import {
  BrowserSettings, cloneSettings, CN_SEARCH_ENGINES, createDefaultSettings, createDefaultWebDavConfig, FabPositionMode,
  GLOBAL_SEARCH_ENGINES, isValidCustomSearchTemplate, RenderModeSetting, resolveSearchEngineOption, SearchEngineId,
  SearchEngineOption, ThemeMode, ToolbarPosition, UserAgentPresetId, WebDavSyncConfig
} from '../model/BrowserTypes';
import {
  BrowserPalette, fastMotion, inlineRevealTransition, MOTION_MICRO,
  RADIUS_CARD, RADIUS_ICON_BOX, RADIUS_INPUT, RADIUS_SUBCARD
} from '../theme/BrowserTheme';
import { AppVersion } from '../model/AppVersion';
import {
  createDefaultLayoutMetrics, createDefaultWindowSafeInsets, isSideFloatingSupported, LayoutMetrics, WindowSafeInsets
} from '../model/LayoutMetrics';
import { UserAgentManager, UserAgentPreset } from '../engine/UserAgentManager';
import { GripAwarenessService, GripDetectionSource, GripHand } from '../services/GripAwarenessService';
import { WebDavSyncService } from '../services/WebDavSyncService';
import { SectionHeaderRow, SwitchSettingRow } from './OverlayPrimitives';

interface SegmentItem { key: string; label: string; }
type SegField = 'fab' | 'theme' | 'zoom' | 'engine' | 'maxTabs';
const FAB_OPTIONS: SegmentItem[] = [{ key: FabPositionMode.AUTO_GRIP, label: '智能握持自适应' }, { key: FabPositionMode.LEFT, label: '固定左下角' }, { key: FabPositionMode.RIGHT, label: '固定右下角' }];
const THEME_OPTIONS: SegmentItem[] = [{ key: ThemeMode.SYSTEM, label: '跟随系统' }, { key: ThemeMode.LIGHT, label: '浅色模式' }, { key: ThemeMode.DARK, label: '深色模式' }];
const TEXT_ZOOM_OPTIONS: SegmentItem[] = [{ key: '85', label: '85%' }, { key: '100', label: '100%' }, { key: '115', label: '115%' }, { key: '130', label: '130%' }];
const MAX_LIVE_TAB_OPTIONS: number[] = [2, 4, 6, 8];

@Component
export struct SettingsPanel {
  @StorageProp('windowSafeInsets') windowSafeInsets: WindowSafeInsets = createDefaultWindowSafeInsets();
  @Prop palette: BrowserPalette;
  @Prop settings: BrowserSettings = createDefaultSettings();
  @Prop detectedHand: GripHand = 'right';
  @Prop gripSource: GripDetectionSource = 'default';
  @Prop layout: LayoutMetrics = createDefaultLayoutMetrics();
  @Prop adBlockRuleCount: number = 0;
  @Prop sitePermissionOverrideCount: number = 0;
  @Prop webDavConfig: WebDavSyncConfig = createDefaultWebDavConfig();
  @Prop webDavSyncing: boolean = false;
  @Prop topInset: number = 0;
  @State customUaDraft: string = '';
  @State customSearchNameDraft: string = '';
  @State customSearchTemplateDraft: string = '';
  @State customSearchError: string = '';
  private settingsScroller: Scroller = new Scroller();
  private lastScrolled: boolean = false;
  onUpdateSettings: (next: BrowserSettings) => void = () => {};
  onOpenPerformanceCenter: () => void = () => {};
  onOpenAdBlockRules: () => void = () => {};
  onOpenSiteSettings: () => void = () => {};
  onOpenWebDavSync: () => void = () => {};
  onOpenPrivacyPolicy: () => void = () => {};
  onCopyUserAgent: (ua: string) => void = () => {};
  onRequestClearCache: () => void = () => {};
  onScrolledChange: (scrolled: boolean) => void = () => {};

  aboutToAppear(): void {
    this.customUaDraft = this.settings.customUserAgent;
    this.customSearchNameDraft = this.settings.customSearchEngineName;
    this.customSearchTemplateDraft = this.settings.customSearchEngineTemplate;
    this.lastScrolled = false;
  }

  private handleScroll(): void {
    let y = 0;
    try {
      y = this.settingsScroller.currentOffset()?.yOffset ?? 0;
    } catch (_e) {
      y = 0;
    }
    const next = y > 4;
    if (next !== this.lastScrolled) {
      this.lastScrolled = next;
      this.onScrolledChange(next);
    }
  }

  private patch(fn: (d: BrowserSettings) => void): void { const d = cloneSettings(this.settings); fn(d); this.onUpdateSettings(d); }
  private uaText(): string { return UserAgentManager.resolveUserAgent(this.settings.userAgentPreset, this.settings.customUserAgent, false); }
  private setEngine(id: SearchEngineId): void { if (this.settings.searchEngine !== id) { this.patch((d: BrowserSettings) => { d.searchEngine = id; }); } }
  private searchEngineLabel(): string {
    return resolveSearchEngineOption(this.settings.searchEngine, this.settings.customSearchEngineName, this.settings.customSearchEngineTemplate).name;
  }
  private customSearchPillLabel(): string {
    const n = this.settings.customSearchEngineName.trim();
    return n.length > 0 ? n : '自定义';
  }
  private applyCustomSearchEngine(): void {
    const tpl = this.customSearchTemplateDraft.trim();
    if (!isValidCustomSearchTemplate(tpl)) { this.customSearchError = '搜索地址需以 http(s):// 开头，并用 %s 代表搜索词'; return; }
    this.customSearchError = '';
    this.patch((d: BrowserSettings) => {
      d.customSearchEngineName = this.customSearchNameDraft.trim();
      d.customSearchEngineTemplate = tpl;
      d.searchEngine = SearchEngineId.CUSTOM;
    });
  }
  private selectCustomSearchEngine(): void {
    if (!isValidCustomSearchTemplate(this.settings.customSearchEngineTemplate)) { this.customSearchError = '请先填写自定义搜索地址并点「保存并启用」'; return; }
    this.customSearchError = '';
    this.setEngine(SearchEngineId.CUSTOM);
  }

  private isSegSelected(field: SegField, optionKey: string): boolean {
    if (field === 'fab') { return this.settings.fabPositionMode === optionKey; }
    if (field === 'theme') { return this.settings.themeMode === optionKey; }
    if (field === 'zoom') { return `${this.settings.textZoom}` === optionKey; }
    if (field === 'engine') { return this.settings.searchEngine === optionKey; }
    return `${this.settings.maxLiveTabs}` === optionKey;
  }

  private toolbarPosLabel(): string {
    if (this.settings.toolbarPosition === ToolbarPosition.TOP) { return '顶部固定'; }
    if (this.settings.toolbarPosition === ToolbarPosition.BOTTOM_FIXED) { return '底部固定'; }
    return '底部悬浮';
  }

  private sideFloatingSubText(): string {
    if (!this.settings.sideFloatingToolbar) {
      return '仅阔直板、折叠展开与平板生效；合盖或窄屏自动回退上方所选布局';
    }
    if (isSideFloatingSupported(this.layout.formFactor)) {
      return `当前形态已生效 · 极简液态竖胶囊（搜索直达 · 刷新/回顶变形 · 站点盾牌），合盖自动回退「${this.toolbarPosLabel()}」`;
    }
    return `当前为${GripAwarenessService.getFormFactorLabel(this.layout.formFactor)}，已自动回退为「${this.toolbarPosLabel()}」`;
  }

  private autoHideSubText(): string {
    return (this.settings.sideFloatingToolbar && isSideFloatingSupported(this.layout.formFactor))
      ? '网页下滑时侧边胶囊自动半透明贴边收敛，上滑即刻恢复'
      : '网页下滑平滑收起，上滑立即跟手呼出';
  }

  private webDavSubText(): string {
    if (this.webDavSyncing) { return '正在与 WebDAV 云端合并书签...'; }
    if (!this.webDavConfig.enabled) { return '支持坚果云、Nextcloud、NAS 等标准 WebDAV 加密同步书签'; }
    const provider = WebDavSyncService.getProviderDisplayName(this.webDavConfig);
    if (this.webDavConfig.lastError.length > 0) { return `已开启（${provider}）· 上次同步异常，点击检查配置`; }
    return `已开启（${provider}）· 上次同步 ${WebDavSyncService.formatRelativeSyncTime(this.webDavConfig.lastSyncAt)}`;
  }

  @Styles private cardSurface() {
    .width('100%')
    .borderRadius(RADIUS_CARD)
    .backgroundColor(this.palette.cardBg)
    .clip(true)
    .border({ width: 0.5, color: this.palette.cardBorder })
    .shadow({ radius: 14, color: this.palette.isDark ? '#30000000' : '#0E141016', offsetX: 0, offsetY: 4 })
  }

  @Builder private CardDivider() {
    Divider().strokeWidth(0.5).color(this.palette.divider).margin({ left: 60, right: 14 })
  }

  @Builder private SegPill(field: SegField, optionKey: string, label: string, onTap: () => void) {
    Text(label).fontSize(12).fontWeight(this.isSegSelected(field, optionKey) ? FontWeight.Medium : FontWeight.Normal)
      .fontColor(this.isSegSelected(field, optionKey) ? this.palette.accent : this.palette.textPrimary)
      .width('100%').height(34).padding({ left: 4, right: 4 }).textAlign(TextAlign.Center).borderRadius(17)
      .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
      .backgroundColor(this.isSegSelected(field, optionKey) ? this.palette.accentSoftBg : Color.Transparent)
      .border({ width: this.isSegSelected(field, optionKey) ? 1 : 0, color: this.palette.accent })
      .animation(fastMotion(MOTION_MICRO)).onClick(() => onTap())
  }

  @Builder private ActionRow(
    icon: Resource | undefined, symbol: Resource | undefined, title: string,
    subFn: () => string, tone: 'normal' | 'danger', showChevron: boolean, onTap: () => void
  ) {
    Row({ space: 12 }) {
      Stack({ alignContent: Alignment.Center }) {
        if (symbol !== undefined) {
          SymbolGlyph(symbol).fontSize(18)
            .fontColor([tone === 'danger' ? this.palette.danger : this.palette.accent])
        } else if (icon !== undefined) {
          Image(icon).width(18).height(18)
            .fillColor(tone === 'danger' ? this.palette.danger : this.palette.accent)
        }
      }.width(34).height(34).borderRadius(RADIUS_ICON_BOX)
        .backgroundColor(tone === 'danger' ? this.palette.dangerSoftBg : this.palette.accentSoftBg)
      Column({ space: 2 }) {
        Text(title).fontSize(15).fontWeight(FontWeight.Medium)
          .fontColor(tone === 'danger' ? this.palette.danger : this.palette.textPrimary)
        Text(subFn()).fontSize(12).lineHeight(17).fontColor(this.palette.textSecondary)
      }.alignItems(HorizontalAlign.Start).layoutWeight(1)
      if (showChevron) { SymbolGlyph($r('sys.symbol.chevron_right')).fontSize(15).fontColor([this.palette.textSecondary]) }
    }.width('100%').padding({ left: 14, right: 14, top: 13, bottom: 13 }).alignItems(VerticalAlign.Center).onClick(() => onTap())
  }

  @Builder private SegmentRow(
    symbol: Resource, title: string, sub: string,
    field: 'fab' | 'theme' | 'zoom', options: SegmentItem[], onSelect: (key: string) => void
  ) {
    Column({ space: 9 }) {
      Row({ space: 12 }) {
        Stack({ alignContent: Alignment.Center }) {
          SymbolGlyph(symbol).fontSize(18).fontColor([this.palette.accent])
        }.width(34).height(34).borderRadius(RADIUS_ICON_BOX).backgroundColor(this.palette.accentSoftBg)
        Column({ space: 2 }) {
          Text(title).fontSize(15).fontWeight(FontWeight.Medium).fontColor(this.palette.textPrimary)
          if (sub.length > 0) { Text(sub).fontSize(12).fontColor(this.palette.textSecondary) }
        }.alignItems(HorizontalAlign.Start).layoutWeight(1)
        if (field === 'zoom') {
          Text(`${this.settings.textZoom}%`).fontSize(11).fontWeight(FontWeight.Medium).fontColor(this.palette.accent)
            .padding({ left: 8, right: 8, top: 3, bottom: 3 }).borderRadius(RADIUS_ICON_BOX).backgroundColor(this.palette.accentSoftBg)
        }
      }.width('100%').alignItems(VerticalAlign.Center)
      Row({ space: 6 }) {
        ForEach(options, (opt: SegmentItem) => {
          Column() { this.SegPill(field, opt.key, opt.label, () => onSelect(opt.key)) }.layoutWeight(1)
        }, (opt: SegmentItem) => opt.key)
      }.width('100%').padding(3).borderRadius(20).backgroundColor(this.palette.pageBg)
    }.width('100%').padding({ left: 14, right: 14, top: 12, bottom: 13 })
  }

  @Builder private UaPresetCard(preset: UserAgentPreset) {
    Row({ space: 6 }) {
      Column({ space: 2 }) {
        Text(preset.name).fontSize(13).fontWeight(this.settings.userAgentPreset === preset.id ? FontWeight.Medium : FontWeight.Normal)
          .fontColor(this.settings.userAgentPreset === preset.id ? this.palette.accent : this.palette.textPrimary)
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(preset.tag).fontSize(10).fontColor(this.settings.userAgentPreset === preset.id ? this.palette.accent : this.palette.textSecondary)
      }.alignItems(HorizontalAlign.Start).layoutWeight(1)
      Stack({ alignContent: Alignment.Center }) {
        if (this.settings.userAgentPreset === preset.id) { Row().width(8).height(8).borderRadius(4).backgroundColor(this.palette.accent) }
      }.width(16).height(16).borderRadius(8)
        .border({ width: 1.5, color: this.settings.userAgentPreset === preset.id ? this.palette.accent : this.palette.cardBorder })
    }.width(this.layout.uaCardWidthPct).padding({ left: 11, right: 9, top: 9, bottom: 9 }).margin({ bottom: 8 }).borderRadius(RADIUS_SUBCARD)
      .backgroundColor(this.settings.userAgentPreset === preset.id ? this.palette.accentSoftBg : this.palette.surfaceElevated)
      .border({ width: this.settings.userAgentPreset === preset.id ? 1.5 : 0.6, color: this.settings.userAgentPreset === preset.id ? this.palette.accent : this.palette.divider })
      .animation(fastMotion(MOTION_MICRO)).onClick(() => this.patch((d: BrowserSettings) => { d.userAgentPreset = preset.id; }))
  }

  @Builder private BarCard(mode: ToolbarPosition, label: string, desc: string) {
    Column({ space: 6 }) {
      Column() {
        if (mode === ToolbarPosition.TOP) {
          Row().width('100%').height(11).borderRadius(3).backgroundColor(this.settings.toolbarPosition === mode ? this.palette.accent : this.palette.textSecondary); Blank()
          Row().width('68%').height(5).borderRadius(2.5).backgroundColor(this.palette.divider).margin({ bottom: 4 })
        } else if (mode === ToolbarPosition.BOTTOM_FIXED) {
          Row().width('68%').height(5).borderRadius(2.5).backgroundColor(this.palette.divider).margin({ top: 4 }); Blank()
          Row().width('100%').height(11).borderRadius(3).backgroundColor(this.settings.toolbarPosition === mode ? this.palette.accent : this.palette.textSecondary)
        } else {
          Row().width('68%').height(5).borderRadius(2.5).backgroundColor(this.palette.divider).margin({ top: 4 }); Blank()
          Row().width('84%').height(11).borderRadius(5.5).backgroundColor(this.settings.toolbarPosition === mode ? this.palette.accent : this.palette.textSecondary).margin({ bottom: 2 })
        }
      }.width('100%').height(52).padding(6).borderRadius(11).backgroundColor(this.palette.pageBg).border({ width: 0.5, color: this.palette.divider })
      Text(label).fontSize(13).fontWeight(FontWeight.Medium).fontColor(this.settings.toolbarPosition === mode ? this.palette.accent : this.palette.textPrimary).maxLines(1)
      Text(desc).fontSize(10.5).fontColor(this.palette.textSecondary).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
    }.width('100%').padding({ left: 8, right: 8, top: 9, bottom: 9 }).borderRadius(15)
      .backgroundColor(this.settings.toolbarPosition === mode ? this.palette.accentSoftBg : this.palette.surfaceElevated)
      .border({ width: this.settings.toolbarPosition === mode ? 1.8 : 0.8, color: this.settings.toolbarPosition === mode ? this.palette.accent : this.palette.cardBorder })
      .animation(fastMotion(MOTION_MICRO)).onClick(() => this.patch((d: BrowserSettings) => { d.toolbarPosition = mode; }))
  }

  @Builder private SearchEngineTrack(label: string, engines: SearchEngineOption[], space: number, topPad: number) {
    Column({ space: 6 }) {
      Text(label).fontSize(11).fontColor(this.palette.textSecondary).width('100%').padding({ left: 2, top: topPad })
      Row({ space: space }) {
        ForEach(engines, (eng: SearchEngineOption) => {
          Column() { this.SegPill('engine', eng.id, eng.name, () => this.setEngine(eng.id)) }.layoutWeight(1)
        }, (eng: SearchEngineOption) => eng.id)
      }.width('100%').padding(3).borderRadius(20).backgroundColor(this.palette.pageBg)
    }.width('100%')
  }

  @Builder private CustomSearchEngineEditor() {
    Column({ space: 8 }) {
      Row({ space: 6 }) {
        Text('自定义搜索地址').fontSize(11).fontColor(this.palette.textSecondary).layoutWeight(1)
        Text('用 %s 代表搜索词').fontSize(10.5).fontColor(this.palette.textSecondary)
      }.width('100%')
      TextInput({ text: this.customSearchNameDraft, placeholder: '显示名称（可选），如 Google 香港' })
        .fontSize(13).fontColor(this.palette.textPrimary).placeholderColor(this.palette.textSecondary)
        .backgroundColor(this.palette.pageBg).borderRadius(RADIUS_INPUT).height(40).padding({ left: 12, right: 12 }).width('100%')
        .onChange((v: string) => { this.customSearchNameDraft = v; this.customSearchError = ''; })
      TextInput({ text: this.customSearchTemplateDraft, placeholder: 'https://www.google.com.hk/search?q=%s' })
        .fontSize(13).fontColor(this.palette.textPrimary).placeholderColor(this.palette.textSecondary)
        .backgroundColor(this.palette.pageBg).borderRadius(RADIUS_INPUT).height(40).padding({ left: 12, right: 12 }).width('100%')
        .onChange((v: string) => { this.customSearchTemplateDraft = v; this.customSearchError = ''; })
      Row({ space: 10 }) {
        Button('保存并启用').height(34).fontSize(12).fontWeight(FontWeight.Medium).fontColor(this.palette.onAccent).backgroundColor(this.palette.accent).borderRadius(17).padding({ left: 14, right: 14 })
          .onClick(() => this.applyCustomSearchEngine())
        if (this.settings.searchEngine === SearchEngineId.CUSTOM) {
          Text('当前使用中').fontSize(11).fontColor(this.palette.accent)
        }
      }.width('100%').alignItems(VerticalAlign.Center)
      if (this.customSearchError.length > 0) {
        Text(this.customSearchError).fontSize(11).fontColor(this.palette.danger).width('100%')
      }
    }.width('100%')
  }

  build() {
    Scroll(this.settingsScroller) {
      Column() {
        Row({ space: 14 }) {
          Image($r('app.media.ic_molly_logo')).width(52).height(52).borderRadius(RADIUS_SUBCARD).objectFit(ImageFit.Cover)
            .interpolation(ImageInterpolation.High)
            .shadow({ radius: 14, color: this.palette.isDark ? '#3866B8FF' : '#28185EA8', offsetX: 0, offsetY: 4 })
          Column({ space: 3 }) {
            Row({ space: 8 }) {
              Text(`${AppVersion.APP_NAME_ZH} · ${AppVersion.APP_NAME_EN}`).fontSize(17).fontWeight(FontWeight.Bold).fontColor(this.palette.textPrimary)
                .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).flexShrink(1)
              Text(`${GripAwarenessService.getFormFactorLabel(this.layout.formFactor)} · ${this.layout.widthBp.toUpperCase()}`).fontSize(10).fontWeight(FontWeight.Medium).fontColor(this.palette.accent).padding({ left: 7, right: 7, top: 2, bottom: 2 }).borderRadius(8).backgroundColor(this.palette.accentSoftBg)
                .maxLines(1).flexShrink(0)
            }.width('100%').alignItems(VerticalAlign.Center)
            Text(`${this.layout.widthVp < 400 ? `v${AppVersion.VERSION_NAME}` : AppVersion.DISPLAY_VERSION} · ${Math.round(this.layout.widthVp)}×${Math.round(this.layout.heightVp)}vp · ${GripAwarenessService.getSourceLabel(this.gripSource)}（${this.detectedHand === 'left' ? '左手' : '右手'}）`)
              .fontSize(12).lineHeight(16).fontColor(this.palette.textSecondary).maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
          }.alignItems(HorizontalAlign.Start).layoutWeight(1)
        }.width('100%').padding(15).margin({ top: 14 }).borderRadius(RADIUS_CARD)
          .backgroundColor(this.palette.cardBg).border({ width: 0.5, color: this.palette.cardBorder })
          .shadow({ radius: 14, color: this.palette.isDark ? '#30000000' : '#0E141016', offsetX: 0, offsetY: 4 })

        SectionHeaderRow({ palette: this.palette, title: '工具栏与单手体验', sub: '专为 16:9.5 阔屏与折叠屏单手操控优化' })
        Column() {
          Row({ space: 8 }) {
            Column() { this.BarCard(ToolbarPosition.BOTTOM, '底部悬浮', '悬浮胶囊') }.layoutWeight(1)
            Column() { this.BarCard(ToolbarPosition.BOTTOM_FIXED, '底部固定', '贴底全宽') }.layoutWeight(1)
            Column() { this.BarCard(ToolbarPosition.TOP, '顶部固定', '贴顶全宽') }.layoutWeight(1)
          }.width('100%').padding({ left: 12, right: 12, top: 12, bottom: 10 })
          this.CardDivider()
          SwitchSettingRow({
            palette: this.palette,
            icon: $r('app.media.ic_desktop'),
            title: '阔屏 / 折叠屏侧边悬浮胶囊',
            sub: this.sideFloatingSubText(),
            isOn: this.settings.sideFloatingToolbar,
            onToggle: (v: boolean) => this.patch((d: BrowserSettings) => { d.sideFloatingToolbar = v; })
          })
          this.CardDivider()
          SwitchSettingRow({ palette: this.palette, icon: $r('app.media.ic_dock_bottom'), title: '滚动时自动隐藏工具栏', sub: this.autoHideSubText(), isOn: this.settings.autoHideToolbar, onToggle: (v: boolean) => this.patch((d: BrowserSettings) => { d.autoHideToolbar = v; }) })
          this.CardDivider()
          SwitchSettingRow({ palette: this.palette, icon: $r('app.media.ic_refresh'), title: '网页深度下拉刷新', sub: '在网页顶部深度下拉呼出浮动圆盘刷新页面', isOn: this.settings.pullToRefreshEnabled, onToggle: (v: boolean) => this.patch((d: BrowserSettings) => { d.pullToRefreshEnabled = v; }) })
          this.CardDivider()
          SwitchSettingRow({ palette: this.palette, icon: $r('app.media.ic_bolt'), title: '阔屏 / 折叠屏全局握持自适应', sub: '根据握持手与折叠状态智能镜像工具栏、菜单与悬浮栏方向', isOn: this.settings.smartAdaptiveLayout, onToggle: (v: boolean) => this.patch((d: BrowserSettings) => { d.smartAdaptiveLayout = v; }) })
          this.CardDivider()
          this.SegmentRow($r('sys.symbol.plus'), '标签页新建按钮位置', '自适应停靠左手左下角或右手右下角', 'fab', FAB_OPTIONS, (k: string) => this.patch((d: BrowserSettings) => { d.fabPositionMode = k as FabPositionMode; }))
        }.cardSurface()

        SectionHeaderRow({ palette: this.palette, title: '浏览器身份（User-Agent）', sub: '内置多端常用 UA，切换即刻生效' })
        Column({ space: 10 }) {
          Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.SpaceBetween }) {
            ForEach(UserAgentManager.PRESETS, (p: UserAgentPreset) => {
              this.UaPresetCard(p)
            }, (p: UserAgentPreset) => p.id)
          }.width('100%')
          if (this.settings.userAgentPreset === UserAgentPresetId.CUSTOM) {
            Row({ space: 8 }) {
              TextInput({ text: this.customUaDraft, placeholder: '输入自定义 User-Agent...' }).fontSize(13).fontColor(this.palette.textPrimary).placeholderColor(this.palette.textSecondary)
                .backgroundColor(this.palette.pageBg).borderRadius(RADIUS_INPUT).height(40).padding({ left: 12, right: 12 }).layoutWeight(1)
                .onChange((v: string) => { this.customUaDraft = v; }).onSubmit(() => this.patch((d: BrowserSettings) => { d.customUserAgent = this.customUaDraft.trim(); }))
              Button('应用').height(36).fontSize(12).fontWeight(FontWeight.Medium).fontColor(this.palette.onAccent).backgroundColor(this.palette.accent).borderRadius(18).padding({ left: 14, right: 14 })
                .onClick(() => this.patch((d: BrowserSettings) => { d.customUserAgent = this.customUaDraft.trim(); }))
            }.width('100%').transition(inlineRevealTransition())
          }
          Column({ space: 5 }) {
            Row() {
              Text(`当前生效：${UserAgentManager.getPresetById(this.settings.userAgentPreset).name}`).fontSize(12).fontWeight(FontWeight.Medium).fontColor(this.palette.textPrimary).layoutWeight(1)
              Row({ space: 4 }) { SymbolGlyph($r('sys.symbol.rectangle_on_rectangle')).fontSize(13).fontColor([this.palette.accent]); Text('复制').fontSize(12).fontColor(this.palette.accent) }
                .padding({ left: 8, right: 8, top: 4, bottom: 4 }).borderRadius(RADIUS_ICON_BOX).backgroundColor(this.palette.accentSoftBg).onClick(() => this.onCopyUserAgent(this.uaText()))
            }.width('100%')
            Text(this.uaText()).fontSize(11).lineHeight(16).fontColor(this.palette.textSecondary).maxLines(3).textOverflow({ overflow: TextOverflow.Ellipsis })
          }.width('100%').padding(11).borderRadius(RADIUS_SUBCARD).backgroundColor(this.palette.pageBg).alignItems(HorizontalAlign.Start)
        }.cardSurface().padding(12)

        SectionHeaderRow({ palette: this.palette, title: '搜索与外观', sub: '' })
        Column() {
          Column({ space: 9 }) {
            Row({ space: 12 }) {
              Stack({ alignContent: Alignment.Center }) { SymbolGlyph($r('sys.symbol.magnifyingglass')).fontSize(18).fontColor([this.palette.accent]) }.width(34).height(34).borderRadius(RADIUS_ICON_BOX).backgroundColor(this.palette.accentSoftBg)
              Text('默认搜索引擎').fontSize(15).fontWeight(FontWeight.Medium).fontColor(this.palette.textPrimary).layoutWeight(1)
              Text(this.searchEngineLabel()).fontSize(11).fontWeight(FontWeight.Medium).fontColor(this.palette.accent).padding({ left: 8, right: 8, top: 3, bottom: 3 }).borderRadius(RADIUS_ICON_BOX).backgroundColor(this.palette.accentSoftBg)
            }.width('100%').alignItems(VerticalAlign.Center)
            this.SearchEngineTrack('国内常用', CN_SEARCH_ENGINES, 4, 0)
            this.SearchEngineTrack('境外常用', GLOBAL_SEARCH_ENGINES, 6, 2)
            Column({ space: 6 }) {
              Text('自定义').fontSize(11).fontColor(this.palette.textSecondary).width('100%').padding({ left: 2, top: 2 })
              Row({ space: 4 }) {
                Column() { this.SegPill('engine', SearchEngineId.CUSTOM, this.customSearchPillLabel(), () => this.selectCustomSearchEngine()) }.layoutWeight(1)
              }.width('100%').padding(3).borderRadius(20).backgroundColor(this.palette.pageBg)
            }.width('100%')
            this.CustomSearchEngineEditor()
          }.width('100%').padding({ left: 14, right: 14, top: 12, bottom: 13 })
          this.CardDivider()
          this.SegmentRow($r('sys.symbol.wand_and_stars'), '主题外观', '', 'theme', THEME_OPTIONS, (k: string) => this.patch((d: BrowserSettings) => { d.themeMode = k as ThemeMode; }))
          this.CardDivider()
          this.SegmentRow($r('sys.symbol.book'), '网页文字缩放', '', 'zoom', TEXT_ZOOM_OPTIONS, (k: string) => this.patch((d: BrowserSettings) => { d.textZoom = Number(k); }))
          this.CardDivider()
          SwitchSettingRow({ palette: this.palette, icon: $r('app.media.ic_settings'), title: '网页智能深色适配', sub: '深色模式下自动优化未适配暗黑主题的网页，夜间浏览不刺眼', isOn: this.settings.forceWebDark, onToggle: (v: boolean) => this.patch((d: BrowserSettings) => { d.forceWebDark = v; }) })
        }.cardSurface()

        SectionHeaderRow({ palette: this.palette, title: '内核性能与隐私防护', sub: '优化鸿蒙设备负载、内存与流量消耗' })
        Column() {
          this.ActionRow($r('app.media.ic_speed'), undefined, '内核性能与省电中心', () => '查看实时防护统计、活跃/休眠标签与估算节省内存', 'normal', true, () => this.onOpenPerformanceCenter())
          this.CardDivider()
          SwitchSettingRow({ palette: this.palette, icon: $r('app.media.ic_shield'), title: '网页净化与广告拦截', sub: 'EasyList 原生内核过滤、网页元素隐藏与广告弹窗拦截', isOn: this.settings.adBlockEnabled, onToggle: (v: boolean) => this.patch((d: BrowserSettings) => { d.adBlockEnabled = v; }) })
          if (this.settings.adBlockEnabled) {
            this.CardDivider()
            this.ActionRow(undefined, $r('sys.symbol.checkmark_shield_fill'), '广告拦截规则与高级防护', () => `已生效 ${this.adBlockRuleCount} 条规则 · AI 智能去广告${this.settings.adBlockAiEnabled ? '已开' : '已关'}`, 'normal', true, () => this.onOpenAdBlockRules())
          }
          this.CardDivider()
          this.ActionRow(
            undefined, $r('sys.symbol.gearshape'), '网站设置与权限',
            () => this.sitePermissionOverrideCount > 0
              ? `已配置 ${this.sitePermissionOverrideCount} 项站点权限 · 位置、摄像头、弹窗与重定向`
              : '管理位置、摄像头、麦克风、弹出式窗口和重定向默认策略',
            'normal', true, () => this.onOpenSiteSettings()
          )
          this.CardDivider()
          SwitchSettingRow({ palette: this.palette, icon: $r('app.media.ic_video'), title: '网页媒体嗅探', sub: '开启后自动识别网页视频与流媒体，直链一键下载、流媒体极简播放；关闭时零注入零开销', isOn: this.settings.mediaSnifferEnabled, onToggle: (v: boolean) => this.patch((d: BrowserSettings) => { d.mediaSnifferEnabled = v; }) })
          this.CardDivider()
          SwitchSettingRow({ palette: this.palette, icon: $r('app.media.ic_lock'), title: '阻止网页强制唤起第三方 App', sub: '拦截非 HTTP/HTTPS 私有跳转协议', isOn: this.settings.blockAppSchemes, onToggle: (v: boolean) => this.patch((d: BrowserSettings) => { d.blockAppSchemes = v; }) })
          this.CardDivider()
          SwitchSettingRow({ palette: this.palette, icon: $r('app.media.ic_speed'), title: '无图极速省流模式', sub: '暂停加载网页图片，弱网或漫游时显著节省流量与加载时间', isOn: this.settings.noImageMode, onToggle: (v: boolean) => this.patch((d: BrowserSettings) => { d.noImageMode = v; }) })
          this.CardDivider()
          SwitchSettingRow({ palette: this.palette, icon: $r('app.media.ic_bolt'), title: '内存省电模式（Memory Saver）', sub: '自动休眠超限后台标签释放渲染内存', isOn: this.settings.memorySaverEnabled, onToggle: (v: boolean) => this.patch((d: BrowserSettings) => { d.memorySaverEnabled = v; }) })
          if (this.settings.memorySaverEnabled) {
            Row({ space: 8 }) {
              Text('活跃标签上限').fontSize(13).fontColor(this.palette.textSecondary).layoutWeight(1)
              Row({ space: 6 }) {
                ForEach(MAX_LIVE_TAB_OPTIONS, (n: number) => {
                  Column() { this.SegPill('maxTabs', `${n}`, `${n}`, () => this.patch((d: BrowserSettings) => { d.maxLiveTabs = n; })) }.width(40)
                }, (n: number) => `${n}`)
              }.padding(3).borderRadius(20).backgroundColor(this.palette.pageBg)
            }.width('100%').padding({ left: 60, right: 14, top: 0, bottom: 12 }).alignItems(VerticalAlign.Center).transition(inlineRevealTransition())
          }
          this.CardDivider()
          SwitchSettingRow({ palette: this.palette, icon: $r('app.media.ic_desktop'), title: '轻载单渲染进程优化（推荐）', sub: '多标签共享内核渲染进程降低内存（重启生效）', isOn: this.settings.renderMode === RenderModeSetting.BALANCED_SINGLE, onToggle: (v: boolean) => this.patch((d: BrowserSettings) => { d.renderMode = v ? RenderModeSetting.BALANCED_SINGLE : RenderModeSetting.ISOLATED_MULTI; }) })
        }.cardSurface()

        SectionHeaderRow({ palette: this.palette, title: '数据同步与隐私', sub: '' })
        Column() {
          this.ActionRow(undefined, $r('sys.symbol.icloud_badge_arrow_2_circlepath'), 'WebDAV 书签云同步', () => this.webDavSubText(), 'normal', true, () => this.onOpenWebDavSync())
          this.CardDivider()
          this.ActionRow(undefined, $r('sys.symbol.checkmark_shield_fill'), '隐私政策与权限说明', () => `纯本地运行 · 零账号与三方统计 SDK · ${AppVersion.DISPLAY_VERSION}`, 'normal', true, () => this.onOpenPrivacyPolicy())
          this.CardDivider()
          this.ActionRow(undefined, $r('sys.symbol.trash'), '清除浏览缓存与 Cookie', () => '释放本地磁盘缓存并退出已登录站点', 'danger', false, () => this.onRequestClearCache())
        }.cardSurface()
        Blank().height(20)
      }.width('100%').constraintSize({ maxWidth: this.layout.settingsMaxWidth }).padding({ top: this.topInset, left: Math.max(this.layout.horizontalPadding, this.windowSafeInsets.safeLeft), right: Math.max(this.layout.horizontalPadding, this.windowSafeInsets.safeRight) }).alignItems(HorizontalAlign.Center)
    }.width('100%').height('100%').align(Alignment.Top).scrollBar(BarState.Off).edgeEffect(EdgeEffect.Spring)
      .expandSafeArea([SafeAreaType.SYSTEM], this.windowSafeInsets.isPortraitThreeButton ? [SafeAreaEdge.TOP] : [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
      .onDidScroll(() => this.handleScroll())
  }
}
