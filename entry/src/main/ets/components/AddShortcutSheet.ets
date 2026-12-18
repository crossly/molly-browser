import { BookmarkItem, QuickShortcut } from '../model/BrowserTypes';
import { createDefaultLayoutMetrics, LayoutMetrics } from '../model/LayoutMetrics';
import { BrowserPalette, fireHaptic, HAPTIC_TICK, MOTION_MICRO } from '../theme/BrowserTheme';
import { UrlHelper } from '../engine/UrlHelper';
import { ShortcutService } from '../services/ShortcutService';
import { BottomSheetShell, EmptyStateView, SearchFilterBar, SiteFavicon } from './OverlayPrimitives';

@Component
struct BookmarkPickRow {
  @Consume('asPalette') palette: BrowserPalette;
  @Consume('asShortcutKeySet') shortcutKeys: string;
  @Prop item: BookmarkItem;
  onToggle: (item: BookmarkItem, currentlyAdded: boolean) => void = () => {};

  private isAdded(): boolean {
    const k = ShortcutService.canonicalKey(this.item.url);
    return k.length > 0 && this.shortcutKeys.indexOf(`\n${k}\n`) >= 0;
  }

  private subtitleText(): string {
    const host = UrlHelper.formatDisplayHost(this.item.url) || this.item.url;
    return this.item.folder && this.item.folder.length > 0 ? `${this.item.folder} · ${host}` : host;
  }

  build() {
    Row({ space: 10 }) {
      SiteFavicon({ palette: this.palette, url: this.item.url, title: this.item.title, boxSize: 36, iconSize: 22, radius: 18, solidMonogramBg: true })
      Column({ space: 2 }) {
        Text(UrlHelper.displayTitle(this.item.title, this.item.url, this.item.url))
          .fontSize(14.5).fontWeight(FontWeight.Medium).fontColor(this.palette.textPrimary)
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(this.subtitleText())
          .fontSize(11.5).fontColor(this.palette.textSecondary)
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
      }.alignItems(HorizontalAlign.Start).layoutWeight(1)

      Button(this.isAdded() ? '已添加' : '添加', { type: ButtonType.Capsule, stateEffect: true })
        .height(30).fontSize(12.5).fontWeight(FontWeight.Medium)
        .fontColor(this.isAdded() ? this.palette.success : this.palette.accent)
        .backgroundColor(this.isAdded() ? this.palette.successSoftBg : this.palette.accentSoftBg)
        .padding({ left: 13, right: 13 })
        .animation({ duration: MOTION_MICRO, curve: Curve.FastOutSlowIn })
        .onClick(() => {
          fireHaptic(HAPTIC_TICK);
          this.onToggle(this.item, this.isAdded());
        })
    }
    .width('100%').padding({ left: 16, right: 16, top: 10, bottom: 10 }).alignItems(VerticalAlign.Center)
    .onClick(() => {
      fireHaptic(HAPTIC_TICK);
      this.onToggle(this.item, this.isAdded());
    })
  }
}

@Component
export struct AddShortcutSheet {
  @Prop @Watch('syncPalette') palette: BrowserPalette;
  @Prop bottomAvoidHeight: number = 16;
  @Prop layout: LayoutMetrics = createDefaultLayoutMetrics();
  @Link @Watch('rebuildList') bookmarks: BookmarkItem[];
  @Link @Watch('syncShortcuts') shortcuts: QuickShortcut[];

  @Provide('asPalette') asPalette: BrowserPalette = this.palette;
  @Provide('asShortcutKeySet') asShortcutKeySet: string = '\n';

  @State mode: 'bookmarks' | 'manual' = 'bookmarks';
  @State @Watch('rebuildList') searchQuery: string = '';
  @State filteredBookmarks: BookmarkItem[] = [];
  @State titleDraft: string = '';
  @State urlDraft: string = '';

  onAddShortcut: (title: string, url: string) => void = () => {};
  onRemoveShortcutByUrl: (url: string) => void = () => {};
  onDismiss: () => void = () => {};

  aboutToAppear(): void {
    this.syncPalette();
    this.syncShortcuts();
    this.mode = this.bookmarks.length > 0 ? 'bookmarks' : 'manual';
    this.rebuildList();
  }

  private syncPalette(): void { this.asPalette = this.palette; }

  private syncShortcuts(): void {
    const keys: string[] = [];
    for (let i = 0; i < this.shortcuts.length; i++) {
      const k = ShortcutService.canonicalKey(this.shortcuts[i].url);
      if (k.length > 0) { keys.push(k); }
    }
    this.asShortcutKeySet = keys.length > 0 ? `\n${keys.join('\n')}\n` : '\n';
  }

  private rebuildList(): void {
    const q = this.searchQuery.trim().toLowerCase();
    if (q.length === 0) {
      this.filteredBookmarks = this.bookmarks.slice(0, 120);
      return;
    }
    const list: BookmarkItem[] = [];
    for (let i = 0; i < this.bookmarks.length && list.length < 120; i++) {
      const it = this.bookmarks[i];
      if (UrlHelper.displayTitle(it.title, it.url).toLowerCase().indexOf(q) >= 0 ||
        it.url.toLowerCase().indexOf(q) >= 0 ||
        (it.folder && it.folder.toLowerCase().indexOf(q) >= 0)) {
        list.push(it);
      }
    }
    this.filteredBookmarks = list;
  }

  private submitManual(): void {
    const u = this.urlDraft.trim();
    if (u.length === 0) { return; }
    const t = this.titleDraft.trim();
    fireHaptic(HAPTIC_TICK);
    this.onAddShortcut(t.length > 0 ? t : u, u);
    this.onDismiss();
  }

  build() {
    BottomSheetShell({
      palette: this.palette,
      bottomAvoidHeight: this.bottomAvoidHeight,
      maxWidth: this.layout.sheetMaxWidth,
      title: '添加主页快捷方式',
      subtitle: this.mode === 'bookmarks' ? `点选收藏即可添加或取消 · 当前 ${this.shortcuts.length}/24` : '自定义名称与网址添加到主页',
      showCloseButton: true,
      onDismiss: () => this.onDismiss()
    }) {
      Column() {
        Column() {
          Row({ space: 6 }) {
            Text(this.bookmarks.length > 0 ? `从收藏夹选择 (${this.bookmarks.length})` : '从收藏夹选择')
              .fontSize(13).fontWeight(this.mode === 'bookmarks' ? FontWeight.Medium : FontWeight.Normal)
              .fontColor(this.mode === 'bookmarks' ? this.palette.accent : this.palette.textPrimary)
              .layoutWeight(1).height(34).textAlign(TextAlign.Center).borderRadius(17)
              .backgroundColor(this.mode === 'bookmarks' ? this.palette.accentSoftBg : Color.Transparent)
              .border({ width: this.mode === 'bookmarks' ? 1 : 0, color: this.palette.accent })
              .animation({ duration: MOTION_MICRO, curve: Curve.FastOutSlowIn })
              .onClick(() => { this.mode = 'bookmarks'; })

            Text('手动输入')
              .fontSize(13).fontWeight(this.mode === 'manual' ? FontWeight.Medium : FontWeight.Normal)
              .fontColor(this.mode === 'manual' ? this.palette.accent : this.palette.textPrimary)
              .layoutWeight(1).height(34).textAlign(TextAlign.Center).borderRadius(17)
              .backgroundColor(this.mode === 'manual' ? this.palette.accentSoftBg : Color.Transparent)
              .border({ width: this.mode === 'manual' ? 1 : 0, color: this.palette.accent })
              .animation({ duration: MOTION_MICRO, curve: Curve.FastOutSlowIn })
              .onClick(() => { this.mode = 'manual'; })
          }.width('100%').padding(3).borderRadius(20).backgroundColor(this.palette.omniboxBg)
        }.width('100%').padding({ left: 16, right: 16, top: 10, bottom: 6 })

        if (this.mode === 'bookmarks') {
          if (this.bookmarks.length > 5) {
            SearchFilterBar({
              palette: this.palette, value: this.searchQuery,
              placeholder: '搜索收藏夹（标题、网址或文件夹）...',
              maxWidth: this.layout.sheetMaxWidth,
              onChange: (v: string) => { this.searchQuery = v; }
            })
          }
          if (this.filteredBookmarks.length === 0) {
            Column() {
              EmptyStateView({
                palette: this.palette,
                icon: this.searchQuery.trim().length > 0 ? $r('app.media.ic_search') : $r('app.media.ic_bookmarks'),
                title: this.searchQuery.trim().length > 0 ? '未找到匹配收藏' : '收藏夹还是空的',
                subtitle: this.searchQuery.trim().length > 0 ? '换个关键词试试' : '可切换到「手动输入」，或在书签页一键导入 Chrome 书签'
              })
            }.width('100%').height(220)
          } else {
            Column() {
              ForEach(this.filteredBookmarks, (item: BookmarkItem, idx: number) => {
                Column() {
                  BookmarkPickRow({
                    item: item,
                    onToggle: (bm: BookmarkItem, added: boolean) => {
                      if (added) {
                        this.onRemoveShortcutByUrl(bm.url);
                      } else {
                        this.onAddShortcut(UrlHelper.displayTitle(bm.title, bm.url, bm.url), bm.url);
                      }
                    }
                  })
                  if (idx < this.filteredBookmarks.length - 1) {
                    Divider().strokeWidth(0.5).color(this.palette.divider).margin({ left: 62, right: 16 })
                  }
                }.width('100%')
              }, (i: BookmarkItem) => i.id)
              if (this.bookmarks.length > 120 && this.searchQuery.trim().length === 0) {
                Text(`仅展示前 120 条，可使用上方搜索框快速定位其余 ${this.bookmarks.length - 120} 条收藏`)
                  .fontSize(11.5).fontColor(this.palette.textSecondary).textAlign(TextAlign.Center)
                  .width('100%').padding({ left: 16, right: 16, top: 8, bottom: 4 })
              }
            }.width('100%')
          }
        } else {
          Column({ space: 12 }) {
            TextInput({ text: this.titleDraft, placeholder: '名称（如：豆瓣）' })
              .height(44).fontSize(14.5).fontColor(this.palette.textPrimary).placeholderColor(this.palette.textSecondary)
              .backgroundColor(this.palette.omniboxBg).border({ width: 0.6, color: this.palette.divider }).borderRadius(14).padding({ left: 14, right: 14 })
              .onChange((v: string) => { this.titleDraft = v; })
            TextInput({ text: this.urlDraft, placeholder: '网址（如：https://m.douban.com）' })
              .height(44).fontSize(14.5).fontColor(this.palette.textPrimary).placeholderColor(this.palette.textSecondary)
              .backgroundColor(this.palette.omniboxBg).border({ width: 0.6, color: this.palette.divider }).borderRadius(14).padding({ left: 14, right: 14 })
              .enterKeyType(EnterKeyType.Done)
              .onChange((v: string) => { this.urlDraft = v; })
              .onSubmit(() => this.submitManual())
            Button('添加到主页', { type: ButtonType.Capsule, stateEffect: true })
              .width('100%').height(44).fontSize(15).fontWeight(FontWeight.Medium)
              .fontColor(this.palette.onAccent).backgroundColor(this.palette.accent)
              .opacity(this.urlDraft.trim().length > 0 ? 1 : 0.45)
              .enabled(this.urlDraft.trim().length > 0)
              .onClick(() => this.submitManual())
          }.width('100%').padding({ left: 16, right: 16, top: 8, bottom: 10 })
        }
      }.width('100%')
    }
  }
}
