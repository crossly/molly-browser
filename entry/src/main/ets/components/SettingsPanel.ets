import {
  BrowserSettings, cloneSettings, CN_SEARCH_ENGINES, createDefaultSettings, FabPositionMode, getSearchEngineOption,
  GLOBAL_SEARCH_ENGINES, RenderModeSetting, SearchEngineId, SearchEngineOption, ThemeMode, ToolbarPosition, UserAgentPresetId
} from '../model/BrowserTypes';
import { BrowserPalette, fullPageTransition, MOTION_MICRO, RADIUS_CARD } from '../theme/BrowserTheme';
import { AppVersion } from '../model/AppVersion';
import { createDefaultLayoutMetrics, createDefaultWindowSafeInsets, LayoutMetrics, WindowSafeInsets } from '../model/LayoutMetrics';
import { UserAgentManager, UserAgentPreset } from '../engine/UserAgentManager';
import { GripAwarenessService, GripDetectionSource, GripHand } from '../services/GripAwarenessService';

interface SegmentItem { key: string; label: string; }
const FAB_OPTIONS: SegmentItem[] = [{ key: FabPositionMode.AUTO_GRIP, label: '智能握持自适应' }, { key: FabPositionMode.LEFT, label: '固定左下角' }, { key: FabPositionMode.RIGHT, label: '固定右下角' }];
const THEME_OPTIONS: SegmentItem[] = [{ key: ThemeMode.SYSTEM, label: '跟随系统' }, { key: ThemeMode.LIGHT, label: '浅色模式' }, { key: ThemeMode.DARK, label: '深色模式' }];
const TEXT_ZOOM_OPTIONS: SegmentItem[] = [{ key: '85', label: '85%' }, { key: '100', label: '100%' }, { key: '115', label: '115%' }, { key: '130', label: '130%' }];
const MAX_LIVE_TAB_OPTIONS: number[] = [2, 4, 6, 8];

@Component
struct SettingsCard {
  @Prop palette: BrowserPalette; @Prop cardPadding: number = 0; @Prop cardSpace: number = 0; @BuilderParam content: () => void;
  build() {
    Column({ space: this.cardSpace }) { this.content() }
      .width('100%').padding(this.cardPadding).borderRadius(RADIUS_CARD)
      .backgroundColor(this.palette.cardBg).border({ width: 0.6, color: this.palette.divider }).clip(true)
  }
}

@Component
struct SettingsSwitchRow {
  @Prop palette: BrowserPalette; @Prop icon: Resource; @Prop title: string = ''; @Prop sub: string = ''; @Prop isOn: boolean = false;
  onToggle: (v: boolean) => void = () => {};
  build() {
    Row({ space: 12 }) {
      Stack({ alignContent: Alignment.Center }) { Image(this.icon).width(18).height(18).fillColor(this.isOn ? this.palette.accent : this.palette.iconPrimary) }
        .width(34).height(34).borderRadius(10).backgroundColor(this.isOn ? this.palette.accentSoftBg : this.palette.chipBg).animation({ duration: MOTION_MICRO, curve: Curve.FastOutSlowIn })
      Column({ space: 2 }) {
        Text(this.title).fontSize(15).fontWeight(FontWeight.Medium).fontColor(this.palette.textPrimary)
        Text(this.sub).fontSize(12).lineHeight(17).fontColor(this.palette.textSecondary)
      }.alignItems(HorizontalAlign.Start).layoutWeight(1).onClick(() => this.onToggle(!this.isOn))
      Toggle({ type: ToggleType.Switch, isOn: this.isOn }).selectedColor(this.palette.accent).onChange((v: boolean) => { if (v !== this.isOn) { this.onToggle(v); } })
    }.width('100%').padding({ left: 14, right: 14, top: 12, bottom: 12 }).alignItems(VerticalAlign.Center)
  }
}

@Component
struct SettingsSegPill {
  @Consume('spPalette') palette: BrowserPalette;
  @Consume('spSettings') settings: BrowserSettings;
  field: 'fab' | 'theme' | 'zoom' | 'engine' | 'maxTabs' = 'theme';
  optionKey: string = '';
  label: string = '';
  onTap: () => void = () => {};

  private isSelected(): boolean {
    if (this.field === 'fab') { return this.settings.fabPositionMode === this.optionKey; }
    if (this.field === 'theme') { return this.settings.themeMode === this.optionKey; }
    if (this.field === 'zoom') { return `${this.settings.textZoom}` === this.optionKey; }
    if (this.field === 'engine') { return this.settings.searchEngine === this.optionKey; }
    return `${this.settings.maxLiveTabs}` === this.optionKey;
  }

  build() {
    Text(this.label).fontSize(12).fontWeight(this.isSelected() ? FontWeight.Medium : FontWeight.Normal)
      .fontColor(this.isSelected() ? this.palette.accent : this.palette.textPrimary)
      .width('100%').height(34).textAlign(TextAlign.Center).borderRadius(17).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
      .backgroundColor(this.isSelected() ? this.palette.accentSoftBg : Color.Transparent)
      .border({ width: this.isSelected() ? 1 : 0, color: this.palette.accent })
      .animation({ duration: MOTION_MICRO, curve: Curve.FastOutSlowIn }).onClick(() => this.onTap())
  }
}

@Component
struct SettingsSegmentRow {
  @Prop palette: BrowserPalette; @Prop icon: Resource; @Prop highlight: boolean = false; @Prop title: string = '';
  @Prop sub: string = ''; @Prop badge: string = '';
  field: 'fab' | 'theme' | 'zoom' = 'theme';
  options: SegmentItem[] = []; onSelect: (key: string) => void = () => {};
  build() {
    Column({ space: 9 }) {
      Row({ space: 12 }) {
        Stack({ alignContent: Alignment.Center }) { Image(this.icon).width(18).height(18).fillColor(this.highlight ? this.palette.accent : this.palette.iconPrimary) }
          .width(34).height(34).borderRadius(10).backgroundColor(this.highlight ? this.palette.accentSoftBg : this.palette.chipBg).animation({ duration: MOTION_MICRO, curve: Curve.FastOutSlowIn })
        Column({ space: 2 }) {
          Text(this.title).fontSize(15).fontWeight(FontWeight.Medium).fontColor(this.palette.textPrimary)
          if (this.sub.length > 0) { Text(this.sub).fontSize(12).fontColor(this.palette.textSecondary) }
        }.alignItems(HorizontalAlign.Start).layoutWeight(1)
        if (this.badge.length > 0) {
          Text(this.badge).fontSize(11).fontWeight(FontWeight.Medium).fontColor(this.palette.accent).padding({ left: 8, right: 8, top: 3, bottom: 3 }).borderRadius(10).backgroundColor(this.palette.accentSoftBg)
        }
      }.width('100%').alignItems(VerticalAlign.Center)
      Row({ space: 6 }) {
        ForEach(this.options, (opt: SegmentItem) => {
          Column() { SettingsSegPill({ field: this.field, optionKey: opt.key, label: opt.label, onTap: () => this.onSelect(opt.key) }) }.layoutWeight(1)
        }, (opt: SegmentItem) => opt.key)
      }.width('100%').padding(3).borderRadius(20).backgroundColor(this.palette.pageBg)
    }.width('100%').padding({ left: 14, right: 14, top: 12, bottom: 13 })
  }
}

@Component
struct UaPresetCard {
  @Consume('spPalette') palette: BrowserPalette;
  @Consume('spSettings') settings: BrowserSettings;
  @Consume('spUaWidth') cardWidthPct: string;
  preset: UserAgentPreset = UserAgentManager.PRESETS[0];
  onTap: () => void = () => {};
  private isSelected(): boolean { return this.settings.userAgentPreset === this.preset.id; }
  build() {
    Row({ space: 6 }) {
      Column({ space: 2 }) {
        Text(this.preset.name).fontSize(13).fontWeight(this.isSelected() ? FontWeight.Medium : FontWeight.Normal)
          .fontColor(this.isSelected() ? this.palette.accent : this.palette.textPrimary).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(this.preset.tag).fontSize(10).fontColor(this.isSelected() ? this.palette.accent : this.palette.textSecondary)
      }.alignItems(HorizontalAlign.Start).layoutWeight(1)
      Stack({ alignContent: Alignment.Center }) {
        if (this.isSelected()) { Row().width(8).height(8).borderRadius(4).backgroundColor(this.palette.accent) }
      }.width(16).height(16).borderRadius(8).border({ width: 1.5, color: this.isSelected() ? this.palette.accent : this.palette.cardBorder })
    }.width(this.cardWidthPct).padding({ left: 11, right: 9, top: 9, bottom: 9 }).margin({ bottom: 8 }).borderRadius(14)
      .backgroundColor(this.isSelected() ? this.palette.accentSoftBg : this.palette.surfaceElevated)
      .border({ width: this.isSelected() ? 1.5 : 0.6, color: this.isSelected() ? this.palette.accent : this.palette.divider })
      .animation({ duration: MOTION_MICRO, curve: Curve.FastOutSlowIn }).onClick(() => this.onTap())
  }
}

@Component
struct SettingsBarCard {
  @Prop palette: BrowserPalette; @Prop mode: ToolbarPosition = ToolbarPosition.BOTTOM; @Prop label: string = ''; @Prop desc: string = ''; @Prop active: boolean = false;
  onTap: () => void = () => {};
  build() {
    Column({ space: 6 }) {
      Column() {
        if (this.mode === ToolbarPosition.TOP) {
          Row().width('100%').height(11).borderRadius(3).backgroundColor(this.active ? this.palette.accent : this.palette.textSecondary); Blank()
          Row().width('68%').height(5).borderRadius(2.5).backgroundColor(this.palette.divider).margin({ bottom: 4 })
        } else if (this.mode === ToolbarPosition.BOTTOM_FIXED) {
          Row().width('68%').height(5).borderRadius(2.5).backgroundColor(this.palette.divider).margin({ top: 4 }); Blank()
          Row().width('100%').height(11).borderRadius(3).backgroundColor(this.active ? this.palette.accent : this.palette.textSecondary)
        } else {
          Row().width('68%').height(5).borderRadius(2.5).backgroundColor(this.palette.divider).margin({ top: 4 }); Blank()
          Row().width('84%').height(11).borderRadius(5.5).backgroundColor(this.active ? this.palette.accent : this.palette.textSecondary).margin({ bottom: 2 })
        }
      }.width('100%').height(52).padding(6).borderRadius(11).backgroundColor(this.palette.pageBg).border({ width: 0.5, color: this.palette.divider })
      Text(this.label).fontSize(13).fontWeight(FontWeight.Medium).fontColor(this.active ? this.palette.accent : this.palette.textPrimary).maxLines(1)
      Text(this.desc).fontSize(10.5).fontColor(this.palette.textSecondary).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
    }.width('100%').padding({ left: 8, right: 8, top: 9, bottom: 9 }).borderRadius(15).backgroundColor(this.active ? this.palette.accentSoftBg : this.palette.surfaceElevated)
      .border({ width: this.active ? 1.8 : 0.8, color: this.active ? this.palette.accent : this.palette.cardBorder })
      .animation({ duration: MOTION_MICRO, curve: Curve.FastOutSlowIn }).onClick(() => this.onTap())
  }
}

@Component
export struct SettingsPanel {
  @StorageProp('windowSafeInsets') windowSafeInsets: WindowSafeInsets = createDefaultWindowSafeInsets();
  @Prop @Watch('syncProvides') palette: BrowserPalette; @Prop @Watch('syncProvides') settings: BrowserSettings = createDefaultSettings();
  @Prop detectedHand: GripHand = 'right'; @Prop gripSource: GripDetectionSource = 'default'; @Prop @Watch('syncProvides') layout: LayoutMetrics = createDefaultLayoutMetrics();
  @Prop adBlockRuleCount: number = 0;
  @Provide('spPalette') spPalette: BrowserPalette = this.palette;
  @Provide('spSettings') spSettings: BrowserSettings = createDefaultSettings();
  @Provide('spUaWidth') spUaWidth: string = '48.6%';
  @State customUaDraft: string = '';
  onUpdateSettings: (next: BrowserSettings) => void = () => {}; onOpenPerformanceCenter: () => void = () => {};
  onOpenAdBlockRules: () => void = () => {};
  onOpenPrivacyPolicy: () => void = () => {}; onCopyUserAgent: (ua: string) => void = () => {}; onRequestClearCache: () => void = () => {};

  aboutToAppear(): void { this.syncProvides(); this.customUaDraft = this.settings.customUserAgent; }
  private syncProvides(): void { this.spPalette = this.palette; this.spSettings = this.settings; this.spUaWidth = this.layout.uaCardWidthPct; }
  private patch(fn: (d: BrowserSettings) => void): void { const d = cloneSettings(this.settings); fn(d); this.onUpdateSettings(d); }
  private uaText(): string { return UserAgentManager.resolveUserAgent(this.settings.userAgentPreset, this.settings.customUserAgent, false); }
  private setEngine(id: SearchEngineId): void { if (this.settings.searchEngine !== id) { this.patch((d: BrowserSettings) => { d.searchEngine = id; }); } }

  @Builder private GroupTitle(title: string, sub: string) {
    Column({ space: 2 }) {
      Text(title).fontSize(13).fontWeight(FontWeight.Medium).fontColor(this.palette.accent)
      if (sub.length > 0) { Text(sub).fontSize(11).fontColor(this.palette.textSecondary) }
    }.width('100%').alignItems(HorizontalAlign.Start).padding({ left: 6, right: 6, top: 16, bottom: 7 })
  }
  @Builder private CardDivider() { Divider().strokeWidth(0.5).color(this.palette.divider).margin({ left: 60, right: 14 }) }
  @Builder private ActionRow(icon: Resource, title: string, sub: string, tone: 'normal' | 'accent' | 'danger', showChevron: boolean, onTap: () => void) {
    Row({ space: 12 }) {
      Stack({ alignContent: Alignment.Center }) {
        Image(icon).width(18).height(18).fillColor(tone === 'danger' ? this.palette.danger : (tone === 'accent' ? this.palette.accent : this.palette.iconPrimary))
      }.width(34).height(34).borderRadius(10).backgroundColor(tone === 'danger' ? this.palette.dangerSoftBg : (tone === 'accent' ? this.palette.accentSoftBg : this.palette.chipBg))
      Column({ space: 2 }) {
        Text(title).fontSize(15).fontWeight(FontWeight.Medium).fontColor(tone === 'danger' ? this.palette.danger : (tone === 'accent' ? this.palette.accent : this.palette.textPrimary))
        Text(sub).fontSize(12).fontColor(this.palette.textSecondary)
      }.alignItems(HorizontalAlign.Start).layoutWeight(1)
      if (showChevron) { Image($r('app.media.ic_forward')).width(18).height(18).fillColor(this.palette.textSecondary) }
    }.width('100%').padding({ left: 14, right: 14, top: 13, bottom: 13 }).alignItems(VerticalAlign.Center).onClick(() => onTap())
  }
  @Builder private SearchEngineTrack(label: string, engines: SearchEngineOption[], space: number, topPad: number) {
    Column({ space: 6 }) {
      Text(label).fontSize(11).fontColor(this.palette.textSecondary).width('100%').padding({ left: 2, top: topPad })
      Row({ space: space }) {
        ForEach(engines, (eng: SearchEngineOption) => {
          Column() { SettingsSegPill({ field: 'engine', optionKey: eng.id, label: eng.name, onTap: () => this.setEngine(eng.id) }) }.layoutWeight(1)
        }, (eng: SearchEngineOption) => eng.id)
      }.width('100%').padding(3).borderRadius(20).backgroundColor(this.palette.pageBg)
    }.width('100%')
  }

  build() {
    Scroll() {
      Column() {
        Row({ space: 14 }) {
          Image($r('app.media.ic_molly_logo')).width(52).height(52).borderRadius(14).objectFit(ImageFit.Cover)
          Column({ space: 3 }) {
            Row({ space: 8 }) {
              Text(`${AppVersion.APP_NAME_ZH} · ${AppVersion.APP_NAME_EN}`).fontSize(17).fontWeight(FontWeight.Bold).fontColor(this.palette.textPrimary)
              Text(`${GripAwarenessService.getFormFactorLabel(this.layout.formFactor)} · ${this.layout.widthBp.toUpperCase()}`).fontSize(10).fontWeight(FontWeight.Medium).fontColor(this.palette.accent).padding({ left: 7, right: 7, top: 2, bottom: 2 }).borderRadius(8).backgroundColor(this.palette.accentSoftBg)
            }
            Text(`${AppVersion.DISPLAY_VERSION} · ${Math.round(this.layout.widthVp)}×${Math.round(this.layout.heightVp)}vp · ${GripAwarenessService.getSourceLabel(this.gripSource)}（${this.detectedHand === 'left' ? '左手' : '右手'}）`).fontSize(12).fontColor(this.palette.textSecondary).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          }.alignItems(HorizontalAlign.Start).layoutWeight(1)
        }.width('100%').padding(15).margin({ top: 14 }).borderRadius(RADIUS_CARD).backgroundColor(this.palette.cardBg).border({ width: 0.6, color: this.palette.divider })

        this.GroupTitle('工具栏与单手体验', '专为 16:9.5 阔屏与折叠屏单手操控优化')
        SettingsCard({ palette: this.palette }) {
          Row({ space: 8 }) {
            Column() { SettingsBarCard({ palette: this.palette, mode: ToolbarPosition.BOTTOM, label: '底部悬浮', desc: '悬浮胶囊', active: this.settings.toolbarPosition === ToolbarPosition.BOTTOM, onTap: () => this.patch((d: BrowserSettings) => { d.toolbarPosition = ToolbarPosition.BOTTOM; }) }) }.layoutWeight(1)
            Column() { SettingsBarCard({ palette: this.palette, mode: ToolbarPosition.BOTTOM_FIXED, label: '底部固定', desc: '贴底全宽', active: this.settings.toolbarPosition === ToolbarPosition.BOTTOM_FIXED, onTap: () => this.patch((d: BrowserSettings) => { d.toolbarPosition = ToolbarPosition.BOTTOM_FIXED; }) }) }.layoutWeight(1)
            Column() { SettingsBarCard({ palette: this.palette, mode: ToolbarPosition.TOP, label: '顶部固定', desc: '贴顶全宽', active: this.settings.toolbarPosition === ToolbarPosition.TOP, onTap: () => this.patch((d: BrowserSettings) => { d.toolbarPosition = ToolbarPosition.TOP; }) }) }.layoutWeight(1)
          }.width('100%').padding({ left: 12, right: 12, top: 12, bottom: 10 })
          this.CardDivider()
          SettingsSwitchRow({ palette: this.palette, icon: $r('app.media.ic_dock_bottom'), title: '滚动时自动隐藏工具栏', sub: '网页下滑平滑收起，上滑立即跟手呼出', isOn: this.settings.autoHideToolbar, onToggle: (v: boolean) => this.patch((d: BrowserSettings) => { d.autoHideToolbar = v; }) })
          this.CardDivider()
          SettingsSwitchRow({ palette: this.palette, icon: $r('app.media.ic_refresh'), title: '网页深度下拉刷新', sub: '在网页顶部深度下拉呼出浮动圆盘刷新页面', isOn: this.settings.pullToRefreshEnabled, onToggle: (v: boolean) => this.patch((d: BrowserSettings) => { d.pullToRefreshEnabled = v; }) })
          this.CardDivider()
          SettingsSwitchRow({ palette: this.palette, icon: $r('app.media.ic_bolt'), title: '阔屏 / 折叠屏全局握持自适应', sub: '根据握持手与折叠状态智能镜像工具栏、菜单与悬浮栏方向', isOn: this.settings.smartAdaptiveLayout, onToggle: (v: boolean) => this.patch((d: BrowserSettings) => { d.smartAdaptiveLayout = v; }) })
          this.CardDivider()
          SettingsSegmentRow({ palette: this.palette, icon: $r('app.media.ic_add'), highlight: this.settings.fabPositionMode === FabPositionMode.AUTO_GRIP, title: '标签页新建按钮位置', sub: '自适应停靠左手左下角或右手右下角', field: 'fab', options: FAB_OPTIONS, onSelect: (k: string) => this.patch((d: BrowserSettings) => { d.fabPositionMode = k as FabPositionMode; }) })
        }

        this.GroupTitle('浏览器身份（User-Agent）', '内置多端常用 UA，切换即刻生效')
        SettingsCard({ palette: this.palette, cardPadding: 12, cardSpace: 10 }) {
          Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.SpaceBetween }) {
            ForEach(UserAgentManager.PRESETS, (p: UserAgentPreset) => {
              UaPresetCard({ preset: p, onTap: () => this.patch((d: BrowserSettings) => { d.userAgentPreset = p.id; }) })
            }, (p: UserAgentPreset) => p.id)
          }.width('100%')
          if (this.settings.userAgentPreset === UserAgentPresetId.CUSTOM) {
            Row({ space: 8 }) {
              TextInput({ text: this.customUaDraft, placeholder: '输入自定义 User-Agent...' }).fontSize(13).fontColor(this.palette.textPrimary).placeholderColor(this.palette.textSecondary)
                .backgroundColor(this.palette.pageBg).borderRadius(12).height(40).padding({ left: 12, right: 12 }).layoutWeight(1)
                .onChange((v: string) => { this.customUaDraft = v; }).onSubmit(() => this.patch((d: BrowserSettings) => { d.customUserAgent = this.customUaDraft.trim(); }))
              Button('应用').height(36).fontSize(12).fontWeight(FontWeight.Medium).fontColor(this.palette.onAccent).backgroundColor(this.palette.accent).borderRadius(18).padding({ left: 14, right: 14 })
                .onClick(() => this.patch((d: BrowserSettings) => { d.customUserAgent = this.customUaDraft.trim(); }))
            }.width('100%').transition(fullPageTransition())
          }
          Column({ space: 5 }) {
            Row() {
              Text(`当前生效：${UserAgentManager.getPresetById(this.settings.userAgentPreset).name}`).fontSize(12).fontWeight(FontWeight.Medium).fontColor(this.palette.textPrimary).layoutWeight(1)
              Row({ space: 4 }) { Image($r('app.media.ic_copy')).width(13).height(13).fillColor(this.palette.accent); Text('复制').fontSize(12).fontColor(this.palette.accent) }
                .padding({ left: 8, right: 8, top: 4, bottom: 4 }).borderRadius(10).backgroundColor(this.palette.accentSoftBg).onClick(() => this.onCopyUserAgent(this.uaText()))
            }.width('100%')
            Text(this.uaText()).fontSize(11).lineHeight(16).fontColor(this.palette.textSecondary).maxLines(3).textOverflow({ overflow: TextOverflow.Ellipsis })
          }.width('100%').padding(11).borderRadius(14).backgroundColor(this.palette.pageBg).alignItems(HorizontalAlign.Start)
        }

        this.GroupTitle('搜索与外观', '')
        SettingsCard({ palette: this.palette }) {
          Column({ space: 9 }) {
            Row({ space: 12 }) {
              Stack({ alignContent: Alignment.Center }) { Image($r('app.media.ic_search')).width(18).height(18).fillColor(this.palette.accent) }.width(34).height(34).borderRadius(10).backgroundColor(this.palette.accentSoftBg)
              Text('默认搜索引擎').fontSize(15).fontWeight(FontWeight.Medium).fontColor(this.palette.textPrimary).layoutWeight(1)
              Text(getSearchEngineOption(this.settings.searchEngine).name).fontSize(11).fontWeight(FontWeight.Medium).fontColor(this.palette.accent).padding({ left: 8, right: 8, top: 3, bottom: 3 }).borderRadius(10).backgroundColor(this.palette.accentSoftBg)
            }.width('100%').alignItems(VerticalAlign.Center)
            this.SearchEngineTrack('国内常用', CN_SEARCH_ENGINES, 4, 0)
            this.SearchEngineTrack('境外常用', GLOBAL_SEARCH_ENGINES, 6, 2)
          }.width('100%').padding({ left: 14, right: 14, top: 12, bottom: 13 })
          this.CardDivider()
          SettingsSegmentRow({ palette: this.palette, icon: $r('app.media.ic_settings'), highlight: false, title: '主题外观', field: 'theme', options: THEME_OPTIONS, onSelect: (k: string) => this.patch((d: BrowserSettings) => { d.themeMode = k as ThemeMode; }) })
          this.CardDivider()
          SettingsSegmentRow({ palette: this.palette, icon: $r('app.media.ic_reader'), highlight: this.settings.textZoom !== 100, title: '网页文字缩放', badge: `${this.settings.textZoom}%`, field: 'zoom', options: TEXT_ZOOM_OPTIONS, onSelect: (k: string) => this.patch((d: BrowserSettings) => { d.textZoom = Number(k); }) })
          this.CardDivider()
          SettingsSwitchRow({ palette: this.palette, icon: $r('app.media.ic_settings'), title: '网页智能深色适配', sub: '深色模式下自动优化未适配暗黑主题的网页，夜间浏览不刺眼', isOn: this.settings.forceWebDark, onToggle: (v: boolean) => this.patch((d: BrowserSettings) => { d.forceWebDark = v; }) })
        }

        this.GroupTitle('内核性能与隐私防护', '优化鸿蒙设备负载、内存与流量消耗')
        SettingsCard({ palette: this.palette }) {
          this.ActionRow($r('app.media.ic_speed'), '内核性能与省电中心', '查看实时防护统计、活跃/休眠标签与估算节省内存', 'accent', true, () => this.onOpenPerformanceCenter())
          this.CardDivider()
          SettingsSwitchRow({ palette: this.palette, icon: $r('app.media.ic_shield'), title: '网页净化与广告拦截', sub: 'EasyList 原生内核过滤、网页元素隐藏与广告弹窗拦截', isOn: this.settings.adBlockEnabled, onToggle: (v: boolean) => this.patch((d: BrowserSettings) => { d.adBlockEnabled = v; }) })
          if (this.settings.adBlockEnabled) {
            this.CardDivider()
            this.ActionRow($r('app.media.ic_shield'), '广告拦截规则与高级防护', `已生效 ${this.adBlockRuleCount} 条规则 · 自定义规则、订阅与白名单`, 'accent', true, () => this.onOpenAdBlockRules())
          }
          this.CardDivider()
          SettingsSwitchRow({ palette: this.palette, icon: $r('app.media.ic_video'), title: '网页媒体嗅探', sub: '开启后自动识别网页视频与流媒体，直链一键下载、流媒体极简播放；关闭时零注入零开销', isOn: this.settings.mediaSnifferEnabled, onToggle: (v: boolean) => this.patch((d: BrowserSettings) => { d.mediaSnifferEnabled = v; }) })
          this.CardDivider()
          SettingsSwitchRow({ palette: this.palette, icon: $r('app.media.ic_lock'), title: '阻止网页强制唤起第三方 App', sub: '拦截非 HTTP/HTTPS 私有跳转协议', isOn: this.settings.blockAppSchemes, onToggle: (v: boolean) => this.patch((d: BrowserSettings) => { d.blockAppSchemes = v; }) })
          this.CardDivider()
          SettingsSwitchRow({ palette: this.palette, icon: $r('app.media.ic_speed'), title: '无图极速省流模式', sub: '暂停加载网页图片，弱网或漫游时显著节省流量与加载时间', isOn: this.settings.noImageMode, onToggle: (v: boolean) => this.patch((d: BrowserSettings) => { d.noImageMode = v; }) })
          this.CardDivider()
          SettingsSwitchRow({ palette: this.palette, icon: $r('app.media.ic_bolt'), title: '内存省电模式（Memory Saver）', sub: '自动休眠超限后台标签释放渲染内存', isOn: this.settings.memorySaverEnabled, onToggle: (v: boolean) => this.patch((d: BrowserSettings) => { d.memorySaverEnabled = v; }) })
          if (this.settings.memorySaverEnabled) {
            Row({ space: 8 }) {
              Text('活跃标签上限').fontSize(13).fontColor(this.palette.textSecondary).layoutWeight(1)
              Row({ space: 6 }) {
                ForEach(MAX_LIVE_TAB_OPTIONS, (n: number) => {
                  Column() { SettingsSegPill({ field: 'maxTabs', optionKey: `${n}`, label: `${n}`, onTap: () => this.patch((d: BrowserSettings) => { d.maxLiveTabs = n; }) }) }.width(40)
                }, (n: number) => `${n}`)
              }.padding(3).borderRadius(20).backgroundColor(this.palette.pageBg)
            }.width('100%').padding({ left: 60, right: 14, top: 0, bottom: 12 }).alignItems(VerticalAlign.Center).transition(fullPageTransition())
          }
          this.CardDivider()
          SettingsSwitchRow({ palette: this.palette, icon: $r('app.media.ic_desktop'), title: '轻载单渲染进程优化（推荐）', sub: '多标签共享内核渲染进程降低内存（重启生效）', isOn: this.settings.renderMode === RenderModeSetting.BALANCED_SINGLE, onToggle: (v: boolean) => this.patch((d: BrowserSettings) => { d.renderMode = v ? RenderModeSetting.BALANCED_SINGLE : RenderModeSetting.ISOLATED_MULTI; }) })
        }

        this.GroupTitle('隐私与关于', '')
        SettingsCard({ palette: this.palette }) {
          this.ActionRow($r('app.media.ic_shield'), '隐私政策与权限说明', `纯本地运行 · 零账号与三方统计 SDK · ${AppVersion.DISPLAY_VERSION}`, 'normal', true, () => this.onOpenPrivacyPolicy())
          this.CardDivider()
          this.ActionRow($r('app.media.ic_delete'), '清除浏览缓存与 Cookie', '释放本地磁盘缓存并退出已登录站点', 'danger', false, () => this.onRequestClearCache())
        }
        Blank().height(20)
      }.width('100%').constraintSize({ maxWidth: this.layout.settingsMaxWidth }).padding({ left: Math.max(this.layout.horizontalPadding, this.windowSafeInsets.safeLeft), right: Math.max(this.layout.horizontalPadding, this.windowSafeInsets.safeRight) }).alignItems(HorizontalAlign.Center)
    }.width('100%').layoutWeight(1).align(Alignment.Top).scrollBar(BarState.Off)
      .expandSafeArea([SafeAreaType.SYSTEM], this.windowSafeInsets.isPortraitThreeButton ? [] : [SafeAreaEdge.BOTTOM])
  }
}
