import { deviceInfo } from '@kit.BasicServicesKit';
import { ThemeMode, ToolbarPosition } from '../model/BrowserTypes';
import { createDefaultLayoutMetrics, createDefaultWindowSafeInsets, LayoutMetrics, WindowSafeInsets } from '../model/LayoutMetrics';
import {
  BrowserPalette, fastMotion, inlineRevealTransition, MOTION_MICRO, RADIUS_POPOVER, resolvePalette
} from '../theme/BrowserTheme';
import { applyNativeDialogMaterial } from '../theme/GlassMaterial';
import { UrlHelper } from '../engine/UrlHelper';
import { UserAgentManager } from '../engine/UserAgentManager';
import {
  SitePermissionDecision, SitePermissionEntry, SitePermissionManager, SitePermissionType
} from '../engine/SitePermissionManager';
import { CircleIconBtn, SiteFavicon } from './OverlayPrimitives';

interface SiteInfoDialogState {
  palette: BrowserPalette;
  currentUrl: string;
  pageTitle: string;
  blockedCount: number;
  adBlockEnabled: boolean;
  isSiteWhitelisted: boolean;
  isSiteLocked: boolean;
  lockedSiteName: string;
  isReaderModeActive: boolean;
  isDesktopMode: boolean;
  isMuted: boolean;
  isIncognito: boolean;
  textZoom: number;
  blockedPopupCount: number;
  sitePopupDecision: SitePermissionDecision | null;
  sitePermissions: SitePermissionEntry[];
  siteOverrideCount: number;
  layout: LayoutMetrics;
  reducedMotion: boolean;
  maxHeightVp: number;
}

interface SiteInfoDialogActions {
  onToggleSiteWhitelist: () => void;
  onToggleSiteLock: () => void;
  onStartElementPicker: () => void;
  onOpenAdBlockRules: () => void;
  onOpenBlockedPopups: () => void;
  onOpenSitePermissions: () => void;
  onCycleSitePermission: (type: SitePermissionType) => void;
  onResetSitePermissions: () => void;
  onToggleReaderMode: () => void;
  onToggleDesktopMode: () => void;
  onToggleMute: () => void;
  onChangeTextZoom: (nextZoom: number) => void;
  onClearSiteData: () => void;
  onCopyUrl: () => void;
}

function createDefaultSiteInfoState(): SiteInfoDialogState {
  return {
    palette: resolvePalette(ThemeMode.LIGHT, false, false),
    currentUrl: '',
    pageTitle: '',
    blockedCount: 0,
    adBlockEnabled: true,
    isSiteWhitelisted: false,
    isSiteLocked: false,
    lockedSiteName: '',
    isReaderModeActive: false,
    isDesktopMode: false,
    isMuted: false,
    isIncognito: false,
    textZoom: 100,
    blockedPopupCount: 0,
    sitePopupDecision: null,
    sitePermissions: [],
    siteOverrideCount: 0,
    layout: createDefaultLayoutMetrics(),
    reducedMotion: false,
    maxHeightVp: 0
  };
}

function createNoopSiteInfoActions(): SiteInfoDialogActions {
  return {
    onToggleSiteWhitelist: () => {},
    onToggleSiteLock: () => {},
    onStartElementPicker: () => {},
    onOpenAdBlockRules: () => {},
    onOpenBlockedPopups: () => {},
    onOpenSitePermissions: () => {},
    onCycleSitePermission: (_type: SitePermissionType) => {},
    onResetSitePermissions: () => {},
    onToggleReaderMode: () => {},
    onToggleDesktopMode: () => {},
    onToggleMute: () => {},
    onChangeTextZoom: (_nextZoom: number) => {},
    onClearSiteData: () => {},
    onCopyUrl: () => {}
  };
}

@Component
struct SiteTogglePillRow {
  @Prop palette: BrowserPalette;
  @Prop icon?: Resource = undefined;
  @Prop symbol?: Resource = undefined;
  @Prop title: string = '';
  @Prop sub: string = '';
  @Prop pill: string = '';
  @Prop active: boolean = false;
  @Prop reducedMotion: boolean = false;
  onTap: () => void = () => {};

  build() {
    Row({ space: 12 }) {
      Stack({ alignContent: Alignment.Center }) {
        if (this.symbol !== undefined) {
          SymbolGlyph(this.symbol).fontSize(18).fontColor([this.active ? this.palette.accent : this.palette.iconPrimary])
        } else if (this.icon !== undefined) {
          Image(this.icon).width(18).height(18).fillColor(this.active ? this.palette.accent : this.palette.iconPrimary)
        }
      }.width(36).height(36).borderRadius(18)
        .backgroundColor(this.active ? this.palette.accentSoftBg : this.palette.chipBg)
        .animation(fastMotion(MOTION_MICRO, this.reducedMotion))

      Column({ space: 2 }) {
        Text(this.title).fontSize(14).fontWeight(FontWeight.Medium).fontColor(this.palette.textPrimary)
        Text(this.sub).fontSize(12).lineHeight(16).fontColor(this.palette.textSecondary).maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
      }.alignItems(HorizontalAlign.Start).layoutWeight(1)

      Text(this.pill).fontSize(12).fontWeight(FontWeight.Medium)
        .fontColor(this.active ? this.palette.accent : this.palette.textPrimary)
        .padding({ left: 12, right: 12, top: 6, bottom: 6 }).borderRadius(14)
        .backgroundColor(this.active ? this.palette.accentSoftBg : this.palette.chipBg)
        .animation(fastMotion(MOTION_MICRO, this.reducedMotion))
    }
    .width('100%').padding({ left: 16, right: 14, top: 12, bottom: 12 }).alignItems(VerticalAlign.Center)
    .onClick(() => this.onTap())
  }
}

@CustomDialog
struct SiteInfoDialogHost {
  controller?: CustomDialogController;
  @State state: SiteInfoDialogState = createDefaultSiteInfoState();
  @State @Watch('emitConfirming') confirmingClear: boolean = false;
  actions: SiteInfoDialogActions = createNoopSiteInfoActions();
  registerSync: (
    pushState: ((next: SiteInfoDialogState) => void) | null,
    pushConfirming: ((v: boolean) => void) | null
  ) => void = () => {};
  onConfirmingChange: (v: boolean) => void = () => {};
  onDialogClosed: () => void = () => {};

  private closing: boolean = false;

  aboutToAppear(): void {
    this.registerSync(
      (next: SiteInfoDialogState) => { this.state = next; },
      (v: boolean) => { this.confirmingClear = v; }
    );
  }

  aboutToDisappear(): void {
    this.registerSync(null, null);
    this.onDialogClosed();
  }

  private emitConfirming(): void {
    this.onConfirmingChange(this.confirmingClear);
  }

  private closeDialog(): void {
    if (this.closing) { return; }
    this.closing = true;
    this.confirmingClear = false;
    this.controller?.close();
    this.onDialogClosed();
  }

  private closeAndRun(action: () => void): void {
    if (this.closing) { return; }
    this.closing = true;
    this.confirmingClear = false;
    this.controller?.close();
    this.onDialogClosed();
    action();
  }

  private isSecure(): boolean { return UrlHelper.isSecureUrl(this.state.currentUrl); }

  private getHost(): string {
    const h = UrlHelper.formatDisplayHost(this.state.currentUrl);
    return h.length > 0 ? h : (this.state.pageTitle.trim().length > 0 ? this.state.pageTitle.trim() : '当前页面');
  }

  private getShieldSub(): string {
    if (!this.state.adBlockEnabled) { return '全局广告拦截已关闭 · 点右侧规则管理可开启'; }
    if (this.state.isSiteWhitelisted) { return '已将此站点加入白名单 · 暂停防护'; }
    return this.state.blockedCount > 0 ? `本页已过滤 ${this.state.blockedCount} 次广告与干扰` : '网页净化防护运行中 · 本地过滤广告与追踪';
  }

  @Builder
  private RowDivider() {
    Divider().strokeWidth(0.5).color(this.state.palette.divider).margin({ left: 64, right: 16 })
  }

  build() {
    Column() {
      Scroll() {
        Column() {
          Row({ space: 12 }) {
            Stack({ alignContent: Alignment.BottomEnd }) {
              SiteFavicon({
                palette: this.state.palette, url: this.state.currentUrl, title: this.state.pageTitle,
                isIncognito: this.state.isIncognito, boxSize: 40, iconSize: 24, radius: 12
              })
              Stack({ alignContent: Alignment.Center }) {
                SymbolGlyph(this.isSecure() ? $r('sys.symbol.lock_fill') : $r('sys.symbol.compass'))
                  .fontSize(10).fontColor([this.isSecure() ? this.state.palette.success : this.state.palette.danger])
              }.width(16).height(16).borderRadius(8)
                .backgroundColor(this.state.palette.surfaceElevated)
                .border({ width: 0.8, color: this.isSecure() ? this.state.palette.success : this.state.palette.danger })
            }

            Column({ space: 3 }) {
              Row({ space: 6 }) {
                Text(this.isSecure() ? '连接安全' : '连接未加密')
                  .fontSize(15).fontWeight(FontWeight.Medium).fontColor(this.isSecure() ? this.state.palette.success : this.state.palette.danger)
                Text(this.isSecure() ? 'HTTPS' : 'HTTP')
                  .fontSize(10).fontWeight(FontWeight.Bold).fontColor(this.isSecure() ? this.state.palette.success : this.state.palette.danger)
                  .padding({ left: 6, right: 6, top: 2, bottom: 2 }).borderRadius(8)
                  .backgroundColor(this.isSecure() ? this.state.palette.successSoftBg : this.state.palette.dangerSoftBg)
              }.alignItems(VerticalAlign.Center)
              Text(this.getHost()).fontSize(14).fontWeight(FontWeight.Medium).fontColor(this.state.palette.textPrimary)
                .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
            }.alignItems(HorizontalAlign.Start).layoutWeight(1)

            CircleIconBtn({
              symbol: $r('sys.symbol.xmark'), iconColor: this.state.palette.iconPrimary,
              btnBg: this.state.palette.chipBg, btnSize: 36, iconSize: 16, onTap: () => this.closeDialog()
            })
          }.width('100%').padding({ left: 16, right: 12, top: 14, bottom: 10 }).alignItems(VerticalAlign.Center)

          if (this.state.currentUrl.length > 0) {
            Row({ space: 8 }) {
              Text(this.state.currentUrl).fontSize(11).lineHeight(16).fontColor(this.state.palette.textSecondary)
                .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
              Row({ space: 4 }) {
                SymbolGlyph($r('sys.symbol.rectangle_on_rectangle')).fontSize(13).fontColor([this.state.palette.accent])
                Text('复制').fontSize(11).fontWeight(FontWeight.Medium).fontColor(this.state.palette.accent)
              }.padding({ left: 9, right: 9, top: 5, bottom: 5 }).borderRadius(12).backgroundColor(this.state.palette.accentSoftBg)
                .onClick(() => { if (!this.closing) { this.actions.onCopyUrl(); } })
            }.width('100%').padding({ left: 16, right: 14, top: 0, bottom: 12 }).alignItems(VerticalAlign.Center)
          }

          Divider().strokeWidth(0.5).color(this.state.palette.divider)

          Row({ space: 12 }) {
            Stack({ alignContent: Alignment.Center }) {
              SymbolGlyph($r('sys.symbol.checkmark_shield_fill')).fontSize(18)
                .fontColor([(!this.state.adBlockEnabled || this.state.isSiteWhitelisted) ? this.state.palette.textSecondary : this.state.palette.accent])
            }.width(36).height(36).borderRadius(18)
              .backgroundColor((!this.state.adBlockEnabled || this.state.isSiteWhitelisted) ? this.state.palette.chipBg : this.state.palette.accentSoftBg)
              .animation(fastMotion(MOTION_MICRO, this.state.reducedMotion))

            Column({ space: 2 }) {
              Row({ space: 6 }) {
                Text('网页净化与广告拦截').fontSize(14).fontWeight(FontWeight.Medium).fontColor(this.state.palette.textPrimary)
                if (this.state.adBlockEnabled && !this.state.isSiteWhitelisted && this.state.blockedCount > 0) {
                  Text(`${this.state.blockedCount}`).fontSize(11).fontWeight(FontWeight.Bold).fontColor(this.state.palette.accent)
                    .padding({ left: 6, right: 6, top: 1, bottom: 1 }).borderRadius(9).backgroundColor(this.state.palette.accentSoftBg)
                }
              }.alignItems(VerticalAlign.Center)
              Text(this.getShieldSub()).fontSize(12).fontColor(this.state.palette.textSecondary).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
            }.alignItems(HorizontalAlign.Start).layoutWeight(1)

            if (this.state.adBlockEnabled) {
              Toggle({ type: ToggleType.Switch, isOn: !this.state.isSiteWhitelisted }).selectedColor(this.state.palette.accent)
                .onChange((enabled: boolean) => {
                  if (!this.closing && !enabled !== this.state.isSiteWhitelisted) {
                    this.actions.onToggleSiteWhitelist();
                  }
                })
            } else {
              Text('规则管理').fontSize(12).fontWeight(FontWeight.Medium).fontColor(this.state.palette.accent)
                .padding({ left: 12, right: 12, top: 6, bottom: 6 }).borderRadius(14).backgroundColor(this.state.palette.accentSoftBg)
                .onClick(() => this.closeAndRun(() => this.actions.onOpenAdBlockRules()))
            }
          }.width('100%').padding({ left: 16, right: 14, top: 12, bottom: 12 }).alignItems(VerticalAlign.Center)

          if (this.state.adBlockEnabled && !this.state.isSiteWhitelisted) {
            Row({ space: 8 }) {
              Button('隐藏页面元素', { type: ButtonType.Capsule, stateEffect: true })
                .height(30).fontSize(12).fontWeight(FontWeight.Medium).fontColor(this.state.palette.accent)
                .backgroundColor(this.state.palette.accentSoftBg).padding({ left: 12, right: 12 })
                .onClick(() => this.closeAndRun(() => this.actions.onStartElementPicker()))
              Button('规则管理', { type: ButtonType.Capsule, stateEffect: true })
                .height(30).fontSize(12).fontWeight(FontWeight.Medium).fontColor(this.state.palette.textPrimary)
                .backgroundColor(this.state.palette.chipBg).padding({ left: 12, right: 12 })
                .onClick(() => this.closeAndRun(() => this.actions.onOpenAdBlockRules()))
            }.width('100%').padding({ left: 64, right: 14, top: 0, bottom: 12 })
          }

          if (this.state.adBlockEnabled) {
            this.RowDivider()
            SiteTogglePillRow({
              palette: this.state.palette,
              symbol: this.state.isSiteLocked ? $r('sys.symbol.lock_fill') : $r('sys.symbol.lock_open_fill'),
              title: '锁定当前站点（禁止跳出）',
              sub: this.state.isSiteLocked
                ? `已锁定在 ${this.state.lockedSiteName || this.getHost()}，拦截一切跨站跳转与弹窗`
                : '站内选集/翻页完全正常，彻底阻止广告带离当前网站',
              pill: this.state.isSiteLocked ? '已锁定' : '开启',
              active: this.state.isSiteLocked,
              reducedMotion: this.state.reducedMotion,
              onTap: () => { if (!this.closing) { this.actions.onToggleSiteLock(); } }
            })
          }

          if (this.state.blockedPopupCount > 0 || this.state.sitePopupDecision !== null) {
            this.RowDivider()
            SiteTogglePillRow({
              palette: this.state.palette,
              symbol: $r('sys.symbol.checkmark_shield_fill'),
              title: this.state.blockedPopupCount > 0 ? `已拦截弹出式窗口 (${this.state.blockedPopupCount})` : '弹出式窗口和重定向',
              sub: this.state.blockedPopupCount > 0
                ? '点击查看被拦截的新窗口链接，支持单次打开或本站放行'
                : (this.state.sitePopupDecision === 'allow' ? '已为此站点放行常规弹出式窗口' : '已严格禁止此站点的全部弹出式窗口'),
              pill: this.state.blockedPopupCount > 0 ? '查看' : (this.state.sitePopupDecision === 'allow' ? '已允许' : '已禁止'),
              active: this.state.blockedPopupCount > 0 || this.state.sitePopupDecision === 'allow',
              reducedMotion: this.state.reducedMotion,
              onTap: () => this.closeAndRun(() => this.actions.onOpenBlockedPopups())
            })
          }

          if (SitePermissionManager.normalizeOrigin(this.state.currentUrl).length > 0) {
            this.RowDivider()
            Column({ space: 0 }) {
              Row({ space: 12 }) {
                Stack({ alignContent: Alignment.Center }) {
                  SymbolGlyph($r('sys.symbol.gearshape')).fontSize(18)
                    .fontColor([this.state.siteOverrideCount > 0 ? this.state.palette.accent : this.state.palette.iconPrimary])
                }.width(36).height(36).borderRadius(18)
                  .backgroundColor(this.state.siteOverrideCount > 0 ? this.state.palette.accentSoftBg : this.state.palette.chipBg)
                Column({ space: 2 }) {
                  Text('网站权限').fontSize(14).fontWeight(FontWeight.Medium).fontColor(this.state.palette.textPrimary)
                  Text(this.state.siteOverrideCount > 0
                    ? `已自定义 ${this.state.siteOverrideCount} 项权限 · 点击下方标签快捷切换`
                    : '管理此站的位置、摄像头、麦克风、传感器与自动播放')
                    .fontSize(12).lineHeight(16).fontColor(this.state.palette.textSecondary).maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
                }.alignItems(HorizontalAlign.Start).layoutWeight(1)
                Text('全部').fontSize(12).fontWeight(FontWeight.Medium).fontColor(this.state.palette.accent)
                  .padding({ left: 10, right: 10, top: 5, bottom: 5 }).borderRadius(12).backgroundColor(this.state.palette.accentSoftBg)
                  .onClick(() => this.closeAndRun(() => this.actions.onOpenSitePermissions()))
              }
              .width('100%').padding({ left: 16, right: 14, top: 12, bottom: this.state.sitePermissions.length > 0 ? 8 : 12 })
              .alignItems(VerticalAlign.Center)
              .onClick(() => this.closeAndRun(() => this.actions.onOpenSitePermissions()))

              if (this.state.sitePermissions.length > 0) {
                Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.Start }) {
                  ForEach(this.state.sitePermissions, (entry: SitePermissionEntry) => {
                    Row({ space: 4 }) {
                      Text(SitePermissionManager.getMeta(entry.type).label)
                        .fontSize(11.5).fontWeight(FontWeight.Medium).fontColor(this.state.palette.textPrimary)
                      Text(SitePermissionManager.siteDecisionBadge(entry.type, entry.decision))
                        .fontSize(11).fontWeight(FontWeight.Bold)
                        .fontColor(entry.decision === 'allow' ? this.state.palette.success : (entry.decision === 'block' ? this.state.palette.danger : this.state.palette.accent))
                    }
                    .padding({ left: 10, right: 10, top: 5, bottom: 5 }).margin({ right: 6, bottom: 6 }).borderRadius(12)
                    .backgroundColor(entry.decision === 'allow' ? this.state.palette.successSoftBg : (entry.decision === 'block' ? this.state.palette.dangerSoftBg : this.state.palette.chipBg))
                    .onClick(() => { if (!this.closing) { this.actions.onCycleSitePermission(entry.type); } })
                  }, (entry: SitePermissionEntry) => `${entry.type}_${entry.decision}_${entry.updatedAt}`)
                  if (this.state.siteOverrideCount > 0) {
                    Text('重置权限')
                      .fontSize(11.5).fontWeight(FontWeight.Medium).fontColor(this.state.palette.danger)
                      .padding({ left: 10, right: 10, top: 5, bottom: 5 }).margin({ right: 6, bottom: 6 }).borderRadius(12)
                      .backgroundColor(this.state.palette.dangerSoftBg)
                      .onClick(() => { if (!this.closing) { this.actions.onResetSitePermissions(); } })
                  }
                }.width('100%').padding({ left: 64, right: 14, bottom: 8 })
              }
            }.width('100%')
          }

          this.RowDivider()
          SiteTogglePillRow({
            palette: this.state.palette, symbol: $r('sys.symbol.book'), title: '阅读模式',
            sub: this.state.isReaderModeActive ? '已开启纯净阅读排版，点击可退出' : '一键净化正文，屏蔽多余排版干扰',
            pill: this.state.isReaderModeActive ? '已开启' : '开启', active: this.state.isReaderModeActive,
            reducedMotion: this.state.reducedMotion,
            onTap: () => this.closeAndRun(() => this.actions.onToggleReaderMode())
          })
          this.RowDivider()
          SiteTogglePillRow({
            palette: this.state.palette, icon: $r('app.media.ic_desktop'), title: '浏览器 User-Agent',
            sub: `当前：${UserAgentManager.getActiveDisplayName(this.state.isDesktopMode)}`,
            pill: this.state.isDesktopMode ? '切回移动版' : '切至桌面版', active: this.state.isDesktopMode,
            reducedMotion: this.state.reducedMotion,
            onTap: () => this.closeAndRun(() => this.actions.onToggleDesktopMode())
          })
          this.RowDivider()
          SiteTogglePillRow({
            palette: this.state.palette, symbol: $r('sys.symbol.speaker_slash'), title: '标签页静音',
            sub: this.state.isMuted ? '已静音此标签页的所有音频与视频声音' : '点击可屏蔽此页面自动播放的声音',
            pill: this.state.isMuted ? '已静音' : '静音', active: this.state.isMuted,
            reducedMotion: this.state.reducedMotion,
            onTap: () => { if (!this.closing) { this.actions.onToggleMute(); } }
          })
          this.RowDivider()

          Row({ space: 12 }) {
            Stack({ alignContent: Alignment.Center }) {
              Text('Aa').fontSize(13).fontWeight(FontWeight.Bold)
                .fontColor(this.state.textZoom !== 100 ? this.state.palette.accent : this.state.palette.iconPrimary)
            }.width(36).height(36).borderRadius(18)
              .backgroundColor(this.state.textZoom !== 100 ? this.state.palette.accentSoftBg : this.state.palette.chipBg)
              .animation(fastMotion(MOTION_MICRO, this.state.reducedMotion))

            Column({ space: 2 }) {
              Text('网页文字缩放').fontSize(14).fontWeight(FontWeight.Medium).fontColor(this.state.palette.textPrimary)
              Text(this.state.textZoom !== 100 ? '点击百分比可一键还原 100%' : '支持 75%–150% 精细缩放')
                .fontSize(12).fontColor(this.state.palette.textSecondary).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
            }.alignItems(HorizontalAlign.Start).layoutWeight(1)

            Row({ space: 4 }) {
              Button({ type: ButtonType.Circle, stateEffect: true }) {
                Text('−').fontSize(17).fontWeight(FontWeight.Medium).fontColor(this.state.palette.textPrimary)
              }.width(34).height(34).padding(0).backgroundColor(this.state.palette.chipBg).enabled(this.state.textZoom > 75)
                .onClick(() => { if (!this.closing) { this.actions.onChangeTextZoom(Math.max(75, this.state.textZoom - 5)); } })
              Text(`${this.state.textZoom}%`).fontSize(12).fontWeight(FontWeight.Medium)
                .fontColor(this.state.textZoom !== 100 ? this.state.palette.accent : this.state.palette.textPrimary)
                .width(46).height(30).textAlign(TextAlign.Center).borderRadius(15)
                .backgroundColor(this.state.textZoom !== 100 ? this.state.palette.accentSoftBg : Color.Transparent)
                .animation(fastMotion(MOTION_MICRO, this.state.reducedMotion))
                .onClick(() => { if (!this.closing && this.state.textZoom !== 100) { this.actions.onChangeTextZoom(100); } })
              Button({ type: ButtonType.Circle, stateEffect: true }) {
                Text('+').fontSize(17).fontWeight(FontWeight.Medium).fontColor(this.state.palette.textPrimary)
              }.width(34).height(34).padding(0).backgroundColor(this.state.palette.chipBg).enabled(this.state.textZoom < 150)
                .onClick(() => { if (!this.closing) { this.actions.onChangeTextZoom(Math.min(150, this.state.textZoom + 5)); } })
            }.alignItems(VerticalAlign.Center)
          }.width('100%').padding({ left: 16, right: 14, top: 11, bottom: 11 }).alignItems(VerticalAlign.Center)

          Divider().strokeWidth(0.5).color(this.state.palette.divider)

          if (this.confirmingClear) {
            Column({ space: 8 }) {
              Text('清除此站点缓存？').fontSize(14).fontWeight(FontWeight.Bold).fontColor(this.state.palette.textPrimary).width('100%')
              Text('将清理当前网页的本地缓存资源以修复加载异常。').fontSize(12).lineHeight(18).fontColor(this.state.palette.textSecondary).width('100%')
              Row({ space: 8 }) {
                Blank()
                Button('取消').height(34).fontSize(13).fontWeight(FontWeight.Medium).fontColor(this.state.palette.textPrimary)
                  .backgroundColor(this.state.palette.chipBg).borderRadius(17).padding({ left: 16, right: 16 })
                  .onClick(() => { this.confirmingClear = false; })
                Button('确认清除').height(34).fontSize(13).fontWeight(FontWeight.Medium).fontColor(this.state.palette.onDanger)
                  .backgroundColor(this.state.palette.danger).borderRadius(17).padding({ left: 16, right: 16 })
                  .onClick(() => {
                    if (!this.closing) {
                      this.confirmingClear = false;
                      this.actions.onClearSiteData();
                    }
                  })
              }.width('100%').margin({ top: 2 })
            }.width('100%').padding({ left: 16, right: 14, top: 12, bottom: 14 }).backgroundColor(this.state.palette.cardBg)
              .transition(inlineRevealTransition(this.state.reducedMotion))
          } else {
            Row({ space: 12 }) {
              Stack({ alignContent: Alignment.Center }) {
                SymbolGlyph($r('sys.symbol.trash')).fontSize(18).fontColor([this.state.palette.danger])
              }.width(36).height(36).borderRadius(18).backgroundColor(this.state.palette.dangerSoftBg)
              Column({ space: 2 }) {
                Text('清除此站点缓存').fontSize(14).fontWeight(FontWeight.Medium).fontColor(this.state.palette.danger)
                Text('清理当前网页的本地缓存资源以修复加载异常')
                  .fontSize(12).fontColor(this.state.palette.textSecondary).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
              }.alignItems(HorizontalAlign.Start).layoutWeight(1)
            }.width('100%').padding({ left: 16, right: 14, top: 12, bottom: 14 }).alignItems(VerticalAlign.Center)
              .onClick(() => { if (!this.closing) { this.confirmingClear = true; } })
          }
        }.width('100%')
      }
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
      .width('100%')
      .constraintSize({ maxHeight: this.state.maxHeightVp > 0 ? this.state.maxHeightVp : '72%' })
      .borderRadius(RADIUS_POPOVER)
      .clip(true)
    }
    .width('100%')
    .borderRadius(RADIUS_POPOVER)
    .clip(true)
  }
}

@Component
export struct SiteInfoSheet {
  @StorageProp('windowWidthVp') @Watch('onGeometryChange') windowWidthVp: number = 0;
  @StorageProp('windowHeightVp') @Watch('syncDialogState') windowHeightVp: number = 0;
  @StorageProp('windowSafeInsets') @Watch('syncDialogState') windowSafeInsets: WindowSafeInsets = createDefaultWindowSafeInsets();
  @StorageProp('reducedMotion') @Watch('syncDialogState') reducedMotion: boolean = false;
  @Prop @Watch('syncDialogState') palette: BrowserPalette;
  @Prop @Watch('onGeometryChange') toolbarPosition: ToolbarPosition = ToolbarPosition.BOTTOM;
  @Prop @Watch('syncDialogState') topMargin: number = 0;
  @Prop @Watch('syncDialogState') bottomMargin: number = 66;
  @Prop safeLeft: number = 0;
  @Prop safeRight: number = 0;
  @Prop @Watch('syncDialogState') currentUrl: string = '';
  @Prop @Watch('syncDialogState') pageTitle: string = '';
  @Prop @Watch('syncDialogState') blockedCount: number = 0;
  @Prop @Watch('syncDialogState') adBlockEnabled: boolean = true;
  @Prop @Watch('syncDialogState') isSiteWhitelisted: boolean = false;
  @Prop @Watch('syncDialogState') isSiteLocked: boolean = false;
  @Prop @Watch('syncDialogState') lockedSiteName: string = '';
  @Prop @Watch('syncDialogState') isReaderModeActive: boolean = false;
  @Prop @Watch('syncDialogState') isDesktopMode: boolean = false;
  @Prop @Watch('syncDialogState') isMuted: boolean = false;
  @Prop @Watch('syncDialogState') isIncognito: boolean = false;
  @Prop @Watch('syncDialogState') textZoom: number = 100;
  @Prop @Watch('syncDialogState') blockedPopupCount: number = 0;
  @Prop @Watch('syncDialogState') sitePopupDecision: SitePermissionDecision | null = null;
  @Prop @Watch('syncDialogState') sitePermissions: SitePermissionEntry[] = [];
  @Prop @Watch('syncDialogState') siteOverrideCount: number = 0;
  @Prop sideAnchor: 'center' | 'left' | 'right' = 'center';
  @Prop @Watch('syncDialogState') layout: LayoutMetrics = createDefaultLayoutMetrics();

  private confirmingClear: boolean = false;
  private dialogState: SiteInfoDialogState = createDefaultSiteInfoState();

  onDismiss: () => void = () => {};
  onRegisterBack: (handler: (() => boolean) | undefined) => void = () => {};
  onToggleSiteWhitelist: () => void = () => {};
  onToggleSiteLock: () => void = () => {};
  onStartElementPicker: () => void = () => {};
  onOpenAdBlockRules: () => void = () => {};
  onOpenBlockedPopups: () => void = () => {};
  onOpenSitePermissions: () => void = () => {};
  onCycleSitePermission: (type: SitePermissionType) => void = () => {};
  onResetSitePermissions: () => void = () => {};
  onToggleReaderMode: () => void = () => {};
  onToggleDesktopMode: () => void = () => {};
  onToggleMute: () => void = () => {};
  onChangeTextZoom: (nextZoom: number) => void = () => {};
  onClearSiteData: () => void = () => {};
  onCopyUrl: () => void = () => {};

  private pushHostState: ((next: SiteInfoDialogState) => void) | null = null;
  private pushHostConfirming: ((v: boolean) => void) | null = null;
  private dialogController: CustomDialogController | null = null;
  private dismissed: boolean = false;
  private openToken: number = 0;
  private openedThemeKey: string = '';

  private setConfirmingClear(v: boolean): void {
    this.confirmingClear = v;
    if (this.pushHostConfirming !== null) {
      this.pushHostConfirming(v);
    }
  }

  private resolveMaxHeightVp(): number {
    if (this.windowHeightVp <= 0) { return 0; }
    return Math.max(180, Math.round(
      this.windowHeightVp - this.windowSafeInsets.safeTop - this.windowSafeInsets.safeBottom - this.topMargin - this.bottomMargin - 16
    ));
  }

  private onGeometryChange(): void {
    if (this.dismissed || this.dialogController === null) { return; }
    const token = this.openToken;
    const ctrl = this.dialogController;
    this.dialogController = null;
    try { ctrl.close(); } catch (_e) {}
    this.notifyDismissOnce(token);
  }

  aboutToAppear(): void {
    this.dismissed = false;
    this.confirmingClear = false;
    this.syncDialogState();
    this.onRegisterBack((): boolean => {
      if (this.confirmingClear) { this.setConfirmingClear(false); return true; }
      return false;
    });
    this.openDialog();
  }

  aboutToDisappear(): void {
    this.dismissed = true;
    this.openToken++;
    this.pushHostState = null;
    this.pushHostConfirming = null;
    this.onRegisterBack(undefined);
    const ctrl = this.dialogController;
    this.dialogController = null;
    if (ctrl !== null) {
      try { ctrl.close(); } catch (_e) {}
    }
  }

  private syncDialogState(): void {
    if (!this.palette) { return; }
    const next: SiteInfoDialogState = {
      palette: this.palette,
      currentUrl: this.currentUrl,
      pageTitle: this.pageTitle,
      blockedCount: this.blockedCount,
      adBlockEnabled: this.adBlockEnabled,
      isSiteWhitelisted: this.isSiteWhitelisted,
      isSiteLocked: this.isSiteLocked,
      lockedSiteName: this.lockedSiteName,
      isReaderModeActive: this.isReaderModeActive,
      isDesktopMode: this.isDesktopMode,
      isMuted: this.isMuted,
      isIncognito: this.isIncognito,
      textZoom: this.textZoom,
      blockedPopupCount: this.blockedPopupCount,
      sitePopupDecision: this.sitePopupDecision,
      sitePermissions: this.sitePermissions,
      siteOverrideCount: this.siteOverrideCount,
      layout: this.layout,
      reducedMotion: this.reducedMotion,
      maxHeightVp: this.resolveMaxHeightVp()
    };
    this.dialogState = next;
    const nextThemeKey = `${this.palette.isDark ? 1 : 0}_${this.palette.isIncognito ? 1 : 0}`;
    if (!this.dismissed && this.dialogController !== null && this.openedThemeKey.length > 0 && nextThemeKey !== this.openedThemeKey) {
      this.openToken++;
      const prev = this.dialogController;
      this.dialogController = null;
      this.pushHostState = null;
      this.pushHostConfirming = null;
      try { prev.close(); } catch (_e) {}
      this.openDialog();
      return;
    }
    if (this.pushHostState !== null) {
      this.pushHostState(next);
    }
  }

  private notifyDismissOnce(token: number): void {
    if (this.dismissed || token !== this.openToken) { return; }
    this.dismissed = true;
    this.confirmingClear = false;
    this.dialogController = null;
    this.onDismiss();
  }

  private resolveDialogWidth(): number {
    return this.windowWidthVp > 0
      ? Math.min(Math.round(this.windowWidthVp * 0.92), this.layout.sheetMaxWidth)
      : this.layout.sheetMaxWidth;
  }

  private resolveDialogAlignment(): DialogAlignment {
    if (this.toolbarPosition === ToolbarPosition.TOP) {
      if (this.sideAnchor === 'left') { return DialogAlignment.TopStart; }
      if (this.sideAnchor === 'right') { return DialogAlignment.TopEnd; }
      return DialogAlignment.Top;
    }
    if (this.sideAnchor === 'left') { return DialogAlignment.BottomStart; }
    if (this.sideAnchor === 'right') { return DialogAlignment.BottomEnd; }
    return DialogAlignment.Bottom;
  }

  private resolveDialogOffset(dialogWidth: number): Offset {
    let dx = 0;
    if (this.sideAnchor === 'left') {
      const baseLeft = Math.max(10, this.safeLeft);
      if (this.toolbarPosition === ToolbarPosition.SIDE_FLOATING) {
        const desired = baseLeft + 64;
        const maxLeft = this.windowWidthVp > 0
          ? Math.max(baseLeft, Math.round(this.windowWidthVp - dialogWidth - Math.max(10, this.safeRight)))
          : desired;
        dx = Math.min(desired, maxLeft);
      } else {
        dx = baseLeft;
      }
    } else if (this.sideAnchor === 'right') {
      const baseRight = Math.max(10, this.safeRight);
      if (this.toolbarPosition === ToolbarPosition.SIDE_FLOATING) {
        const desired = baseRight + 64;
        const maxRight = this.windowWidthVp > 0
          ? Math.max(baseRight, Math.round(this.windowWidthVp - dialogWidth - Math.max(10, this.safeLeft)))
          : desired;
        dx = -Math.min(desired, maxRight);
      } else {
        dx = -baseRight;
      }
    } else {
      dx = Math.round((this.safeLeft - this.safeRight) / 2);
    }
    const dy = this.toolbarPosition === ToolbarPosition.TOP ? this.topMargin : -this.bottomMargin;
    return { dx, dy };
  }

  private buildActions(): SiteInfoDialogActions {
    return {
      onToggleSiteWhitelist: () => this.onToggleSiteWhitelist(),
      onToggleSiteLock: () => this.onToggleSiteLock(),
      onStartElementPicker: () => this.onStartElementPicker(),
      onOpenAdBlockRules: () => this.onOpenAdBlockRules(),
      onOpenBlockedPopups: () => this.onOpenBlockedPopups(),
      onOpenSitePermissions: () => this.onOpenSitePermissions(),
      onCycleSitePermission: (type: SitePermissionType) => this.onCycleSitePermission(type),
      onResetSitePermissions: () => this.onResetSitePermissions(),
      onToggleReaderMode: () => this.onToggleReaderMode(),
      onToggleDesktopMode: () => this.onToggleDesktopMode(),
      onToggleMute: () => this.onToggleMute(),
      onChangeTextZoom: (nextZoom: number) => this.onChangeTextZoom(nextZoom),
      onClearSiteData: () => this.onClearSiteData(),
      onCopyUrl: () => this.onCopyUrl()
    };
  }

  private handleWillDismiss(action: DismissDialogAction): void {
    if (action.reason === DismissReason.PRESS_BACK && this.confirmingClear) {
      this.setConfirmingClear(false);
      return;
    }
    this.setConfirmingClear(false);
    action.dismiss();
  }

  private openDialog(): void {
    const token = ++this.openToken;
    this.openedThemeKey = `${this.palette.isDark ? 1 : 0}_${this.palette.isIncognito ? 1 : 0}`;
    const dialogWidth = this.resolveDialogWidth();
    const alignment = this.resolveDialogAlignment();
    const offset = this.resolveDialogOffset(dialogWidth);
    const actions = this.buildActions();
    const matOpts: CustomDialogControllerOptions = applyNativeDialogMaterial(
      { builder: (): void => {} },
      this.palette,
      'popover',
      this.reducedMotion
    );

    let createdNative = false;
    if (deviceInfo.sdkApiVersion >= 26) {
      if (deviceInfo.apiAvailable('26.0.0')) {
        if (matOpts.systemMaterial !== undefined) {
          this.dialogController = new CustomDialogController({
            builder: SiteInfoDialogHost({
              state: this.dialogState,
              confirmingClear: this.confirmingClear,
              actions: actions,
              registerSync: (
                pushState: ((next: SiteInfoDialogState) => void) | null,
                pushConfirming: ((v: boolean) => void) | null
              ) => {
                if (token === this.openToken) {
                  this.pushHostState = pushState;
                  this.pushHostConfirming = pushConfirming;
                }
              },
              onConfirmingChange: (v: boolean) => { if (token === this.openToken) { this.confirmingClear = v; } },
              onDialogClosed: () => this.notifyDismissOnce(token)
            }),
            customStyle: false,
            cornerRadius: RADIUS_POPOVER,
            maskColor: this.palette.scrim,
            autoCancel: true,
            alignment: alignment,
            offset: offset,
            width: dialogWidth,
            systemMaterial: matOpts.systemMaterial,
            onWillDismiss: (action: DismissDialogAction) => this.handleWillDismiss(action)
          });
          createdNative = true;
        }
      }
    }

    if (!createdNative && deviceInfo.sdkApiVersion >= 19) {
      if (deviceInfo.apiAvailable(19)) {
        if (matOpts.backgroundBlurStyleOptions !== undefined) {
          this.dialogController = new CustomDialogController({
            builder: SiteInfoDialogHost({
              state: this.dialogState,
              confirmingClear: this.confirmingClear,
              actions: actions,
              registerSync: (
                pushState: ((next: SiteInfoDialogState) => void) | null,
                pushConfirming: ((v: boolean) => void) | null
              ) => {
                if (token === this.openToken) {
                  this.pushHostState = pushState;
                  this.pushHostConfirming = pushConfirming;
                }
              },
              onConfirmingChange: (v: boolean) => { if (token === this.openToken) { this.confirmingClear = v; } },
              onDialogClosed: () => this.notifyDismissOnce(token)
            }),
            customStyle: false,
            cornerRadius: RADIUS_POPOVER,
            maskColor: this.palette.scrim,
            autoCancel: true,
            alignment: alignment,
            offset: offset,
            width: dialogWidth,
            backgroundColor: matOpts.backgroundColor,
            backgroundBlurStyle: matOpts.backgroundBlurStyle,
            backgroundBlurStyleOptions: matOpts.backgroundBlurStyleOptions,
            onWillDismiss: (action: DismissDialogAction) => this.handleWillDismiss(action)
          });
          createdNative = true;
        }
      }
    }

    if (!createdNative) {
      this.dialogController = new CustomDialogController({
        builder: SiteInfoDialogHost({
          state: this.dialogState,
          confirmingClear: this.confirmingClear,
          actions: actions,
          registerSync: (
            pushState: ((next: SiteInfoDialogState) => void) | null,
            pushConfirming: ((v: boolean) => void) | null
          ) => {
            if (token === this.openToken) {
              this.pushHostState = pushState;
              this.pushHostConfirming = pushConfirming;
            }
          },
          onConfirmingChange: (v: boolean) => { if (token === this.openToken) { this.confirmingClear = v; } },
          onDialogClosed: () => this.notifyDismissOnce(token)
        }),
        customStyle: false,
        cornerRadius: RADIUS_POPOVER,
        maskColor: this.palette.scrim,
        autoCancel: true,
        alignment: alignment,
        offset: offset,
        width: dialogWidth,
        backgroundColor: matOpts.backgroundColor,
        backgroundBlurStyle: matOpts.backgroundBlurStyle,
        onWillDismiss: (action: DismissDialogAction) => this.handleWillDismiss(action)
      });
    }

    try {
      this.dialogController?.open();
    } catch (_e) {
      this.notifyDismissOnce(token);
    }
  }

  build() {
    Column().width(0).height(0)
  }
}
