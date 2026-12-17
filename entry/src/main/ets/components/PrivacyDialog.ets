import { BrowserPalette } from '../theme/BrowserTheme';
import { AppVersion } from '../model/AppVersion';

@Component
export struct PrivacyDialog {
  @Prop palette: BrowserPalette;
  @Prop isFirstLaunch: boolean = true;

  onAgree: () => void = () => {};
  onDisagree: () => void = () => {};
  onDismiss: () => void = () => {};

  build() {
    Column() {
      Column({ space: 14 }) {
        Row({ space: 12 }) {
          Image($r('app.media.ic_molly_logo')).width(42).height(42).borderRadius(12)
          Column({ space: 2 }) {
            Text(`${AppVersion.APP_NAME_ZH}隐私保护指引`).fontSize(17).fontWeight(FontWeight.Bold).fontColor(this.palette.textPrimary)
            Text(`纯本地运行 · 零账号收集 · ${AppVersion.DISPLAY_VERSION}`).fontSize(12).fontColor(this.palette.accent)
          }.alignItems(HorizontalAlign.Start).layoutWeight(1)
        }.width('100%')

        Scroll() {
          Column({ space: 10 }) {
            Text(`欢迎使用${AppVersion.APP_NAME_ZH}（${AppVersion.APP_NAME_EN} · dev.ricky.molly）。我们高度重视您的个人隐私与数据安全，在您开始浏览前，请阅读以下核心说明：`)
              .fontSize(13).lineHeight(20).fontColor(this.palette.textPrimary)

            this.PolicyBullet('1. 纯本地数据存储', '您的书签、历史记录、自定义快捷导航与浏览器设置仅加密/本地保存在本机应用沙盒中，绝不上传至任何服务器，您可随时在设置中一键清空。')
            this.PolicyBullet('2. 网络访问说明', '本应用仅在您主动访问网页或同意本指引后使用网络能力加载网页内容，未集成任何第三方广告或统计追踪 SDK。')
            this.PolicyBullet('3. 本地传感器与震动', '加速度与手势握持感知仅用于本地识别左右手握持姿态，以自适应调整工具栏与新建按钮位置；震动仅用于下拉刷新触发反馈，均不记录或上传任何数据。')
            this.PolicyBullet('4. 无痕模式与网页净化', '无痕模式下不记录浏览历史，关闭全部无痕标签自动清理无痕 Cookie；内置追踪防护仅在本地过滤常见追踪脚本。')
          }.width('100%').alignItems(HorizontalAlign.Start)
        }.constraintSize({ maxHeight: 280 }).scrollBar(BarState.Off)

        if (this.isFirstLaunch) {
          Row({ space: 10 }) {
            Button('不同意并退出')
              .height(42).layoutWeight(1).fontSize(14).fontColor(this.palette.textSecondary)
              .backgroundColor(this.palette.chipBg).borderRadius(21)
              .onClick(() => this.onDisagree())
            Button('同意并继续')
              .height(42).layoutWeight(1).fontSize(14).fontWeight(FontWeight.Medium).fontColor('#FFFFFF')
              .backgroundColor(this.palette.accent).borderRadius(21)
              .onClick(() => this.onAgree())
          }.width('100%').padding({ top: 4 })
        } else {
          Button('我知道了')
            .width('100%').height(42).fontSize(14).fontWeight(FontWeight.Medium).fontColor('#FFFFFF')
            .backgroundColor(this.palette.accent).borderRadius(21)
            .onClick(() => this.onDismiss())
        }
      }
      .width('88%').constraintSize({ maxWidth: 400 }).padding(20).borderRadius(22)
      .backgroundColor(this.palette.surfaceElevated)
      .border({ width: 0.6, color: this.palette.divider })
      .shadow({ radius: 28, color: this.palette.shadowColor, offsetX: 0, offsetY: 10 })
      .onClick(() => {})
    }
    .width('100%').height('100%')
    .justifyContent(FlexAlign.Center).alignItems(HorizontalAlign.Center)
    .backgroundColor(this.palette.scrim)
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
    .onClick(() => { if (!this.isFirstLaunch) { this.onDismiss(); } })
  }

  @Builder
  private PolicyBullet(title: string, body: string) {
    Column({ space: 2 }) {
      Text(title).fontSize(13).fontWeight(FontWeight.Medium).fontColor(this.palette.textPrimary)
      Text(body).fontSize(12).lineHeight(18).fontColor(this.palette.textSecondary)
    }.width('100%').alignItems(HorizontalAlign.Start)
  }
}
