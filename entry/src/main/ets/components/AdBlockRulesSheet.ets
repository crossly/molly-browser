import { AdBlockSubscription, BrowserSettings, cloneSettings, createDefaultSettings } from '../model/BrowserTypes';
import { createDefaultLayoutMetrics, createDefaultWindowSafeInsets, LayoutMetrics, WindowSafeInsets } from '../model/LayoutMetrics';
import {
  BrowserPalette, fastMotion, fireHaptic, formatShortDateTime, fullPageTransition, HAPTIC_TICK,
  inlineRevealTransition, MOTION_MICRO, RADIUS_CARD, RADIUS_INPUT
} from '../theme/BrowserTheme';
import { AdBlockSummary } from '../engine/AdBlocker';
import {
  CircleIconBtn, ConfirmDialog, OverlayHeader, SectionHeaderRow, SwitchSettingRow, TwoFieldDialog
} from './OverlayPrimitives';

const CUSTOM_RULE_COLLAPSE_LIMIT: number = 12;

@Component
struct AdBlockStatPill {
  @Prop palette: BrowserPalette;
  @Prop value: string = '0';
  @Prop label: string = '';
  @Prop accent: boolean = false;

  build() {
    Column({ space: 3 }) {
      Text(this.value).fontSize(18).fontWeight(FontWeight.Bold).fontColor(this.accent ? this.palette.accent : this.palette.textPrimary)
      Text(this.label).fontSize(11).fontColor(this.palette.textSecondary)
    }.layoutWeight(1).padding({ top: 10, bottom: 10 }).borderRadius(RADIUS_INPUT).backgroundColor(this.palette.pageBg).alignItems(HorizontalAlign.Center)
  }
}

@Component
struct AdBlockSubscriptionRow {
  @Prop palette: BrowserPalette;
  @Consume('abSubs') @Watch('syncRow') subs: AdBlockSubscription[];
  @Consume('abUpdatingIds') @Watch('syncRow') updatingIds: string[];
  @Prop @Watch('syncRow') subId: string = '';

  @State curSub: AdBlockSubscription | null = null;
  @State curShowDivider: boolean = false;
  @State curUpdating: boolean = false;

  onRefresh: (id: string) => void = () => {};
  onRequestDelete: (id: string, name: string) => void = () => {};
  onToggle: (id: string, enabled: boolean) => void = () => {};

  aboutToAppear(): void {
    this.syncRow();
  }

  private syncRow(): void {
    this.curUpdating = this.updatingIds.indexOf(this.subId) >= 0;
    for (let i = 0; i < this.subs.length; i++) {
      if (this.subs[i].id === this.subId) {
        this.curSub = this.subs[i];
        this.curShowDivider = i > 0;
        return;
      }
    }
    this.curSub = null;
    this.curShowDivider = false;
  }

  private statusText(sub: AdBlockSubscription): string {
    if (this.curUpdating) { return '正在拉取最新规则...'; }
    if (sub.lastError.length > 0) { return `更新失败：${sub.lastError}`; }
    if (sub.updatedAt > 0) {
      return `${sub.ruleCount} 条规则 · 更新于 ${formatShortDateTime(sub.updatedAt, false)}`;
    }
    return sub.url;
  }

  build() {
    Column() {
      if (this.curSub !== null) {
        if (this.curShowDivider) { Divider().strokeWidth(0.5).color(this.palette.divider).margin({ left: 14, right: 14 }) }
        Row({ space: 8 }) {
          Column({ space: 3 }) {
            Text(this.curSub!.name).fontSize(14.5).fontWeight(FontWeight.Medium).fontColor(this.palette.textPrimary)
              .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
            Text(this.statusText(this.curSub!))
              .fontSize(11.5).fontColor(this.curSub!.lastError.length > 0 ? this.palette.danger : this.palette.textSecondary)
              .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          }.alignItems(HorizontalAlign.Start).layoutWeight(1)
          if (this.curUpdating) {
            Stack({ alignContent: Alignment.Center }) {
              LoadingProgress().width(18).height(18).color(this.palette.accent)
            }.width(32).height(32).borderRadius(16).backgroundColor(this.palette.accentSoftBg)
          } else {
            CircleIconBtn({
              symbol: $r('sys.symbol.arrow_clockwise'),
              iconColor: this.palette.accent,
              btnBg: this.palette.accentSoftBg,
              btnSize: 32, iconSize: 15,
              onTap: () => this.onRefresh(this.subId)
            })
          }
          CircleIconBtn({
            symbol: $r('sys.symbol.trash'),
            iconColor: this.palette.textSecondary,
            btnSize: 32, iconSize: 15,
            onTap: () => {
              if (this.curSub !== null) { this.onRequestDelete(this.curSub.id, this.curSub.name); }
            }
          })
          Toggle({ type: ToggleType.Switch, isOn: this.curSub!.enabled }).selectedColor(this.palette.accent)
            .onChange((v: boolean) => {
              if (this.curSub !== null && v !== this.curSub.enabled) { this.onToggle(this.curSub.id, v); }
            })
        }.width('100%').padding({ left: 14, right: 12, top: 12, bottom: 12 }).alignItems(VerticalAlign.Center)
      }
    }
  }
}

@Component
export struct AdBlockRulesSheet {
  @StorageProp('windowSafeInsets') windowSafeInsets: WindowSafeInsets = createDefaultWindowSafeInsets();
  @Prop palette: BrowserPalette;
  @Prop settings: BrowserSettings = createDefaultSettings();
  @Prop layout: LayoutMetrics = createDefaultLayoutMetrics();
  @Prop isIncognito: boolean = false;
  @Prop summary: AdBlockSummary = {
    nativeEngineActive: false,
    builtinRuleCount: 0,
    subscriptionRuleCount: 0,
    customRuleCount: 0,
    totalRuleCount: 0,
    totalBlockedCount: 0,
    whitelistCount: 0
  };
  @Prop @Watch('syncCustomRules') customRules: string[] = [];
  @Prop @Watch('syncProvidedSubs') subscriptions: AdBlockSubscription[] = [];
  @Prop whitelistHosts: string[] = [];
  @Prop @Watch('syncProvidedSubs') updatingSubIds: string[] = [];

  @Provide('abSubs') providedSubs: AdBlockSubscription[] = [];
  @Provide('abUpdatingIds') providedUpdatingIds: string[] = [];
  @State ruleDraft: string = '';
  @State @Watch('syncCustomRules') customRuleFilter: string = '';
  @State @Watch('syncCustomRules') customRulesExpanded: boolean = false;
  @State filteredRules: string[] = [];
  @State visibleRules: string[] = [];
  @State showAddSubDialog: boolean = false;
  @State pendingDeleteSubId: string = '';
  @State pendingDeleteSubName: string = '';
  @State isScrolled: boolean = false;
  private contentScroller: Scroller = new Scroller();

  onDismiss: () => void = () => {};
  onRegisterBack: (handler: (() => boolean) | undefined) => void = () => {};
  onUpdateSettings: (next: BrowserSettings) => void = () => {};
  onAddCustomRule: (raw: string) => boolean = () => false;
  onRemoveCustomRule: (rule: string) => void = () => {};
  onAddSubscription: (name: string, url: string) => void = () => {};
  onToggleSubscription: (id: string, enabled: boolean) => void = () => {};
  onRefreshSubscription: (id: string) => void = () => {};
  onRefreshAllSubscriptions: () => void = () => {};
  onRemoveSubscription: (id: string) => void = () => {};
  onRemoveWhitelistHost: (host: string) => void = () => {};

  aboutToAppear(): void {
    this.syncProvidedSubs();
    this.syncCustomRules();
    this.onRegisterBack((): boolean => {
      if (this.pendingDeleteSubId.length > 0) { this.pendingDeleteSubId = ''; this.pendingDeleteSubName = ''; return true; }
      if (this.showAddSubDialog) { this.showAddSubDialog = false; return true; }
      return false;
    });
  }

  private syncProvidedSubs(): void {
    this.providedSubs = this.subscriptions.slice();
    this.providedUpdatingIds = this.updatingSubIds.slice();
  }

  private syncCustomRules(): void {
    const q = this.customRuleFilter.trim().toLowerCase();
    const filtered = q.length === 0
      ? this.customRules.slice()
      : this.customRules.filter((r: string) => r.toLowerCase().indexOf(q) >= 0);
    this.filteredRules = filtered;
    this.visibleRules = (this.customRulesExpanded || filtered.length <= CUSTOM_RULE_COLLAPSE_LIMIT)
      ? filtered
      : filtered.slice(0, CUSTOM_RULE_COLLAPSE_LIMIT);
  }

  aboutToDisappear(): void { this.onRegisterBack(undefined); }

  private syncScrollState(): void {
    let y = 0;
    try {
      const off = this.contentScroller.currentOffset();
      if (off !== undefined && off !== null) { y = off.yOffset; }
    } catch (_e) {
      y = 0;
    }
    const next = y > 4;
    if (next !== this.isScrolled) { this.isScrolled = next; }
  }

  private patch(fn: (d: BrowserSettings) => void): void {
    const d = cloneSettings(this.settings);
    fn(d);
    this.onUpdateSettings(d);
  }

  private submitRule(): void {
    const raw = this.ruleDraft.trim();
    if (raw.length === 0) { return; }
    if (this.onAddCustomRule(raw)) {
      fireHaptic(HAPTIC_TICK);
      this.ruleDraft = '';
    }
  }

  private ruleKindLabel(rule: string): string {
    if (rule.indexOf('#@#') >= 0) { return '元素例外'; }
    if (rule.indexOf('##') >= 0) { return '元素隐藏'; }
    if (rule.toLowerCase().indexOf('$popup') >= 0) { return '弹窗规则'; }
    if (rule.startsWith('@@')) { return '放行规则'; }
    return '网络拦截';
  }

  private hasAnyUpdating(): boolean {
    return this.updatingSubIds.length > 0;
  }

  private hasEnabledSubs(): boolean {
    return this.subscriptions.some((s: AdBlockSubscription) => s.enabled);
  }

  @Builder private CustomRulesListBody() {
    Column({ space: 8 }) {
      if (this.customRules.length > 6) {
        TextInput({ text: this.customRuleFilter, placeholder: '按关键字过滤自定义规则...' })
          .height(34).fontSize(12.5).fontColor(this.palette.textPrimary).placeholderColor(this.palette.textSecondary)
          .backgroundColor(this.palette.pageBg).borderRadius(RADIUS_INPUT).padding({ left: 10, right: 10 }).width('100%')
          .onChange((v: string) => { this.customRuleFilter = v; })
      }
      if (this.filteredRules.length === 0) {
        Text('未找到匹配的自定义规则')
          .fontSize(12).fontColor(this.palette.textSecondary).width('100%').padding({ top: 4, bottom: 4 })
      } else {
        Column() {
          ForEach(this.visibleRules, (rule: string, idx: number) => {
            Column() {
              if (idx > 0) { Divider().strokeWidth(0.5).color(this.palette.divider) }
              Row({ space: 8 }) {
                Text(this.ruleKindLabel(rule))
                  .fontSize(10.5).fontWeight(FontWeight.Medium).fontColor(this.palette.accent)
                  .padding({ left: 7, right: 7, top: 3, bottom: 3 }).borderRadius(8).backgroundColor(this.palette.accentSoftBg)
                Text(rule).fontSize(13).fontColor(this.palette.textPrimary)
                  .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
                CircleIconBtn({
                  symbol: $r('sys.symbol.trash'), iconColor: this.palette.textSecondary,
                  btnSize: 32, iconSize: 15, onTap: () => this.onRemoveCustomRule(rule)
                })
              }.width('100%').padding({ top: 8, bottom: 8 }).alignItems(VerticalAlign.Center)
            }
          }, (rule: string) => rule)
        }.width('100%')

        if (this.filteredRules.length > CUSTOM_RULE_COLLAPSE_LIMIT) {
          Row() {
            Text(this.customRulesExpanded
              ? '收起列表'
              : `展开全部 ${this.filteredRules.length} 条`)
              .fontSize(12.5).fontWeight(FontWeight.Medium).fontColor(this.palette.accent)
          }.width('100%').height(34).justifyContent(FlexAlign.Center).alignItems(VerticalAlign.Center)
            .borderRadius(10).backgroundColor(this.palette.pageBg)
            .onClick(() => { this.customRulesExpanded = !this.customRulesExpanded; })
        }
      }
    }.width('100%')
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      Stack({ alignContent: Alignment.Top }) {
        Scroll(this.contentScroller) {
          Column() {
            // 1. Overview Stats Card
            Column({ space: 12 }) {
              Row({ space: 10 }) {
                Stack({ alignContent: Alignment.Center }) {
                  SymbolGlyph($r('sys.symbol.checkmark_shield_fill')).fontSize(22)
                    .fontColor([this.settings.adBlockEnabled ? this.palette.accent : this.palette.textSecondary])
                }.width(42).height(42).borderRadius(13)
                  .backgroundColor(this.settings.adBlockEnabled ? this.palette.accentSoftBg : this.palette.chipBg)
                  .animation(fastMotion(MOTION_MICRO))
                Column({ space: 2 }) {
                  Text(this.settings.adBlockEnabled ? 'EasyList 网页净化运行中' : '网页净化防护已暂停')
                    .fontSize(15).fontWeight(FontWeight.Bold).fontColor(this.palette.textPrimary)
                  Text(this.summary.nativeEngineActive
                    ? 'C++ EasyList 原生内核 · CSS 隐藏 · 弹窗规则'
                    : '标准 EasyList 过滤 · CSS 隐藏 · 弹窗规则')
                    .fontSize(11.5).lineHeight(16).fontColor(this.palette.textSecondary).maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
                }.alignItems(HorizontalAlign.Start).layoutWeight(1)
                Toggle({ type: ToggleType.Switch, isOn: this.settings.adBlockEnabled }).selectedColor(this.palette.accent)
                  .onChange((v: boolean) => { if (v !== this.settings.adBlockEnabled) { this.patch((d: BrowserSettings) => { d.adBlockEnabled = v; }); } })
              }.width('100%').alignItems(VerticalAlign.Center)

              Row({ space: 8 }) {
                AdBlockStatPill({ palette: this.palette, value: `${this.summary.totalBlockedCount}`, label: '本次已拦截', accent: true })
                AdBlockStatPill({ palette: this.palette, value: `${this.summary.totalRuleCount}`, label: this.settings.adBlockEnabled ? '生效规则数' : '已配置规则', accent: false })
                AdBlockStatPill({ palette: this.palette, value: `${this.customRules.length}`, label: this.isIncognito ? '无痕临时规则' : '自定义规则', accent: false })
              }.width('100%')
            }.width('100%').padding(14).margin({ top: 14 }).borderRadius(RADIUS_CARD)
              .backgroundColor(this.palette.cardBg).border({ width: 0.5, color: this.palette.cardBorder })
              .shadow({ radius: 14, color: this.palette.isDark ? '#30000000' : '#0E141016', offsetX: 0, offsetY: 4 })

            // 2. Standard Popup Guard Toggle
            if (this.settings.adBlockEnabled) {
              Column() {
                SectionHeaderRow({
                  palette: this.palette,
                  title: '弹窗防护',
                  sub: '基于浏览器用户手势与 EasyList $popup 规则，不破坏正常登录与跳转'
                })
                Column() {
                  SwitchSettingRow({
                    palette: this.palette,
                    icon: $r('app.media.ic_lock'),
                    title: '拦截广告与无手势弹窗',
                    sub: '拦截非用户触发的脚本强弹及命中 EasyList $popup 规则的广告新窗口',
                    isOn: this.settings.adBlockBlockPopups,
                    onToggle: (v: boolean) => {
                      this.patch((d: BrowserSettings) => { d.adBlockBlockPopups = v; });
                    }
                  })
                }.width('100%').borderRadius(RADIUS_CARD).backgroundColor(this.palette.cardBg).clip(true)
                  .border({ width: 0.5, color: this.palette.cardBorder })
                  .shadow({ radius: 14, color: this.palette.isDark ? '#30000000' : '#0E141016', offsetX: 0, offsetY: 4 })
              }.width('100%').transition(inlineRevealTransition())
            }

            // 3. Custom Rules (including Interactive Element Picker rules)
            SectionHeaderRow({
              palette: this.palette,
              title: this.isIncognito ? `无痕临时规则（${this.customRules.length}）` : `自定义规则（${this.customRules.length}）`,
              sub: this.isIncognito
                ? '仅保存在内存中，关闭全部无痕标签页后自动清除，不会写入本地存储'
                : '支持标准 EasyList 网络、$popup 与 ## 元素隐藏语法，或点选「隐藏页面元素」'
            })
            Column({ space: 10 }) {
              Row({ space: 8 }) {
                TextInput({ text: this.ruleDraft, placeholder: '如 ||ad.example.com^ 或 ##.ad' })
                  .height(40).fontSize(13).placeholderFont({ size: 13 }).fontColor(this.palette.textPrimary).placeholderColor(this.palette.textSecondary)
                  .backgroundColor(this.palette.pageBg).borderRadius(RADIUS_INPUT).padding({ left: 12, right: 12 }).layoutWeight(1)
                  .onChange((v: string) => { this.ruleDraft = v; })
                  .onSubmit(() => this.submitRule())
                Button('添加', { type: ButtonType.Capsule, stateEffect: true })
                  .height(36).fontSize(13).fontWeight(FontWeight.Medium)
                  .fontColor(this.palette.onAccent).backgroundColor(this.palette.accent)
                  .padding({ left: 14, right: 14 }).enabled(this.ruleDraft.trim().length > 0)
                  .onClick(() => this.submitRule())
              }.width('100%')

              if (this.customRules.length === 0) {
                Text(this.isIncognito
                  ? '当前无痕会话暂无临时规则。可在此添加规则或在网页菜单点选「隐藏页面元素」。'
                  : '暂无自定义规则。浏览网页时可在「更多菜单 → 隐藏页面元素」直接点选顽固浮层自动生成规则。')
                  .fontSize(12).lineHeight(18).fontColor(this.palette.textSecondary).width('100%').padding({ top: 2, bottom: 2 })
              } else {
                this.CustomRulesListBody()
              }
            }.width('100%').padding(14).borderRadius(RADIUS_CARD)
              .backgroundColor(this.palette.cardBg).border({ width: 0.5, color: this.palette.cardBorder })
              .shadow({ radius: 14, color: this.palette.isDark ? '#30000000' : '#0E141016', offsetX: 0, offsetY: 4 })

            // 4. Filter List Subscriptions (User-supplied EasyList URLs)
            Row({ space: 8 }) {
              Column() {
                SectionHeaderRow({
                  palette: this.palette,
                  title: `规则订阅（${this.subscriptions.length}）`,
                  sub: `内置基础规则 ${this.summary.builtinRuleCount} 条 · 可自由添加外部 EasyList 规则源`,
                  topPad: 0
                })
              }.layoutWeight(1)
              Button({ type: ButtonType.Capsule, stateEffect: true }) {
                Row({ space: 5 }) {
                  if (this.subscriptions.length > 0 && this.hasAnyUpdating()) {
                    LoadingProgress().width(14).height(14).color(this.palette.accent)
                  }
                  Text(this.subscriptions.length > 0 ? (this.hasAnyUpdating() ? '更新中...' : '全部更新') : '添加订阅')
                    .fontSize(12).fontWeight(FontWeight.Medium).fontColor(this.palette.accent)
                }.alignItems(VerticalAlign.Center)
              }
                .height(28)
                .backgroundColor(this.palette.accentSoftBg)
                .padding({ left: 11, right: 11 })
                .enabled(this.subscriptions.length === 0 || (this.hasEnabledSubs() && !this.hasAnyUpdating()))
                .margin({ bottom: 7 })
                .onClick(() => {
                  if (this.subscriptions.length > 0) { this.onRefreshAllSubscriptions(); }
                  else { this.showAddSubDialog = true; }
                })
            }.width('100%').padding({ right: 6, top: 16 }).alignItems(VerticalAlign.Center)
            Column({ space: 0 }) {
              if (this.subscriptions.length === 0) {
                Row({ space: 12 }) {
                  Column({ space: 2 }) {
                    Text('暂未添加外部规则订阅').fontSize(14).fontWeight(FontWeight.Medium).fontColor(this.palette.textPrimary)
                    Text('支持粘贴任意标准 EasyList / AdGuard 纯文本规则链接，离线缓存并交由内核加速')
                      .fontSize(12).lineHeight(17).fontColor(this.palette.textSecondary)
                  }.alignItems(HorizontalAlign.Start).layoutWeight(1)
                }.width('100%').padding(14)
              } else {
                ForEach(this.subscriptions, (sub: AdBlockSubscription) => {
                  AdBlockSubscriptionRow({
                    palette: this.palette,
                    subId: sub.id,
                    onRefresh: (id: string) => this.onRefreshSubscription(id),
                    onRequestDelete: (id: string, name: string) => { this.pendingDeleteSubId = id; this.pendingDeleteSubName = name; },
                    onToggle: (id: string, enabled: boolean) => this.onToggleSubscription(id, enabled)
                  })
                }, (sub: AdBlockSubscription) => sub.id)
                Divider().strokeWidth(0.5).color(this.palette.divider).margin({ left: 14, right: 14 })
                Row({ space: 6 }) {
                  SymbolGlyph($r('sys.symbol.plus')).fontSize(15).fontColor([this.palette.accent])
                  Text('添加新规则订阅').fontSize(13.5).fontWeight(FontWeight.Medium).fontColor(this.palette.accent)
                }.width('100%').height(44).justifyContent(FlexAlign.Center).alignItems(VerticalAlign.Center)
                  .onClick(() => { this.showAddSubDialog = true; })
              }
            }.width('100%').borderRadius(RADIUS_CARD).backgroundColor(this.palette.cardBg).clip(true)
              .border({ width: 0.5, color: this.palette.cardBorder })
              .shadow({ radius: 14, color: this.palette.isDark ? '#30000000' : '#0E141016', offsetX: 0, offsetY: 4 })

            // 5. Whitelisted Sites
            if (this.whitelistHosts.length > 0) {
              Column() {
                SectionHeaderRow({
                  palette: this.palette,
                  title: this.isIncognito ? `无痕临时白名单（${this.whitelistHosts.length}）` : `站点白名单（${this.whitelistHosts.length}）`,
                  sub: this.isIncognito ? '仅本次无痕会话暂停防护，关闭无痕标签后自动清除' : '以下站点将暂停网络与元素净化防护'
                })
                Column() {
                  ForEach(this.whitelistHosts, (host: string, idx: number) => {
                    Column() {
                      if (idx > 0) { Divider().strokeWidth(0.5).color(this.palette.divider).margin({ left: 14, right: 14 }) }
                      Row({ space: 10 }) {
                        Image($r('app.media.ic_globe')).width(16).height(16).fillColor(this.palette.textSecondary)
                        Text(host).fontSize(14).fontColor(this.palette.textPrimary).layoutWeight(1)
                          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
                        Button('恢复防护', { type: ButtonType.Capsule, stateEffect: true })
                          .height(28).fontSize(12).fontWeight(FontWeight.Medium)
                          .fontColor(this.palette.accent).backgroundColor(this.palette.accentSoftBg)
                          .padding({ left: 11, right: 11 })
                          .onClick(() => this.onRemoveWhitelistHost(host))
                      }.width('100%').padding({ left: 14, right: 12, top: 10, bottom: 10 }).alignItems(VerticalAlign.Center)
                    }
                  }, (host: string) => host)
                }.width('100%').borderRadius(RADIUS_CARD).backgroundColor(this.palette.cardBg).clip(true)
                  .border({ width: 0.5, color: this.palette.cardBorder })
                  .shadow({ radius: 14, color: this.palette.isDark ? '#30000000' : '#0E141016', offsetX: 0, offsetY: 4 })
              }.width('100%').transition(inlineRevealTransition())
            }

            Blank().height(28)
          }.width('100%').constraintSize({ maxWidth: this.layout.settingsMaxWidth })
            .padding({
              left: Math.max(this.layout.horizontalPadding, this.windowSafeInsets.safeLeft),
              right: Math.max(this.layout.horizontalPadding, this.windowSafeInsets.safeRight),
              top: 56
            })
            .alignItems(HorizontalAlign.Center)
        }.width('100%').height('100%').align(Alignment.Top).scrollBar(BarState.Off).edgeEffect(EdgeEffect.Spring)
          .expandSafeArea([SafeAreaType.SYSTEM], this.windowSafeInsets.isPortraitThreeButton ? [SafeAreaEdge.TOP] : [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
          .onDidScroll(() => this.syncScrollState())

        OverlayHeader({
          palette: this.palette,
          title: '广告拦截与规则管理',
          badgeText: this.isIncognito
            ? '无痕会话隔离'
            : (this.settings.adBlockEnabled
              ? (this.summary.nativeEngineActive ? '原生内核加速' : '高速本地引擎')
              : '已暂停'),
          maxWidth: this.layout.settingsMaxWidth,
          translucent: true,
          scrolled: this.isScrolled,
          onClose: () => this.onDismiss()
        })
      }.width('100%').height('100%').expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])

      if (this.showAddSubDialog) {
        TwoFieldDialog({
          palette: this.palette,
          title: '添加规则订阅',
          firstPlaceholder: '订阅名称（可选，留空自动识别）',
          secondPlaceholder: '规则文件 URL（https://...）',
          confirmLabel: '添加并拉取',
          httpWarningHint: '提示：建议优先使用 HTTPS 链接，防止规则在传输途中被篡改',
          onCancel: () => { this.showAddSubDialog = false; },
          onSubmit: (name: string, url: string) => {
            const u = url.trim();
            if (u.length === 0) { return; }
            this.showAddSubDialog = false;
            this.onAddSubscription(name.trim(), u);
          }
        })
      }

      if (this.pendingDeleteSubId.length > 0) {
        ConfirmDialog({
          palette: this.palette,
          title: '移除规则订阅？',
          message: `将移除订阅「${this.pendingDeleteSubName}」并清理本地缓存规则文件。`,
          confirmLabel: '确认移除',
          danger: true,
          onCancel: () => { this.pendingDeleteSubId = ''; this.pendingDeleteSubName = ''; },
          onConfirm: () => {
            const id = this.pendingDeleteSubId;
            this.pendingDeleteSubId = '';
            this.pendingDeleteSubName = '';
            this.onRemoveSubscription(id);
          }
        })
      }
    }.width('100%').height('100%').backgroundColor(this.palette.pageBg)
      .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
      .transition(fullPageTransition())
  }
}
