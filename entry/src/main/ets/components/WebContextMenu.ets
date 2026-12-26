import { createDefaultLayoutMetrics, LayoutMetrics } from '../model/LayoutMetrics';
import { BrowserPalette, fastMotion, MOTION_MICRO, RADIUS_ICON_BOX, RADIUS_INPUT } from '../theme/BrowserTheme';
import { I18n, trLang } from '../theme/I18n';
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
export struct WebContextMenuSheet {
  @StorageProp('appIsZh') isZh: boolean = I18n.isZh();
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

  private t(zh: string, en: string): string { return trLang(this.isZh, zh, en); }

  private runAndDismiss(action: () => void): void {
    if (this.closeSeq > 0) { return; }
    this.closeSeq++;
    action();
  }

  private headerTitle(): string {
    if (this.data.linkText.trim().length > 0) { return this.data.linkText.trim(); }
    if (this.data.linkUrl.length > 0) { return UrlHelper.formatDisplayHost(this.data.linkUrl) || this.t('链接操作', 'Link options'); }
    return this.t('图片操作', 'Image options');
  }

  @Builder private ActionRow(icon: Resource, labelFn: () => string, accentFn: () => boolean, onTap: () => void) {
    Row({ space: 14 }) {
      Stack({ alignContent: Alignment.Center }) {
        Image(icon).width(18).height(18)
          .fillColor(accentFn() ? this.palette.accent : this.palette.iconPrimary)
      }.width(34).height(34).borderRadius(RADIUS_ICON_BOX)
        .backgroundColor(accentFn() ? this.palette.accentSoftBg : this.palette.chipBg)
        .animation(fastMotion(MOTION_MICRO))
      Text(labelFn()).fontSize(15).fontWeight(FontWeight.Medium)
        .fontColor(this.palette.textPrimary).layoutWeight(1)
    }.width('100%').padding({ left: 16, right: 16, top: 12, bottom: 12 }).alignItems(VerticalAlign.Center).onClick(() => onTap())
  }

  build() {
    BottomSheetShell({
      palette: this.palette, maxWidth: this.layout.sheetMaxWidth,
      title: this.headerTitle(), subtitle: this.primaryUrl(), closeSeq: this.closeSeq, onDismiss: () => this.onDismiss()
    }) {
      Column() {
        if (this.data.linkUrl.length > 0) {
          this.ActionRow($r('app.media.ic_add'), () => this.t('在新标签页中打开', 'Open in new tab'), () => true, () => {
            const u = this.data.linkUrl; this.runAndDismiss(() => this.onOpenForeground(u));
          })
          this.ActionRow($r('app.media.ic_dock_bottom'), () => this.t('在后台标签页中打开', 'Open in background tab'), () => false, () => {
            const u = this.data.linkUrl; this.runAndDismiss(() => this.onOpenBackground(u));
          })
          this.ActionRow($r('app.media.ic_incognito'), () => this.t('在无痕标签页中打开', 'Open in incognito tab'), () => false, () => {
            const u = this.data.linkUrl; this.runAndDismiss(() => this.onOpenIncognito(u));
          })
          this.ActionRow($r('app.media.ic_copy'), () => this.t('复制链接地址', 'Copy link address'), () => false, () => {
            const u = this.data.linkUrl; this.runAndDismiss(() => this.onCopyUrl(u));
          })
        }
        if (this.data.imageUrl.length > 0) {
          if (this.data.linkUrl.length > 0) { Divider().strokeWidth(0.5).color(this.palette.divider).margin({ left: 16, right: 16 }) }
          this.ActionRow($r('app.media.ic_globe'), () => this.t('在新标签页中查看图片', 'Open image in new tab'), () => this.data.linkUrl.length === 0, () => {
            const u = this.data.imageUrl; this.runAndDismiss(() => this.onOpenForeground(u));
          })
          this.ActionRow($r('app.media.ic_download'), () => this.t('下载此图片', 'Download image'), () => false, () => {
            const u = this.data.imageUrl; this.runAndDismiss(() => this.onDownloadImage(u));
          })
          this.ActionRow($r('app.media.ic_copy'), () => this.t('复制图片链接', 'Copy image URL'), () => false, () => {
            const u = this.data.imageUrl; this.runAndDismiss(() => this.onCopyUrl(u));
          })
        }
      }.width('100%')
    }
  }
}

@Component
export struct WebJsDialogOverlay {
  @StorageProp('windowHeightVp') windowHeightVp: number = 0;
  @StorageProp('appIsZh') isZh: boolean = I18n.isZh();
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

  private t(zh: string, en: string): string { return trLang(this.isZh, zh, en); }

  private hostLabel(): string {
    const h = UrlHelper.formatDisplayHost(this.data.url);
    return h.length > 0 ? this.t(`${h} 显示`, `${h} says`) : this.t('网页提示', 'Page alert');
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
          TextInput({ text: this.promptDraft, placeholder: this.t('请输入内容...', 'Enter text...') })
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
            Text(this.t('阻止此页面再显示其他对话框', 'Prevent this page from creating additional dialogs'))
              .fontSize(13).fontColor(this.palette.textPrimary).layoutWeight(1)
          }
          .width('100%').padding({ top: 4, bottom: 2 }).alignItems(VerticalAlign.Center)
          .onClick(() => { this.suppressFuture = !this.suppressFuture; })
        }

        Row({ space: 10 }) {
          if (this.data.kind !== 'alert') {
            Button(this.t('取消', 'Cancel')).layoutWeight(1).height(40).fontSize(14).fontWeight(FontWeight.Medium)
              .fontColor(this.palette.textPrimary).backgroundColor(this.palette.chipBg).borderRadius(20)
              .onClick(() => this.runOnce(() => this.onCancel(this.suppressFuture)))
          }
          Button(this.t('确定', 'OK')).layoutWeight(1).height(40).fontSize(14).fontWeight(FontWeight.Medium)
            .fontColor(this.palette.onAccent).backgroundColor(this.palette.accent).borderRadius(20)
            .onClick(() => this.runOnce(() => this.onConfirm(this.promptDraft, this.suppressFuture)))
        }.width('100%').margin({ top: 2 })
      }.width('100%').alignItems(HorizontalAlign.Start)
    }
  }
}

@Component
export struct TabHistorySheet {
  @StorageProp('appIsZh') isZh: boolean = I18n.isZh();
  @Prop palette: BrowserPalette;
  @Prop title: string = '';
  @Prop entries: TabHistoryEntry[] = [];
  @Prop isIncognito: boolean = false;
  @Prop layout: LayoutMetrics = createDefaultLayoutMetrics();

  @State private closeSeq: number = 0;

  onSelectStep: (step: number) => void = () => {};
  onDismiss: () => void = () => {};

  private t(zh: string, en: string): string { return trLang(this.isZh, zh, en); }

  build() {
    BottomSheetShell({
      palette: this.palette, maxWidth: this.layout.sheetMaxWidth,
      title: this.title.length > 0 ? this.title : this.t('返回历史', 'Back History'),
      subtitle: this.t(`${this.entries.length} 条记录`, `${this.entries.length} ${this.entries.length === 1 ? 'item' : 'items'}`),
      closeSeq: this.closeSeq, onDismiss: () => this.onDismiss()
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
                Text(UrlHelper.displayTitle(entry.title, entry.url, this.t('网页', 'Webpage')))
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
  @StorageProp('appIsZh') isZh: boolean = I18n.isZh();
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

  private t(zh: string, en: string): string { return trLang(this.isZh, zh, en); }

  private runAndDismiss(action: () => void): void {
    if (this.closeSeq > 0) { return; }
    this.closeSeq++;
    action();
  }

  @Builder private QuickActionRow(
    iconFn: () => Resource, labelFn: () => string, accentFn: () => boolean, danger: boolean, onTap: () => void
  ) {
    Row({ space: 14 }) {
      Stack({ alignContent: Alignment.Center }) {
        Image(iconFn()).width(18).height(18)
          .fillColor(danger ? this.palette.danger : (accentFn() ? this.palette.accent : this.palette.iconPrimary))
      }.width(34).height(34).borderRadius(RADIUS_ICON_BOX)
        .backgroundColor(danger ? this.palette.dangerSoftBg : (accentFn() ? this.palette.accentSoftBg : this.palette.chipBg))
        .animation(fastMotion(MOTION_MICRO))
      Text(labelFn()).fontSize(15).fontWeight(FontWeight.Medium)
        .fontColor(danger ? this.palette.danger : this.palette.textPrimary).layoutWeight(1)
    }.width('100%').padding({ left: 16, right: 16, top: 12, bottom: 12 }).alignItems(VerticalAlign.Center).onClick(() => onTap())
  }

  build() {
    BottomSheetShell({
      palette: this.palette,
      maxWidth: this.layout.sheetMaxWidth, closeSeq: this.closeSeq, onDismiss: () => this.onDismiss()
    }) {
      Column() {
        this.QuickActionRow(() => $r('app.media.ic_add'), () => this.t('新建标签页', 'New tab'), () => true, false, () => this.runAndDismiss(() => this.onNewTab()))
        this.QuickActionRow(() => $r('app.media.ic_incognito'), () => this.t('新建无痕标签页', 'New incognito tab'), () => false, false, () => this.runAndDismiss(() => this.onNewIncognitoTab()))
        Divider().strokeWidth(0.5).color(this.palette.divider).margin({ left: 16, right: 16 })
        this.QuickActionRow(
          () => this.displayLocked ? $r('app.media.ic_lock_open') : $r('app.media.ic_lock'),
          () => this.displayLocked ? this.t('解锁当前标签页', 'Unlock current tab') : this.t('锁定当前标签页', 'Lock current tab'),
          () => this.displayLocked,
          false,
          () => this.runAndDismiss(() => this.onToggleLockCurrentTab())
        )
        if (!this.displayLocked) {
          this.QuickActionRow(() => $r('app.media.ic_close'), () => this.t('关闭当前标签页', 'Close current tab'), () => false, true, () => this.runAndDismiss(() => this.onCloseCurrentTab()))
        }
      }.width('100%')
    }
  }
}

@Component
export struct WebPermissionOverlay {
  @StorageProp('appIsZh') isZh: boolean = I18n.isZh();
  @Prop palette: BrowserPalette;
  @Prop data: WebPermissionDialogData = {
    origin: '', resourceDesc: '', canRememberAllow: true, isIncognito: false, isSecure: true, queueTotal: 1
  };
  @Prop layout: LayoutMetrics = createDefaultLayoutMetrics();

  onAllowAlways: () => void = () => {};
  onAllowOnce: () => void = () => {};
  onDeny: () => void = () => {};
  private acted: boolean = false;

  aboutToAppear(): void { this.acted = false; }
  private t(zh: string, en: string): string { return trLang(this.isZh, zh, en); }
  private runOnce(fn: () => void): void { if (this.acted) { return; } this.acted = true; fn(); }
  private resolvedResourceDesc(): string {
    return this.data.resourceDesc.length > 0 ? this.data.resourceDesc : this.t('网页权限', 'site permissions');
  }

  build() {
    ModalDialogShell({ palette: this.palette, maxWidth: this.layout.sheetMaxWidth, onDismiss: () => this.runOnce(() => this.onDeny()) }) {
      Column({ space: 14 }) {
        Row({ space: 10 }) {
          Stack({ alignContent: Alignment.Center }) {
            Image($r('app.media.ic_shield')).width(18).height(18).fillColor(this.palette.accent)
          }.width(36).height(36).borderRadius(18).backgroundColor(this.palette.accentSoftBg)
          Column({ space: 2 }) {
            Row({ space: 6 }) {
              Text(this.t('网站权限请求', 'Permission request')).fontSize(17).fontWeight(FontWeight.Bold).fontColor(this.palette.textPrimary)
              if (this.data.queueTotal > 1) {
                Text(this.t(`剩余 ${this.data.queueTotal} 项`, `${this.data.queueTotal} left`)).fontSize(11).fontWeight(FontWeight.Medium)
                  .fontColor(this.palette.accent).padding({ left: 7, right: 7, top: 2, bottom: 2 }).borderRadius(9)
                  .backgroundColor(this.palette.accentSoftBg)
              }
            }.alignItems(VerticalAlign.Center)
            Text(UrlHelper.formatDisplayHost(this.data.origin) || this.data.origin || this.t('当前网页', 'Current site'))
              .fontSize(12).fontColor(this.palette.textSecondary).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          }.alignItems(HorizontalAlign.Start).layoutWeight(1)
        }.width('100%')

        Text(this.t(`此网站请求使用：${this.resolvedResourceDesc()}。仅在信任该网站时允许。`, `This site wants to use ${this.resolvedResourceDesc()}. Allow only if you trust this site.`))
          .fontSize(14).lineHeight(21).fontColor(this.palette.textPrimary).width('100%')

        if (this.data.isIncognito) {
          Text(this.t('无痕模式下不会持久保存权限，关闭无痕标签后自动清除。', 'Permissions are not saved in incognito and clear when all incognito tabs close.'))
            .fontSize(12).lineHeight(17).fontColor(this.palette.textSecondary).width('100%')
        } else if (!this.data.isSecure) {
          Text(this.t('此网站连接未加密（HTTP），仅支持单次授权。', 'Unencrypted HTTP connection. Only one-time permission is allowed.'))
            .fontSize(12).lineHeight(17).fontColor(this.palette.danger).width('100%')
        }

        Column({ space: 8 }) {
          if (this.data.canRememberAllow) {
            Button(this.t('始终允许', 'Always allow'), { type: ButtonType.Capsule, stateEffect: true })
              .width('100%').height(42).fontSize(14).fontWeight(FontWeight.Medium)
              .fontColor(this.palette.onAccent).backgroundColor(this.palette.accent)
              .onClick(() => this.runOnce(() => this.onAllowAlways()))
            Button(this.t('仅本次允许', 'Allow once'), { type: ButtonType.Capsule, stateEffect: true })
              .width('100%').height(40).fontSize(14).fontWeight(FontWeight.Medium)
              .fontColor(this.palette.accent).backgroundColor(this.palette.accentSoftBg)
              .onClick(() => this.runOnce(() => this.onAllowOnce()))
          } else {
            Button(this.t('仅本次允许', 'Allow once'), { type: ButtonType.Capsule, stateEffect: true })
              .width('100%').height(42).fontSize(14).fontWeight(FontWeight.Medium)
              .fontColor(this.palette.onAccent).backgroundColor(this.palette.accent)
              .onClick(() => this.runOnce(() => this.onAllowOnce()))
          }
          Button(this.t('禁止（不再询问）', "Deny (don't ask again)"), { type: ButtonType.Capsule, stateEffect: true })
            .width('100%').height(40).fontSize(14).fontWeight(FontWeight.Medium)
            .fontColor(this.palette.textPrimary).backgroundColor(this.palette.chipBg)
            .onClick(() => this.runOnce(() => this.onDeny()))
        }.width('100%').margin({ top: 2 })
      }.width('100%').alignItems(HorizontalAlign.Start)
    }
  }
}
