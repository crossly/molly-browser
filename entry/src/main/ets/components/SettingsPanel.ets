import {
  BrowserSettings, cloneSettings, CN_SEARCH_ENGINES, createDefaultSettings, createDefaultWebDavConfig,
  getOverseasGlobalSearchEngines, getSearchEngineLabel, GLOBAL_SEARCH_ENGINES, isValidCustomSearchTemplate,
  resolveSearchEngineOption, SearchEngineId, SearchEngineOption, ThemeMode, ToolbarPosition, UserAgentPresetId,
  WebDavSyncConfig
} from '../model/BrowserTypes';
import { ENABLE_MEDIA_SNIFFER } from 'BuildProfile';
import { MediaSnifferSettingRow } from 'entry/ets/channel/MediaChannel';
import { AppConfig } from '../model/AppConfig';
import { I18n, trLang } from '../theme/I18n';
import {
  BrowserPalette, fastMotion, fireHaptic, HAPTIC_TICK, inlineRevealTransition, MOTION_MICRO,
  RADIUS_CARD, RADIUS_ICON_BOX, RADIUS_INPUT, RADIUS_SUBCARD
} from '../theme/BrowserTheme';
import { AppVersion } from '../model/AppVersion';
import {
  createDefaultLayoutMetrics, createDefaultWindowSafeInsets, isSideFloatingSupported, LayoutMetrics, WindowSafeInsets
} from '../model/LayoutMetrics';
import { UserAgentManager, UserAgentPreset } from '../engine/UserAgentManager';
import { GripAwarenessService } from '../services/GripAwarenessService';
import { WebDavSyncService } from '../services/WebDavSyncService';
import { SectionHeaderRow, SwitchSettingRow } from './OverlayPrimitives';

interface SegmentItem { key: string; labelZh: string; labelEn: string; }
type SegField = 'theme' | 'zoom' | 'engine';
const THEME_OPTIONS: SegmentItem[] = [
  { key: ThemeMode.SYSTEM, labelZh: '跟随系统', labelEn: 'Follow System' },
  { key: ThemeMode.LIGHT, labelZh: '浅色模式', labelEn: 'Light' },
  { key: ThemeMode.DARK, labelZh: '深色模式', labelEn: 'Dark' }
];
const TEXT_ZOOM_OPTIONS: SegmentItem[] = [
  { key: '85', labelZh: '85%', labelEn: '85%' },
  { key: '100', labelZh: '100%', labelEn: '100%' },
  { key: '115', labelZh: '115%', labelEn: '115%' },
  { key: '130', labelZh: '130%', labelEn: '130%' }
];

@Component
export struct SettingsPanel {
  @StorageProp('windowSafeInsets') windowSafeInsets: WindowSafeInsets = createDefaultWindowSafeInsets();
  @StorageProp('reducedMotion') reducedMotion: boolean = false;
  @StorageProp('appIsZh') isZh: boolean = I18n.isZh();
  @StorageProp('appIsMainlandCn') isMainlandCn: boolean = I18n.isMainlandChina();
  @Prop palette: BrowserPalette;
  @Prop @Watch('syncDraft') settings: BrowserSettings = createDefaultSettings();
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
  @State showCustomSearchEditor: boolean = false;
  @State showUaPicker: boolean = false;
  private settingsScroller: Scroller = new Scroller();
  private lastScrolled: boolean = false;
  onUpdateSettings: (next: BrowserSettings) => void = () => {};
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

  private syncDraft(): void {
    if (!this.showCustomSearchEditor) {
      this.customSearchNameDraft = this.settings.customSearchEngineName;
      this.customSearchTemplateDraft = this.settings.customSearchEngineTemplate;
    }
    if (!this.showUaPicker || this.settings.userAgentPreset !== UserAgentPresetId.CUSTOM) {
      this.customUaDraft = this.settings.customUserAgent;
    }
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

  private t(zh: string, en: string): string { return trLang(this.isZh, zh, en); }
  private patch(fn: (d: BrowserSettings) => void): void { const d = cloneSettings(this.settings); fn(d); this.onUpdateSettings(d); }
  private uaText(): string { return UserAgentManager.resolveUserAgent(this.settings.userAgentPreset, this.settings.customUserAgent, false); }
  private setEngine(id: SearchEngineId): void {
    this.showCustomSearchEditor = false;
    this.customSearchNameDraft = this.settings.customSearchEngineName;
    this.customSearchTemplateDraft = this.settings.customSearchEngineTemplate;
    this.customSearchError = '';
    if (this.settings.searchEngine !== id) { this.patch((d: BrowserSettings) => { d.searchEngine = id; }); }
  }
  private searchEngineLabel(): string {
    if (this.settings.searchEngine === SearchEngineId.CUSTOM && isValidCustomSearchTemplate(this.settings.customSearchEngineTemplate)) {
      return this.customSearchPillLabel();
    }
    return getSearchEngineLabel(
      resolveSearchEngineOption(this.settings.searchEngine, this.settings.customSearchEngineName, this.settings.customSearchEngineTemplate),
      this.isZh
    );
  }
  private customSearchPillLabel(): string {
    const n = this.settings.customSearchEngineName.trim();
    return n.length > 0 ? n : this.t('自定义', 'Custom');
  }
  private applyCustomSearchEngine(): void {
    const tpl = this.customSearchTemplateDraft.trim();
    if (!isValidCustomSearchTemplate(tpl)) {
      this.customSearchError = this.t('搜索地址需以 http(s):// 开头，并用 %s 代表搜索词', 'URL must start with http(s):// and include %s for the query');
      return;
    }
    this.customSearchError = '';
    fireHaptic(HAPTIC_TICK);
    this.patch((d: BrowserSettings) => {
      d.customSearchEngineName = this.customSearchNameDraft.trim();
      d.customSearchEngineTemplate = tpl;
      d.searchEngine = SearchEngineId.CUSTOM;
    });
    this.showCustomSearchEditor = false;
  }

  private isSegSelected(field: SegField, optionKey: string): boolean {
    if (field === 'theme') { return this.settings.themeMode === optionKey; }
    if (field === 'zoom') { return `${this.settings.textZoom}` === optionKey; }
    return this.settings.searchEngine === optionKey;
  }

  private toolbarPosLabel(): string {
    if (this.settings.toolbarPosition === ToolbarPosition.TOP) { return this.t('顶部固定', 'Top Fixed'); }
    if (this.settings.toolbarPosition === ToolbarPosition.BOTTOM_FIXED) { return this.t('底部固定', 'Bottom Fixed'); }
    return this.t('底部悬浮', 'Floating Bottom');
  }

  private formFactorLabel(): string {
    const _zh = this.isZh;
    return GripAwarenessService.getFormFactorLabel(this.layout.formFactor);
  }

  private sideFloatingSubText(): string {
    if (!this.settings.sideFloatingToolbar) {
      return this.t(
        '仅阔直板、折叠展开与平板生效；合盖或窄屏自动回退上方所选布局',
        'Active on wide phones, unfolded foldables, and tablets; falls back to the layout above on compact screens'
      );
    }
    if (isSideFloatingSupported(this.layout.formFactor)) {
      return this.t(
        `当前形态已生效 · 极简液态竖胶囊（搜索直达 · 刷新/回顶变形 · 站点盾牌），合盖自动回退「${this.toolbarPosLabel()}」`,
        `Active on current form factor · Floating side pill (Search · Reload/Top · Site Shield), falls back to "${this.toolbarPosLabel()}" when folded`
      );
    }
    return this.t(
      `当前为${this.formFactorLabel()}，已自动回退为「${this.toolbarPosLabel()}」`,
      `Currently ${this.formFactorLabel()}, automatically using "${this.toolbarPosLabel()}"`
    );
  }

  private autoHideSubText(): string {
    return (this.settings.sideFloatingToolbar && isSideFloatingSupported(this.layout.formFactor))
      ? this.t('网页下滑时侧边胶囊自动半透明贴边收敛，上滑即刻恢复', 'Side pill tucks softly to the edge while scrolling down and restores on scroll up')
      : this.t('网页下滑平滑收起，上滑立即跟手呼出', 'Smoothly hides while scrolling down and returns on scroll up');
  }

  private webDavProviderLabel(): string {
    if (this.webDavConfig.preset === 'jianguoyun') { return this.t('坚果云', 'Jianguoyun'); }
    return WebDavSyncService.getProviderDisplayName(this.webDavConfig);
  }

  private webDavRelativeTimeLabel(ts: number): string {
    if (!Number.isFinite(ts) || ts <= 0) { return ''; }
    if (this.isZh) { return WebDavSyncService.formatRelativeSyncTime(ts); }
    const diffSec = Math.max(0, Math.floor((Date.now() - ts) / 1000));
    if (diffSec < 45) { return 'just now'; }
    const diffMin = Math.floor(diffSec / 60);
    if (diffMin < 60) { return `${diffMin}m ago`; }
    const diffHour = Math.floor(diffMin / 60);
    if (diffHour < 24) { return `${diffHour}h ago`; }
    const diffDay = Math.floor(diffHour / 24);
    if (diffDay < 30) { return `${diffDay}d ago`; }
    const d = new Date(ts);
    return `${d.getMonth() + 1}/${d.getDate()}`;
  }

  private webDavSubText(): string {
    if (this.webDavSyncing) { return this.t('正在与 WebDAV 云端合并书签...', 'Syncing bookmarks with WebDAV...'); }
    if (!this.webDavConfig.enabled) {
      return this.t(
        '支持坚果云、Nextcloud、NAS 等标准 WebDAV 加密同步书签',
        'Sync bookmarks over standard WebDAV (Nextcloud, NAS, Jianguoyun, etc.)'
      );
    }
    const provider = this.webDavProviderLabel();
    if (this.webDavConfig.lastError.length > 0) {
      return this.t(`已开启（${provider}）· 上次同步异常，点击检查配置`, `Enabled (${provider}) · Last sync failed, tap to inspect`);
    }
    const syncTime = this.webDavRelativeTimeLabel(this.webDavConfig.lastSyncAt);
    return this.t(
      syncTime.length > 0 ? `已开启（${provider}）· 上次同步 ${syncTime}` : `已开启（${provider}）· 尚未同步`,
      syncTime.length > 0 ? `Enabled (${provider}) · Last synced ${syncTime}` : `Enabled (${provider}) · Not synced yet`
    );
  }

  private uaPresetName(preset: UserAgentPreset): string {
    const _zh = this.isZh;
    return UserAgentManager.getPresetName(preset.id);
  }

  private uaPresetTag(preset: UserAgentPreset): string {
    const _zh = this.isZh;
    return UserAgentManager.getPresetTag(preset.id);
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

  @Builder private SegPill(field: SegField, optionKey: string, labelFn: () => string, onTap: () => void) {
    Text(labelFn()).fontSize(12).minFontSize(9.5).maxFontSize(12).fontWeight(this.isSegSelected(field, optionKey) ? FontWeight.Medium : FontWeight.Normal)
      .fontColor(this.isSegSelected(field, optionKey) ? this.palette.accent : this.palette.textPrimary)
      .width('100%').height(34).padding({ left: 2, right: 2 }).textAlign(TextAlign.Center).borderRadius(17)
      .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
      .backgroundColor(this.isSegSelected(field, optionKey) ? this.palette.accentSoftBg : Color.Transparent)
      .border({ width: this.isSegSelected(field, optionKey) ? 1 : 0, color: this.palette.accent })
      .animation(fastMotion(MOTION_MICRO)).onClick(() => onTap())
  }

  @Builder private ActionRow(
    icon: Resource | undefined, symbol: Resource | undefined, titleFn: () => string,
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
        Text(titleFn()).fontSize(15).fontWeight(FontWeight.Medium)
          .fontColor(tone === 'danger' ? this.palette.danger : this.palette.textPrimary)
        Text(subFn()).fontSize(12).lineHeight(17).fontColor(this.palette.textSecondary)
      }.alignItems(HorizontalAlign.Start).layoutWeight(1)
      if (showChevron) { SymbolGlyph($r('sys.symbol.chevron_right')).fontSize(15).fontColor([this.palette.textSecondary]) }
    }.width('100%').padding({ left: 14, right: 14, top: 13, bottom: 13 }).alignItems(VerticalAlign.Center).onClick(() => onTap())
  }

  @Builder private SegmentRow(
    symbol: Resource, titleFn: () => string, subFn: () => string,
    field: 'theme' | 'zoom', options: SegmentItem[], onSelect: (key: string) => void
  ) {
    Column({ space: 9 }) {
      Row({ space: 12 }) {
        Stack({ alignContent: Alignment.Center }) {
          SymbolGlyph(symbol).fontSize(18).fontColor([this.palette.accent])
        }.width(34).height(34).borderRadius(RADIUS_ICON_BOX).backgroundColor(this.palette.accentSoftBg)
        Column({ space: 2 }) {
          Text(titleFn()).fontSize(15).fontWeight(FontWeight.Medium).fontColor(this.palette.textPrimary)
          if (subFn().length > 0) { Text(subFn()).fontSize(12).fontColor(this.palette.textSecondary) }
        }.alignItems(HorizontalAlign.Start).layoutWeight(1)
        if (field === 'zoom') {
          Text(`${this.settings.textZoom}%`).fontSize(11).fontWeight(FontWeight.Medium).fontColor(this.palette.accent)
            .padding({ left: 8, right: 8, top: 3, bottom: 3 }).borderRadius(RADIUS_ICON_BOX).backgroundColor(this.palette.accentSoftBg)
        }
      }.width('100%').alignItems(VerticalAlign.Center)
      Row({ space: 6 }) {
        ForEach(options, (opt: SegmentItem) => {
          Column() { this.SegPill(field, opt.key, () => this.t(opt.labelZh, opt.labelEn), () => onSelect(opt.key)) }.layoutWeight(1)
        }, (opt: SegmentItem) => `${opt.key}_${this.isZh ? 'z' : 'e'}`)
      }.width('100%').padding(3).borderRadius(20).backgroundColor(this.palette.pageBg)
    }.width('100%').padding({ left: 14, right: 14, top: 12, bottom: 13 })
  }

  @Builder private UaPresetCard(preset: UserAgentPreset) {
    Row({ space: 6 }) {
      Column({ space: 2 }) {
        Text(this.uaPresetName(preset)).fontSize(13).fontWeight(this.settings.userAgentPreset === preset.id ? FontWeight.Medium : FontWeight.Normal)
          .fontColor(this.settings.userAgentPreset === preset.id ? this.palette.accent : this.palette.textPrimary)
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(this.uaPresetTag(preset)).fontSize(10).fontColor(this.settings.userAgentPreset === preset.id ? this.palette.accent : this.palette.textSecondary)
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

  @Builder private BarCard(mode: ToolbarPosition, labelFn: () => string, descFn: () => string) {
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
      Text(labelFn()).fontSize(13).fontWeight(FontWeight.Medium).fontColor(this.settings.toolbarPosition === mode ? this.palette.accent : this.palette.textPrimary).maxLines(1)
      Text(descFn()).fontSize(10.5).fontColor(this.palette.textSecondary).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
    }.width('100%').padding({ left: 8, right: 8, top: 9, bottom: 9 }).borderRadius(15)
      .backgroundColor(this.settings.toolbarPosition === mode ? this.palette.accentSoftBg : this.palette.surfaceElevated)
      .border({ width: this.settings.toolbarPosition === mode ? 1.8 : 0.8, color: this.settings.toolbarPosition === mode ? this.palette.accent : this.palette.cardBorder })
      .animation(fastMotion(MOTION_MICRO)).onClick(() => this.patch((d: BrowserSettings) => { d.toolbarPosition = mode; }))
  }

  @Builder private SearchEngineTrack(labelFn: () => string, engines: SearchEngineOption[], space: number, topPad: number) {
    Column({ space: 6 }) {
      Text(labelFn()).fontSize(11).fontColor(this.palette.textSecondary).width('100%').padding({ left: 2, top: topPad })
      Row({ space: space }) {
        ForEach(engines, (eng: SearchEngineOption) => {
          Column() { this.SegPill('engine', eng.id, () => getSearchEngineLabel(eng, this.isZh), () => this.setEngine(eng.id)) }.layoutWeight(1)
        }, (eng: SearchEngineOption) => `${eng.id}_${this.isZh ? 'z' : 'e'}`)
      }.width('100%').padding(3).borderRadius(20).backgroundColor(this.palette.pageBg)
    }.width('100%')
  }

  @Builder private CustomSearchEngineEditor() {
    Column({ space: 8 }) {
      Row({ space: 6 }) {
        Text(this.t('自定义搜索地址', 'Custom Search URL')).fontSize(11).fontColor(this.palette.textSecondary).layoutWeight(1)
        Text(this.t('用 %s 代表搜索词', 'Use %s for query')).fontSize(10.5).fontColor(this.palette.textSecondary)
      }.width('100%')
      TextInput({ text: this.customSearchNameDraft, placeholder: this.t('显示名称（可选），如 Google 香港', 'Display name (optional), e.g. Startpage') })
        .fontSize(13).fontColor(this.palette.textPrimary).placeholderColor(this.palette.textSecondary)
        .backgroundColor(this.palette.pageBg).borderRadius(RADIUS_INPUT).height(40).padding({ left: 12, right: 12 }).width('100%')
        .onChange((v: string) => { this.customSearchNameDraft = v; this.customSearchError = ''; })
      TextInput({ text: this.customSearchTemplateDraft, placeholder: this.t('https://www.google.com.hk/search?q=%s', 'https://www.google.com/search?q=%s') })
        .fontSize(13).fontColor(this.palette.textPrimary).placeholderColor(this.palette.textSecondary)
        .backgroundColor(this.palette.pageBg).borderRadius(RADIUS_INPUT).height(40).padding({ left: 12, right: 12 }).width('100%')
        .onChange((v: string) => { this.customSearchTemplateDraft = v; this.customSearchError = ''; })
      Row({ space: 10 }) {
        Button(this.t('保存并启用', 'Save & Enable')).height(34).fontSize(12).fontWeight(FontWeight.Medium).fontColor(this.palette.onAccent).backgroundColor(this.palette.accent).borderRadius(17).padding({ left: 14, right: 14 })
          .onClick(() => this.applyCustomSearchEngine())
        if (this.settings.searchEngine === SearchEngineId.CUSTOM) {
          Text(this.t('当前使用中', 'Active')).fontSize(11).fontColor(this.palette.accent)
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
              Text(this.t(`${AppVersion.APP_NAME_ZH} · ${AppVersion.APP_NAME_EN}`, 'Molly Browser')).fontSize(17).fontWeight(FontWeight.Bold).fontColor(this.palette.textPrimary)
                .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).flexShrink(1)
              Text(`v${AppVersion.VERSION_NAME}`).fontSize(11).fontWeight(FontWeight.Medium).fontColor(this.palette.accent)
                .padding({ left: 7, right: 7, top: 2, bottom: 2 }).borderRadius(8).backgroundColor(this.palette.accentSoftBg)
                .maxLines(1).flexShrink(0)
            }.width('100%').alignItems(VerticalAlign.Center)
            Text(this.t('ArkWeb 原生内核 · 纯本地零追踪', 'ArkWeb Engine · Local-First & Zero Tracking'))
              .fontSize(12).lineHeight(16).fontColor(this.palette.textSecondary).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          }.alignItems(HorizontalAlign.Start).layoutWeight(1)
        }.width('100%').padding(15).margin({ top: 14 }).borderRadius(RADIUS_CARD)
          .backgroundColor(this.palette.cardBg).border({ width: 0.5, color: this.palette.cardBorder })
          .shadow({ radius: 14, color: this.palette.isDark ? '#30000000' : '#0E141016', offsetX: 0, offsetY: 4 })

        SectionHeaderRow({
          palette: this.palette,
          title: this.t('工具栏与单手体验', 'Toolbar & One-Handed Ergonomics'),
          sub: this.t('专为 16:9.5 阔屏与折叠屏单手操控优化', 'Optimized for one-handed use on wide screens and foldables')
        })
        Column() {
          Row({ space: 8 }) {
            Column() { this.BarCard(ToolbarPosition.BOTTOM, () => this.t('底部悬浮', 'Floating'), () => this.t('悬浮胶囊', 'Pill bar')) }.layoutWeight(1)
            Column() { this.BarCard(ToolbarPosition.BOTTOM_FIXED, () => this.t('底部固定', 'Bottom'), () => this.t('贴底全宽', 'Full-width')) }.layoutWeight(1)
            Column() { this.BarCard(ToolbarPosition.TOP, () => this.t('顶部固定', 'Top'), () => this.t('贴顶全宽', 'Full-width')) }.layoutWeight(1)
          }.width('100%').padding({ left: 12, right: 12, top: 12, bottom: 10 })
          this.CardDivider()
          SwitchSettingRow({
            palette: this.palette,
            icon: $r('app.media.ic_desktop'),
            title: this.t('阔屏 / 折叠屏侧边悬浮胶囊', 'Side Floating Pill (Wide & Foldable)'),
            sub: this.sideFloatingSubText(),
            isOn: this.settings.sideFloatingToolbar,
            onToggle: (v: boolean) => this.patch((d: BrowserSettings) => { d.sideFloatingToolbar = v; })
          })
          this.CardDivider()
          SwitchSettingRow({ palette: this.palette, icon: $r('app.media.ic_dock_bottom'), title: this.t('滚动时自动隐藏工具栏', 'Auto-Hide Toolbar on Scroll'), sub: this.autoHideSubText(), isOn: this.settings.autoHideToolbar, onToggle: (v: boolean) => this.patch((d: BrowserSettings) => { d.autoHideToolbar = v; }) })
          this.CardDivider()
          SwitchSettingRow({ palette: this.palette, icon: $r('app.media.ic_refresh'), title: this.t('网页深度下拉刷新', 'Pull Down to Refresh'), sub: this.t('在网页顶部深度下拉呼出浮动圆盘刷新页面', 'Pull down from the top of a page to refresh'), isOn: this.settings.pullToRefreshEnabled, onToggle: (v: boolean) => this.patch((d: BrowserSettings) => { d.pullToRefreshEnabled = v; }) })
          this.CardDivider()
          SwitchSettingRow({ palette: this.palette, icon: $r('app.media.ic_bolt'), title: this.t('全局握持自适应', 'Adaptive Grip Layout'), sub: this.t('按握持手自动镜像工具栏、菜单、侧边坞、操作提示条与多标签按钮位置', 'Automatically mirrors toolbar, menus, side dock, action banners, and new-tab controls to your holding hand'), isOn: this.settings.smartAdaptiveLayout, onToggle: (v: boolean) => this.patch((d: BrowserSettings) => { d.smartAdaptiveLayout = v; }) })
        }.cardSurface()

        SectionHeaderRow({ palette: this.palette, title: this.t('搜索与外观', 'Search & Appearance'), sub: '' })
        Column() {
          Column({ space: 9 }) {
            Row({ space: 12 }) {
              Stack({ alignContent: Alignment.Center }) { SymbolGlyph($r('sys.symbol.magnifyingglass')).fontSize(18).fontColor([this.palette.accent]) }.width(34).height(34).borderRadius(RADIUS_ICON_BOX).backgroundColor(this.palette.accentSoftBg)
              Text(this.t('默认搜索引擎', 'Default Search Engine')).fontSize(15).fontWeight(FontWeight.Medium).fontColor(this.palette.textPrimary).layoutWeight(1)
              Text(this.searchEngineLabel()).fontSize(11).fontWeight(FontWeight.Medium).fontColor(this.palette.accent).padding({ left: 8, right: 8, top: 3, bottom: 3 }).borderRadius(RADIUS_ICON_BOX).backgroundColor(this.palette.accentSoftBg)
            }.width('100%').alignItems(VerticalAlign.Center)
            if (this.isMainlandCn) {
              this.SearchEngineTrack(() => this.t('国内常用', 'China'), CN_SEARCH_ENGINES, 4, 0)
              this.SearchEngineTrack(() => this.t('境外常用', 'Global'), GLOBAL_SEARCH_ENGINES, 6, 2)
            } else if (AppConfig.IS_APPGALLERY) {
              this.SearchEngineTrack(() => this.t('常用搜索引擎', 'Global'), getOverseasGlobalSearchEngines(this.isZh), 6, 0)
            } else {
              this.SearchEngineTrack(() => this.t('境外常用', 'Global'), getOverseasGlobalSearchEngines(this.isZh), 6, 0)
              this.SearchEngineTrack(() => this.t('国内常用', 'China'), CN_SEARCH_ENGINES, 4, 2)
            }
            Row({ space: 8 }) {
              Text(this.t('自定义搜索引擎', 'Custom Search Engine'))
                .fontSize(12.5)
                .fontWeight(this.settings.searchEngine === SearchEngineId.CUSTOM ? FontWeight.Medium : FontWeight.Normal)
                .fontColor(this.settings.searchEngine === SearchEngineId.CUSTOM ? this.palette.accent : this.palette.textPrimary)
                .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
              if (this.settings.searchEngine === SearchEngineId.CUSTOM) {
                Text(this.customSearchPillLabel())
                  .fontSize(11).fontWeight(FontWeight.Medium).fontColor(this.palette.accent)
                  .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).constraintSize({ maxWidth: 120 })
              } else if (isValidCustomSearchTemplate(this.settings.customSearchEngineTemplate)) {
                Text(this.customSearchPillLabel())
                  .fontSize(11).fontColor(this.palette.textSecondary)
                  .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).constraintSize({ maxWidth: 120 })
              }
              SymbolGlyph(this.showCustomSearchEditor ? $r('sys.symbol.chevron_up') : $r('sys.symbol.chevron_down'))
                .fontSize(13)
                .fontColor([this.settings.searchEngine === SearchEngineId.CUSTOM ? this.palette.accent : this.palette.textSecondary])
            }
            .width('100%').height(38).padding({ left: 12, right: 12 }).margin({ top: 2 })
            .borderRadius(19)
            .backgroundColor(this.settings.searchEngine === SearchEngineId.CUSTOM ? this.palette.accentSoftBg : this.palette.pageBg)
            .border({ width: this.settings.searchEngine === SearchEngineId.CUSTOM ? 1 : 0, color: this.palette.accent })
            .alignItems(VerticalAlign.Center)
            .animation(fastMotion(MOTION_MICRO, this.reducedMotion))
            .onClick(() => {
              fireHaptic(HAPTIC_TICK);
              this.customSearchError = '';
              this.customSearchNameDraft = this.settings.customSearchEngineName;
              this.customSearchTemplateDraft = this.settings.customSearchEngineTemplate;
              this.showCustomSearchEditor = !this.showCustomSearchEditor;
            })
            if (this.showCustomSearchEditor) {
              Column() {
                this.CustomSearchEngineEditor()
              }.width('100%').padding({ top: 2 }).transition(inlineRevealTransition(this.reducedMotion))
            }
          }.width('100%').padding({ left: 14, right: 14, top: 12, bottom: 13 })
          this.CardDivider()
          this.SegmentRow($r('sys.symbol.wand_and_stars'), () => this.t('主题外观', 'Theme'), () => '', 'theme', THEME_OPTIONS, (k: string) => this.patch((d: BrowserSettings) => { d.themeMode = k as ThemeMode; }))
          this.CardDivider()
          this.SegmentRow($r('sys.symbol.book'), () => this.t('网页文字缩放', 'Page Text Zoom'), () => '', 'zoom', TEXT_ZOOM_OPTIONS, (k: string) => this.patch((d: BrowserSettings) => { d.textZoom = Number(k); }))
          this.CardDivider()
          SwitchSettingRow({ palette: this.palette, icon: $r('app.media.ic_settings'), title: this.t('网页智能深色适配', 'Smart Dark Mode for Webpages'), sub: this.t('深色模式下自动优化未适配暗黑主题的网页，夜间浏览不刺眼', 'Automatically adapts light webpages in dark mode for comfortable night reading'), isOn: this.settings.forceWebDark, onToggle: (v: boolean) => this.patch((d: BrowserSettings) => { d.forceWebDark = v; }) })
        }.cardSurface()

        SectionHeaderRow({ palette: this.palette, title: this.t('防护与高级浏览', 'Protection & Advanced Browsing'), sub: this.t('隐私净化、站点权限与按需功能', 'Content filtering, site permissions, and on-demand tools') })
        Column() {
          SwitchSettingRow({ palette: this.palette, icon: $r('app.media.ic_shield'), title: this.t('网页净化与广告拦截', 'Content & Ad Blocker'), sub: this.t('EasyList 原生内核过滤、网页元素隐藏与广告弹窗拦截', 'Native EasyList filtering, cosmetic hiding, and popup blocking'), isOn: this.settings.adBlockEnabled, onToggle: (v: boolean) => this.patch((d: BrowserSettings) => { d.adBlockEnabled = v; }) })
          if (this.settings.adBlockEnabled) {
            this.CardDivider()
            this.ActionRow(
              undefined, $r('sys.symbol.checkmark_shield_fill'), () => this.t('广告拦截规则与高级防护', 'Filter Rules & Advanced Protection'),
              () => this.t(
                `已生效 ${this.adBlockRuleCount} 条规则 · AI 智能去广告${this.settings.adBlockAiEnabled ? '已开' : '已关'}`,
                `${this.adBlockRuleCount} active rules · Smart Ad Filter ${this.settings.adBlockAiEnabled ? 'On' : 'Off'}`
              ),
              'normal', true, () => this.onOpenAdBlockRules()
            )
          }
          this.CardDivider()
          this.ActionRow(
            undefined, $r('sys.symbol.gearshape'), () => this.t('网站设置与权限', 'Site Settings & Permissions'),
            () => this.sitePermissionOverrideCount > 0
              ? this.t(
                `已配置 ${this.sitePermissionOverrideCount} 项站点权限 · 位置、摄像头、弹窗与重定向`,
                `${this.sitePermissionOverrideCount} site overrides · Location, camera, popups & redirects`
              )
              : this.t('管理位置、摄像头、麦克风、弹出式窗口和重定向默认策略', 'Manage defaults for location, camera, microphone, popups, and redirects'),
            'normal', true, () => this.onOpenSiteSettings()
          )
          if (ENABLE_MEDIA_SNIFFER) {
            MediaSnifferSettingRow({
              palette: this.palette,
              isOn: this.settings.mediaSnifferEnabled,
              onToggle: (v: boolean) => this.patch((d: BrowserSettings) => { d.mediaSnifferEnabled = v; })
            })
          }
          this.CardDivider()
          SwitchSettingRow({ palette: this.palette, icon: $r('app.media.ic_lock'), title: this.t('阻止网页强制唤起第三方 App', 'Block External App Launches'), sub: this.t('拦截非 HTTP/HTTPS 私有跳转协议', 'Block non-HTTP/HTTPS custom URL schemes'), isOn: this.settings.blockAppSchemes, onToggle: (v: boolean) => this.patch((d: BrowserSettings) => { d.blockAppSchemes = v; }) })
          this.CardDivider()
          SwitchSettingRow({ palette: this.palette, icon: $r('app.media.ic_speed'), title: this.t('无图极速省流模式', 'Data Saver (No Images)'), sub: this.t('暂停加载网页图片，弱网或漫游时显著节省流量与加载时间', 'Pause webpage images to save data and speed up loading on slow networks'), isOn: this.settings.noImageMode, onToggle: (v: boolean) => this.patch((d: BrowserSettings) => { d.noImageMode = v; }) })
          this.CardDivider()
          Row({ space: 12 }) {
            Stack({ alignContent: Alignment.Center }) {
              Image($r('app.media.ic_globe')).width(18).height(18).fillColor(this.palette.accent)
            }.width(34).height(34).borderRadius(RADIUS_ICON_BOX).backgroundColor(this.palette.accentSoftBg)
            Column({ space: 2 }) {
              Text(this.t('浏览器标识（UA）', 'User-Agent')).fontSize(15).fontWeight(FontWeight.Medium).fontColor(this.palette.textPrimary)
              Text(this.t(
                `当前：${this.uaPresetName(UserAgentManager.getPresetById(this.settings.userAgentPreset))}`,
                `Current: ${this.uaPresetName(UserAgentManager.getPresetById(this.settings.userAgentPreset))}`
              ))
                .fontSize(12).fontColor(this.palette.textSecondary).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
            }.alignItems(HorizontalAlign.Start).layoutWeight(1)
            SymbolGlyph(this.showUaPicker ? $r('sys.symbol.chevron_up') : $r('sys.symbol.chevron_down'))
              .fontSize(15).fontColor([this.palette.textSecondary])
          }
          .width('100%').padding({ left: 14, right: 14, top: 13, bottom: 13 }).alignItems(VerticalAlign.Center)
          .onClick(() => { fireHaptic(HAPTIC_TICK); this.showUaPicker = !this.showUaPicker; })
          if (this.showUaPicker) {
            Column({ space: 10 }) {
              Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.SpaceBetween }) {
                ForEach(UserAgentManager.PRESETS, (p: UserAgentPreset) => {
                  this.UaPresetCard(p)
                }, (p: UserAgentPreset) => `${p.id}_${this.isZh ? 'z' : 'e'}`)
              }.width('100%')
              if (this.settings.userAgentPreset === UserAgentPresetId.CUSTOM) {
                Row({ space: 8 }) {
                  TextInput({ text: this.customUaDraft, placeholder: this.t('输入自定义 User-Agent...', 'Enter custom User-Agent...') }).fontSize(13).fontColor(this.palette.textPrimary).placeholderColor(this.palette.textSecondary)
                    .backgroundColor(this.palette.pageBg).borderRadius(RADIUS_INPUT).height(40).padding({ left: 12, right: 12 }).layoutWeight(1)
                    .onChange((v: string) => { this.customUaDraft = v; }).onSubmit(() => {
                      const clean = UserAgentManager.sanitizeUserAgent(this.customUaDraft);
                      this.customUaDraft = clean;
                      this.patch((d: BrowserSettings) => { d.customUserAgent = clean; });
                    })
                  Button(this.t('应用', 'Apply')).height(36).fontSize(12).fontWeight(FontWeight.Medium).fontColor(this.palette.onAccent).backgroundColor(this.palette.accent).borderRadius(18).padding({ left: 14, right: 14 })
                    .onClick(() => {
                      const clean = UserAgentManager.sanitizeUserAgent(this.customUaDraft);
                      this.customUaDraft = clean;
                      this.patch((d: BrowserSettings) => { d.customUserAgent = clean; });
                    })
                }.width('100%').transition(inlineRevealTransition(this.reducedMotion))
              }
              Column({ space: 5 }) {
                Row() {
                  Text(this.t(
                    `当前生效：${this.uaPresetName(UserAgentManager.getPresetById(this.settings.userAgentPreset))}`,
                    `Active: ${this.uaPresetName(UserAgentManager.getPresetById(this.settings.userAgentPreset))}`
                  )).fontSize(12).fontWeight(FontWeight.Medium).fontColor(this.palette.textPrimary).layoutWeight(1)
                  Row({ space: 4 }) { SymbolGlyph($r('sys.symbol.rectangle_on_rectangle')).fontSize(13).fontColor([this.palette.accent]); Text(this.t('复制', 'Copy')).fontSize(12).fontColor(this.palette.accent) }
                    .padding({ left: 8, right: 8, top: 4, bottom: 4 }).borderRadius(RADIUS_ICON_BOX).backgroundColor(this.palette.accentSoftBg).onClick(() => this.onCopyUserAgent(this.uaText()))
                }.width('100%')
                Text(this.uaText()).fontSize(11).lineHeight(16).fontColor(this.palette.textSecondary).maxLines(3).textOverflow({ overflow: TextOverflow.Ellipsis })
              }.width('100%').padding(11).borderRadius(RADIUS_SUBCARD).backgroundColor(this.palette.pageBg).alignItems(HorizontalAlign.Start)
            }.width('100%').padding({ left: 12, right: 12, top: 2, bottom: 14 }).transition(inlineRevealTransition(this.reducedMotion))
          }
        }.cardSurface()

        SectionHeaderRow({ palette: this.palette, title: this.t('数据同步与隐私', 'Sync & Privacy'), sub: '' })
        Column() {
          this.ActionRow(undefined, $r('sys.symbol.icloud_badge_arrow_2_circlepath'), () => this.t('WebDAV 书签云同步', 'WebDAV Bookmark Sync'), () => this.webDavSubText(), 'normal', true, () => this.onOpenWebDavSync())
          this.CardDivider()
          this.ActionRow(
            undefined, $r('sys.symbol.checkmark_shield_fill'), () => this.t('隐私政策与权限说明', 'Privacy Policy & Permissions'),
            () => this.t(
              `纯本地运行 · 零账号与三方统计 SDK · 开发者 ${AppConfig.DEVELOPER_NAME} · ${AppVersion.DISPLAY_VERSION}`,
              `Local-first · No accounts or analytics SDKs · Developer: ${AppConfig.DEVELOPER_NAME} · ${AppVersion.DISPLAY_VERSION}`
            ),
            'normal', true, () => this.onOpenPrivacyPolicy()
          )
          this.CardDivider()
          this.ActionRow(undefined, $r('sys.symbol.trash'), () => this.t('清除浏览缓存与 Cookie', 'Clear Cache & Cookies'), () => this.t('释放本地磁盘缓存并退出已登录站点', 'Free local disk cache and sign out of websites'), 'danger', false, () => this.onRequestClearCache())
        }.cardSurface()
        Blank().height(20)
      }.width('100%').constraintSize({ maxWidth: this.layout.settingsMaxWidth }).padding({ top: this.topInset, left: Math.max(this.layout.horizontalPadding, this.windowSafeInsets.safeLeft), right: Math.max(this.layout.horizontalPadding, this.windowSafeInsets.safeRight) }).alignItems(HorizontalAlign.Center)
    }.width('100%').height('100%').align(Alignment.Top).scrollBar(BarState.Off).edgeEffect(EdgeEffect.Spring)
      .expandSafeArea([SafeAreaType.SYSTEM], this.windowSafeInsets.isPortraitThreeButton ? [SafeAreaEdge.TOP] : [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
      .onDidScroll(() => this.handleScroll())
  }
}
