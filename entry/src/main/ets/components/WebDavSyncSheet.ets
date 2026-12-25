import { cloneWebDavConfig, createDefaultWebDavConfig, WebDavPresetId, WebDavSyncConfig } from '../model/BrowserTypes';
import { createDefaultLayoutMetrics, createDefaultWindowSafeInsets, LayoutMetrics, WindowSafeInsets } from '../model/LayoutMetrics';
import {
  BrowserPalette, fastMotion, fireHaptic, fullPageTransition, HAPTIC_TICK, inlineRevealTransition, MOTION_MICRO,
  RADIUS_CARD, RADIUS_ICON_BOX, RADIUS_INPUT, RADIUS_SUBCARD
} from '../theme/BrowserTheme';
import {
  DEFAULT_WEBDAV_REMOTE_PATH, WEBDAV_PRESETS, WebDavPresetMeta, WebDavSyncMode, WebDavSyncService, WebDavTestResult
} from '../services/WebDavSyncService';
import { OverlayHeader, SectionHeaderRow, SwitchSettingRow } from './OverlayPrimitives';

@Component
export struct WebDavSyncSheet {
  @StorageProp('windowSafeInsets') windowSafeInsets: WindowSafeInsets = createDefaultWindowSafeInsets();
  @Prop palette: BrowserPalette;
  @Prop layout: LayoutMetrics = createDefaultLayoutMetrics();
  @Prop config: WebDavSyncConfig = createDefaultWebDavConfig();
  @Prop isSyncing: boolean = false;
  @Prop bookmarkCount: number = 0;
  @Prop reducedMotion: boolean = false;

  @State private preset: WebDavPresetId = 'jianguoyun';
  @State private serverUrlDraft: string = '';
  @State private remotePathDraft: string = DEFAULT_WEBDAV_REMOTE_PATH;
  @State private usernameDraft: string = '';
  @State private passwordDraft: string = '';
  @State private showPassword: boolean = false;
  @State private autoSyncDraft: boolean = true;
  @State private hasSavedPwd: boolean = false;
  @State private showAdvanced: boolean = false;
  @State private isTesting: boolean = false;
  @State private feedbackKind: '' | 'ok' | 'error' = '';
  @State private feedbackText: string = '';
  @State private pendingConfirm: '' | 'force_push' | 'force_pull' | 'disconnect' = '';
  @State private isScrolled: boolean = false;

  private contentScroller: Scroller = new Scroller();
  private disposed: boolean = false;
  private testSeq: number = 0;

  onSaveAndSync: (nextCfg: WebDavSyncConfig, newPassword: string, mode: WebDavSyncMode) => void = () => {};
  onToggleAutoSync: (enabled: boolean) => void = () => {};
  onDisconnect: () => void = () => {};
  onDismiss: () => void = () => {};
  onRegisterBack: (handler: (() => boolean) | undefined) => void = () => {};

  aboutToAppear(): void {
    this.disposed = false;
    this.testSeq = 0;
    this.preset = this.config.preset;
    this.serverUrlDraft = this.config.serverUrl;
    this.remotePathDraft = this.config.remotePath.length > 0 ? this.config.remotePath : DEFAULT_WEBDAV_REMOTE_PATH;
    this.usernameDraft = this.config.username;
    this.passwordDraft = '';
    this.showPassword = false;
    this.autoSyncDraft = this.config.autoSync;
    this.hasSavedPwd = WebDavSyncService.hasSavedPassword();
    this.showAdvanced = false;
    this.isTesting = false;
    this.feedbackKind = '';
    this.feedbackText = '';
    this.pendingConfirm = '';
    this.isScrolled = false;
    this.onRegisterBack((): boolean => {
      try { this.getUIContext().getFocusController().clearFocus(); } catch (_e) {}
      if (this.pendingConfirm !== '') {
        this.pendingConfirm = '';
        return true;
      }
      return false;
    });
  }

  aboutToDisappear(): void {
    this.disposed = true;
    this.testSeq++;
    this.onRegisterBack(undefined);
    if (this.isTesting && !this.isSyncing) {
      WebDavSyncService.cancelActive();
    }
  }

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

  private handleBack(): void {
    try { this.getUIContext().getFocusController().clearFocus(); } catch (_e) {}
    if (this.pendingConfirm !== '') {
      this.pendingConfirm = '';
      return;
    }
    this.onDismiss();
  }

  private cardShadow(): ShadowOptions {
    return { radius: 14, color: this.palette.isDark ? '#30000000' : '#0E141016', offsetX: 0, offsetY: 4 };
  }

  private isBusy(): boolean { return this.isSyncing || this.isTesting; }

  private selectPreset(meta: WebDavPresetMeta): void {
    if (this.isBusy()) { return; }
    fireHaptic(HAPTIC_TICK);
    const prevMeta = WebDavSyncService.getPresetMeta(this.preset);
    this.preset = meta.id;
    const cur = this.serverUrlDraft.trim();
    if (cur.length === 0 || cur === prevMeta.defaultUrl || cur === 'https://' || cur === 'http://') {
      this.serverUrlDraft = meta.defaultUrl;
    } else if (meta.id === 'jianguoyun' && cur.indexOf('jianguoyun') < 0 && !this.config.enabled) {
      this.serverUrlDraft = meta.defaultUrl;
    }
    this.feedbackKind = '';
    this.feedbackText = '';
  }

  private buildDraftConfig(): WebDavSyncConfig {
    const next = cloneWebDavConfig(this.config);
    next.enabled = true;
    next.preset = this.preset;
    next.serverUrl = this.serverUrlDraft.trim();
    next.remotePath = this.remotePathDraft.trim().length > 0 ? this.remotePathDraft.trim() : DEFAULT_WEBDAV_REMOTE_PATH;
    next.username = this.usernameDraft.trim();
    next.autoSync = this.autoSyncDraft;
    if (next.serverUrl !== this.config.serverUrl || next.remotePath !== this.config.remotePath || next.username !== this.config.username) {
      next.lastEtag = '';
      next.lastSyncedFingerprint = '';
    }
    return next;
  }

  private effectivePassword(): string {
    const typed = WebDavSyncService.normalizePasswordForPreset(this.preset, this.passwordDraft);
    if (typed.length > 0) { return typed; }
    return this.hasSavedPwd ? WebDavSyncService.loadPassword() : '';
  }

  private validateInputs(): string {
    const err = WebDavSyncService.validateConfig(this.serverUrlDraft, this.remotePathDraft, this.usernameDraft);
    if (err.length > 0) { return err; }
    if (this.effectivePassword().length === 0) {
      return this.preset === 'jianguoyun'
        ? '请输入坚果云「应用专用密码」'
        : '请输入 WebDAV 密码或应用专用密码';
    }
    return '';
  }

  private runTestConnection(): void {
    if (this.isBusy()) { return; }
    try { this.getUIContext().getFocusController().clearFocus(); } catch (_e) {}
    const err = this.validateInputs();
    if (err.length > 0) {
      this.feedbackKind = 'error';
      this.feedbackText = err;
      return;
    }
    fireHaptic(HAPTIC_TICK);
    this.isTesting = true;
    this.feedbackKind = '';
    this.feedbackText = '';
    const seq = ++this.testSeq;
    const draft = this.buildDraftConfig();
    const pwd = this.effectivePassword();
    WebDavSyncService.testConnection(draft, pwd).then((res: WebDavTestResult) => {
      if (this.disposed || seq !== this.testSeq) { return; }
      this.isTesting = false;
      this.feedbackKind = res.ok ? 'ok' : 'error';
      this.feedbackText = res.message;
    }).catch(() => {
      if (this.disposed || seq !== this.testSeq) { return; }
      this.isTesting = false;
      this.feedbackKind = 'error';
      this.feedbackText = '连接检测异常，请稍后重试';
    });
  }

  private triggerSaveAndSync(mode: WebDavSyncMode): void {
    if (this.isBusy()) { return; }
    try { this.getUIContext().getFocusController().clearFocus(); } catch (_e) {}
    const err = this.validateInputs();
    if (err.length > 0) {
      this.feedbackKind = 'error';
      this.feedbackText = err;
      return;
    }
    fireHaptic(HAPTIC_TICK);
    this.pendingConfirm = '';
    this.feedbackKind = '';
    this.feedbackText = '';
    const nextCfg = this.buildDraftConfig();
    const typedPwd = WebDavSyncService.normalizePasswordForPreset(this.preset, this.passwordDraft);
    if (typedPwd.length > 0) {
      this.hasSavedPwd = true;
      this.passwordDraft = '';
      this.showPassword = false;
    }
    this.onSaveAndSync(nextCfg, typedPwd, mode);
  }

  private runDisconnect(): void {
    if (this.isBusy()) { return; }
    try { this.getUIContext().getFocusController().clearFocus(); } catch (_e) {}
    fireHaptic(HAPTIC_TICK);
    this.pendingConfirm = '';
    this.hasSavedPwd = false;
    this.passwordDraft = '';
    this.showPassword = false;
    this.feedbackKind = '';
    this.feedbackText = '';
    this.onDisconnect();
    this.onDismiss();
  }

  @Builder private PresetPill(meta: WebDavPresetMeta) {
    Text(meta.label)
      .fontSize(12.5)
      .fontWeight(this.preset === meta.id ? FontWeight.Medium : FontWeight.Normal)
      .fontColor(this.preset === meta.id ? this.palette.accent : this.palette.textPrimary)
      .width('100%').height(34).padding({ left: 4, right: 4 }).textAlign(TextAlign.Center).borderRadius(17)
      .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
      .backgroundColor(this.preset === meta.id ? this.palette.accentSoftBg : Color.Transparent)
      .border({ width: this.preset === meta.id ? 1 : 0, color: this.palette.accent })
      .animation(fastMotion(MOTION_MICRO, this.reducedMotion))
      .onClick(() => this.selectPreset(meta))
  }

  @Builder private StatusOverviewCard() {
    if (this.isSyncing) {
      Row({ space: 12 }) {
        LoadingProgress().width(20).height(20).color(this.palette.accent)
        Column({ space: 2 }) {
          Text('正在与云端安全合并书签...').fontSize(14).fontWeight(FontWeight.Medium).fontColor(this.palette.accent)
          Text('采用 ETag 增量检测 + 双向防冲突合并').fontSize(12).fontColor(this.palette.textSecondary)
        }.alignItems(HorizontalAlign.Start).layoutWeight(1)
      }
      .width('100%').padding(14).borderRadius(RADIUS_CARD)
      .backgroundColor(this.palette.accentSoftBg).border({ width: 0.5, color: this.palette.cardBorder })
      .alignItems(VerticalAlign.Center)
      .transition(inlineRevealTransition(this.reducedMotion))
    } else if (this.feedbackText.length > 0) {
      Row({ space: 10 }) {
        SymbolGlyph(this.feedbackKind === 'ok' ? $r('sys.symbol.checkmark_circle_fill') : $r('sys.symbol.exclamationmark_circle_fill'))
          .fontSize(18).fontColor([this.feedbackKind === 'ok' ? this.palette.success : this.palette.danger])
        Text(this.feedbackText).fontSize(13).lineHeight(19)
          .fontColor(this.feedbackKind === 'ok' ? this.palette.success : this.palette.danger).layoutWeight(1)
      }
      .width('100%').padding(14).borderRadius(RADIUS_CARD)
      .backgroundColor(this.feedbackKind === 'ok' ? this.palette.successSoftBg : this.palette.dangerSoftBg)
      .border({ width: 0.5, color: this.palette.cardBorder })
      .alignItems(VerticalAlign.Center)
      .transition(inlineRevealTransition(this.reducedMotion))
    } else if (this.config.enabled && this.config.lastError.length > 0) {
      Row({ space: 10 }) {
        SymbolGlyph($r('sys.symbol.exclamationmark_circle_fill')).fontSize(18).fontColor([this.palette.danger])
        Column({ space: 2 }) {
          Text(`${WebDavSyncService.getProviderDisplayName(this.config)} · 上次同步异常`)
            .fontSize(13.5).fontWeight(FontWeight.Medium).fontColor(this.palette.danger)
          Text(this.config.lastError).fontSize(12).lineHeight(17).fontColor(this.palette.textSecondary)
        }.alignItems(HorizontalAlign.Start).layoutWeight(1)
      }
      .width('100%').padding(14).borderRadius(RADIUS_CARD)
      .backgroundColor(this.palette.dangerSoftBg).border({ width: 0.5, color: this.palette.cardBorder })
      .alignItems(VerticalAlign.Center)
      .transition(inlineRevealTransition(this.reducedMotion))
    } else if (this.config.enabled && this.config.lastSyncAt > 0) {
      Row({ space: 12 }) {
        Stack({ alignContent: Alignment.Center }) {
          SymbolGlyph($r('sys.symbol.checkmark_circle_fill')).fontSize(20).fontColor([this.palette.success])
        }.width(36).height(36).borderRadius(RADIUS_ICON_BOX).backgroundColor(this.palette.successSoftBg)
        Column({ space: 2 }) {
          Text(this.config.lastSummary.length > 0 ? this.config.lastSummary : `已同步至云端（共 ${this.bookmarkCount} 条书签）`)
            .fontSize(14).fontWeight(FontWeight.Medium).fontColor(this.palette.textPrimary)
          Text(`${WebDavSyncService.getProviderDisplayName(this.config)} · 上次同步 ${WebDavSyncService.formatRelativeSyncTime(this.config.lastSyncAt)}`)
            .fontSize(12).fontColor(this.palette.textSecondary).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        }.alignItems(HorizontalAlign.Start).layoutWeight(1)
      }
      .width('100%').padding(14).borderRadius(RADIUS_CARD)
      .backgroundColor(this.palette.cardBg).border({ width: 0.5, color: this.palette.cardBorder })
      .shadow(this.cardShadow()).alignItems(VerticalAlign.Center)
      .transition(inlineRevealTransition(this.reducedMotion))
    } else {
      Row({ space: 12 }) {
        Stack({ alignContent: Alignment.Center }) {
          SymbolGlyph($r('sys.symbol.icloud_badge_arrow_2_circlepath')).fontSize(20).fontColor([this.palette.accent])
        }.width(36).height(36).borderRadius(RADIUS_ICON_BOX).backgroundColor(this.palette.accentSoftBg)
        Column({ space: 2 }) {
          Text(`当前本机共有 ${this.bookmarkCount} 条书签`).fontSize(14).fontWeight(FontWeight.Medium).fontColor(this.palette.textPrimary)
          Text('直连个人 WebDAV 云盘，单文件 ETag 增量同步，不经过任何第三方中转服务器')
            .fontSize(12).lineHeight(17).fontColor(this.palette.textSecondary)
        }.alignItems(HorizontalAlign.Start).layoutWeight(1)
      }
      .width('100%').padding(14).borderRadius(RADIUS_CARD)
      .backgroundColor(this.palette.cardBg).border({ width: 0.5, color: this.palette.cardBorder })
      .shadow(this.cardShadow()).alignItems(VerticalAlign.Center)
    }
  }

  @Builder private InlineConfirmCard(title: string, desc: string, confirmLabel: string, danger: boolean, onConfirm: () => void) {
    Column({ space: 10 }) {
      Text(title).fontSize(14).fontWeight(FontWeight.Bold).fontColor(danger ? this.palette.danger : this.palette.warning).width('100%')
      Text(desc).fontSize(12.5).lineHeight(18).fontColor(this.palette.textSecondary).width('100%')
      Row({ space: 10 }) {
        Button('取消', { type: ButtonType.Capsule, stateEffect: true })
          .layoutWeight(1).height(38).fontSize(13).fontWeight(FontWeight.Medium)
          .fontColor(this.palette.textPrimary).backgroundColor(this.palette.chipBg)
          .onClick(() => { this.pendingConfirm = ''; })
        Button(confirmLabel, { type: ButtonType.Capsule, stateEffect: true })
          .layoutWeight(1).height(38).fontSize(13).fontWeight(FontWeight.Medium)
          .fontColor(danger ? this.palette.onDanger : this.palette.onAccent)
          .backgroundColor(danger ? this.palette.danger : this.palette.accent)
          .onClick(() => onConfirm())
      }.width('100%')
    }
    .width('100%').padding(14).borderRadius(RADIUS_SUBCARD)
    .backgroundColor(danger ? this.palette.dangerSoftBg : this.palette.warningSoftBg)
    .border({ width: 0.8, color: danger ? this.palette.danger : this.palette.warning })
    .transition(inlineRevealTransition(this.reducedMotion))
  }

  build() {
    Stack({ alignContent: Alignment.Top }) {
      Column() {
        List({ scroller: this.contentScroller }) {
          // 1. Sync Status / Overview Card
          ListItem() {
            this.StatusOverviewCard()
          }.padding({ top: 64 })

          // 2. Provider Preset Selector
          ListItem() {
            Column({ space: 0 }) {
              SectionHeaderRow({
                palette: this.palette,
                title: '服务商预设',
                sub: '支持坚果云、Nextcloud、NAS 等标准 RFC 4918 WebDAV 服务',
                topPad: 14
              })
              Column({ space: 10 }) {
                Row({ space: 4 }) {
                  ForEach(WEBDAV_PRESETS, (meta: WebDavPresetMeta) => {
                    Column() { this.PresetPill(meta) }.layoutWeight(1)
                  }, (meta: WebDavPresetMeta) => meta.id)
                }.width('100%').padding(3).borderRadius(20).backgroundColor(this.palette.pageBg)

                Text(WebDavSyncService.getPresetMeta(this.preset).hint)
                  .fontSize(12).lineHeight(18).fontColor(this.palette.textSecondary).width('100%').padding({ left: 2, right: 2 })
              }
              .width('100%').padding(14).borderRadius(RADIUS_CARD)
              .backgroundColor(this.palette.cardBg).border({ width: 0.5, color: this.palette.cardBorder })
              .shadow(this.cardShadow())
            }.width('100%')
          }

          // 3. Server & Credentials Card
          ListItem() {
            Column({ space: 0 }) {
              SectionHeaderRow({
                palette: this.palette,
                title: '服务器与凭据',
                sub: '密码由系统安全库（Asset Store）硬件级加密托管',
                topPad: 16
              })
              Column({ space: 12 }) {
                Column({ space: 5 }) {
                  Text('WebDAV 服务器地址').fontSize(12.5).fontColor(this.palette.textSecondary).width('100%')
                  TextInput({ text: this.serverUrlDraft, placeholder: WebDavSyncService.getPresetMeta(this.preset).urlPlaceholder })
                    .type(InputType.URL).fontSize(14).fontColor(this.palette.textPrimary).placeholderColor(this.palette.textSecondary)
                    .caretColor(this.palette.accent)
                    .backgroundColor(this.palette.pageBg).borderRadius(RADIUS_INPUT).height(42).padding({ left: 12, right: 12 }).width('100%')
                    .onChange((v: string) => { this.serverUrlDraft = v; this.feedbackText = ''; })
                  if (WebDavSyncService.isInsecureHttpUrl(this.serverUrlDraft)) {
                    Text('当前为明文 HTTP 连接，仅建议用于可信局域网 NAS；公网强烈建议使用 HTTPS。')
                      .fontSize(11.5).lineHeight(16).fontColor(this.palette.warning).width('100%')
                  }
                }.width('100%')

                Column({ space: 5 }) {
                  Text('账号 / 用户名').fontSize(12.5).fontColor(this.palette.textSecondary).width('100%')
                  TextInput({ text: this.usernameDraft, placeholder: this.preset === 'jianguoyun' ? '坚果云注册邮箱' : '用户名或邮箱' })
                    .fontSize(14).fontColor(this.palette.textPrimary).placeholderColor(this.palette.textSecondary)
                    .caretColor(this.palette.accent)
                    .backgroundColor(this.palette.pageBg).borderRadius(RADIUS_INPUT).height(42).padding({ left: 12, right: 12 }).width('100%')
                    .onChange((v: string) => { this.usernameDraft = v; this.feedbackText = ''; })
                }.width('100%')

                Column({ space: 5 }) {
                  Row() {
                    Text('密码 / 应用专用密码').fontSize(12.5).fontColor(this.palette.textSecondary).layoutWeight(1)
                    if (this.hasSavedPwd) {
                      Text('系统安全库已加密托管').fontSize(11).fontColor(this.palette.success)
                    }
                  }.width('100%')
                  Row({ space: 6 }) {
                    TextInput({
                      text: this.passwordDraft,
                      placeholder: this.hasSavedPwd ? '已安全保存，留空保持不变' : (this.preset === 'jianguoyun' ? '输入 16 位第三方应用密码' : '输入密码或应用专用密码')
                    })
                      .type(this.showPassword ? InputType.Normal : InputType.Password)
                      .showPasswordIcon(false)
                      .fontSize(14).fontColor(this.palette.textPrimary).placeholderColor(this.palette.textSecondary)
                      .caretColor(this.palette.accent)
                      .backgroundColor(Color.Transparent).height(42).padding({ left: 12, right: 4 }).layoutWeight(1)
                      .onChange((v: string) => { this.passwordDraft = v; this.feedbackText = ''; })
                    if (this.passwordDraft.length > 0) {
                      Button({ type: ButtonType.Circle, stateEffect: true }) {
                        SymbolGlyph(this.showPassword ? $r('sys.symbol.eye_slash') : $r('sys.symbol.eye'))
                          .fontSize(16).fontColor([this.palette.textSecondary])
                      }
                      .width(34).height(34).margin({ right: 4 }).backgroundColor(Color.Transparent)
                      .accessibilityText(this.showPassword ? '隐藏密码' : '显示密码')
                      .onClick(() => { this.showPassword = !this.showPassword; })
                    }
                  }
                  .width('100%').height(42).borderRadius(RADIUS_INPUT).backgroundColor(this.palette.pageBg)
                  .alignItems(VerticalAlign.Center)
                }.width('100%')
              }
              .width('100%').padding(16).borderRadius(RADIUS_CARD)
              .backgroundColor(this.palette.cardBg).border({ width: 0.5, color: this.palette.cardBorder })
              .shadow(this.cardShadow())
            }.width('100%')
          }

          // 4. Primary Action Row
          ListItem() {
            Row({ space: 10 }) {
              Button({ type: ButtonType.Capsule, stateEffect: true }) {
                Row({ space: 6 }) {
                  if (this.isTesting) {
                    LoadingProgress().width(15).height(15).color(this.palette.textPrimary)
                  }
                  Text(this.isTesting ? '检测中...' : '测试连接').fontSize(14).fontWeight(FontWeight.Medium).fontColor(this.palette.textPrimary)
                }.alignItems(VerticalAlign.Center)
              }
              .layoutWeight(1).height(44).backgroundColor(this.palette.chipBg)
              .enabled(!this.isBusy())
              .onClick(() => this.runTestConnection())

              Button({ type: ButtonType.Capsule, stateEffect: true }) {
                Row({ space: 6 }) {
                  if (this.isSyncing) {
                    LoadingProgress().width(15).height(15).color(this.palette.onAccent)
                  }
                  Text(this.isSyncing ? '同步中...' : (this.config.enabled ? '保存并同步' : '启用并同步'))
                    .fontSize(14).fontWeight(FontWeight.Medium).fontColor(this.palette.onAccent)
                }.alignItems(VerticalAlign.Center)
              }
              .layoutWeight(1.3).height(44).backgroundColor(this.palette.accent)
              .enabled(!this.isBusy())
              .onClick(() => this.triggerSaveAndSync('merge'))
            }.width('100%')
          }.margin({ top: 14 })

          // 5. Sync Behavior & Collapsible Recovery Card
          ListItem() {
            Column({ space: 0 }) {
              SectionHeaderRow({
                palette: this.palette,
                title: '同步策略与高级选项',
                sub: '防抖自动同步、远端文件路径与手动恢复',
                topPad: 18
              })
              Column({ space: 0 }) {
                SwitchSettingRow({
                  palette: this.palette,
                  icon: $r('app.media.ic_refresh'),
                  title: '自动双向同步',
                  sub: '书签增删改后自动防抖同步；前台恢复或打开书签时静默 ETag 增量检测',
                  isOn: this.autoSyncDraft,
                  onToggle: (v: boolean) => {
                    this.autoSyncDraft = v;
                    if (this.config.enabled) {
                      this.onToggleAutoSync(v);
                    }
                  }
                })

                Divider().strokeWidth(0.5).color(this.palette.divider).margin({ left: 60, right: 14 })

                Row({ space: 12 }) {
                  Stack({ alignContent: Alignment.Center }) {
                    SymbolGlyph($r('sys.symbol.gearshape')).fontSize(18).fontColor([this.palette.accent])
                  }.width(36).height(36).borderRadius(RADIUS_ICON_BOX).backgroundColor(this.palette.accentSoftBg)
                  Column({ space: 2 }) {
                    Text('路径与数据恢复').fontSize(15).fontWeight(FontWeight.Medium).fontColor(this.palette.textPrimary)
                    Text(this.remotePathDraft.trim() || DEFAULT_WEBDAV_REMOTE_PATH)
                      .fontSize(12).fontColor(this.palette.textSecondary).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
                  }.alignItems(HorizontalAlign.Start).layoutWeight(1)
                  SymbolGlyph(this.showAdvanced ? $r('sys.symbol.chevron_up') : $r('sys.symbol.chevron_down'))
                    .fontSize(15).fontColor([this.palette.textSecondary])
                }
                .width('100%').padding({ left: 14, right: 14, top: 12, bottom: 12 }).alignItems(VerticalAlign.Center)
                .onClick(() => {
                  fireHaptic(HAPTIC_TICK);
                  if (this.showAdvanced) {
                    try { this.getUIContext().getFocusController().clearFocus(); } catch (_e) {}
                  }
                  this.showAdvanced = !this.showAdvanced;
                  this.pendingConfirm = '';
                })

                if (this.showAdvanced) {
                  Column({ space: 12 }) {
                    Divider().strokeWidth(0.5).color(this.palette.divider).margin({ left: 14, right: 14 })
                    Column({ space: 5 }) {
                      Text('云端文件路径（相对服务器根目录）').fontSize(12.5).fontColor(this.palette.textSecondary).width('100%')
                      TextInput({ text: this.remotePathDraft, placeholder: DEFAULT_WEBDAV_REMOTE_PATH })
                        .fontSize(13.5).fontColor(this.palette.textPrimary).placeholderColor(this.palette.textSecondary)
                        .caretColor(this.palette.accent)
                        .backgroundColor(this.palette.pageBg).borderRadius(RADIUS_INPUT).height(40).padding({ left: 12, right: 12 }).width('100%')
                        .onChange((v: string) => { this.remotePathDraft = v; })
                      if (this.serverUrlDraft.trim().length > 8) {
                        Text(`目标地址：${WebDavSyncService.resolveRemoteFileUrl(this.serverUrlDraft, this.remotePathDraft)}`)
                          .fontSize(11).lineHeight(16).fontColor(this.palette.textSecondary)
                          .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%')
                      }
                    }.width('100%').padding({ left: 14, right: 14 })

                    Row({ space: 10 }) {
                      Button('本地覆盖云端', { type: ButtonType.Capsule, stateEffect: true })
                        .layoutWeight(1).height(38).fontSize(13).fontWeight(FontWeight.Medium)
                        .fontColor(this.palette.textPrimary).backgroundColor(this.palette.chipBg)
                        .enabled(!this.isBusy())
                        .onClick(() => { this.pendingConfirm = this.pendingConfirm === 'force_push' ? '' : 'force_push'; })
                      Button('云端覆盖本地', { type: ButtonType.Capsule, stateEffect: true })
                        .layoutWeight(1).height(38).fontSize(13).fontWeight(FontWeight.Medium)
                        .fontColor(this.palette.warning).backgroundColor(this.palette.warningSoftBg)
                        .enabled(!this.isBusy())
                        .onClick(() => { this.pendingConfirm = this.pendingConfirm === 'force_pull' ? '' : 'force_pull'; })
                    }.width('100%').padding({ left: 14, right: 14 })

                    if (this.pendingConfirm === 'force_push') {
                      Column() {
                        this.InlineConfirmCard(
                          '确认用本地书签覆盖云端？',
                          `将直接以本机当前 ${this.bookmarkCount} 条书签覆盖云端备份文件，云端独有书签将被替换。`,
                          '确认覆盖云端',
                          false,
                          () => this.triggerSaveAndSync('force_push')
                        )
                      }.width('100%').padding({ left: 14, right: 14 })
                    } else if (this.pendingConfirm === 'force_pull') {
                      Column() {
                        this.InlineConfirmCard(
                          '确认用云端书签覆盖本机？',
                          `将丢弃本机未上传的书签改动，完全以云端备份替换本机全部 ${this.bookmarkCount} 条书签。`,
                          '确认覆盖本机',
                          true,
                          () => this.triggerSaveAndSync('force_pull')
                        )
                      }.width('100%').padding({ left: 14, right: 14 })
                    }
                  }.width('100%').padding({ bottom: 14 }).transition(inlineRevealTransition(this.reducedMotion))
                }
              }
              .width('100%').borderRadius(RADIUS_CARD)
              .backgroundColor(this.palette.cardBg).border({ width: 0.5, color: this.palette.cardBorder }).clip(true)
              .shadow(this.cardShadow())
            }.width('100%')
          }

          // 6. Disconnect Action (only when configured or password saved, identical to SiteSettingsOverlay reset button)
          if (this.config.enabled || this.hasSavedPwd) {
            ListItem() {
              if (this.pendingConfirm === 'disconnect') {
                this.InlineConfirmCard(
                  '断开 WebDAV 并清除本地凭证？',
                  '将停用书签云同步并从系统安全库删除已保存密码；本机与云端现有书签均不受影响。',
                  '确认断开',
                  true,
                  () => this.runDisconnect()
                )
              } else {
                Button('断开连接并清除本地凭证', { type: ButtonType.Capsule, stateEffect: true })
                  .width('100%').height(42).fontSize(13.5).fontWeight(FontWeight.Medium)
                  .fontColor(this.palette.danger).backgroundColor(this.palette.dangerSoftBg)
                  .enabled(!this.isBusy())
                  .onClick(() => { this.pendingConfirm = 'disconnect'; })
              }
            }.margin({ top: 16 })
          }
        }
        .cachedCount(6)
        .width('100%').height('100%').constraintSize({ maxWidth: this.layout.settingsMaxWidth })
        .padding({
          left: Math.max(this.layout.horizontalPadding, this.windowSafeInsets.safeLeft),
          right: Math.max(this.layout.horizontalPadding, this.windowSafeInsets.safeRight)
        })
        .contentEndOffset(28)
        .scrollBar(BarState.Off).edgeEffect(EdgeEffect.Spring)
        .expandSafeArea([SafeAreaType.SYSTEM], this.windowSafeInsets.isPortraitThreeButton ? [SafeAreaEdge.TOP] : [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
        .onDidScroll(() => this.syncScrollState())
      }.width('100%').height('100%').alignItems(HorizontalAlign.Center)

      OverlayHeader({
        palette: this.palette,
        title: 'WebDAV 书签同步',
        maxWidth: this.layout.settingsMaxWidth,
        translucent: true,
        scrolled: this.isScrolled,
        onClose: () => this.handleBack()
      })
    }
    .width('100%').height('100%').backgroundColor(this.palette.pageBg)
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
    .transition(fullPageTransition(this.reducedMotion))
  }
}
