import {
  BrowserSettings,
  cloneSettings,
  createDefaultSettings,
  FabPositionMode,
  getSearchEngineOption,
  RenderModeSetting,
  SearchEngineId,
  ThemeMode,
  ToolbarPosition,
  UserAgentPresetId
} from '../model/BrowserTypes';
import { BrowserPalette } from '../theme/BrowserTheme';
import { AppVersion } from '../model/AppVersion';
import { createDefaultLayoutMetrics, LayoutMetrics } from '../model/LayoutMetrics';
import { UserAgentManager, UserAgentPreset } from '../engine/UserAgentManager';
import { GripAwarenessService, GripDetectionSource, GripHand, ScreenFormFactor } from '../services/GripAwarenessService';

@Component
struct SettingsSwitchRow {
  @Prop palette: BrowserPalette;
  @Prop icon: Resource;
  @Prop title: string = '';
  @Prop sub: string = '';
  @Prop isOn: boolean = false;
  onToggle: (v: boolean) => void = () => {};

  build() {
    Row({ space: 12 }) {
      Stack({ alignContent: Alignment.Center }) {
        Image(this.icon).width(18).height(18)
          .fillColor(this.isOn ? this.palette.accent : this.palette.iconPrimary)
      }
      .width(34).height(34).borderRadius(10)
      .backgroundColor(this.isOn ? this.palette.accentSoftBg : this.palette.chipBg)
      .animation({ duration: 160, curve: Curve.FastOutSlowIn })

      Column({ space: 2 }) {
        Text(this.title).fontSize(15).fontWeight(FontWeight.Medium).fontColor(this.palette.textPrimary)
        Text(this.sub).fontSize(12).lineHeight(17).fontColor(this.palette.textSecondary)
      }
      .alignItems(HorizontalAlign.Start).layoutWeight(1)
      .onClick(() => this.onToggle(!this.isOn))

      Toggle({ type: ToggleType.Switch, isOn: this.isOn })
        .selectedColor(this.palette.accent)
        .onChange((v: boolean) => {
          if (v !== this.isOn) { this.onToggle(v); }
        })
    }
    .width('100%').padding({ left: 14, right: 14, top: 12, bottom: 12 }).alignItems(VerticalAlign.Center)
  }
}

@Component
struct SettingsSegPill {
  @Prop palette: BrowserPalette;
  @Prop label: string = '';
  @Prop active: boolean = false;
  onTap: () => void = () => {};

  build() {
    Text(this.label)
      .fontSize(12).fontWeight(this.active ? FontWeight.Medium : FontWeight.Normal)
      .fontColor(this.active ? this.palette.accent : this.palette.textPrimary)
      .width('100%').height(34).textAlign(TextAlign.Center).borderRadius(17)
      .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
      .backgroundColor(this.active ? this.palette.accentSoftBg : Color.Transparent)
      .border({ width: this.active ? 1 : 0, color: this.palette.accent })
      .animation({ duration: 150, curve: Curve.FastOutSlowIn })
      .onClick(() => this.onTap())
  }
}

@Component
struct SettingsBarCard {
  @Prop palette: BrowserPalette;
  @Prop isTop: boolean = false;
  @Prop label: string = '';
  @Prop desc: string = '';
  @Prop active: boolean = false;
  onTap: () => void = () => {};

  build() {
    Column({ space: 7 }) {
      Column() {
        if (this.isTop) {
          Row().width('100%').height(11).borderRadius(4)
            .backgroundColor(this.active ? this.palette.accent : this.palette.textSecondary)
          Blank()
          Row().width('68%').height(5).borderRadius(2.5).backgroundColor(this.palette.divider).margin({ bottom: 5 })
        } else {
          Row().width('68%').height(5).borderRadius(2.5).backgroundColor(this.palette.divider).margin({ top: 5 })
          Blank()
          Row().width('88%').height(12).borderRadius(6)
            .backgroundColor(this.active ? this.palette.accent : this.palette.textSecondary).margin({ bottom: 2 })
        }
      }.width('100%').height(54).padding(7).borderRadius(12).backgroundColor(this.palette.pageBg).border({ width: 0.5, color: this.palette.divider })

      Text(this.label).fontSize(14).fontWeight(FontWeight.Medium).fontColor(this.active ? this.palette.accent : this.palette.textPrimary)
      Text(this.desc).fontSize(11).fontColor(this.palette.textSecondary)
    }
    .width('100%').padding(10).borderRadius(16)
    .backgroundColor(this.active ? this.palette.accentSoftBg : this.palette.surfaceElevated)
    .border({ width: this.active ? 1.8 : 0.8, color: this.active ? this.palette.accent : this.palette.cardBorder })
    .animation({ duration: 160, curve: Curve.FastOutSlowIn })
    .onClick(() => this.onTap())
  }
}

@Component
export struct SettingsPanel {
  @Prop palette: BrowserPalette;
  @Prop settings: BrowserSettings = createDefaultSettings();
  @Prop bottomAvoidHeight: number = 16;
  @Prop detectedHand: GripHand = 'right';
  @Prop gripSource: GripDetectionSource = 'default';
  @Prop formFactor: ScreenFormFactor = 'wide_phone';
  @Prop layout: LayoutMetrics = createDefaultLayoutMetrics();

  @State customUaDraft: string = '';

  onUpdateSettings: (next: BrowserSettings) => void = () => {};
  onOpenPerformanceCenter: () => void = () => {};
  onOpenPrivacyPolicy: () => void = () => {};
  onCopyUserAgent: (ua: string) => void = () => {};
  onRequestClearCache: () => void = () => {};

  aboutToAppear(): void { this.customUaDraft = this.settings.customUserAgent; }

  private patch(fn: (d: BrowserSettings) => void): void {
    const d = cloneSettings(this.settings);
    fn(d);
    this.onUpdateSettings(d);
  }

  private uaText(): string {
    return UserAgentManager.resolveUserAgent(this.settings.userAgentPreset, this.settings.customUserAgent, false);
  }

  private uaName(): string { return UserAgentManager.getPresetById(this.settings.userAgentPreset).name; }

  private uaPresets(): UserAgentPreset[] {
    const _key = `${this.settings.userAgentPreset}_${this.palette.isDark}_${this.layout.uaCardWidthPct}`;
    return _key.length > 0 ? UserAgentManager.PRESETS.slice() : UserAgentManager.PRESETS;
  }

  private setEngine(id: SearchEngineId): void {
    if (this.settings.searchEngine === id) { return; }
    this.patch((d: BrowserSettings) => { d.searchEngine = id; });
  }

  @Builder
  private GroupTitle(title: string, sub: string) {
    Column({ space: 2 }) {
      Text(title).fontSize(13).fontWeight(FontWeight.Medium).fontColor(this.palette.accent)
      if (sub.length > 0) { Text(sub).fontSize(11).fontColor(this.palette.textSecondary) }
    }.width('100%').alignItems(HorizontalAlign.Start).padding({ left: 6, right: 6, top: 16, bottom: 7 })
  }

  @Builder
  private CardDivider() {
    Divider().strokeWidth(0.5).color(this.palette.divider).margin({ left: 60, right: 14 })
  }

  build() {
    Scroll() {
      Column() {
        // Brand Hero Card
        Row({ space: 14 }) {
          Image($r('app.media.ic_molly_logo')).width(52).height(52).borderRadius(14).objectFit(ImageFit.Cover)
          Column({ space: 3 }) {
            Row({ space: 8 }) {
              Text(`${AppVersion.APP_NAME_ZH} · ${AppVersion.APP_NAME_EN}`).fontSize(17).fontWeight(FontWeight.Bold).fontColor(this.palette.textPrimary)
              Text(`${GripAwarenessService.getFormFactorLabel(this.formFactor)} · ${this.layout.widthBp.toUpperCase()}`)
                .fontSize(10).fontWeight(FontWeight.Medium).fontColor(this.palette.accent)
                .padding({ left: 7, right: 7, top: 2, bottom: 2 }).borderRadius(8).backgroundColor(this.palette.accentSoftBg)
            }
            Text(`${AppVersion.DISPLAY_VERSION} · ${Math.round(this.layout.widthVp)}×${Math.round(this.layout.heightVp)}vp · ${GripAwarenessService.getSourceLabel(this.gripSource)}（${this.detectedHand === 'left' ? '左手' : '右手'}）`)
              .fontSize(12).fontColor(this.palette.textSecondary).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          }.alignItems(HorizontalAlign.Start).layoutWeight(1)
        }
        .width('100%').padding(15).margin({ top: 14 }).borderRadius(20)
        .backgroundColor(this.palette.cardBg).border({ width: 0.6, color: this.palette.divider })

        // 1. Toolbar, Pull-to-Refresh & Wide/Fold Ergonomics
        this.GroupTitle('工具栏与单手体验', '专为 16:9.5 阔屏与折叠屏单手操控优化')
        Column() {
          Row({ space: 10 }) {
            Column() {
              SettingsBarCard({
                palette: this.palette, isTop: false, label: '底部悬浮', desc: '悬浮胶囊 · 单手直达',
                active: this.settings.toolbarPosition === ToolbarPosition.BOTTOM,
                onTap: () => this.patch((d: BrowserSettings) => { d.toolbarPosition = ToolbarPosition.BOTTOM; })
              })
            }.layoutWeight(1)
            Column() {
              SettingsBarCard({
                palette: this.palette, isTop: true, label: '顶部固定', desc: '贴顶布局 · 下滑隐藏',
                active: this.settings.toolbarPosition === ToolbarPosition.TOP,
                onTap: () => this.patch((d: BrowserSettings) => { d.toolbarPosition = ToolbarPosition.TOP; })
              })
            }.layoutWeight(1)
          }.width('100%').padding({ left: 12, right: 12, top: 12, bottom: 10 })

          this.CardDivider()
          SettingsSwitchRow({
            palette: this.palette, icon: $r('app.media.ic_dock_bottom'),
            title: '滚动时自动隐藏工具栏', sub: '网页下滑平滑收起，上滑立即跟手呼出',
            isOn: this.settings.autoHideToolbar,
            onToggle: (v: boolean) => this.patch((d: BrowserSettings) => { d.autoHideToolbar = v; })
          })

          this.CardDivider()
          SettingsSwitchRow({
            palette: this.palette, icon: $r('app.media.ic_refresh'),
            title: '网页深度下拉刷新', sub: '在网页顶部深度下拉呼出浮动圆盘刷新页面',
            isOn: this.settings.pullToRefreshEnabled,
            onToggle: (v: boolean) => this.patch((d: BrowserSettings) => { d.pullToRefreshEnabled = v; })
          })

          this.CardDivider()
          SettingsSwitchRow({
            palette: this.palette, icon: $r('app.media.ic_bolt'),
            title: '阔屏 / 折叠屏全局握持自适应', sub: '根据握持手与折叠状态智能镜像工具栏、菜单与悬浮栏方向',
            isOn: this.settings.smartAdaptiveLayout,
            onToggle: (v: boolean) => this.patch((d: BrowserSettings) => { d.smartAdaptiveLayout = v; })
          })

          this.CardDivider()
          Column({ space: 9 }) {
            Row({ space: 12 }) {
              Stack({ alignContent: Alignment.Center }) {
                Image($r('app.media.ic_add')).width(18).height(18)
                  .fillColor(this.settings.fabPositionMode === FabPositionMode.AUTO_GRIP ? this.palette.accent : this.palette.iconPrimary)
              }.width(34).height(34).borderRadius(10)
                .backgroundColor(this.settings.fabPositionMode === FabPositionMode.AUTO_GRIP ? this.palette.accentSoftBg : this.palette.chipBg)
              Column({ space: 2 }) {
                Text('标签页新建按钮位置').fontSize(15).fontWeight(FontWeight.Medium).fontColor(this.palette.textPrimary)
                Text('自适应停靠左手左下角或右手右下角').fontSize(12).fontColor(this.palette.textSecondary)
              }.alignItems(HorizontalAlign.Start).layoutWeight(1)
            }.width('100%')
            Row({ space: 6 }) {
              Column() {
                SettingsSegPill({
                  palette: this.palette, label: '智能握持自适应',
                  active: this.settings.fabPositionMode === FabPositionMode.AUTO_GRIP,
                  onTap: () => this.patch((d: BrowserSettings) => { d.fabPositionMode = FabPositionMode.AUTO_GRIP; })
                })
              }.layoutWeight(1)
              Column() {
                SettingsSegPill({
                  palette: this.palette, label: '固定左下角',
                  active: this.settings.fabPositionMode === FabPositionMode.LEFT,
                  onTap: () => this.patch((d: BrowserSettings) => { d.fabPositionMode = FabPositionMode.LEFT; })
                })
              }.layoutWeight(1)
              Column() {
                SettingsSegPill({
                  palette: this.palette, label: '固定右下角',
                  active: this.settings.fabPositionMode === FabPositionMode.RIGHT,
                  onTap: () => this.patch((d: BrowserSettings) => { d.fabPositionMode = FabPositionMode.RIGHT; })
                })
              }.layoutWeight(1)
            }.width('100%').padding(3).borderRadius(20).backgroundColor(this.palette.pageBg)
          }.width('100%').padding({ left: 14, right: 14, top: 12, bottom: 13 })
        }.width('100%').borderRadius(20).backgroundColor(this.palette.cardBg).border({ width: 0.6, color: this.palette.divider }).clip(true)

        // 2. Multi User-Agent Selector
        this.GroupTitle('浏览器身份（User-Agent）', '内置多端常用 UA，切换即刻生效')
        Column({ space: 10 }) {
          Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.SpaceBetween }) {
            ForEach(this.uaPresets(), (p: UserAgentPreset) => {
              Row({ space: 6 }) {
                Column({ space: 2 }) {
                  Text(p.name).fontSize(13).fontWeight(this.settings.userAgentPreset === p.id ? FontWeight.Medium : FontWeight.Normal)
                    .fontColor(this.settings.userAgentPreset === p.id ? this.palette.accent : this.palette.textPrimary)
                    .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
                  Text(p.tag).fontSize(10)
                    .fontColor(this.settings.userAgentPreset === p.id ? this.palette.accent : this.palette.textSecondary)
                }.alignItems(HorizontalAlign.Start).layoutWeight(1)
                Stack({ alignContent: Alignment.Center }) {
                  if (this.settings.userAgentPreset === p.id) { Row().width(8).height(8).borderRadius(4).backgroundColor(this.palette.accent) }
                }.width(16).height(16).borderRadius(8)
                  .border({ width: 1.5, color: this.settings.userAgentPreset === p.id ? this.palette.accent : this.palette.cardBorder })
              }
              .width(this.layout.uaCardWidthPct).padding({ left: 11, right: 9, top: 9, bottom: 9 }).margin({ bottom: 8 }).borderRadius(14)
              .backgroundColor(this.settings.userAgentPreset === p.id ? this.palette.accentSoftBg : this.palette.surfaceElevated)
              .border({ width: this.settings.userAgentPreset === p.id ? 1.5 : 0.6, color: this.settings.userAgentPreset === p.id ? this.palette.accent : this.palette.divider })
              .onClick(() => this.patch((d: BrowserSettings) => { d.userAgentPreset = p.id; }))
            }, (p: UserAgentPreset) => `${p.id}_${this.settings.userAgentPreset === p.id}_${this.palette.isDark}_${this.layout.uaCardWidthPct}`)
          }.width('100%')

          if (this.settings.userAgentPreset === UserAgentPresetId.CUSTOM) {
            Row({ space: 8 }) {
              TextInput({ text: this.customUaDraft, placeholder: '输入自定义 User-Agent...' })
                .fontSize(13).fontColor(this.palette.textPrimary).placeholderColor(this.palette.textSecondary)
                .backgroundColor(this.palette.pageBg).borderRadius(12).height(40).padding({ left: 12, right: 12 }).layoutWeight(1)
                .onChange((v: string) => { this.customUaDraft = v; })
              Button('应用').height(36).fontSize(12).fontColor('#FFFFFF').backgroundColor(this.palette.accent).borderRadius(18).padding({ left: 14, right: 14 })
                .onClick(() => this.patch((d: BrowserSettings) => { d.customUserAgent = this.customUaDraft.trim(); }))
            }.width('100%')
          }

          Column({ space: 5 }) {
            Row() {
              Text(`当前生效：${this.uaName()}`).fontSize(12).fontWeight(FontWeight.Medium).fontColor(this.palette.textPrimary).layoutWeight(1)
              Row({ space: 4 }) {
                Image($r('app.media.ic_copy')).width(13).height(13).fillColor(this.palette.accent)
                Text('复制').fontSize(12).fontColor(this.palette.accent)
              }.padding({ left: 8, right: 8, top: 4, bottom: 4 }).borderRadius(10).backgroundColor(this.palette.accentSoftBg)
                .onClick(() => this.onCopyUserAgent(this.uaText()))
            }.width('100%')
            Text(this.uaText()).fontSize(11).lineHeight(16).fontColor(this.palette.textSecondary).maxLines(3).textOverflow({ overflow: TextOverflow.Ellipsis })
          }.width('100%').padding(11).borderRadius(14).backgroundColor(this.palette.pageBg).alignItems(HorizontalAlign.Start)
        }.width('100%').padding(12).borderRadius(20).backgroundColor(this.palette.cardBg).border({ width: 0.6, color: this.palette.divider })

        // 3. Search & Theme (Domestic + International Search Engines)
        this.GroupTitle('搜索与外观', '')
        Column() {
          Column({ space: 9 }) {
            Row({ space: 12 }) {
              Stack({ alignContent: Alignment.Center }) {
                Image($r('app.media.ic_search')).width(18).height(18).fillColor(this.palette.accent)
              }.width(34).height(34).borderRadius(10).backgroundColor(this.palette.accentSoftBg)
              Text('默认搜索引擎').fontSize(15).fontWeight(FontWeight.Medium).fontColor(this.palette.textPrimary).layoutWeight(1)
              Text(getSearchEngineOption(this.settings.searchEngine).name)
                .fontSize(11).fontWeight(FontWeight.Medium).fontColor(this.palette.accent)
                .padding({ left: 8, right: 8, top: 3, bottom: 3 }).borderRadius(10).backgroundColor(this.palette.accentSoftBg)
            }.width('100%').alignItems(VerticalAlign.Center)

            Text('国内常用').fontSize(11).fontColor(this.palette.textSecondary).width('100%').padding({ left: 2 })
            Row({ space: 4 }) {
              Column() { SettingsSegPill({ palette: this.palette, label: '百度', active: this.settings.searchEngine === SearchEngineId.BAIDU, onTap: () => this.setEngine(SearchEngineId.BAIDU) }) }.layoutWeight(1)
              Column() { SettingsSegPill({ palette: this.palette, label: '必应', active: this.settings.searchEngine === SearchEngineId.BING, onTap: () => this.setEngine(SearchEngineId.BING) }) }.layoutWeight(1)
              Column() { SettingsSegPill({ palette: this.palette, label: '搜狗', active: this.settings.searchEngine === SearchEngineId.SOGOU, onTap: () => this.setEngine(SearchEngineId.SOGOU) }) }.layoutWeight(1)
              Column() { SettingsSegPill({ palette: this.palette, label: '360', active: this.settings.searchEngine === SearchEngineId.SO360, onTap: () => this.setEngine(SearchEngineId.SO360) }) }.layoutWeight(1)
              Column() { SettingsSegPill({ palette: this.palette, label: '夸克', active: this.settings.searchEngine === SearchEngineId.QUARK, onTap: () => this.setEngine(SearchEngineId.QUARK) }) }.layoutWeight(1)
            }.width('100%').padding(3).borderRadius(20).backgroundColor(this.palette.pageBg)

            Text('境外常用').fontSize(11).fontColor(this.palette.textSecondary).width('100%').padding({ left: 2, top: 2 })
            Row({ space: 6 }) {
              Column() { SettingsSegPill({ palette: this.palette, label: 'Google', active: this.settings.searchEngine === SearchEngineId.GOOGLE, onTap: () => this.setEngine(SearchEngineId.GOOGLE) }) }.layoutWeight(1)
              Column() { SettingsSegPill({ palette: this.palette, label: 'DuckDuckGo', active: this.settings.searchEngine === SearchEngineId.DUCKDUCKGO, onTap: () => this.setEngine(SearchEngineId.DUCKDUCKGO) }) }.layoutWeight(1)
              Column() { SettingsSegPill({ palette: this.palette, label: 'Yahoo', active: this.settings.searchEngine === SearchEngineId.YAHOO, onTap: () => this.setEngine(SearchEngineId.YAHOO) }) }.layoutWeight(1)
            }.width('100%').padding(3).borderRadius(20).backgroundColor(this.palette.pageBg)
          }.width('100%').padding({ left: 14, right: 14, top: 12, bottom: 13 })

          this.CardDivider()
          Column({ space: 9 }) {
            Row({ space: 12 }) {
              Stack({ alignContent: Alignment.Center }) {
                Image($r('app.media.ic_settings')).width(18).height(18).fillColor(this.palette.iconPrimary)
              }.width(34).height(34).borderRadius(10).backgroundColor(this.palette.chipBg)
              Text('主题外观').fontSize(15).fontWeight(FontWeight.Medium).fontColor(this.palette.textPrimary)
            }.width('100%').alignItems(VerticalAlign.Center)
            Row({ space: 6 }) {
              Column() {
                SettingsSegPill({
                  palette: this.palette, label: '跟随系统',
                  active: this.settings.themeMode === ThemeMode.SYSTEM,
                  onTap: () => this.patch((d: BrowserSettings) => { d.themeMode = ThemeMode.SYSTEM; })
                })
              }.layoutWeight(1)
              Column() {
                SettingsSegPill({
                  palette: this.palette, label: '浅色模式',
                  active: this.settings.themeMode === ThemeMode.LIGHT,
                  onTap: () => this.patch((d: BrowserSettings) => { d.themeMode = ThemeMode.LIGHT; })
                })
              }.layoutWeight(1)
              Column() {
                SettingsSegPill({
                  palette: this.palette, label: '深色模式',
                  active: this.settings.themeMode === ThemeMode.DARK,
                  onTap: () => this.patch((d: BrowserSettings) => { d.themeMode = ThemeMode.DARK; })
                })
              }.layoutWeight(1)
            }.width('100%').padding(3).borderRadius(20).backgroundColor(this.palette.pageBg)
          }.width('100%').padding({ left: 14, right: 14, top: 12, bottom: 13 })

          this.CardDivider()
          Column({ space: 9 }) {
            Row({ space: 12 }) {
              Stack({ alignContent: Alignment.Center }) {
                Image($r('app.media.ic_reader')).width(18).height(18)
                  .fillColor(this.settings.textZoom !== 100 ? this.palette.accent : this.palette.iconPrimary)
              }.width(34).height(34).borderRadius(10)
                .backgroundColor(this.settings.textZoom !== 100 ? this.palette.accentSoftBg : this.palette.chipBg)
              Text('网页文字缩放').fontSize(15).fontWeight(FontWeight.Medium).fontColor(this.palette.textPrimary).layoutWeight(1)
              Text(`${this.settings.textZoom}%`)
                .fontSize(11).fontWeight(FontWeight.Medium).fontColor(this.palette.accent)
                .padding({ left: 8, right: 8, top: 3, bottom: 3 }).borderRadius(10).backgroundColor(this.palette.accentSoftBg)
            }.width('100%').alignItems(VerticalAlign.Center)
            Row({ space: 6 }) {
              Column() { SettingsSegPill({ palette: this.palette, label: '85%', active: this.settings.textZoom === 85, onTap: () => this.patch((d: BrowserSettings) => { d.textZoom = 85; }) }) }.layoutWeight(1)
              Column() { SettingsSegPill({ palette: this.palette, label: '100%', active: this.settings.textZoom === 100, onTap: () => this.patch((d: BrowserSettings) => { d.textZoom = 100; }) }) }.layoutWeight(1)
              Column() { SettingsSegPill({ palette: this.palette, label: '115%', active: this.settings.textZoom === 115, onTap: () => this.patch((d: BrowserSettings) => { d.textZoom = 115; }) }) }.layoutWeight(1)
              Column() { SettingsSegPill({ palette: this.palette, label: '130%', active: this.settings.textZoom === 130, onTap: () => this.patch((d: BrowserSettings) => { d.textZoom = 130; }) }) }.layoutWeight(1)
            }.width('100%').padding(3).borderRadius(20).backgroundColor(this.palette.pageBg)
          }.width('100%').padding({ left: 14, right: 14, top: 12, bottom: 13 })

          this.CardDivider()
          SettingsSwitchRow({
            palette: this.palette, icon: $r('app.media.ic_settings'),
            title: '网页智能深色适配', sub: '深色模式下自动优化未适配暗黑主题的网页，夜间浏览不刺眼',
            isOn: this.settings.forceWebDark,
            onToggle: (v: boolean) => this.patch((d: BrowserSettings) => { d.forceWebDark = v; })
          })
        }.width('100%').borderRadius(20).backgroundColor(this.palette.cardBg).border({ width: 0.6, color: this.palette.divider }).clip(true)

        // 4. ArkWeb Kernel Performance & Privacy Protection
        this.GroupTitle('内核性能与隐私防护', '优化鸿蒙设备负载、内存与流量消耗')
        Column() {
          Row({ space: 12 }) {
            Stack({ alignContent: Alignment.Center }) {
              Image($r('app.media.ic_speed')).width(18).height(18).fillColor(this.palette.accent)
            }.width(34).height(34).borderRadius(10).backgroundColor(this.palette.accentSoftBg)
            Column({ space: 2 }) {
              Text('内核性能与省电中心').fontSize(15).fontWeight(FontWeight.Medium).fontColor(this.palette.accent)
              Text('查看实时防护统计、活跃/休眠标签与估算节省内存').fontSize(12).fontColor(this.palette.textSecondary)
            }.alignItems(HorizontalAlign.Start).layoutWeight(1)
            Image($r('app.media.ic_forward')).width(18).height(18).fillColor(this.palette.textSecondary)
          }.width('100%').padding({ left: 14, right: 14, top: 12, bottom: 12 }).onClick(() => this.onOpenPerformanceCenter())

          this.CardDivider()
          SettingsSwitchRow({
            palette: this.palette, icon: $r('app.media.ic_shield'),
            title: '网页净化与追踪防护', sub: '在本地网络层过滤常见追踪脚本，降低流量与 CPU 负载',
            isOn: this.settings.adBlockEnabled,
            onToggle: (v: boolean) => this.patch((d: BrowserSettings) => { d.adBlockEnabled = v; })
          })

          this.CardDivider()
          SettingsSwitchRow({
            palette: this.palette, icon: $r('app.media.ic_lock'),
            title: '阻止网页强制唤起第三方 App', sub: '拦截非 HTTP/HTTPS 私有跳转协议',
            isOn: this.settings.blockAppSchemes,
            onToggle: (v: boolean) => this.patch((d: BrowserSettings) => { d.blockAppSchemes = v; })
          })

          this.CardDivider()
          SettingsSwitchRow({
            palette: this.palette, icon: $r('app.media.ic_speed'),
            title: '无图极速省流模式', sub: '暂停加载网页图片，弱网或漫游时显著节省流量与加载时间',
            isOn: this.settings.noImageMode,
            onToggle: (v: boolean) => this.patch((d: BrowserSettings) => { d.noImageMode = v; })
          })

          this.CardDivider()
          SettingsSwitchRow({
            palette: this.palette, icon: $r('app.media.ic_bolt'),
            title: '内存省电模式（Memory Saver）', sub: '自动休眠超限后台标签释放渲染内存',
            isOn: this.settings.memorySaverEnabled,
            onToggle: (v: boolean) => this.patch((d: BrowserSettings) => { d.memorySaverEnabled = v; })
          })

          if (this.settings.memorySaverEnabled) {
            Row({ space: 8 }) {
              Text('活跃标签上限').fontSize(13).fontColor(this.palette.textSecondary).layoutWeight(1)
              Row({ space: 6 }) {
                Column() { SettingsSegPill({ palette: this.palette, label: '2', active: this.settings.maxLiveTabs === 2, onTap: () => this.patch((d: BrowserSettings) => { d.maxLiveTabs = 2; }) }) }.width(40)
                Column() { SettingsSegPill({ palette: this.palette, label: '4', active: this.settings.maxLiveTabs === 4, onTap: () => this.patch((d: BrowserSettings) => { d.maxLiveTabs = 4; }) }) }.width(40)
                Column() { SettingsSegPill({ palette: this.palette, label: '6', active: this.settings.maxLiveTabs === 6, onTap: () => this.patch((d: BrowserSettings) => { d.maxLiveTabs = 6; }) }) }.width(40)
                Column() { SettingsSegPill({ palette: this.palette, label: '8', active: this.settings.maxLiveTabs === 8, onTap: () => this.patch((d: BrowserSettings) => { d.maxLiveTabs = 8; }) }) }.width(40)
              }.padding(3).borderRadius(20).backgroundColor(this.palette.pageBg)
            }.width('100%').padding({ left: 60, right: 14, top: 0, bottom: 12 }).alignItems(VerticalAlign.Center)
          }

          this.CardDivider()
          SettingsSwitchRow({
            palette: this.palette, icon: $r('app.media.ic_desktop'),
            title: '轻载单渲染进程优化（推荐）', sub: '多标签共享 Chromium 渲染进程降低内存（重启生效）',
            isOn: this.settings.renderMode === RenderModeSetting.BALANCED_SINGLE,
            onToggle: (v: boolean) => this.patch((d: BrowserSettings) => { d.renderMode = v ? RenderModeSetting.BALANCED_SINGLE : RenderModeSetting.ISOLATED_MULTI; })
          })
        }.width('100%').borderRadius(20).backgroundColor(this.palette.cardBg).border({ width: 0.6, color: this.palette.divider }).clip(true)

        // 5. Privacy, Data & About
        this.GroupTitle('隐私与关于', '')
        Column() {
          Row({ space: 12 }) {
            Stack({ alignContent: Alignment.Center }) {
              Image($r('app.media.ic_shield')).width(18).height(18).fillColor(this.palette.iconPrimary)
            }.width(34).height(34).borderRadius(10).backgroundColor(this.palette.chipBg)
            Column({ space: 2 }) {
              Text('隐私政策与权限说明').fontSize(15).fontWeight(FontWeight.Medium).fontColor(this.palette.textPrimary)
              Text(`纯本地运行 · 零账号与三方统计 SDK · ${AppVersion.DISPLAY_VERSION}`).fontSize(12).fontColor(this.palette.textSecondary)
            }.alignItems(HorizontalAlign.Start).layoutWeight(1)
            Image($r('app.media.ic_forward')).width(18).height(18).fillColor(this.palette.textSecondary)
          }.width('100%').padding({ left: 14, right: 14, top: 13, bottom: 13 }).onClick(() => this.onOpenPrivacyPolicy())

          this.CardDivider()
          Row({ space: 12 }) {
            Stack({ alignContent: Alignment.Center }) {
              Image($r('app.media.ic_delete')).width(18).height(18).fillColor(this.palette.danger)
            }.width(34).height(34).borderRadius(10).backgroundColor(this.palette.pageBg)
            Column({ space: 2 }) {
              Text('清除浏览缓存与 Cookie').fontSize(15).fontWeight(FontWeight.Medium).fontColor(this.palette.danger)
              Text('释放本地磁盘缓存并退出已登录站点').fontSize(12).fontColor(this.palette.textSecondary)
            }.alignItems(HorizontalAlign.Start).layoutWeight(1)
          }.width('100%').padding({ left: 14, right: 14, top: 13, bottom: 13 }).onClick(() => this.onRequestClearCache())
        }
        .width('100%').borderRadius(20)
        .backgroundColor(this.palette.cardBg).border({ width: 0.6, color: this.palette.divider }).clip(true)

        Blank().height(this.bottomAvoidHeight + 24)
      }.width('100%').constraintSize({ maxWidth: this.layout.settingsMaxWidth })
        .padding({ left: this.layout.horizontalPadding, right: this.layout.horizontalPadding }).alignItems(HorizontalAlign.Center)
    }.width('100%').layoutWeight(1).align(Alignment.Top).scrollBar(BarState.Off)
      .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.BOTTOM])
  }
}
