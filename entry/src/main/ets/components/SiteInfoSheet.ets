import { ToolbarPosition } from '../model/BrowserTypes';
import { createDefaultLayoutMetrics, LayoutMetrics } from '../model/LayoutMetrics';
import { BrowserPalette, fastMotion, inlineRevealTransition, MOTION_MICRO } from '../theme/BrowserTheme';
import { UrlHelper } from '../engine/UrlHelper';
import { UserAgentManager } from '../engine/UserAgentManager';
import {
  SitePermissionDecision, SitePermissionEntry, SitePermissionManager, SitePermissionType
} from '../engine/SitePermissionManager';
import { AnchoredPopoverShell, CircleIconBtn, NativeDialogHandle, SiteFavicon } from './OverlayPrimitives';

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

@Component
export struct SiteInfoSheet {
  @StorageProp('windowWidthVp') windowWidthVp: number = 0;
  @StorageProp('reducedMotion') reducedMotion: boolean = false;
  @Prop palette: BrowserPalette;
  @Prop toolbarPosition: ToolbarPosition = ToolbarPosition.BOTTOM;
  @Prop topMargin: number = 0;
  @Prop bottomMargin: number = 66;
  @Prop safeLeft: number = 0;
  @Prop safeRight: number = 0;
  @Prop currentUrl: string = '';
  @Prop pageTitle: string = '';
  @Prop blockedCount: number = 0;
  @Prop aiHiddenCount: number = 0;
  @Prop adBlockEnabled: boolean = true;
  @Prop isSiteWhitelisted: boolean = false;
  @Prop isSiteLocked: boolean = false;
  @Prop lockedSiteName: string = '';
  @Prop isReaderModeActive: boolean = false;
  @Prop isDesktopMode: boolean = false;
  @Prop isMuted: boolean = false;
  @Prop isIncognito: boolean = false;
  @Prop textZoom: number = 100;
  @Prop blockedPopupCount: number = 0;
  @Prop sitePopupDecision: SitePermissionDecision | null = null;
  @Prop sitePermissions: SitePermissionEntry[] = [];
  @Prop siteOverrideCount: number = 0;
  @Prop sideAnchor: 'center' | 'left' | 'right' = 'center';
  @Prop layout: LayoutMetrics = createDefaultLayoutMetrics();

  @State private confirmingClear: boolean = false;

  onDismiss: () => void = () => {};
  onRegisterBack: (handler: (() => boolean) | undefined) => void = () => {};
  onToggleSiteWhitelist: () => void = () => {};
  onToggleSiteLock: () => void = () => {};
  onStartElementPicker: () => void = () => {};
  onRestoreAiHidden: () => void = () => {};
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

  private readonly dialogHandle: NativeDialogHandle = new NativeDialogHandle();
  private closing: boolean = false;

  aboutToAppear(): void {
    this.closing = false;
    this.confirmingClear = false;
    this.onRegisterBack((): boolean => {
      if (this.confirmingClear) { this.confirmingClear = false; return true; }
      return false;
    });
  }

  aboutToDisappear(): void {
    this.onRegisterBack(undefined);
  }

  private closeDialog(): void {
    if (this.closing) { return; }
    this.closing = true;
    this.confirmingClear = false;
    this.dialogHandle.closeNow();
  }

  private closeAndRun(action: () => void): void {
    if (this.closing) { return; }
    this.closing = true;
    this.confirmingClear = false;
    this.dialogHandle.closeNow();
    action();
  }

  private handleWillDismiss(action: DismissDialogAction): void {
    if (action.reason === DismissReason.PRESS_BACK && this.confirmingClear) {
      this.confirmingClear = false;
      return;
    }
    this.confirmingClear = false;
    action.dismiss();
  }

  private isSecure(): boolean { return UrlHelper.isSecureUrl(this.currentUrl); }

  private getHost(): string {
    const h = UrlHelper.formatDisplayHost(this.currentUrl);
    return h.length > 0 ? h : (this.pageTitle.trim().length > 0 ? this.pageTitle.trim() : '当前页面');
  }

  private getShieldSub(): string {
    if (!this.adBlockEnabled) { return '全局广告拦截已关闭 · 点右侧规则管理可开启'; }
    if (this.isSiteWhitelisted) { return '已将此站点加入白名单 · 暂停防护'; }
    if (this.blockedCount > 0) {
      return this.aiHiddenCount > 0
        ? `本页已过滤 ${this.blockedCount} 次（含 AI 隐藏 ${this.aiHiddenCount} 处）`
        : `本页已过滤 ${this.blockedCount} 次广告与干扰`;
    }
    return '网页净化防护运行中 · 本地过滤广告与追踪';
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

  private resolveDialogOffsetX(): number {
    const dialogWidth = this.resolveDialogWidth();
    if (this.sideAnchor === 'left') {
      const baseLeft = Math.max(10, this.safeLeft);
      if (this.toolbarPosition === ToolbarPosition.SIDE_FLOATING) {
        const desired = baseLeft + 60;
        const maxLeft = this.windowWidthVp > 0
          ? Math.max(baseLeft, Math.round(this.windowWidthVp - dialogWidth - Math.max(10, this.safeRight)))
          : desired;
        return Math.min(desired, maxLeft);
      }
      return baseLeft;
    }
    if (this.sideAnchor === 'right') {
      const baseRight = Math.max(10, this.safeRight);
      if (this.toolbarPosition === ToolbarPosition.SIDE_FLOATING) {
        const desired = baseRight + 60;
        const maxRight = this.windowWidthVp > 0
          ? Math.max(baseRight, Math.round(this.windowWidthVp - dialogWidth - Math.max(10, this.safeLeft)))
          : desired;
        return -Math.min(desired, maxRight);
      }
      return -baseRight;
    }
    return Math.round((this.safeLeft - this.safeRight) / 2);
  }

  private resolveDialogOffsetY(): number {
    return this.toolbarPosition === ToolbarPosition.TOP ? this.topMargin : -this.bottomMargin;
  }

  @Builder
  private RowDivider() {
    Divider().strokeWidth(0.5).color(this.palette.divider).margin({ left: 64, right: 16 })
  }

  build() {
    AnchoredPopoverShell({
      palette: this.palette,
      geometryKey: this.toolbarPosition,
      topMargin: this.topMargin,
      bottomMargin: this.bottomMargin,
      dialogWidth: this.resolveDialogWidth(),
      alignment: this.resolveDialogAlignment(),
      offsetX: this.resolveDialogOffsetX(),
      offsetY: this.resolveDialogOffsetY(),
      dialogHandle: this.dialogHandle,
      onWillDismiss: (action: DismissDialogAction) => this.handleWillDismiss(action),
      onDismiss: () => {
        this.confirmingClear = false;
        this.onDismiss();
      }
    }) {
      Row({ space: 12 }) {
        Stack({ alignContent: Alignment.BottomEnd }) {
          SiteFavicon({
            palette: this.palette, url: this.currentUrl, title: this.pageTitle,
            isIncognito: this.isIncognito, boxSize: 40, iconSize: 24, radius: 12
          })
          Stack({ alignContent: Alignment.Center }) {
            SymbolGlyph(this.isSecure() ? $r('sys.symbol.lock_fill') : $r('sys.symbol.compass'))
              .fontSize(10).fontColor([this.isSecure() ? this.palette.success : this.palette.danger])
          }.width(16).height(16).borderRadius(8)
            .backgroundColor(this.palette.surfaceElevated)
            .border({ width: 0.8, color: this.isSecure() ? this.palette.success : this.palette.danger })
        }

        Column({ space: 3 }) {
          Row({ space: 6 }) {
            Text(this.isSecure() ? '连接安全' : '连接未加密')
              .fontSize(15).fontWeight(FontWeight.Medium).fontColor(this.isSecure() ? this.palette.success : this.palette.danger)
            Text(this.isSecure() ? 'HTTPS' : 'HTTP')
              .fontSize(10).fontWeight(FontWeight.Bold).fontColor(this.isSecure() ? this.palette.success : this.palette.danger)
              .padding({ left: 6, right: 6, top: 2, bottom: 2 }).borderRadius(8)
              .backgroundColor(this.isSecure() ? this.palette.successSoftBg : this.palette.dangerSoftBg)
          }.alignItems(VerticalAlign.Center)
          Text(this.getHost()).fontSize(14).fontWeight(FontWeight.Medium).fontColor(this.palette.textPrimary)
            .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        }.alignItems(HorizontalAlign.Start).layoutWeight(1)

        CircleIconBtn({
          symbol: $r('sys.symbol.xmark'), iconColor: this.palette.iconPrimary,
          btnBg: this.palette.chipBg, btnSize: 36, iconSize: 16, onTap: () => this.closeDialog()
        })
      }.width('100%').padding({ left: 16, right: 12, top: 14, bottom: 10 }).alignItems(VerticalAlign.Center)

      if (this.currentUrl.length > 0) {
        Row({ space: 8 }) {
          Text(this.currentUrl).fontSize(11).lineHeight(16).fontColor(this.palette.textSecondary)
            .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
          Row({ space: 4 }) {
            SymbolGlyph($r('sys.symbol.rectangle_on_rectangle')).fontSize(13).fontColor([this.palette.accent])
            Text('复制').fontSize(11).fontWeight(FontWeight.Medium).fontColor(this.palette.accent)
          }.padding({ left: 9, right: 9, top: 5, bottom: 5 }).borderRadius(12).backgroundColor(this.palette.accentSoftBg)
            .onClick(() => { if (!this.closing) { this.onCopyUrl(); } })
        }.width('100%').padding({ left: 16, right: 14, top: 0, bottom: 12 }).alignItems(VerticalAlign.Center)
      }

      Divider().strokeWidth(0.5).color(this.palette.divider)

      Row({ space: 12 }) {
        Stack({ alignContent: Alignment.Center }) {
          SymbolGlyph($r('sys.symbol.checkmark_shield_fill')).fontSize(18)
            .fontColor([(!this.adBlockEnabled || this.isSiteWhitelisted) ? this.palette.textSecondary : this.palette.accent])
        }.width(36).height(36).borderRadius(18)
          .backgroundColor((!this.adBlockEnabled || this.isSiteWhitelisted) ? this.palette.chipBg : this.palette.accentSoftBg)
          .animation(fastMotion(MOTION_MICRO, this.reducedMotion))

        Column({ space: 2 }) {
          Row({ space: 6 }) {
            Text('网页净化与广告拦截').fontSize(14).fontWeight(FontWeight.Medium).fontColor(this.palette.textPrimary)
            if (this.adBlockEnabled && !this.isSiteWhitelisted && this.blockedCount > 0) {
              Text(`${this.blockedCount}`).fontSize(11).fontWeight(FontWeight.Bold).fontColor(this.palette.accent)
                .padding({ left: 6, right: 6, top: 1, bottom: 1 }).borderRadius(9).backgroundColor(this.palette.accentSoftBg)
            }
          }.alignItems(VerticalAlign.Center)
          Text(this.getShieldSub()).fontSize(12).fontColor(this.palette.textSecondary).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        }.alignItems(HorizontalAlign.Start).layoutWeight(1)

        if (this.adBlockEnabled) {
          Toggle({ type: ToggleType.Switch, isOn: !this.isSiteWhitelisted }).selectedColor(this.palette.accent)
            .onChange((enabled: boolean) => {
              if (!this.closing && !enabled !== this.isSiteWhitelisted) {
                this.onToggleSiteWhitelist();
              }
            })
        } else {
          Text('规则管理').fontSize(12).fontWeight(FontWeight.Medium).fontColor(this.palette.accent)
            .padding({ left: 12, right: 12, top: 6, bottom: 6 }).borderRadius(14).backgroundColor(this.palette.accentSoftBg)
            .onClick(() => this.closeAndRun(() => this.onOpenAdBlockRules()))
        }
      }.width('100%').padding({ left: 16, right: 14, top: 12, bottom: 12 }).alignItems(VerticalAlign.Center)

      if (this.adBlockEnabled && !this.isSiteWhitelisted) {
        Column({ space: 8 }) {
          Row({ space: 8 }) {
            Button('隐藏页面元素', { type: ButtonType.Capsule, stateEffect: true })
              .height(30).fontSize(12).fontWeight(FontWeight.Medium).fontColor(this.palette.accent)
              .backgroundColor(this.palette.accentSoftBg).padding({ left: 12, right: 12 })
              .onClick(() => this.closeAndRun(() => this.onStartElementPicker()))
            Button('规则管理', { type: ButtonType.Capsule, stateEffect: true })
              .height(30).fontSize(12).fontWeight(FontWeight.Medium).fontColor(this.palette.textPrimary)
              .backgroundColor(this.palette.chipBg).padding({ left: 12, right: 12 })
              .onClick(() => this.closeAndRun(() => this.onOpenAdBlockRules()))
          }.width('100%')
          if (this.aiHiddenCount > 0) {
            Row() {
              Button(`撤销本页 AI 隐藏 (${this.aiHiddenCount})`, { type: ButtonType.Capsule, stateEffect: true })
                .height(30).fontSize(12).fontWeight(FontWeight.Medium).fontColor(this.palette.warning)
                .backgroundColor(this.palette.warningSoftBg).padding({ left: 12, right: 12 })
                .onClick(() => this.closeAndRun(() => this.onRestoreAiHidden()))
            }.width('100%').transition(inlineRevealTransition(this.reducedMotion))
          }
        }.width('100%').padding({ left: 64, right: 14, top: 0, bottom: 12 })
      }

      if (this.adBlockEnabled) {
        this.RowDivider()
        SiteTogglePillRow({
          palette: this.palette,
          symbol: this.isSiteLocked ? $r('sys.symbol.lock_fill') : $r('sys.symbol.lock_open_fill'),
          title: '锁定当前站点（禁止跳出）',
          sub: this.isSiteLocked
            ? `已锁定在 ${this.lockedSiteName || this.getHost()}，拦截一切跨站跳转与弹窗`
            : '站内选集/翻页完全正常，彻底阻止广告带离当前网站',
          pill: this.isSiteLocked ? '已锁定' : '开启',
          active: this.isSiteLocked,
          reducedMotion: this.reducedMotion,
          onTap: () => { if (!this.closing) { this.onToggleSiteLock(); } }
        })
      }

      if (this.blockedPopupCount > 0 || this.sitePopupDecision !== null) {
        this.RowDivider()
        SiteTogglePillRow({
          palette: this.palette,
          symbol: $r('sys.symbol.checkmark_shield_fill'),
          title: this.blockedPopupCount > 0 ? `已拦截弹出式窗口 (${this.blockedPopupCount})` : '弹出式窗口和重定向',
          sub: this.blockedPopupCount > 0
            ? '点击查看被拦截的新窗口链接，支持单次打开或本站放行'
            : (this.sitePopupDecision === 'allow' ? '已为此站点放行常规弹出式窗口' : '已严格禁止此站点的全部弹出式窗口'),
          pill: this.blockedPopupCount > 0 ? '查看' : (this.sitePopupDecision === 'allow' ? '已允许' : '已禁止'),
          active: this.blockedPopupCount > 0 || this.sitePopupDecision === 'allow',
          reducedMotion: this.reducedMotion,
          onTap: () => this.closeAndRun(() => this.onOpenBlockedPopups())
        })
      }

      if (SitePermissionManager.normalizeOrigin(this.currentUrl).length > 0) {
        this.RowDivider()
        Column({ space: 0 }) {
          Row({ space: 12 }) {
            Stack({ alignContent: Alignment.Center }) {
              SymbolGlyph($r('sys.symbol.gearshape')).fontSize(18)
                .fontColor([this.siteOverrideCount > 0 ? this.palette.accent : this.palette.iconPrimary])
            }.width(36).height(36).borderRadius(18)
              .backgroundColor(this.siteOverrideCount > 0 ? this.palette.accentSoftBg : this.palette.chipBg)
            Column({ space: 2 }) {
              Text('网站权限').fontSize(14).fontWeight(FontWeight.Medium).fontColor(this.palette.textPrimary)
              Text(this.siteOverrideCount > 0
                ? `已自定义 ${this.siteOverrideCount} 项权限 · 点击下方标签快捷切换`
                : '管理此站的位置、摄像头、麦克风、传感器与自动播放')
                .fontSize(12).lineHeight(16).fontColor(this.palette.textSecondary).maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
            }.alignItems(HorizontalAlign.Start).layoutWeight(1)
            Text('全部').fontSize(12).fontWeight(FontWeight.Medium).fontColor(this.palette.accent)
              .padding({ left: 10, right: 10, top: 5, bottom: 5 }).borderRadius(12).backgroundColor(this.palette.accentSoftBg)
              .onClick(() => this.closeAndRun(() => this.onOpenSitePermissions()))
          }
          .width('100%').padding({ left: 16, right: 14, top: 12, bottom: this.sitePermissions.length > 0 ? 8 : 12 })
          .alignItems(VerticalAlign.Center)
          .onClick(() => this.closeAndRun(() => this.onOpenSitePermissions()))

          if (this.sitePermissions.length > 0) {
            Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.Start }) {
              ForEach(this.sitePermissions, (entry: SitePermissionEntry) => {
                Row({ space: 4 }) {
                  Text(SitePermissionManager.getMeta(entry.type).label)
                    .fontSize(11.5).fontWeight(FontWeight.Medium).fontColor(this.palette.textPrimary)
                  Text(SitePermissionManager.siteDecisionBadge(entry.type, entry.decision))
                    .fontSize(11).fontWeight(FontWeight.Bold)
                    .fontColor(entry.decision === 'allow' ? this.palette.success : (entry.decision === 'block' ? this.palette.danger : this.palette.accent))
                }
                .padding({ left: 10, right: 10, top: 5, bottom: 5 }).margin({ right: 6, bottom: 6 }).borderRadius(12)
                .backgroundColor(entry.decision === 'allow' ? this.palette.successSoftBg : (entry.decision === 'block' ? this.palette.dangerSoftBg : this.palette.chipBg))
                .onClick(() => { if (!this.closing) { this.onCycleSitePermission(entry.type); } })
              }, (entry: SitePermissionEntry) => `${entry.type}_${entry.decision}_${entry.updatedAt}`)
              if (this.siteOverrideCount > 0) {
                Text('重置权限')
                  .fontSize(11.5).fontWeight(FontWeight.Medium).fontColor(this.palette.danger)
                  .padding({ left: 10, right: 10, top: 5, bottom: 5 }).margin({ right: 6, bottom: 6 }).borderRadius(12)
                  .backgroundColor(this.palette.dangerSoftBg)
                  .onClick(() => { if (!this.closing) { this.onResetSitePermissions(); } })
              }
            }.width('100%').padding({ left: 64, right: 14, bottom: 8 })
          }
        }.width('100%')
      }

      this.RowDivider()
      SiteTogglePillRow({
        palette: this.palette, symbol: $r('sys.symbol.book'), title: '阅读模式',
        sub: this.isReaderModeActive ? '已开启纯净阅读排版，点击可退出' : '一键净化正文，屏蔽多余排版干扰',
        pill: this.isReaderModeActive ? '已开启' : '开启', active: this.isReaderModeActive,
        reducedMotion: this.reducedMotion,
        onTap: () => this.closeAndRun(() => this.onToggleReaderMode())
      })
      this.RowDivider()
      SiteTogglePillRow({
        palette: this.palette, icon: $r('app.media.ic_desktop'), title: '浏览器 User-Agent',
        sub: `当前：${UserAgentManager.getActiveDisplayName(this.isDesktopMode)}`,
        pill: this.isDesktopMode ? '切回移动版' : '切至桌面版', active: this.isDesktopMode,
        reducedMotion: this.reducedMotion,
        onTap: () => this.closeAndRun(() => this.onToggleDesktopMode())
      })
      this.RowDivider()
      SiteTogglePillRow({
        palette: this.palette, symbol: $r('sys.symbol.speaker_slash'), title: '标签页静音',
        sub: this.isMuted ? '已静音此标签页的所有音频与视频声音' : '点击可屏蔽此页面自动播放的声音',
        pill: this.isMuted ? '已静音' : '静音', active: this.isMuted,
        reducedMotion: this.reducedMotion,
        onTap: () => { if (!this.closing) { this.onToggleMute(); } }
      })
      this.RowDivider()

      Row({ space: 12 }) {
        Stack({ alignContent: Alignment.Center }) {
          Text('Aa').fontSize(13).fontWeight(FontWeight.Bold)
            .fontColor(this.textZoom !== 100 ? this.palette.accent : this.palette.iconPrimary)
        }.width(36).height(36).borderRadius(18)
          .backgroundColor(this.textZoom !== 100 ? this.palette.accentSoftBg : this.palette.chipBg)
          .animation(fastMotion(MOTION_MICRO, this.reducedMotion))

        Column({ space: 2 }) {
          Text('网页文字缩放').fontSize(14).fontWeight(FontWeight.Medium).fontColor(this.palette.textPrimary)
          Text(this.textZoom !== 100 ? '点击百分比可一键还原 100%' : '支持 75%–150% 精细缩放')
            .fontSize(12).fontColor(this.palette.textSecondary).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        }.alignItems(HorizontalAlign.Start).layoutWeight(1)

        Row({ space: 4 }) {
          Button({ type: ButtonType.Circle, stateEffect: true }) {
            Text('−').fontSize(17).fontWeight(FontWeight.Medium).fontColor(this.palette.textPrimary)
          }.width(34).height(34).padding(0).backgroundColor(this.palette.chipBg).enabled(this.textZoom > 75)
            .onClick(() => { if (!this.closing) { this.onChangeTextZoom(Math.max(75, this.textZoom - 5)); } })
          Text(`${this.textZoom}%`).fontSize(12).fontWeight(FontWeight.Medium)
            .fontColor(this.textZoom !== 100 ? this.palette.accent : this.palette.textPrimary)
            .width(46).height(30).textAlign(TextAlign.Center).borderRadius(15)
            .backgroundColor(this.textZoom !== 100 ? this.palette.accentSoftBg : Color.Transparent)
            .animation(fastMotion(MOTION_MICRO, this.reducedMotion))
            .onClick(() => { if (!this.closing && this.textZoom !== 100) { this.onChangeTextZoom(100); } })
          Button({ type: ButtonType.Circle, stateEffect: true }) {
            Text('+').fontSize(17).fontWeight(FontWeight.Medium).fontColor(this.palette.textPrimary)
          }.width(34).height(34).padding(0).backgroundColor(this.palette.chipBg).enabled(this.textZoom < 150)
            .onClick(() => { if (!this.closing) { this.onChangeTextZoom(Math.min(150, this.textZoom + 5)); } })
        }.alignItems(VerticalAlign.Center)
      }.width('100%').padding({ left: 16, right: 14, top: 11, bottom: 11 }).alignItems(VerticalAlign.Center)

      Divider().strokeWidth(0.5).color(this.palette.divider)

      if (this.confirmingClear) {
        Column({ space: 8 }) {
          Text('清除此站点缓存？').fontSize(14).fontWeight(FontWeight.Bold).fontColor(this.palette.textPrimary).width('100%')
          Text('将清理当前网页的本地缓存资源以修复加载异常。').fontSize(12).lineHeight(18).fontColor(this.palette.textSecondary).width('100%')
          Row({ space: 8 }) {
            Blank()
            Button('取消').height(34).fontSize(13).fontWeight(FontWeight.Medium).fontColor(this.palette.textPrimary)
              .backgroundColor(this.palette.chipBg).borderRadius(17).padding({ left: 16, right: 16 })
              .onClick(() => { this.confirmingClear = false; })
            Button('确认清除').height(34).fontSize(13).fontWeight(FontWeight.Medium).fontColor(this.palette.onDanger)
              .backgroundColor(this.palette.danger).borderRadius(17).padding({ left: 16, right: 16 })
              .onClick(() => {
                if (!this.closing) {
                  this.confirmingClear = false;
                  this.onClearSiteData();
                }
              })
          }.width('100%').margin({ top: 2 })
        }.width('100%').padding({ left: 16, right: 14, top: 12, bottom: 14 }).backgroundColor(this.palette.cardBg)
          .transition(inlineRevealTransition(this.reducedMotion))
      } else {
        Row({ space: 12 }) {
          Stack({ alignContent: Alignment.Center }) {
            SymbolGlyph($r('sys.symbol.trash')).fontSize(18).fontColor([this.palette.danger])
          }.width(36).height(36).borderRadius(18).backgroundColor(this.palette.dangerSoftBg)
          Column({ space: 2 }) {
            Text('清除此站点缓存').fontSize(14).fontWeight(FontWeight.Medium).fontColor(this.palette.danger)
            Text('清理当前网页的本地缓存资源以修复加载异常')
              .fontSize(12).fontColor(this.palette.textSecondary).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          }.alignItems(HorizontalAlign.Start).layoutWeight(1)
        }.width('100%').padding({ left: 16, right: 14, top: 12, bottom: 14 }).alignItems(VerticalAlign.Center)
          .onClick(() => { if (!this.closing) { this.confirmingClear = true; } })
      }
    }
  }
}
