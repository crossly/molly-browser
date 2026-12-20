import { createDefaultLayoutMetrics, LayoutMetrics } from '../model/LayoutMetrics';
import { BrowserPalette, fastMotion, MOTION_MICRO, RADIUS_ICON_BOX, RADIUS_INPUT } from '../theme/BrowserTheme';
import { UrlHelper } from '../engine/UrlHelper';
import { BottomSheetShell, ModalDialogShell, SiteFavicon } from './OverlayPrimitives';

export interface WebContextMenuData { linkUrl: string; imageUrl: string; linkText: string; }
export interface WebJsDialogData { kind: 'alert' | 'confirm' | 'prompt'; url: string; message: string; defaultValue: string; canSuppress?: boolean; }
export interface TabHistoryEntry { title: string; url: string; step: number; }
export interface WebPermissionDialogData {
  origin: string;
  resourceDesc: string;
  canRememberAllow: boolean;
  isIncognito: boolean;
  isSecure: boolean;
  queueTotal: number;
}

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
      }.width(34).height(34).borderRadius(RADIUS_ICON_BOX)
        .backgroundColor(this.danger ? this.palette.dangerSoftBg : (this.accent ? this.palette.accentSoftBg : this.palette.chipBg))
        .animation(fastMotion(MOTION_MICRO))
      Text(this.label).fontSize(15).fontWeight(FontWeight.Medium)
        .fontColor(this.danger ? this.palette.danger : this.palette.textPrimary).layoutWeight(1)
    }.width('100%').padding({ left: 16, right: 16, top: 12, bottom: 12 }).alignItems(VerticalAlign.Center).onClick(() => this.onTap())
  }
}

@Component
export struct WebContextMenuSheet {
  @Prop palette: BrowserPalette;
  @Prop data: WebContextMenuData = { linkUrl: '', imageUrl: '', linkText: '' };
  @Prop layout: LayoutMetrics = createDefaultLayoutMetrics();

  onDismiss: () => void = () => {};
  onOpenForeground: (url: string) => void = () => {};
  onOpenBackground: (url: string) => void = () => {};
  onOpenIncognito: (url: string) => void = () => {};
  onCopyUrl: (url: string) => void = () => {};
  onDownloadImage: (url: string) => void = () => {};

  private primaryUrl(): string { return this.data.linkUrl.length > 0 ? this.data.linkUrl : this.data.imageUrl; }

  @State private closeSeq: number = 0;

  private runAndDismiss(action: () => void): void {
    if (this.closeSeq > 0) { return; }
    this.closeSeq++;
    action();
  }

  private headerTitle(): string {
    if (this.data.linkText.trim().length > 0) { return this.data.linkText.trim(); }
    if (this.data.linkUrl.length > 0) { return UrlHelper.formatDisplayHost(this.data.linkUrl) || '链接操作'; }
    return '图片操作';
  }

  build() {
    BottomSheetShell({
      palette: this.palette, maxWidth: this.layout.sheetMaxWidth,
      title: this.headerTitle(), subtitle: this.primaryUrl(), closeSeq: this.closeSeq, onDismiss: () => this.onDismiss()
    }) {
      Column() {
        if (this.data.linkUrl.length > 0) {
          ContextActionRow({
            palette: this.palette, icon: $r('app.media.ic_add'), label: '在新标签页中打开', accent: true,
            onTap: () => { const u = this.data.linkUrl; this.runAndDismiss(() => this.onOpenForeground(u)); }
          })
          ContextActionRow({
            palette: this.palette, icon: $r('app.media.ic_dock_bottom'), label: '在后台标签页中打开',
            onTap: () => { const u = this.data.linkUrl; this.runAndDismiss(() => this.onOpenBackground(u)); }
          })
          ContextActionRow({
            palette: this.palette, icon: $r('app.media.ic_incognito'), label: '在无痕标签页中打开',
            onTap: () => { const u = this.data.linkUrl; this.runAndDismiss(() => this.onOpenIncognito(u)); }
          })
          ContextActionRow({
            palette: this.palette, icon: $r('app.media.ic_copy'), label: '复制链接地址',
            onTap: () => { const u = this.data.linkUrl; this.runAndDismiss(() => this.onCopyUrl(u)); }
          })
        }
        if (this.data.imageUrl.length > 0) {
          if (this.data.linkUrl.length > 0) { Divider().strokeWidth(0.5).color(this.palette.divider).margin({ left: 16, right: 16 }) }
          ContextActionRow({
            palette: this.palette, icon: $r('app.media.ic_globe'), label: '在新标签页中查看图片', accent: this.data.linkUrl.length === 0,
            onTap: () => { const u = this.data.imageUrl; this.runAndDismiss(() => this.onOpenForeground(u)); }
          })
          ContextActionRow({
            palette: this.palette, icon: $r('app.media.ic_download'), label: '下载此图片',
            onTap: () => { const u = this.data.imageUrl; this.runAndDismiss(() => this.onDownloadImage(u)); }
          })
          ContextActionRow({
            palette: this.palette, icon: $r('app.media.ic_copy'), label: '复制图片链接',
            onTap: () => { const u = this.data.imageUrl; this.runAndDismiss(() => this.onCopyUrl(u)); }
          })
        }
      }.width('100%')
    }
  }
}

@Component
export struct WebJsDialogOverlay {
  @StorageProp('windowHeightVp') windowHeightVp: number = 0;
  @Prop palette: BrowserPalette;
  @Prop @Watch('syncDraft') data: WebJsDialogData = { kind: 'alert', url: '', message: '', defaultValue: '', canSuppress: false };
  @Prop layout: LayoutMetrics = createDefaultLayoutMetrics();
  @State promptDraft: string = '';
  @State suppressFuture: boolean = false;
  private acted: boolean = false;

  onConfirm: (value: string, suppress: boolean) => void = () => {};
  onCancel: (suppress: boolean) => void = () => {};

  aboutToAppear(): void { this.acted = false; this.syncDraft(); }
  private syncDraft(): void { this.promptDraft = this.data.defaultValue; this.suppressFuture = false; }
  private runOnce(fn: () => void): void { if (this.acted) { return; } this.acted = true; fn(); }

  private messageScrollMaxHeight(): number {
    return this.windowHeightVp > 0
      ? Math.max(88, Math.min(220, Math.round(this.windowHeightVp * 0.8) - 180))
      : 220;
  }

  private hostLabel(): string {
    const h = UrlHelper.formatDisplayHost(this.data.url);
    return h.length > 0 ? `${h} 显示` : '网页提示';
  }

  build() {
    ModalDialogShell({
      palette: this.palette, maxWidth: this.layout.sheetMaxWidth,
      onDismiss: () => this.runOnce(() => {
        if (this.data.kind === 'alert') { this.onConfirm('', this.suppressFuture); } else { this.onCancel(this.suppressFuture); }
      })
    }) {
      Column({ space: 14 }) {
        Text(this.hostLabel()).fontSize(17).fontWeight(FontWeight.Bold).fontColor(this.palette.textPrimary)
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%')

        Scroll() {
          Text(this.data.message.length > 0 ? this.data.message : ' ').fontSize(14).lineHeight(21)
            .fontColor(this.palette.textSecondary).width('100%')
        }.width('100%').constraintSize({ maxHeight: this.messageScrollMaxHeight() })
          .nestedScroll({ scrollForward: NestedScrollMode.SELF_FIRST, scrollBackward: NestedScrollMode.SELF_FIRST })
          .scrollBar(BarState.Auto)

        if (this.data.kind === 'prompt') {
          TextInput({ text: this.promptDraft, placeholder: '请输入内容...' })
            .defaultFocus(true).fontSize(14).fontColor(this.palette.textPrimary)
            .placeholderColor(this.palette.textSecondary).backgroundColor(this.palette.omniboxBg)
            .borderRadius(RADIUS_INPUT).height(42).padding({ left: 12, right: 12 })
            .onChange((v: string) => { this.promptDraft = v; })
            .onSubmit(() => this.runOnce(() => this.onConfirm(this.promptDraft, this.suppressFuture)))
        }

        if (this.data.canSuppress) {
          Row({ space: 10 }) {
            Toggle({ type: ToggleType.Checkbox, isOn: this.suppressFuture })
              .selectedColor(this.palette.accent).width(20).height(20)
              .onChange((checked: boolean) => { this.suppressFuture = checked; })
            Text('阻止此页面再显示其他对话框')
              .fontSize(13).fontColor(this.palette.textPrimary).layoutWeight(1)
          }
          .width('100%').padding({ top: 4, bottom: 2 }).alignItems(VerticalAlign.Center)
          .onClick(() => { this.suppressFuture = !this.suppressFuture; })
        }

        Row({ space: 10 }) {
          if (this.data.kind !== 'alert') {
            Button('取消').layoutWeight(1).height(40).fontSize(14).fontWeight(FontWeight.Medium)
              .fontColor(this.palette.textPrimary).backgroundColor(this.palette.chipBg).borderRadius(20)
              .onClick(() => this.runOnce(() => this.onCancel(this.suppressFuture)))
          }
          Button('确定').layoutWeight(1).height(40).fontSize(14).fontWeight(FontWeight.Medium)
            .fontColor(this.palette.onAccent).backgroundColor(this.palette.accent).borderRadius(20)
            .onClick(() => this.runOnce(() => this.onConfirm(this.promptDraft, this.suppressFuture)))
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
  @Prop layout: LayoutMetrics = createDefaultLayoutMetrics();

  @State private closeSeq: number = 0;

  onSelectStep: (step: number) => void = () => {};
  onDismiss: () => void = () => {};

  build() {
    BottomSheetShell({
      palette: this.palette, maxWidth: this.layout.sheetMaxWidth,
      title: this.title, subtitle: `${this.entries.length} 条记录`, closeSeq: this.closeSeq, onDismiss: () => this.onDismiss()
    }) {
      Column() {
        ForEach(this.entries, (entry: TabHistoryEntry, idx: number) => {
          Column() {
            Row({ space: 12 }) {
              SiteFavicon({
                palette: this.palette, url: entry.url, title: entry.title,
                isIncognito: this.isIncognito, boxSize: 32, iconSize: 19, radius: RADIUS_ICON_BOX
              })
              Column({ space: 2 }) {
                Text(UrlHelper.displayTitle(entry.title, entry.url, '网页'))
                  .fontSize(14).fontWeight(FontWeight.Medium).fontColor(this.palette.textPrimary)
                  .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
                Text(entry.url).fontSize(11).fontColor(this.palette.textSecondary)
                  .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
              }.alignItems(HorizontalAlign.Start).layoutWeight(1)
            }.width('100%').padding({ left: 16, right: 16, top: 11, bottom: 11 }).alignItems(VerticalAlign.Center)
              .onClick(() => { if (this.closeSeq > 0) { return; } this.closeSeq++; this.onSelectStep(entry.step); })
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
  @Prop layout: LayoutMetrics = createDefaultLayoutMetrics();
  @Prop @Watch('syncLockState') isCurrentTabLocked: boolean = false;

  @State private displayLocked: boolean = false;
  @State private closeSeq: number = 0;

  onNewTab: () => void = () => {};
  onNewIncognitoTab: () => void = () => {};
  onToggleLockCurrentTab: () => void = () => {};
  onCloseCurrentTab: () => void = () => {};
  onDismiss: () => void = () => {};

  aboutToAppear(): void { this.displayLocked = this.isCurrentTabLocked; }
  private syncLockState(): void {
    // Freeze lock-row visibility during slide-down dismissal to prevent FIT_CONTENT height jump.
    if (this.closeSeq > 0) { return; }
    this.displayLocked = this.isCurrentTabLocked;
  }

  private runAndDismiss(action: () => void): void {
    if (this.closeSeq > 0) { return; }
    this.closeSeq++;
    action();
  }

  build() {
    BottomSheetShell({
      palette: this.palette,
      maxWidth: this.layout.sheetMaxWidth, closeSeq: this.closeSeq, onDismiss: () => this.onDismiss()
    }) {
      Column() {
        ContextActionRow({
          palette: this.palette, icon: $r('app.media.ic_add'), label: '新建标签页', accent: true,
          onTap: () => this.runAndDismiss(() => this.onNewTab())
        })
        ContextActionRow({
          palette: this.palette, icon: $r('app.media.ic_incognito'), label: '新建无痕标签页',
          onTap: () => this.runAndDismiss(() => this.onNewIncognitoTab())
        })
        Divider().strokeWidth(0.5).color(this.palette.divider).margin({ left: 16, right: 16 })
        ContextActionRow({
          palette: this.palette,
          icon: this.displayLocked ? $r('app.media.ic_lock_open') : $r('app.media.ic_lock'),
          label: this.displayLocked ? '解锁当前标签页' : '锁定当前标签页',
          accent: this.displayLocked,
          onTap: () => this.runAndDismiss(() => this.onToggleLockCurrentTab())
        })
        if (!this.displayLocked) {
          ContextActionRow({
            palette: this.palette, icon: $r('app.media.ic_close'), label: '关闭当前标签页', danger: true,
            onTap: () => this.runAndDismiss(() => this.onCloseCurrentTab())
          })
        }
      }.width('100%')
    }
  }
}

@Component
export struct WebPermissionOverlay {
  @Prop palette: BrowserPalette;
  @Prop data: WebPermissionDialogData = {
    origin: '', resourceDesc: '网页权限', canRememberAllow: true, isIncognito: false, isSecure: true, queueTotal: 1
  };
  @Prop layout: LayoutMetrics = createDefaultLayoutMetrics();

  onAllowAlways: () => void = () => {};
  onAllowOnce: () => void = () => {};
  onDeny: () => void = () => {};
  private acted: boolean = false;

  aboutToAppear(): void { this.acted = false; }
  private runOnce(fn: () => void): void { if (this.acted) { return; } this.acted = true; fn(); }

  build() {
    ModalDialogShell({ palette: this.palette, maxWidth: this.layout.sheetMaxWidth, onDismiss: () => this.runOnce(() => this.onDeny()) }) {
      Column({ space: 14 }) {
        Row({ space: 10 }) {
          Stack({ alignContent: Alignment.Center }) {
            Image($r('app.media.ic_shield')).width(18).height(18).fillColor(this.palette.accent)
          }.width(36).height(36).borderRadius(18).backgroundColor(this.palette.accentSoftBg)
          Column({ space: 2 }) {
            Row({ space: 6 }) {
              Text('网站权限请求').fontSize(17).fontWeight(FontWeight.Bold).fontColor(this.palette.textPrimary)
              if (this.data.queueTotal > 1) {
                Text(`剩余 ${this.data.queueTotal} 项`).fontSize(11).fontWeight(FontWeight.Medium)
                  .fontColor(this.palette.accent).padding({ left: 7, right: 7, top: 2, bottom: 2 }).borderRadius(9)
                  .backgroundColor(this.palette.accentSoftBg)
              }
            }.alignItems(VerticalAlign.Center)
            Text(UrlHelper.formatDisplayHost(this.data.origin) || this.data.origin || '当前网页')
              .fontSize(12).fontColor(this.palette.textSecondary).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          }.alignItems(HorizontalAlign.Start).layoutWeight(1)
        }.width('100%')

        Text(`此网站请求使用：${this.data.resourceDesc}。仅在信任该网站时允许。`)
          .fontSize(14).lineHeight(21).fontColor(this.palette.textPrimary).width('100%')

        if (this.data.isIncognito) {
          Text('无痕模式下不会持久保存权限，关闭无痕标签后自动清除。')
            .fontSize(12).lineHeight(17).fontColor(this.palette.textSecondary).width('100%')
        } else if (!this.data.isSecure) {
          Text('此网站连接未加密（HTTP），仅支持单次授权。')
            .fontSize(12).lineHeight(17).fontColor(this.palette.danger).width('100%')
        }

        Column({ space: 8 }) {
          if (this.data.canRememberAllow) {
            Button('始终允许', { type: ButtonType.Capsule, stateEffect: true })
              .width('100%').height(42).fontSize(14).fontWeight(FontWeight.Medium)
              .fontColor(this.palette.onAccent).backgroundColor(this.palette.accent)
              .onClick(() => this.runOnce(() => this.onAllowAlways()))
            Button('仅本次允许', { type: ButtonType.Capsule, stateEffect: true })
              .width('100%').height(40).fontSize(14).fontWeight(FontWeight.Medium)
              .fontColor(this.palette.accent).backgroundColor(this.palette.accentSoftBg)
              .onClick(() => this.runOnce(() => this.onAllowOnce()))
          } else {
            Button('仅本次允许', { type: ButtonType.Capsule, stateEffect: true })
              .width('100%').height(42).fontSize(14).fontWeight(FontWeight.Medium)
              .fontColor(this.palette.onAccent).backgroundColor(this.palette.accent)
              .onClick(() => this.runOnce(() => this.onAllowOnce()))
          }
          Button('禁止（不再询问）', { type: ButtonType.Capsule, stateEffect: true })
            .width('100%').height(40).fontSize(14).fontWeight(FontWeight.Medium)
            .fontColor(this.palette.textPrimary).backgroundColor(this.palette.chipBg)
            .onClick(() => this.runOnce(() => this.onDeny()))
        }.width('100%').margin({ top: 2 })
      }.width('100%').alignItems(HorizontalAlign.Start)
    }
  }
}
