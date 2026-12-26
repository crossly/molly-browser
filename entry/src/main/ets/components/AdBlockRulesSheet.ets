import { AdBlockAiMode, AdBlockSubscription, BrowserSettings, cloneSettings, createDefaultSettings } from '../model/BrowserTypes';
import { createDefaultLayoutMetrics, createDefaultWindowSafeInsets, LayoutMetrics, WindowSafeInsets } from '../model/LayoutMetrics';
import {
  BrowserPalette, fastMotion, fireHaptic, formatShortDateTime, fullPageTransition, HAPTIC_TICK,
  inlineRevealTransition, MOTION_MICRO, RADIUS_CARD, RADIUS_INPUT
} from '../theme/BrowserTheme';
import { I18n, trLang } from '../theme/I18n';
import { AdBlockSummary } from '../engine/AdBlocker';
import {
  CircleIconBtn, ConfirmDialog, OverlayHeader, SectionHeaderRow, SwitchSettingRow, TwoFieldDialog
} from './OverlayPrimitives';

const CUSTOM_RULE_COLLAPSE_LIMIT: number = 12;

@Component
export struct AdBlockRulesSheet {
  @StorageProp('appIsZh') isZh: boolean = I18n.isZh();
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
    whitelistCount: 0,
    aiEnabled: true,
    aiMode: 'safe',
    aiNetReady: false,
    aiDomReady: false,
    totalAiBlockedCount: 0
  };
  @Prop @Watch('syncCustomRules') customRules: string[] = [];
  @Prop subscriptions: AdBlockSubscription[] = [];
  @Prop whitelistHosts: string[] = [];
  @Prop updatingSubIds: string[] = [];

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
    this.syncCustomRules();
    this.onRegisterBack((): boolean => {
      if (this.pendingDeleteSubId.length > 0) { this.pendingDeleteSubId = ''; this.pendingDeleteSubName = ''; return true; }
      if (this.showAddSubDialog) { this.showAddSubDialog = false; return true; }
      return false;
    });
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

  private t(zh: string, en: string): string {
    return trLang(this.isZh, zh, en);
  }

  private ruleKindLabel(rule: string): string {
    if (rule.indexOf('#@#') >= 0) { return this.t('元素例外', 'Exception'); }
    if (rule.indexOf('##') >= 0) { return this.t('元素隐藏', 'Cosmetic'); }
    if (rule.toLowerCase().indexOf('$popup') >= 0) { return this.t('弹窗规则', 'Pop-up'); }
    if (rule.startsWith('@@')) { return this.t('放行规则', 'Allow'); }
    return this.t('网络拦截', 'Network');
  }

  private hasAnyUpdating(): boolean {
    return this.updatingSubIds.length > 0;
  }

  private hasEnabledSubs(): boolean {
    return this.subscriptions.some((s: AdBlockSubscription) => s.enabled);
  }

  private findSubIndex(subId: string): number {
    for (let i = 0; i < this.subscriptions.length; i++) {
      if (this.subscriptions[i].id === subId) { return i; }
    }
    return -1;
  }

  private findSub(subId: string): AdBlockSubscription | null {
    const idx = this.findSubIndex(subId);
    return idx >= 0 ? this.subscriptions[idx] : null;
  }

  private subStatusText(subId: string): string {
    if (this.updatingSubIds.indexOf(subId) >= 0) { return this.t('正在拉取最新规则...', 'Updating rules...'); }
    const sub = this.findSub(subId);
    if (sub === null) { return ''; }
    if (sub.lastError.length > 0) { return this.t(`更新失败：${sub.lastError}`, `Update failed: ${sub.lastError}`); }
    if (sub.updatedAt > 0) {
      return this.t(
        `${sub.ruleCount} 条规则 · 更新于 ${formatShortDateTime(sub.updatedAt, false)}`,
        `${sub.ruleCount} rules · Updated ${formatShortDateTime(sub.updatedAt, false)}`
      );
    }
    return sub.url;
  }

  private aiModeLabel(mode: AdBlockAiMode): string {
    if (mode === 'balanced') { return this.t('均衡', 'Balanced'); }
    if (mode === 'aggressive') { return this.t('强力', 'Aggressive'); }
    return this.t('精准', 'Precise');
  }

  private aiModeDesc(mode: AdBlockAiMode): string {
    if (mode === 'balanced') {
      return this.t('兼顾补拦率与页面兼容，适合资讯与社区站点', 'Balances coverage and compatibility for news and forums');
    }
    if (mode === 'aggressive') {
      return this.t('最大化识别伪装广告，如遇误隐可在地址栏一键撤销', 'Maximum detection of disguised ads; undo anytime from the address bar');
    }
    return this.t('优先防误杀（推荐），高置信度补拦浮层、横幅与第三方广告', 'Minimizes false positives (recommended); catches high-confidence overlays & banners');
  }

  @Builder private AiModePill(mode: AdBlockAiMode) {
    Text(this.aiModeLabel(mode))
      .fontSize(12.5)
      .fontWeight(this.settings.adBlockAiMode === mode ? FontWeight.Medium : FontWeight.Normal)
      .fontColor(this.settings.adBlockAiMode === mode ? this.palette.accent : this.palette.textPrimary)
      .width('100%').height(34).textAlign(TextAlign.Center).borderRadius(17)
      .backgroundColor(this.settings.adBlockAiMode === mode ? this.palette.accentSoftBg : Color.Transparent)
      .border({ width: this.settings.adBlockAiMode === mode ? 1 : 0, color: this.palette.accent })
      .animation(fastMotion(MOTION_MICRO))
      .onClick(() => {
        if (this.settings.adBlockAiMode !== mode) {
          fireHaptic(HAPTIC_TICK);
          this.patch((d: BrowserSettings) => { d.adBlockAiMode = mode; });
        }
      })
  }

  @Builder private StatPill(valueFn: () => string, labelFn: () => string, accent: boolean) {
    Column({ space: 3 }) {
      Text(valueFn()).fontSize(18).fontWeight(FontWeight.Bold).fontColor(accent ? this.palette.accent : this.palette.textPrimary)
      Text(labelFn()).fontSize(11).fontColor(this.palette.textSecondary)
    }.layoutWeight(1).padding({ top: 10, bottom: 10 }).borderRadius(RADIUS_INPUT).backgroundColor(this.palette.pageBg).alignItems(HorizontalAlign.Center)
  }

  @Builder private SubscriptionRow(subId: string) {
    Column() {
      if (this.findSubIndex(subId) >= 0) {
        if (this.findSubIndex(subId) > 0) {
          Divider().strokeWidth(0.5).color(this.palette.divider).margin({ left: 14, right: 14 })
        }
        Row({ space: 8 }) {
          Column({ space: 3 }) {
            Text(this.findSub(subId)?.name ?? '').fontSize(14.5).fontWeight(FontWeight.Medium).fontColor(this.palette.textPrimary)
              .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
            Text(this.subStatusText(subId))
              .fontSize(11.5).fontColor((this.findSub(subId)?.lastError.length ?? 0) > 0 ? this.palette.danger : this.palette.textSecondary)
              .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          }.alignItems(HorizontalAlign.Start).layoutWeight(1)
          if (this.updatingSubIds.indexOf(subId) >= 0) {
            Stack({ alignContent: Alignment.Center }) {
              LoadingProgress().width(18).height(18).color(this.palette.accent)
            }.width(32).height(32).borderRadius(16).backgroundColor(this.palette.accentSoftBg)
          } else {
            CircleIconBtn({
              symbol: $r('sys.symbol.arrow_clockwise'),
              iconColor: this.palette.accent,
              btnBg: this.palette.accentSoftBg,
              btnSize: 32, iconSize: 15,
              onTap: () => this.onRefreshSubscription(subId)
            })
          }
          CircleIconBtn({
            symbol: $r('sys.symbol.trash'),
            iconColor: this.palette.textSecondary,
            btnSize: 32, iconSize: 15,
            onTap: () => {
              const cur = this.findSub(subId);
              if (cur !== null) { this.pendingDeleteSubId = cur.id; this.pendingDeleteSubName = cur.name; }
            }
          })
          Toggle({ type: ToggleType.Switch, isOn: this.findSub(subId)?.enabled ?? false }).selectedColor(this.palette.accent)
            .onChange((v: boolean) => {
              const cur = this.findSub(subId);
              if (cur !== null && v !== cur.enabled) { this.onToggleSubscription(cur.id, v); }
            })
        }.width('100%').padding({ left: 14, right: 12, top: 12, bottom: 12 }).alignItems(VerticalAlign.Center)
      }
    }
  }

  @Builder private CustomRulesListBody() {
    Column({ space: 8 }) {
      if (this.customRules.length > 6) {
        TextInput({ text: this.customRuleFilter, placeholder: this.t('按关键字过滤自定义规则...', 'Filter custom rules...') })
          .height(34).fontSize(12.5).fontColor(this.palette.textPrimary).placeholderColor(this.palette.textSecondary)
          .backgroundColor(this.palette.pageBg).borderRadius(RADIUS_INPUT).padding({ left: 10, right: 10 }).width('100%')
          .onChange((v: string) => { this.customRuleFilter = v; })
      }
      if (this.filteredRules.length === 0) {
        Text(this.t('未找到匹配的自定义规则', 'No matching custom rules'))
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
          }, (rule: string) => `${rule}_${this.isZh ? 1 : 0}`)
        }.width('100%')

        if (this.filteredRules.length > CUSTOM_RULE_COLLAPSE_LIMIT) {
          Row() {
            Text(this.customRulesExpanded
              ? this.t('收起列表', 'Show less')
              : this.t(`展开全部 ${this.filteredRules.length} 条`, `Show all ${this.filteredRules.length}`))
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
                  Text(this.settings.adBlockEnabled
                    ? this.t('EasyList 网页净化运行中', 'EasyList Ad Blocker Active')
                    : this.t('网页净化防护已暂停', 'Ad Blocker Paused'))
                    .fontSize(15).fontWeight(FontWeight.Bold).fontColor(this.palette.textPrimary)
                  Text(this.summary.nativeEngineActive
                    ? (this.settings.adBlockAiEnabled
                      ? this.t('C++ EasyList 原生内核 · CSS 隐藏 · L4 AI 净盾', 'Native C++ EasyList · CSS Hiding · L4 AI Shield')
                      : this.t('C++ EasyList 原生内核 · CSS 隐藏 · 弹窗规则', 'Native C++ EasyList · CSS Hiding · Pop-up Rules'))
                    : (this.settings.adBlockAiEnabled
                      ? this.t('标准 EasyList 过滤 · CSS 隐藏 · L4 AI 净盾', 'Standard EasyList · CSS Hiding · L4 AI Shield')
                      : this.t('标准 EasyList 过滤 · CSS 隐藏 · 弹窗规则', 'Standard EasyList · CSS Hiding · Pop-up Rules')))
                    .fontSize(11.5).lineHeight(16).fontColor(this.palette.textSecondary).maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
                }.alignItems(HorizontalAlign.Start).layoutWeight(1)
                Toggle({ type: ToggleType.Switch, isOn: this.settings.adBlockEnabled }).selectedColor(this.palette.accent)
                  .onChange((v: boolean) => { if (v !== this.settings.adBlockEnabled) { this.patch((d: BrowserSettings) => { d.adBlockEnabled = v; }); } })
              }.width('100%').alignItems(VerticalAlign.Center)

              Row({ space: 8 }) {
                this.StatPill(() => `${this.summary.totalBlockedCount}`, () => this.t('本次已拦截', 'Blocked'), true)
                this.StatPill(() => `${this.summary.totalRuleCount}`, () => this.settings.adBlockEnabled ? this.t('生效规则数', 'Active Rules') : this.t('已配置规则', 'Total Rules'), false)
                this.StatPill(() => `${this.customRules.length}`, () => this.isIncognito ? this.t('无痕临时规则', 'Session Rules') : this.t('自定义规则', 'Custom Rules'), false)
              }.width('100%')
            }.width('100%').padding(14).margin({ top: 14 }).borderRadius(RADIUS_CARD)
              .backgroundColor(this.palette.cardBg).border({ width: 0.5, color: this.palette.cardBorder })
              .shadow({ radius: 14, color: this.palette.isDark ? '#30000000' : '#0E141016', offsetX: 0, offsetY: 4 })

            // 2. L4 On-Device AI Anti-Ads Shield
            if (this.settings.adBlockEnabled) {
              Column() {
                SectionHeaderRow({
                  palette: this.palette,
                  title: this.t('AI 智能去广告（L4）', 'On-Device AI Ad Shield (L4)'),
                  sub: this.t('端侧 INT8 神经网络补漏规则未覆盖的浮层、信息流与第三方广告请求', 'On-device INT8 neural model catches overlays, feed ads & trackers missed by lists')
                })
                Column({ space: 0 }) {
                  SwitchSettingRow({
                    palette: this.palette,
                    icon: $r('app.media.ic_bolt'),
                    title: this.t('启用 AI 智能去广告', 'Enable AI Ad Blocking'),
                    sub: this.summary.totalAiBlockedCount > 0
                      ? this.t(
                          `本地零上传推理 · 本次 AI 补拦 ${this.summary.totalAiBlockedCount} 次 · 支持一键撤销`,
                          `100% local inference · AI blocked ${this.summary.totalAiBlockedCount} this session · One-tap undo`
                        )
                      : this.t(
                          '本地零上传推理 · 仅补漏 L1~L3 规则未命中项 · 支持一键撤销',
                          '100% local inference · Supplements L1–L3 filter lists · One-tap undo'
                        ),
                    isOn: this.settings.adBlockAiEnabled,
                    onToggle: (v: boolean) => {
                      this.patch((d: BrowserSettings) => { d.adBlockAiEnabled = v; });
                    }
                  })
                  if (this.settings.adBlockAiEnabled) {
                    Column({ space: 8 }) {
                      Divider().strokeWidth(0.5).color(this.palette.divider)
                      Row() {
                        Text(this.t('检测灵敏度', 'Detection Sensitivity')).fontSize(12.5).fontWeight(FontWeight.Medium).fontColor(this.palette.textPrimary).layoutWeight(1)
                        Text(this.summary.aiNetReady || this.summary.aiDomReady ? this.t('端侧模型已就绪', 'Model ready') : this.t('按需懒加载', 'Loads on demand'))
                          .fontSize(11).fontColor(this.summary.aiNetReady || this.summary.aiDomReady ? this.palette.success : this.palette.textSecondary)
                      }.width('100%')
                      Row({ space: 4 }) {
                        Column() { this.AiModePill('safe') }.layoutWeight(1)
                        Column() { this.AiModePill('balanced') }.layoutWeight(1)
                        Column() { this.AiModePill('aggressive') }.layoutWeight(1)
                      }.width('100%').padding(3).borderRadius(20).backgroundColor(this.palette.pageBg)
                      Text(this.aiModeDesc(this.settings.adBlockAiMode))
                        .fontSize(11.5).lineHeight(16.5).fontColor(this.palette.textSecondary).width('100%')
                    }.width('100%').padding({ left: 14, right: 14, bottom: 13 }).transition(inlineRevealTransition())
                  }
                }.width('100%').borderRadius(RADIUS_CARD).backgroundColor(this.palette.cardBg).clip(true)
                  .border({ width: 0.5, color: this.palette.cardBorder })
                  .shadow({ radius: 14, color: this.palette.isDark ? '#30000000' : '#0E141016', offsetX: 0, offsetY: 4 })
              }.width('100%').transition(inlineRevealTransition())
            }

            // 3. Standard Popup Guard Toggle
            if (this.settings.adBlockEnabled) {
              Column() {
                SectionHeaderRow({
                  palette: this.palette,
                  title: this.t('弹窗防护', 'Pop-up Guard'),
                  sub: this.t('基于浏览器用户手势与 EasyList $popup 规则，不破坏正常登录与跳转', 'Uses user-gesture checks & EasyList $popup rules without breaking sign-ins')
                })
                Column() {
                  SwitchSettingRow({
                    palette: this.palette,
                    icon: $r('app.media.ic_lock'),
                    title: this.t('拦截广告与无手势弹窗', 'Block Ad & Unrequested Pop-ups'),
                    sub: this.t('拦截非用户触发的脚本强弹及命中 EasyList $popup 规则的广告新窗口', 'Blocks script-forced pop-ups and windows matching EasyList $popup rules'),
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
              title: this.isIncognito
                ? this.t(`无痕临时规则（${this.customRules.length}）`, `Incognito Rules (${this.customRules.length})`)
                : this.t(`自定义规则（${this.customRules.length}）`, `Custom Rules (${this.customRules.length})`),
              sub: this.isIncognito
                ? this.t('仅保存在内存中，关闭全部无痕标签页后自动清除，不会写入本地存储', 'Kept in memory only and cleared when all incognito tabs close')
                : this.t('支持标准 EasyList 网络、$popup 与 ## 元素隐藏语法，或点选「隐藏页面元素」', 'Supports EasyList network, $popup & ## cosmetic syntax, or use Hide Element')
            })
            Column({ space: 10 }) {
              Row({ space: 8 }) {
                TextInput({ text: this.ruleDraft, placeholder: this.t('如 ||ad.example.com^ 或 ##.ad', 'e.g. ||ad.example.com^ or ##.ad') })
                  .height(40).fontSize(13).placeholderFont({ size: 13 }).fontColor(this.palette.textPrimary).placeholderColor(this.palette.textSecondary)
                  .backgroundColor(this.palette.pageBg).borderRadius(RADIUS_INPUT).padding({ left: 12, right: 12 }).layoutWeight(1)
                  .onChange((v: string) => { this.ruleDraft = v; })
                  .onSubmit(() => this.submitRule())
                Button(this.t('添加', 'Add'), { type: ButtonType.Capsule, stateEffect: true })
                  .height(36).fontSize(13).fontWeight(FontWeight.Medium)
                  .fontColor(this.palette.onAccent).backgroundColor(this.palette.accent)
                  .padding({ left: 14, right: 14 }).enabled(this.ruleDraft.trim().length > 0)
                  .onClick(() => this.submitRule())
              }.width('100%')

              if (this.customRules.length === 0) {
                Text(this.isIncognito
                  ? this.t('当前无痕会话暂无临时规则。可在此添加规则或在网页菜单点选「隐藏页面元素」。', 'No temporary rules in this incognito session. Add one above or use Hide Element from the page menu.')
                  : this.t('暂无自定义规则。浏览网页时可在「更多菜单 → 隐藏页面元素」直接点选顽固浮层自动生成规则。', 'No custom rules yet. Tap Menu → Hide Element while browsing to pick stubborn overlays.'))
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
                  title: this.t(`规则订阅（${this.subscriptions.length}）`, `Filter Subscriptions (${this.subscriptions.length})`),
                  sub: this.t(`内置基础规则 ${this.summary.builtinRuleCount} 条 · 可自由添加外部 EasyList 规则源`, `${this.summary.builtinRuleCount} built-in rules · Add external EasyList sources`),
                  topPad: 0
                })
              }.layoutWeight(1)
              Button({ type: ButtonType.Capsule, stateEffect: true }) {
                Row({ space: 5 }) {
                  if (this.subscriptions.length > 0 && this.hasAnyUpdating()) {
                    LoadingProgress().width(14).height(14).color(this.palette.accent)
                  }
                  Text(this.subscriptions.length > 0
                    ? (this.hasAnyUpdating() ? this.t('更新中...', 'Updating...') : this.t('全部更新', 'Update All'))
                    : this.t('添加订阅', 'Add List'))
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
                    Text(this.t('暂未添加外部规则订阅', 'No external filter lists')).fontSize(14).fontWeight(FontWeight.Medium).fontColor(this.palette.textPrimary)
                    Text(this.t('支持粘贴任意标准 EasyList / AdGuard 纯文本规则链接，离线缓存并交由内核加速', 'Paste any EasyList / AdGuard plain-text filter URL; cached offline for native-speed matching'))
                      .fontSize(12).lineHeight(17).fontColor(this.palette.textSecondary)
                  }.alignItems(HorizontalAlign.Start).layoutWeight(1)
                }.width('100%').padding(14)
              } else {
                ForEach(this.subscriptions, (sub: AdBlockSubscription) => {
                  this.SubscriptionRow(sub.id)
                }, (sub: AdBlockSubscription) => `${sub.id}_${this.isZh ? 1 : 0}`)
                Divider().strokeWidth(0.5).color(this.palette.divider).margin({ left: 14, right: 14 })
                Row({ space: 6 }) {
                  SymbolGlyph($r('sys.symbol.plus')).fontSize(15).fontColor([this.palette.accent])
                  Text(this.t('添加新规则订阅', 'Add Filter Subscription')).fontSize(13.5).fontWeight(FontWeight.Medium).fontColor(this.palette.accent)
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
                  title: this.isIncognito
                    ? this.t(`无痕临时白名单（${this.whitelistHosts.length}）`, `Incognito Whitelist (${this.whitelistHosts.length})`)
                    : this.t(`站点白名单（${this.whitelistHosts.length}）`, `Whitelisted Sites (${this.whitelistHosts.length})`),
                  sub: this.isIncognito
                    ? this.t('仅本次无痕会话暂停防护，关闭无痕标签后自动清除', 'Protection paused for this incognito session only')
                    : this.t('以下站点将暂停网络与元素净化防护', 'Network and cosmetic filtering are paused on these sites')
                })
                Column() {
                  ForEach(this.whitelistHosts, (host: string, idx: number) => {
                    Column() {
                      if (idx > 0) { Divider().strokeWidth(0.5).color(this.palette.divider).margin({ left: 14, right: 14 }) }
                      Row({ space: 10 }) {
                        Image($r('app.media.ic_globe')).width(16).height(16).fillColor(this.palette.textSecondary)
                        Text(host).fontSize(14).fontColor(this.palette.textPrimary).layoutWeight(1)
                          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
                        Button(this.t('恢复防护', 'Resume'), { type: ButtonType.Capsule, stateEffect: true })
                          .height(28).fontSize(12).fontWeight(FontWeight.Medium)
                          .fontColor(this.palette.accent).backgroundColor(this.palette.accentSoftBg)
                          .padding({ left: 11, right: 11 })
                          .onClick(() => this.onRemoveWhitelistHost(host))
                      }.width('100%').padding({ left: 14, right: 12, top: 10, bottom: 10 }).alignItems(VerticalAlign.Center)
                    }
                  }, (host: string) => `${host}_${this.isZh ? 1 : 0}`)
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
          title: this.t('广告拦截与规则管理', 'Ad Blocker & Rules'),
          badgeText: this.isIncognito
            ? this.t('无痕会话隔离', 'Incognito')
            : (this.settings.adBlockEnabled
              ? (this.summary.nativeEngineActive ? this.t('原生内核加速', 'Native Engine') : this.t('高速本地引擎', 'Local Engine'))
              : this.t('已暂停', 'Paused')),
          maxWidth: this.layout.settingsMaxWidth,
          translucent: true,
          scrolled: this.isScrolled,
          onClose: () => this.onDismiss()
        })
      }.width('100%').height('100%').expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])

      if (this.showAddSubDialog) {
        TwoFieldDialog({
          palette: this.palette,
          title: this.t('添加规则订阅', 'Add Filter Subscription'),
          firstPlaceholder: this.t('订阅名称（可选，留空自动识别）', 'List name (optional)'),
          secondPlaceholder: this.t('规则文件 URL（https://...）', 'Filter list URL (https://...)'),
          confirmLabel: this.t('添加并拉取', 'Add & Fetch'),
          httpWarningHint: this.t('提示：建议优先使用 HTTPS 链接，防止规则在传输途中被篡改', 'Tip: Prefer HTTPS URLs to prevent tampering in transit'),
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
          title: this.t('移除规则订阅？', 'Remove subscription?'),
          message: this.t(
            `将移除订阅「${this.pendingDeleteSubName}」并清理本地缓存规则文件。`,
            `Removes "${this.pendingDeleteSubName}" and clears its cached rules.`
          ),
          confirmLabel: this.t('确认移除', 'Remove'),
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
