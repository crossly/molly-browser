import { BrowserPalette } from '../theme/BrowserTheme';
import { UrlHelper } from '../engine/UrlHelper';

export interface WebContextMenuData {
  linkUrl: string;
  imageUrl: string;
  linkText: string;
}

export interface WebJsDialogData {
  kind: 'alert' | 'confirm' | 'prompt';
  url: string;
  message: string;
  defaultValue: string;
}

export interface TabHistoryEntry {
  title: string;
  url: string;
  step: number;
}

export interface WebPermissionDialogData {
  origin: string;
  resourceDesc: string;
}

@Component
struct ContextActionRow {
  @Prop palette: BrowserPalette;
  @Prop icon: Resource;
  @Prop label: string = '';
  @Prop accent: boolean = false;
  onTap: () => void = () => {};

  build() {
    Row({ space: 14 }) {
      Stack({ alignContent: Alignment.Center }) {
        Image(this.icon).width(18).height(18)
          .fillColor(this.accent ? this.palette.accent : this.palette.iconPrimary)
      }.width(34).height(34).borderRadius(10)
        .backgroundColor(this.accent ? this.palette.accentSoftBg : this.palette.chipBg)
      Text(this.label).fontSize(15).fontWeight(FontWeight.Medium).fontColor(this.palette.textPrimary).layoutWeight(1)
    }
    .width('100%').padding({ left: 16, right: 16, top: 12, bottom: 12 }).alignItems(VerticalAlign.Center)
    .onClick(() => this.onTap())
  }
}

@Component
export struct WebContextMenuSheet {
  @Prop palette: BrowserPalette;
  @Prop data: WebContextMenuData = { linkUrl: '', imageUrl: '', linkText: '' };
  @Prop bottomAvoidHeight: number = 16;

  onDismiss: () => void = () => {};
  onOpenForeground: (url: string) => void = () => {};
  onOpenBackground: (url: string) => void = () => {};
  onOpenIncognito: (url: string) => void = () => {};
  onCopyUrl: (url: string) => void = () => {};
  onDownloadImage: (url: string) => void = () => {};

  private primaryUrl(): string { return this.data.linkUrl.length > 0 ? this.data.linkUrl : this.data.imageUrl; }

  private headerTitle(): string {
    if (this.data.linkText.trim().length > 0) { return this.data.linkText.trim(); }
    if (this.data.linkUrl.length > 0) { return UrlHelper.formatDisplayHost(this.data.linkUrl) || '链接操作'; }
    return '图片操作';
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column().width('100%').height('100%').backgroundColor(this.palette.scrim).onClick(() => this.onDismiss())

      Column() {
        Row() { Column().width(36).height(4).borderRadius(2).backgroundColor(this.palette.divider) }
          .width('100%').justifyContent(FlexAlign.Center).padding({ top: 10, bottom: 6 })

        Column({ space: 3 }) {
          Text(this.headerTitle()).fontSize(15).fontWeight(FontWeight.Bold).fontColor(this.palette.textPrimary)
            .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%')
          Text(this.primaryUrl()).fontSize(12).fontColor(this.palette.textSecondary)
            .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%')
        }.width('100%').padding({ left: 18, right: 18, top: 4, bottom: 12 }).alignItems(HorizontalAlign.Start)

        Divider().strokeWidth(0.5).color(this.palette.divider)

        if (this.data.linkUrl.length > 0) {
          ContextActionRow({
            palette: this.palette, icon: $r('app.media.ic_add'), label: '在新标签页中打开', accent: true,
            onTap: () => { const u = this.data.linkUrl; this.onDismiss(); this.onOpenForeground(u); }
          })
          ContextActionRow({
            palette: this.palette, icon: $r('app.media.ic_dock_bottom'), label: '在后台标签页中打开', accent: false,
            onTap: () => { const u = this.data.linkUrl; this.onDismiss(); this.onOpenBackground(u); }
          })
          ContextActionRow({
            palette: this.palette, icon: $r('app.media.ic_incognito'), label: '在无痕标签页中打开', accent: false,
            onTap: () => { const u = this.data.linkUrl; this.onDismiss(); this.onOpenIncognito(u); }
          })
          ContextActionRow({
            palette: this.palette, icon: $r('app.media.ic_copy'), label: '复制链接地址', accent: false,
            onTap: () => { const u = this.data.linkUrl; this.onDismiss(); this.onCopyUrl(u); }
          })
        }

        if (this.data.imageUrl.length > 0) {
          if (this.data.linkUrl.length > 0) {
            Divider().strokeWidth(0.5).color(this.palette.divider).margin({ left: 16, right: 16 })
          }
          ContextActionRow({
            palette: this.palette, icon: $r('app.media.ic_globe'), label: '在新标签页中查看图片', accent: this.data.linkUrl.length === 0,
            onTap: () => { const u = this.data.imageUrl; this.onDismiss(); this.onOpenForeground(u); }
          })
          ContextActionRow({
            palette: this.palette, icon: $r('app.media.ic_download'), label: '下载此图片', accent: false,
            onTap: () => { const u = this.data.imageUrl; this.onDismiss(); this.onDownloadImage(u); }
          })
          ContextActionRow({
            palette: this.palette, icon: $r('app.media.ic_copy'), label: '复制图片链接', accent: false,
            onTap: () => { const u = this.data.imageUrl; this.onDismiss(); this.onCopyUrl(u); }
          })
        }

        Blank().height(Math.max(12, this.bottomAvoidHeight + 6))
      }
      .width('100%').constraintSize({ maxWidth: 480 })
      .backgroundColor(this.palette.surfaceElevated)
      .borderRadius({ topLeft: 22, topRight: 22, bottomLeft: 0, bottomRight: 0 })
      .border({ width: { top: 0.6 }, color: this.palette.divider })
      .shadow({ radius: 28, color: this.palette.shadowColor, offsetX: 0, offsetY: -6 })
      .transition(TransitionEffect.OPACITY.animation({ duration: 150, curve: Curve.FastOutSlowIn })
        .combine(TransitionEffect.translate({ y: 40 }).animation({ duration: 190, curve: Curve.FastOutSlowIn })))
    }
    .width('100%').height('100%')
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }
}

@Component
export struct WebJsDialogOverlay {
  @Prop palette: BrowserPalette;
  @Prop data: WebJsDialogData = { kind: 'alert', url: '', message: '', defaultValue: '' };
  @State promptDraft: string = '';

  onConfirm: (value: string) => void = () => {};
  onCancel: () => void = () => {};

  aboutToAppear(): void { this.promptDraft = this.data.defaultValue; }

  private hostLabel(): string {
    const h = UrlHelper.formatDisplayHost(this.data.url);
    return h.length > 0 ? `${h} 显示` : '网页提示';
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      Column().width('100%').height('100%').backgroundColor(this.palette.scrim)
        .onClick(() => { if (this.data.kind === 'alert') { this.onConfirm(''); } else { this.onCancel(); } })

      Column({ space: 14 }) {
        Text(this.hostLabel()).fontSize(16).fontWeight(FontWeight.Bold).fontColor(this.palette.textPrimary)
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%')

        Scroll() {
          Text(this.data.message.length > 0 ? this.data.message : ' ').fontSize(14).lineHeight(21)
            .fontColor(this.palette.textSecondary).width('100%')
        }.width('100%').constraintSize({ maxHeight: 220 }).scrollBar(BarState.Auto)

        if (this.data.kind === 'prompt') {
          TextInput({ text: this.promptDraft, placeholder: '请输入内容...' })
            .defaultFocus(true).fontSize(14).fontColor(this.palette.textPrimary)
            .placeholderColor(this.palette.textSecondary).backgroundColor(this.palette.omniboxBg)
            .borderRadius(12).height(42).padding({ left: 12, right: 12 })
            .onChange((v: string) => { this.promptDraft = v; })
            .onSubmit(() => this.onConfirm(this.promptDraft))
        }

        Row({ space: 10 }) {
          Blank()
          if (this.data.kind !== 'alert') {
            Button('取消').height(38).fontSize(14).fontColor(this.palette.textSecondary)
              .backgroundColor(this.palette.chipBg).borderRadius(19).padding({ left: 16, right: 16 })
              .onClick(() => this.onCancel())
          }
          Button('确定').height(38).fontSize(14).fontWeight(FontWeight.Medium).fontColor('#FFFFFF')
            .backgroundColor(this.palette.accent).borderRadius(19).padding({ left: 20, right: 20 })
            .onClick(() => this.onConfirm(this.promptDraft))
        }.width('100%')
      }
      .width('86%').constraintSize({ maxWidth: 380 }).padding(20).borderRadius(22)
      .backgroundColor(this.palette.surfaceElevated).border({ width: 0.6, color: this.palette.divider })
      .shadow({ radius: 28, color: this.palette.shadowColor, offsetX: 0, offsetY: 8 })
      .transition(TransitionEffect.OPACITY.animation({ duration: 150, curve: Curve.FastOutSlowIn })
        .combine(TransitionEffect.scale({ x: 0.94, y: 0.94 }).animation({ duration: 170, curve: Curve.FastOutSlowIn })))
    }
    .width('100%').height('100%')
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }
}

@Component
export struct TabHistorySheet {
  @Prop palette: BrowserPalette;
  @Prop title: string = '返回历史';
  @Prop entries: TabHistoryEntry[] = [];
  @Prop bottomAvoidHeight: number = 16;

  onSelectStep: (step: number) => void = () => {};
  onDismiss: () => void = () => {};

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column().width('100%').height('100%').backgroundColor(this.palette.scrim).onClick(() => this.onDismiss())

      Column() {
        Row() { Column().width(36).height(4).borderRadius(2).backgroundColor(this.palette.divider) }
          .width('100%').justifyContent(FlexAlign.Center).padding({ top: 10, bottom: 6 })

        Row() {
          Text(this.title).fontSize(15).fontWeight(FontWeight.Bold).fontColor(this.palette.textPrimary).layoutWeight(1)
          Text(`${this.entries.length} 条记录`).fontSize(12).fontColor(this.palette.textSecondary)
        }.width('100%').padding({ left: 18, right: 18, top: 4, bottom: 10 }).alignItems(VerticalAlign.Center)

        Divider().strokeWidth(0.5).color(this.palette.divider)

        List() {
          ForEach(this.entries, (entry: TabHistoryEntry) => {
            ListItem() {
              Row({ space: 12 }) {
                Stack({ alignContent: Alignment.Center }) {
                  Image(entry.step < 0 ? $r('app.media.ic_back') : $r('app.media.ic_forward'))
                    .width(15).height(15).fillColor(this.palette.accent)
                }.width(30).height(30).borderRadius(15).backgroundColor(this.palette.accentSoftBg)
                Column({ space: 2 }) {
                  Text(entry.title.length > 0 ? entry.title : UrlHelper.formatDisplayHost(entry.url))
                    .fontSize(14).fontWeight(FontWeight.Medium).fontColor(this.palette.textPrimary)
                    .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
                  Text(entry.url).fontSize(11).fontColor(this.palette.textSecondary)
                    .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
                }.alignItems(HorizontalAlign.Start).layoutWeight(1)
              }.width('100%').padding({ left: 16, right: 16, top: 11, bottom: 11 })
                .onClick(() => { this.onDismiss(); this.onSelectStep(entry.step); })
            }
          }, (e: TabHistoryEntry) => `${e.step}_${e.url}`)
        }.width('100%').constraintSize({ maxHeight: 320 })
          .divider({ strokeWidth: 0.5, color: this.palette.divider, startMargin: 58, endMargin: 16 })

        Blank().height(Math.max(12, this.bottomAvoidHeight + 6))
      }
      .width('100%').constraintSize({ maxWidth: 480 })
      .backgroundColor(this.palette.surfaceElevated)
      .borderRadius({ topLeft: 22, topRight: 22, bottomLeft: 0, bottomRight: 0 })
      .border({ width: { top: 0.6 }, color: this.palette.divider })
      .shadow({ radius: 28, color: this.palette.shadowColor, offsetX: 0, offsetY: -6 })
      .transition(TransitionEffect.OPACITY.animation({ duration: 150, curve: Curve.FastOutSlowIn })
        .combine(TransitionEffect.translate({ y: 40 }).animation({ duration: 190, curve: Curve.FastOutSlowIn })))
    }
    .width('100%').height('100%')
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }
}

@Component
export struct TabQuickActionSheet {
  @Prop palette: BrowserPalette;
  @Prop bottomAvoidHeight: number = 16;

  onNewTab: () => void = () => {};
  onNewIncognitoTab: () => void = () => {};
  onCloseCurrentTab: () => void = () => {};
  onDismiss: () => void = () => {};

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column().width('100%').height('100%').backgroundColor(this.palette.scrim).onClick(() => this.onDismiss())

      Column() {
        Row() { Column().width(36).height(4).borderRadius(2).backgroundColor(this.palette.divider) }
          .width('100%').justifyContent(FlexAlign.Center).padding({ top: 10, bottom: 6 })

        ContextActionRow({
          palette: this.palette, icon: $r('app.media.ic_add'), label: '新建标签页', accent: true,
          onTap: () => { this.onDismiss(); this.onNewTab(); }
        })
        ContextActionRow({
          palette: this.palette, icon: $r('app.media.ic_incognito'), label: '新建无痕标签页', accent: false,
          onTap: () => { this.onDismiss(); this.onNewIncognitoTab(); }
        })
        Divider().strokeWidth(0.5).color(this.palette.divider).margin({ left: 16, right: 16 })
        Row({ space: 14 }) {
          Stack({ alignContent: Alignment.Center }) {
            Image($r('app.media.ic_close')).width(18).height(18).fillColor(this.palette.danger)
          }.width(34).height(34).borderRadius(10).backgroundColor(this.palette.chipBg)
          Text('关闭当前标签页').fontSize(15).fontWeight(FontWeight.Medium).fontColor(this.palette.danger).layoutWeight(1)
        }.width('100%').padding({ left: 16, right: 16, top: 12, bottom: 12 }).alignItems(VerticalAlign.Center)
          .onClick(() => { this.onDismiss(); this.onCloseCurrentTab(); })

        Blank().height(Math.max(12, this.bottomAvoidHeight + 6))
      }
      .width('100%').constraintSize({ maxWidth: 440 })
      .backgroundColor(this.palette.surfaceElevated)
      .borderRadius({ topLeft: 22, topRight: 22, bottomLeft: 0, bottomRight: 0 })
      .border({ width: { top: 0.6 }, color: this.palette.divider })
      .shadow({ radius: 28, color: this.palette.shadowColor, offsetX: 0, offsetY: -6 })
      .transition(TransitionEffect.OPACITY.animation({ duration: 150, curve: Curve.FastOutSlowIn })
        .combine(TransitionEffect.translate({ y: 40 }).animation({ duration: 190, curve: Curve.FastOutSlowIn })))
    }
    .width('100%').height('100%')
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }
}

@Component
export struct WebPermissionOverlay {
  @Prop palette: BrowserPalette;
  @Prop data: WebPermissionDialogData = { origin: '', resourceDesc: '网页权限' };

  onAllow: () => void = () => {};
  onDeny: () => void = () => {};

  build() {
    Stack({ alignContent: Alignment.Center }) {
      Column().width('100%').height('100%').backgroundColor(this.palette.scrim).onClick(() => this.onDeny())

      Column({ space: 14 }) {
        Row({ space: 10 }) {
          Stack({ alignContent: Alignment.Center }) {
            Image($r('app.media.ic_shield')).width(18).height(18).fillColor(this.palette.accent)
          }.width(36).height(36).borderRadius(18).backgroundColor(this.palette.accentSoftBg)
          Column({ space: 2 }) {
            Text('网站权限请求').fontSize(16).fontWeight(FontWeight.Bold).fontColor(this.palette.textPrimary)
            Text(UrlHelper.formatDisplayHost(this.data.origin) || this.data.origin || '当前网页')
              .fontSize(12).fontColor(this.palette.textSecondary).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          }.alignItems(HorizontalAlign.Start).layoutWeight(1)
        }.width('100%')

        Text(`此网站请求使用：${this.data.resourceDesc}。仅在信任该网站时允许。`)
          .fontSize(14).lineHeight(21).fontColor(this.palette.textSecondary).width('100%')

        Row({ space: 10 }) {
          Button('拒绝').height(40).layoutWeight(1).fontSize(14).fontColor(this.palette.textSecondary)
            .backgroundColor(this.palette.chipBg).borderRadius(20).onClick(() => this.onDeny())
          Button('仅本次允许').height(40).layoutWeight(1).fontSize(14).fontWeight(FontWeight.Medium).fontColor('#FFFFFF')
            .backgroundColor(this.palette.accent).borderRadius(20).onClick(() => this.onAllow())
        }.width('100%')
      }
      .width('86%').constraintSize({ maxWidth: 380 }).padding(20).borderRadius(22)
      .backgroundColor(this.palette.surfaceElevated).border({ width: 0.6, color: this.palette.divider })
      .shadow({ radius: 28, color: this.palette.shadowColor, offsetX: 0, offsetY: 8 })
      .transition(TransitionEffect.OPACITY.animation({ duration: 150, curve: Curve.FastOutSlowIn })
        .combine(TransitionEffect.scale({ x: 0.94, y: 0.94 }).animation({ duration: 170, curve: Curve.FastOutSlowIn })))
    }
    .width('100%').height('100%')
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }
}
