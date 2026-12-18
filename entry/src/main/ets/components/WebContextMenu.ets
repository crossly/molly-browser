import { createDefaultLayoutMetrics, LayoutMetrics } from '../model/LayoutMetrics';
import { BrowserPalette } from '../theme/BrowserTheme';
import { UrlHelper } from '../engine/UrlHelper';
import { BottomSheetShell, ModalDialogShell, SiteFavicon } from './OverlayPrimitives';

export interface WebContextMenuData { linkUrl: string; imageUrl: string; linkText: string; }
export interface WebJsDialogData { kind: 'alert' | 'confirm' | 'prompt'; url: string; message: string; defaultValue: string; }
export interface TabHistoryEntry { title: string; url: string; step: number; }
export interface WebPermissionDialogData { origin: string; resourceDesc: string; }

@Component
struct ContextActionRow {
  @Prop palette: BrowserPalette;
  @Prop icon: Resource;
  @Prop label: string = '';
  @Prop accent: boolean = false;
  @Prop danger: boolean = false;
  onTap: () => void = () => {};

  build() {
    Row({ space: 14 }) {
      Stack({ alignContent: Alignment.Center }) {
        Image(this.icon).width(18).height(18)
          .fillColor(this.danger ? this.palette.danger : (this.accent ? this.palette.accent : this.palette.iconPrimary))
      }.width(34).height(34).borderRadius(10)
        .backgroundColor(this.danger ? this.palette.dangerSoftBg : (this.accent ? this.palette.accentSoftBg : this.palette.chipBg))
      Text(this.label).fontSize(15).fontWeight(FontWeight.Medium)
        .fontColor(this.danger ? this.palette.danger : this.palette.textPrimary).layoutWeight(1)
    }.width('100%').padding({ left: 16, right: 16, top: 12, bottom: 12 }).alignItems(VerticalAlign.Center).onClick(() => this.onTap())
  }
}

@Component
export struct WebContextMenuSheet {
  @Prop palette: BrowserPalette;
  @Prop data: WebContextMenuData = { linkUrl: '', imageUrl: '', linkText: '' };
  @Prop bottomAvoidHeight: number = 16;
  @Prop layout: LayoutMetrics = createDefaultLayoutMetrics();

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
    BottomSheetShell({
      palette: this.palette, bottomAvoidHeight: this.bottomAvoidHeight, maxWidth: this.layout.sheetMaxWidth,
      title: this.headerTitle(), subtitle: this.primaryUrl(), onDismiss: () => this.onDismiss()
    }) {
      Column() {
        if (this.data.linkUrl.length > 0) {
          ContextActionRow({
            palette: this.palette, icon: $r('app.media.ic_add'), label: '在新标签页中打开', accent: true,
            onTap: () => { const u = this.data.linkUrl; this.onDismiss(); this.onOpenForeground(u); }
          })
          ContextActionRow({
            palette: this.palette, icon: $r('app.media.ic_dock_bottom'), label: '在后台标签页中打开',
            onTap: () => { const u = this.data.linkUrl; this.onDismiss(); this.onOpenBackground(u); }
          })
          ContextActionRow({
            palette: this.palette, icon: $r('app.media.ic_incognito'), label: '在无痕标签页中打开',
            onTap: () => { const u = this.data.linkUrl; this.onDismiss(); this.onOpenIncognito(u); }
          })
          ContextActionRow({
            palette: this.palette, icon: $r('app.media.ic_copy'), label: '复制链接地址',
            onTap: () => { const u = this.data.linkUrl; this.onDismiss(); this.onCopyUrl(u); }
          })
        }
        if (this.data.imageUrl.length > 0) {
          if (this.data.linkUrl.length > 0) { Divider().strokeWidth(0.5).color(this.palette.divider).margin({ left: 16, right: 16 }) }
          ContextActionRow({
            palette: this.palette, icon: $r('app.media.ic_globe'), label: '在新标签页中查看图片', accent: this.data.linkUrl.length === 0,
            onTap: () => { const u = this.data.imageUrl; this.onDismiss(); this.onOpenForeground(u); }
          })
          ContextActionRow({
            palette: this.palette, icon: $r('app.media.ic_download'), label: '下载此图片',
            onTap: () => { const u = this.data.imageUrl; this.onDismiss(); this.onDownloadImage(u); }
          })
          ContextActionRow({
            palette: this.palette, icon: $r('app.media.ic_copy'), label: '复制图片链接',
            onTap: () => { const u = this.data.imageUrl; this.onDismiss(); this.onCopyUrl(u); }
          })
        }
      }.width('100%')
    }
  }
}

@Component
export struct WebJsDialogOverlay {
  @Prop palette: BrowserPalette;
  @Prop @Watch('syncDraft') data: WebJsDialogData = { kind: 'alert', url: '', message: '', defaultValue: '' };
  @Prop layout: LayoutMetrics = createDefaultLayoutMetrics();
  @State promptDraft: string = '';

  onConfirm: (value: string) => void = () => {};
  onCancel: () => void = () => {};

  aboutToAppear(): void { this.syncDraft(); }
  private syncDraft(): void { this.promptDraft = this.data.defaultValue; }

  private hostLabel(): string {
    const h = UrlHelper.formatDisplayHost(this.data.url);
    return h.length > 0 ? `${h} 显示` : '网页提示';
  }

  build() {
    ModalDialogShell({
      palette: this.palette, maxWidth: this.layout.sheetMaxWidth,
      onDismiss: () => { if (this.data.kind === 'alert') { this.onConfirm(''); } else { this.onCancel(); } }
    }) {
      Column({ space: 14 }) {
        Text(this.hostLabel()).fontSize(17).fontWeight(FontWeight.Bold).fontColor(this.palette.textPrimary)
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
          if (this.data.kind !== 'alert') {
            Button('取消').layoutWeight(1).height(40).fontSize(14).fontWeight(FontWeight.Medium)
              .fontColor(this.palette.textPrimary).backgroundColor(this.palette.chipBg).borderRadius(20)
              .onClick(() => this.onCancel())
          }
          Button('确定').layoutWeight(1).height(40).fontSize(14).fontWeight(FontWeight.Medium)
            .fontColor(this.palette.onAccent).backgroundColor(this.palette.accent).borderRadius(20)
            .onClick(() => this.onConfirm(this.promptDraft))
        }.width('100%').margin({ top: 2 })
      }.width('100%').alignItems(HorizontalAlign.Start)
    }
  }
}

@Component
export struct TabHistorySheet {
  @Prop palette: BrowserPalette;
  @Prop title: string = '返回历史';
  @Prop entries: TabHistoryEntry[] = [];
  @Prop isIncognito: boolean = false;
  @Prop bottomAvoidHeight: number = 16;
  @Prop layout: LayoutMetrics = createDefaultLayoutMetrics();

  onSelectStep: (step: number) => void = () => {};
  onDismiss: () => void = () => {};

  build() {
    BottomSheetShell({
      palette: this.palette, bottomAvoidHeight: this.bottomAvoidHeight, maxWidth: this.layout.sheetMaxWidth,
      title: this.title, subtitle: `${this.entries.length} 条记录`, onDismiss: () => this.onDismiss()
    }) {
      Column() {
        ForEach(this.entries, (entry: TabHistoryEntry, idx: number) => {
          Column() {
            Row({ space: 12 }) {
              SiteFavicon({
                palette: this.palette, url: entry.url, title: entry.title,
                isIncognito: this.isIncognito, boxSize: 32, iconSize: 19, radius: 9
              })
              Column({ space: 2 }) {
                Text(UrlHelper.displayTitle(entry.title, entry.url, '网页'))
                  .fontSize(14).fontWeight(FontWeight.Medium).fontColor(this.palette.textPrimary)
                  .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
                Text(entry.url).fontSize(11).fontColor(this.palette.textSecondary)
                  .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
              }.alignItems(HorizontalAlign.Start).layoutWeight(1)
            }.width('100%').padding({ left: 16, right: 16, top: 11, bottom: 11 }).alignItems(VerticalAlign.Center)
              .onClick(() => { this.onDismiss(); this.onSelectStep(entry.step); })
            if (idx < this.entries.length - 1) {
              Divider().strokeWidth(0.5).color(this.palette.divider).margin({ left: 58, right: 16 })
            }
          }.width('100%')
        }, (e: TabHistoryEntry, idx: number) => `${e.step}_${idx}_${e.url}`)
      }.width('100%')
    }
  }
}

@Component
export struct TabQuickActionSheet {
  @Prop palette: BrowserPalette;
  @Prop bottomAvoidHeight: number = 16;
  @Prop layout: LayoutMetrics = createDefaultLayoutMetrics();

  onNewTab: () => void = () => {};
  onNewIncognitoTab: () => void = () => {};
  onCloseCurrentTab: () => void = () => {};
  onDismiss: () => void = () => {};

  build() {
    BottomSheetShell({
      palette: this.palette, bottomAvoidHeight: this.bottomAvoidHeight,
      maxWidth: this.layout.sheetMaxWidth, onDismiss: () => this.onDismiss()
    }) {
      Column() {
        ContextActionRow({
          palette: this.palette, icon: $r('app.media.ic_add'), label: '新建标签页', accent: true,
          onTap: () => { this.onDismiss(); this.onNewTab(); }
        })
        ContextActionRow({
          palette: this.palette, icon: $r('app.media.ic_incognito'), label: '新建无痕标签页',
          onTap: () => { this.onDismiss(); this.onNewIncognitoTab(); }
        })
        Divider().strokeWidth(0.5).color(this.palette.divider).margin({ left: 16, right: 16 })
        ContextActionRow({
          palette: this.palette, icon: $r('app.media.ic_close'), label: '关闭当前标签页', danger: true,
          onTap: () => { this.onDismiss(); this.onCloseCurrentTab(); }
        })
      }.width('100%')
    }
  }
}

@Component
export struct WebPermissionOverlay {
  @Prop palette: BrowserPalette;
  @Prop data: WebPermissionDialogData = { origin: '', resourceDesc: '网页权限' };
  @Prop layout: LayoutMetrics = createDefaultLayoutMetrics();

  onAllow: () => void = () => {};
  onDeny: () => void = () => {};

  build() {
    ModalDialogShell({ palette: this.palette, maxWidth: this.layout.sheetMaxWidth, onDismiss: () => this.onDeny() }) {
      Column({ space: 14 }) {
        Row({ space: 10 }) {
          Stack({ alignContent: Alignment.Center }) {
            Image($r('app.media.ic_shield')).width(18).height(18).fillColor(this.palette.accent)
          }.width(36).height(36).borderRadius(18).backgroundColor(this.palette.accentSoftBg)
          Column({ space: 2 }) {
            Text('网站权限请求').fontSize(17).fontWeight(FontWeight.Bold).fontColor(this.palette.textPrimary)
            Text(UrlHelper.formatDisplayHost(this.data.origin) || this.data.origin || '当前网页')
              .fontSize(12).fontColor(this.palette.textSecondary).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          }.alignItems(HorizontalAlign.Start).layoutWeight(1)
        }.width('100%')

        Text(`此网站请求使用：${this.data.resourceDesc}。仅在信任该网站时允许。`)
          .fontSize(14).lineHeight(21).fontColor(this.palette.textSecondary).width('100%')

        Row({ space: 10 }) {
          Button('拒绝').layoutWeight(1).height(40).fontSize(14).fontWeight(FontWeight.Medium)
            .fontColor(this.palette.textPrimary).backgroundColor(this.palette.chipBg).borderRadius(20)
            .onClick(() => this.onDeny())
          Button('仅本次允许').layoutWeight(1).height(40).fontSize(14).fontWeight(FontWeight.Medium)
            .fontColor(this.palette.onAccent).backgroundColor(this.palette.accent).borderRadius(20)
            .onClick(() => this.onAllow())
        }.width('100%').margin({ top: 2 })
      }.width('100%').alignItems(HorizontalAlign.Start)
    }
  }
}
