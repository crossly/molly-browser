import { BookmarkItem, QuickShortcut } from '../model/BrowserTypes';
import { createDefaultLayoutMetrics, LayoutMetrics } from '../model/LayoutMetrics';
import { BrowserPalette, fastMotion, fireHaptic, HAPTIC_TICK, MOTION_MICRO, RADIUS_ICON_BOX, RADIUS_INPUT, RADIUS_SUBCARD } from '../theme/BrowserTheme';
import { UrlHelper } from '../engine/UrlHelper';
import { ShortcutService } from '../services/ShortcutService';
import { BookmarkFolderSummary, BookmarkPortabilityService } from '../services/BookmarkPortabilityService';
import { BottomSheetShell, EmptyStateView, SearchFilterBar, SiteFavicon } from './OverlayPrimitives';

interface SheetBreadcrumb { label: string; path: string; isCurrent: boolean; }

@Component
struct BookmarkFolderPickRow {
  @Consume('asPalette') palette: BrowserPalette;
  @Prop folder: BookmarkFolderSummary;
  onOpenFolder: (path: string) => void = () => {};

  private subtitleText(): string {
    if (this.folder.subfolderCount > 0) {
      return `${this.folder.subfolderCount} 个子文件夹 · ${this.folder.bookmarkCount} 条书签`;
    }
    return `${this.folder.bookmarkCount} 条书签`;
  }

  build() {
    Row({ space: 10 }) {
      Stack({ alignContent: Alignment.Center }) {
        Image($r('app.media.ic_folder')).width(19).height(19).fillColor(this.palette.accent)
      }.width(36).height(36).borderRadius(RADIUS_ICON_BOX).backgroundColor(this.palette.accentSoftBg)

      Column({ space: 2 }) {
        Text(this.folder.name)
          .fontSize(14.5).fontWeight(FontWeight.Medium).fontColor(this.palette.textPrimary)
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(this.subtitleText())
          .fontSize(11.5).fontColor(this.palette.textSecondary)
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
      }.alignItems(HorizontalAlign.Start).layoutWeight(1)

      Image($r('app.media.ic_chevron_right')).width(18).height(18).fillColor(this.palette.textSecondary)
    }
    .width('100%').padding({ left: 16, right: 16, top: 10, bottom: 10 }).alignItems(VerticalAlign.Center)
    .onClick(() => {
      fireHaptic(HAPTIC_TICK);
      this.onOpenFolder(this.folder.path);
    })
  }
}

@Component
struct BookmarkPickRow {
  @Consume('asPalette') palette: BrowserPalette;
  @Consume('asShortcutKeySet') shortcutKeys: string;
  @Prop item: BookmarkItem;
  @Prop showFolderPath: boolean = false;
  onToggle: (item: BookmarkItem, currentlyAdded: boolean) => void = () => {};

  private isAdded(): boolean {
    const k = ShortcutService.canonicalKey(this.item.url);
    return k.length > 0 && this.shortcutKeys.indexOf(`\n${k}\n`) >= 0;
  }

  private subtitleText(): string {
    const host = UrlHelper.formatDisplayHost(this.item.url) || this.item.url;
    if (this.showFolderPath && this.item.folder && this.item.folder.length > 0) {
      const pretty = BookmarkPortabilityService.formatFolderBreadcrumb(this.item.folder);
      return pretty.length > 0 ? `${pretty} · ${host}` : host;
    }
    return host;
  }

  build() {
    Row({ space: 10 }) {
      SiteFavicon({ palette: this.palette, url: this.item.url, title: this.item.title, boxSize: 36, iconSize: 22, radius: RADIUS_ICON_BOX, solidMonogramBg: true })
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
        .padding({ left: 13, right: 13 }).flexShrink(0)
        .animation(fastMotion(MOTION_MICRO))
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
  @Prop layout: LayoutMetrics = createDefaultLayoutMetrics();
  @Link @Watch('rebuildList') bookmarks: BookmarkItem[];
  @Link @Watch('syncShortcuts') shortcuts: QuickShortcut[];

  @Provide('asPalette') asPalette: BrowserPalette = this.palette;
  @Provide('asShortcutKeySet') asShortcutKeySet: string = '\n';

  @State mode: 'bookmarks' | 'manual' = 'bookmarks';
  @State @Watch('rebuildList') searchQuery: string = '';
  @State @Watch('rebuildList') currentFolderPath: string = '';
  @State currentFolders: BookmarkFolderSummary[] = [];
  @State filteredBookmarks: BookmarkItem[] = [];
  @State breadcrumbs: SheetBreadcrumb[] = [];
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

  private isSearching(): boolean { return this.searchQuery.trim().length > 0; }

  private rebuildList(): void {
    const q = this.searchQuery.trim().toLowerCase();
    if (q.length > 0) {
      const list: BookmarkItem[] = [];
      for (let i = 0; i < this.bookmarks.length && list.length < 120; i++) {
        const it = this.bookmarks[i];
        if (UrlHelper.displayTitle(it.title, it.url).toLowerCase().indexOf(q) >= 0 ||
          it.url.toLowerCase().indexOf(q) >= 0 ||
          (it.folder && it.folder.toLowerCase().indexOf(q) >= 0)) {
          list.push(it);
        }
      }
      this.currentFolders = [];
      this.breadcrumbs = [];
      this.filteredBookmarks = list;
      return;
    }

    const normPath = BookmarkPortabilityService.normalizeFolderPath(this.currentFolderPath);
    const view = BookmarkPortabilityService.listFolderContents(this.bookmarks, normPath);
    this.currentFolders = view.folders;
    this.filteredBookmarks = view.bookmarks.slice(0, 120);

    const crumbs: SheetBreadcrumb[] = [];
    if (normPath.length > 0) {
      const segs = BookmarkPortabilityService.folderSegments(normPath);
      crumbs.push({ label: '全部书签', path: '', isCurrent: false });
      let acc = '';
      for (let i = 0; i < segs.length; i++) {
        acc = acc.length > 0 ? `${acc}/${segs[i]}` : segs[i];
        crumbs.push({ label: segs[i], path: acc, isCurrent: i === segs.length - 1 });
      }
    }
    this.breadcrumbs = crumbs;
  }

  @State private closeSeq: number = 0;

  private submitManual(): void {
    const u = this.urlDraft.trim();
    if (u.length === 0 || this.closeSeq > 0) { return; }
    const t = this.titleDraft.trim();
    fireHaptic(HAPTIC_TICK);
    this.closeSeq++;
    this.onAddShortcut(t.length > 0 ? t : u, u);
  }

  build() {
    BottomSheetShell({
      palette: this.palette,
      maxWidth: this.layout.sheetMaxWidth,
      title: '添加主页快捷方式',
      subtitle: this.mode === 'bookmarks' ? `点选收藏即可添加或取消 · 当前 ${this.shortcuts.length}/24` : '自定义名称与网址添加到主页',
      showCloseButton: true,
      closeSeq: this.closeSeq,
      onDismiss: () => this.onDismiss()
    }) {
      Column() {
        Column() {
          Row({ space: 6 }) {
            Text(this.bookmarks.length > 0 ? `从收藏夹选择 (${this.bookmarks.length})` : '从收藏夹选择')
              .fontSize(13).fontWeight(this.mode === 'bookmarks' ? FontWeight.Medium : FontWeight.Normal)
              .fontColor(this.mode === 'bookmarks' ? this.palette.accent : this.palette.textPrimary)
              .layoutWeight(1).height(34).padding({ left: 6, right: 6 }).textAlign(TextAlign.Center).borderRadius(17)
              .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
              .backgroundColor(this.mode === 'bookmarks' ? this.palette.accentSoftBg : Color.Transparent)
              .border({ width: this.mode === 'bookmarks' ? 1 : 0, color: this.palette.accent })
              .animation(fastMotion(MOTION_MICRO))
              .onClick(() => { this.mode = 'bookmarks'; })

            Text('手动输入')
              .fontSize(13).fontWeight(this.mode === 'manual' ? FontWeight.Medium : FontWeight.Normal)
              .fontColor(this.mode === 'manual' ? this.palette.accent : this.palette.textPrimary)
              .layoutWeight(1).height(34).padding({ left: 6, right: 6 }).textAlign(TextAlign.Center).borderRadius(17)
              .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
              .backgroundColor(this.mode === 'manual' ? this.palette.accentSoftBg : Color.Transparent)
              .border({ width: this.mode === 'manual' ? 1 : 0, color: this.palette.accent })
              .animation(fastMotion(MOTION_MICRO))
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
          if (this.breadcrumbs.length > 0) {
            Scroll() {
              Row({ space: 4 }) {
                ForEach(this.breadcrumbs, (crumb: SheetBreadcrumb, idx: number) => {
                  Row({ space: 4 }) {
                    if (idx > 0) {
                      Image($r('app.media.ic_chevron_right')).width(14).height(14).fillColor(this.palette.textSecondary)
                    }
                    Text(crumb.label)
                      .fontSize(12)
                      .fontWeight(crumb.isCurrent ? FontWeight.Medium : FontWeight.Normal)
                      .fontColor(crumb.isCurrent ? this.palette.accent : this.palette.textPrimary)
                      .padding({ left: 9, right: 9, top: 4, bottom: 4 })
                      .borderRadius(RADIUS_SUBCARD)
                      .backgroundColor(crumb.isCurrent ? this.palette.accentSoftBg : this.palette.chipBg)
                      .animation(fastMotion(MOTION_MICRO))
                      .onClick(() => {
                        if (!crumb.isCurrent) {
                          fireHaptic(HAPTIC_TICK);
                          this.currentFolderPath = crumb.path;
                        }
                      })
                  }.alignItems(VerticalAlign.Center)
                }, (c: SheetBreadcrumb) => `${c.path}_${c.isCurrent}`)
              }.padding({ left: 16, right: 16, bottom: 6 }).alignItems(VerticalAlign.Center)
            }.scrollable(ScrollDirection.Horizontal).scrollBar(BarState.Off).align(Alignment.Start).width('100%')
          }

          if (this.currentFolders.length === 0 && this.filteredBookmarks.length === 0) {
            Column() {
              EmptyStateView({
                palette: this.palette,
                icon: this.isSearching() ? $r('app.media.ic_search') : $r('app.media.ic_bookmarks'),
                title: this.isSearching() ? '未找到匹配收藏' : '收藏夹还是空的',
                subtitle: this.isSearching() ? '换个关键词试试' : '可切换到「手动输入」，或在书签页一键导入通用 HTML 书签'
              })
            }.width('100%').height(220)
          } else {
            Column() {
              ForEach(this.currentFolders, (folder: BookmarkFolderSummary, idx: number) => {
                Column() {
                  BookmarkFolderPickRow({
                    folder: folder,
                    onOpenFolder: (path: string) => { this.currentFolderPath = path; }
                  })
                  if (idx < this.currentFolders.length - 1 || this.filteredBookmarks.length > 0) {
                    Divider().strokeWidth(0.5).color(this.palette.divider).margin({ left: 62, right: 16 })
                  }
                }.width('100%')
              }, (f: BookmarkFolderSummary) => `${f.path}_${f.bookmarkCount}_${f.subfolderCount}`)

              ForEach(this.filteredBookmarks, (item: BookmarkItem, idx: number) => {
                Column() {
                  BookmarkPickRow({
                    item: item,
                    showFolderPath: this.isSearching(),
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
              }, (i: BookmarkItem) => `${i.id}_${i.folder || ''}`)
            }.width('100%')
          }
        } else {
          Column({ space: 12 }) {
            TextInput({ text: this.titleDraft, placeholder: '名称（如：豆瓣）' })
              .height(44).fontSize(14.5).fontColor(this.palette.textPrimary).placeholderColor(this.palette.textSecondary)
              .backgroundColor(this.palette.omniboxBg).border({ width: 0.6, color: this.palette.divider }).borderRadius(RADIUS_INPUT).padding({ left: 14, right: 14 })
              .onChange((v: string) => { this.titleDraft = v; })
            TextInput({ text: this.urlDraft, placeholder: '网址（如：https://m.douban.com）' })
              .height(44).fontSize(14.5).fontColor(this.palette.textPrimary).placeholderColor(this.palette.textSecondary)
              .backgroundColor(this.palette.omniboxBg).border({ width: 0.6, color: this.palette.divider }).borderRadius(RADIUS_INPUT).padding({ left: 14, right: 14 })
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
