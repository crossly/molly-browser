import { BrowserPalette, RADIUS_INPUT } from '../theme/BrowserTheme';
import { AppVersion } from '../model/AppVersion';
import { ModalDialogShell } from './OverlayPrimitives';

@Component
export struct PrivacyDialog {
  @StorageProp('windowHeightVp') windowHeightVp: number = 0;
  @Prop palette: BrowserPalette;
  @Prop isFirstLaunch: boolean = true;

  onAgree: () => void = () => {};
  onDisagree: () => void = () => {};
  onDismiss: () => void = () => {};

  private policyScrollMaxHeight(): number {
    return this.windowHeightVp > 0
      ? Math.max(108, Math.min(280, Math.round(this.windowHeightVp * 0.8) - 160))
      : 280;
  }

  build() {
    ModalDialogShell({
      palette: this.palette,
      maxWidth: 400,
      dismissible: !this.isFirstLaunch,
      onDismiss: () => this.onDismiss()
    }) {
      Column({ space: 14 }) {
        Row({ space: 12 }) {
          Image($r('app.media.ic_molly_logo')).width(42).height(42).borderRadius(RADIUS_INPUT).objectFit(ImageFit.Cover).interpolation(ImageInterpolation.High)
          Column({ space: 2 }) {
            Text(`${AppVersion.APP_NAME_ZH}隐私保护指引`).fontSize(17).fontWeight(FontWeight.Bold).fontColor(this.palette.textPrimary)
              .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
            Text(`纯本地运行 · 零账号收集 · ${AppVersion.DISPLAY_VERSION}`).fontSize(12).fontColor(this.palette.accent)
          }.alignItems(HorizontalAlign.Start).layoutWeight(1)
        }.width('100%')

        Scroll() {
          Column({ space: 10 }) {
            Text(`欢迎使用${AppVersion.APP_NAME_ZH}（${AppVersion.APP_NAME_EN} · dev.ricky.molly）。我们高度重视您的个人隐私与数据安全，在您开始浏览前，请阅读以下核心说明：`)
              .fontSize(13).lineHeight(20).fontColor(this.palette.textPrimary)

            this.PolicyBullet('1. 纯本地数据存储与可选云同步', '您的书签、历史记录、自定义快捷导航与浏览器设置默认纯本地保存在本机应用沙盒中，不上传至任何开发者服务器；仅在您主动配置并开启 WebDAV 书签云同步时，书签才会直连同步至您自行指定的 WebDAV 服务器（密码由系统安全库加密托管），您可随时断开并一键清空。')
            this.PolicyBullet('2. 网络访问说明', '本应用仅在您主动访问网页、主动配置 WebDAV 同步、主动添加/更新外部规则订阅或同意本指引后使用网络能力加载内容，未集成任何第三方广告或统计追踪 SDK。')
            this.PolicyBullet('3. 本地传感器与震动', '加速度与手势握持感知仅用于本地识别左右手握持姿态，以自适应调整工具栏与新建按钮位置；震动仅用于下拉刷新、工具栏手势与长按触觉反馈，均不记录或上传任何数据。')
            this.PolicyBullet('4. 网页按需权限说明', '位置信息、摄像头、麦克风、运动传感器与屏幕共享权限默认不申请，仅在您访问的网页主动请求且您明确点击允许后按需启用；您可随时在地址栏站点面板或「设置 → 网站设置」中修改或撤销任意网站权限。')
            this.PolicyBullet('5. 无痕模式与网页净化', '无痕模式下不记录浏览历史，站点权限与规则仅在本次无痕会话内存生效，关闭全部无痕标签自动清理；内置广告与弹窗防护仅在本地执行。')
          }.width('100%').alignItems(HorizontalAlign.Start)
        }.constraintSize({ maxHeight: this.policyScrollMaxHeight() })
          .nestedScroll({ scrollForward: NestedScrollMode.SELF_FIRST, scrollBackward: NestedScrollMode.SELF_FIRST })
          .scrollBar(BarState.Off)

        if (this.isFirstLaunch) {
          Row({ space: 10 }) {
            Button('不同意并退出')
              .height(40).layoutWeight(1).fontSize(14).fontWeight(FontWeight.Medium).fontColor(this.palette.textPrimary)
              .backgroundColor(this.palette.chipBg).borderRadius(20).padding({ left: 10, right: 10 })
              .onClick(() => this.onDisagree())
            Button('同意并继续')
              .height(40).layoutWeight(1).fontSize(14).fontWeight(FontWeight.Medium).fontColor(this.palette.onAccent)
              .backgroundColor(this.palette.accent).borderRadius(20).padding({ left: 10, right: 10 })
              .onClick(() => this.onAgree())
          }.width('100%').padding({ top: 4 })
        } else {
          Button('我知道了')
            .width('100%').height(40).fontSize(14).fontWeight(FontWeight.Medium).fontColor(this.palette.onAccent)
            .backgroundColor(this.palette.accent).borderRadius(20).padding({ left: 16, right: 16 })
            .onClick(() => this.onDismiss())
        }
      }.width('100%')
    }
  }

  @Builder
  private PolicyBullet(title: string, body: string) {
    Column({ space: 2 }) {
      Text(title).fontSize(13).fontWeight(FontWeight.Medium).fontColor(this.palette.textPrimary)
      Text(body).fontSize(12).lineHeight(18).fontColor(this.palette.textSecondary)
    }.width('100%').alignItems(HorizontalAlign.Start)
  }
}
