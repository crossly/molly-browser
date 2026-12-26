import { BrowserPalette, inlineRevealTransition, RADIUS_INPUT, RADIUS_SUBCARD } from '../theme/BrowserTheme';
import { I18n, trLang } from '../theme/I18n';
import { AppVersion } from '../model/AppVersion';
import { AppConfig } from '../model/AppConfig';
import { ModalDialogShell } from './OverlayPrimitives';

@Component
export struct PrivacyDialog {
  @StorageProp('windowHeightVp') windowHeightVp: number = 0;
  @StorageProp('appIsZh') isZh: boolean = I18n.isZh();
  @StorageProp('reducedMotion') reducedMotion: boolean = false;
  @Prop palette: BrowserPalette;
  @Prop isFirstLaunch: boolean = true;
  @State private confirmingWithdraw: boolean = false;
  @State private showFullPolicyInline: boolean = false;

  onAgree: () => void = () => {};
  onDisagree: () => void = () => {};
  onWithdrawConsent: () => void = () => {};
  onOpenOnlinePolicy: () => void = () => {};
  onDismiss: () => void = () => {};

  aboutToAppear(): void {
    this.confirmingWithdraw = false;
    this.showFullPolicyInline = false;
  }

  private t(zh: string, en: string): string {
    return trLang(this.isZh, zh, en);
  }

  private policyScrollMaxHeight(): number {
    return this.windowHeightVp > 0
      ? Math.max(108, Math.min(300, Math.round(this.windowHeightVp * 0.8) - 190))
      : 280;
  }

  build() {
    ModalDialogShell({
      palette: this.palette,
      maxWidth: 400,
      dismissible: !this.isFirstLaunch,
      onDismiss: () => {
        this.confirmingWithdraw = false;
        this.onDismiss();
      }
    }) {
      Column({ space: 13 }) {
        Row({ space: 12 }) {
          Image($r('app.media.ic_molly_logo')).width(42).height(42).borderRadius(RADIUS_INPUT).objectFit(ImageFit.Cover).interpolation(ImageInterpolation.High)
          Column({ space: 2 }) {
            Text(this.t(`${AppVersion.APP_NAME_ZH}隐私保护指引`, `${AppVersion.APP_NAME_EN} Privacy Policy`))
              .fontSize(17).fontWeight(FontWeight.Bold).fontColor(this.palette.textPrimary)
              .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
            Text(this.t(
              `纯本地运行 · 零账号收集 · ${AppVersion.DISPLAY_VERSION}`,
              `Local-first · Zero Account · v${AppVersion.VERSION_NAME}`
            )).fontSize(12).fontColor(this.palette.accent)
          }.alignItems(HorizontalAlign.Start).layoutWeight(1)
        }.width('100%')

        Scroll() {
          Column({ space: 10 }) {
            Text(this.t(
              `欢迎使用${AppVersion.APP_NAME_ZH}（${AppVersion.APP_NAME_EN} · dev.ricky.molly）。开发者：${AppConfig.DEVELOPER_NAME}（联系邮箱：${AppConfig.CONTACT_EMAIL}）。更新日期：${AppConfig.PRIVACY_UPDATED_DATE}。请阅读以下核心说明：`,
              `Welcome to ${AppVersion.APP_NAME_EN} (dev.ricky.molly). Developer: ${AppConfig.DEVELOPER_NAME} (Contact: ${AppConfig.CONTACT_EMAIL}). Effective & Updated: ${AppConfig.PRIVACY_UPDATED_DATE}. Please review how we protect your privacy:`
            )).fontSize(12.5).lineHeight(19).fontColor(this.palette.textPrimary)

            this.PolicyBullet(
              () => this.t('1. 纯本地数据存储与可选云同步', '1. Local-First Storage & Optional WebDAV Sync'),
              () => this.t(
                '您的书签、历史记录、快捷导航与浏览器设置默认纯本地保存在本机应用沙盒中，不上传至任何开发者服务器；仅在您主动配置并开启 WebDAV 书签云同步时，书签才会直连同步至您自行指定的 WebDAV 服务器（密码由系统安全库硬件加密托管），您可随时断开并一键清除。',
                'Your bookmarks, history, shortcuts, and settings stay strictly inside your device sandbox and are never uploaded to developer servers. Only when you explicitly configure WebDAV sync will bookmarks sync directly with your chosen WebDAV server (credentials are encrypted via system Asset Store).'
              )
            )
            this.PolicyBullet(
              () => this.t('2. 网络访问与零追踪声明', '2. Network Access & Zero Tracking'),
              () => this.t(
                '本应用仅在您同意本指引并主动访问网页、配置 WebDAV 同步或更新规则订阅时访问网络，未集成任何第三方广告、统计分析或行为追踪 SDK。',
                'Network access occurs only after your consent and when you browse websites, sync WebDAV, or update filter subscriptions. Molly integrates zero third-party ad, analytics, or telemetry SDKs.'
              )
            )
            this.PolicyBullet(
              () => this.t('3. 本地传感器与触觉反馈', '3. On-Device Sensors & Haptics'),
              () => this.t(
                '加速度与握持手势感知仅在本地用于自适应单手工具栏与按钮方向；震动仅用于手势与长按触觉反馈，均不记录或上传任何数据。',
                'Motion and holding-hand sensors are processed strictly on-device to mirror one-handed toolbar layouts; haptics are used solely for gesture feedback. Zero sensor data is logged or transmitted.'
              )
            )
            this.PolicyBullet(
              () => this.t('4. 网页按需权限说明', '4. On-Demand Website Permissions'),
              () => this.t(
                '位置、摄像头、麦克风与屏幕共享权限默认不申请，仅在您访问的网页主动请求且您明确点击允许后按需启用；您可随时在地址栏站点面板或「设置 → 网站设置」中修改或撤销任意网站权限。',
                'Location, camera, microphone, and screen-capture permissions are never requested at launch. They are requested only when a webpage asks and you explicitly allow them, and can be revoked anytime in Site Info or Settings.'
              )
            )
            this.PolicyBullet(
              () => this.t('5. 无痕模式与端侧 AI 网页净化', '5. Incognito Mode & On-Device AI Shield'),
              () => this.t(
                '无痕模式下不保存浏览历史，站点权限与规则仅在内存生效，关闭全部无痕标签后自动清空；内置 EasyList 与端侧 AI 去广告模型均 100% 本地推理，不向云端发送任何网页内容。',
                'Incognito tabs never write history to disk, keep site rules in memory only, and wipe session state when closed. Both EasyList filters and the on-device AI content blocker run 100% locally with zero cloud upload.'
              )
            )
            this.PolicyBullet(
              () => this.t('6. 您的隐私权利与撤回同意', '6. Your Rights & Withdrawing Consent'),
              () => this.t(
                `您可随时在「设置 → 隐私政策与权限说明」中查看完整政策、撤回授权同意或清除全部本地浏览数据；如有疑问或数据权利诉求，请联系 ${AppConfig.CONTACT_EMAIL}。`,
                `You may review this policy, withdraw consent, or clear all local browsing data anytime in Settings -> Privacy Policy & Permissions. For any privacy inquiries (including GDPR/CCPA requests), contact ${AppConfig.CONTACT_EMAIL}.`
              )
            )

            Row({ space: 6 }) {
              SymbolGlyph($r('sys.symbol.doc_text')).fontSize(14).fontColor([this.palette.accent])
              Text(this.isFirstLaunch
                ? (this.showFullPolicyInline
                  ? this.t('收起完整隐私政策详情', 'Hide Full Privacy Policy Details')
                  : this.t('查看完整隐私政策（无需联网）', 'Read Full Privacy Policy (Offline)'))
                : this.t('查看完整在线隐私政策（HTTPS）', 'View Full Online Privacy Policy (HTTPS)'))
                .fontSize(12.5).fontWeight(FontWeight.Medium).fontColor(this.palette.accent)
                .layoutWeight(1)
              SymbolGlyph(this.isFirstLaunch
                ? (this.showFullPolicyInline ? $r('sys.symbol.chevron_up') : $r('sys.symbol.chevron_down'))
                : $r('sys.symbol.chevron_right')).fontSize(13).fontColor([this.palette.accent])
            }
            .width('100%').padding({ left: 10, right: 10, top: 8, bottom: 8 }).borderRadius(RADIUS_SUBCARD)
            .backgroundColor(this.palette.accentSoftBg)
            .alignItems(VerticalAlign.Center)
            .onClick(() => {
              if (this.isFirstLaunch) {
                this.showFullPolicyInline = !this.showFullPolicyInline;
              } else {
                this.onOpenOnlinePolicy();
              }
            })

            if (this.isFirstLaunch && this.showFullPolicyInline) {
              Column({ space: 6 }) {
                Text(this.t(
                  '完整权限与数据处理清单（离线完整版）：\n• 网络权限（INTERNET）：仅在您同意后用于加载您主动访问的网页、您配置的 WebDAV 服务器或您手动添加的广告过滤规则订阅。\n• 运动与握持传感器（ACCELEROMETER / DETECT_GESTURE / VIBRATE）：纯端侧实时计算单手工具栏方向与震动反馈，绝不存储或传输。\n• 位置 / 摄像头 / 麦克风：默认拒绝，仅在网页请求且经您单次或站点确认后按需授予。\n• 零第三方 SDK：未集成广告、统计分析、崩溃上报、推送或账号 SDK。\n• 数据删除与撤回：您可随时在「设置 → 清除浏览缓存与 Cookie」、书签/历史管理页或「设置 → 隐私政策与权限说明 → 撤回隐私政策同意」行使 GDPR/CCPA 权利。\n• 未成年人保护：本应用不主动收集任何个人身份信息。',
                  'Complete Permissions & Data Handling Summary (Offline Copy):\n• Internet (INTERNET): Used only after consent to load pages you visit, connect to your chosen WebDAV server, or refresh filter lists you subscribe to.\n• Sensors & Haptics (ACCELEROMETER / DETECT_GESTURE / VIBRATE): Processed strictly on-device for adaptive one-handed UI and haptic feedback; never stored or transmitted.\n• Location / Camera / Microphone: Denied by default; requested strictly on demand when a website asks and you explicitly grant permission.\n• Zero Third-Party SDKs: No analytics, advertising, telemetry, crash-reporting, push, or account SDKs.\n• Deletion & Withdrawal Rights (GDPR / CCPA): Clear cookies/cache, bookmarks, history, or withdraw privacy consent anytime in Settings.\n• Children’s Privacy: Molly collects no personal data from anyone, including children.'
                )).fontSize(11.5).lineHeight(17).fontColor(this.palette.textSecondary).width('100%')
                Text(this.t(
                  `在线完整版地址（同意前不自动联网）：${AppConfig.PRIVACY_POLICY_URL}`,
                  `Online HTTPS URL (not loaded before consent): ${AppConfig.PRIVACY_POLICY_URL}`
                )).fontSize(11).lineHeight(16).fontColor(this.palette.textSecondary).width('100%')
                Row() {
                  Button(this.t('复制在线政策链接', 'Copy HTTPS Policy Link'))
                    .height(30).fontSize(11.5).fontWeight(FontWeight.Medium)
                    .fontColor(this.palette.accent).backgroundColor(this.palette.cardBg)
                    .border({ width: 0.6, color: this.palette.cardBorder }).borderRadius(15)
                    .padding({ left: 12, right: 12 })
                    .onClick(() => this.onOpenOnlinePolicy())
                }.width('100%').padding({ top: 2 })
              }
              .width('100%').padding(11).borderRadius(RADIUS_SUBCARD)
              .backgroundColor(this.palette.pageBg).border({ width: 0.5, color: this.palette.divider })
              .transition(inlineRevealTransition(this.reducedMotion))
            }
          }.width('100%').alignItems(HorizontalAlign.Start)
        }.constraintSize({ maxHeight: this.policyScrollMaxHeight() })
          .nestedScroll({ scrollForward: NestedScrollMode.SELF_FIRST, scrollBackward: NestedScrollMode.SELF_FIRST })
          .scrollBar(BarState.Off)

        if (this.isFirstLaunch) {
          Row({ space: 10 }) {
            Button(this.t('不同意并退出', 'Decline & Exit'))
              .height(40).layoutWeight(1).fontSize(14).fontWeight(FontWeight.Medium).fontColor(this.palette.textPrimary)
              .backgroundColor(this.palette.chipBg).borderRadius(20).padding({ left: 10, right: 10 })
              .onClick(() => this.onDisagree())
            Button(this.t('同意并继续', 'Agree & Continue'))
              .height(40).layoutWeight(1).fontSize(14).fontWeight(FontWeight.Medium).fontColor(this.palette.onAccent)
              .backgroundColor(this.palette.accent).borderRadius(20).padding({ left: 10, right: 10 })
              .onClick(() => this.onAgree())
          }.width('100%').padding({ top: 4 })
        } else if (this.confirmingWithdraw) {
          Column({ space: 8 }) {
            Text(this.t(
              '确认撤回隐私政策同意？撤回后将立即停止网页加载与本地传感器，并返回首次授权页面。',
              'Withdraw privacy consent? Web browsing and local sensors will pause immediately and return to the consent screen.'
            )).fontSize(12).lineHeight(17).fontColor(this.palette.danger).width('100%')
            Row({ space: 10 }) {
              Button(this.t('取消', 'Cancel'))
                .height(38).layoutWeight(1).fontSize(13.5).fontWeight(FontWeight.Medium).fontColor(this.palette.textPrimary)
                .backgroundColor(this.palette.chipBg).borderRadius(19)
                .onClick(() => { this.confirmingWithdraw = false; })
              Button(this.t('确认撤回', 'Confirm Withdraw'))
                .height(38).layoutWeight(1).fontSize(13.5).fontWeight(FontWeight.Medium).fontColor(this.palette.onDanger)
                .backgroundColor(this.palette.danger).borderRadius(19)
                .onClick(() => {
                  this.confirmingWithdraw = false;
                  this.onWithdrawConsent();
                })
            }.width('100%')
          }
          .width('100%').padding(12).borderRadius(RADIUS_SUBCARD)
          .backgroundColor(this.palette.dangerSoftBg)
          .transition(inlineRevealTransition(this.reducedMotion))
        } else {
          Column({ space: 8 }) {
            Button(this.t('我知道了', 'Got It'))
              .width('100%').height(40).fontSize(14).fontWeight(FontWeight.Medium).fontColor(this.palette.onAccent)
              .backgroundColor(this.palette.accent).borderRadius(20).padding({ left: 16, right: 16 })
              .onClick(() => this.onDismiss())
            Button(this.t('撤回隐私政策同意', 'Withdraw Privacy Consent'))
              .width('100%').height(36).fontSize(12.5).fontWeight(FontWeight.Medium).fontColor(this.palette.danger)
              .backgroundColor(Color.Transparent).borderRadius(18)
              .onClick(() => { this.confirmingWithdraw = true; })
          }.width('100%')
        }
      }.width('100%')
    }
  }

  @Builder
  private PolicyBullet(titleFn: () => string, bodyFn: () => string) {
    Column({ space: 2 }) {
      Text(titleFn()).fontSize(13).fontWeight(FontWeight.Medium).fontColor(this.palette.textPrimary)
      Text(bodyFn()).fontSize(12).lineHeight(18).fontColor(this.palette.textSecondary)
    }.width('100%').alignItems(HorizontalAlign.Start)
  }
}
