import { BookmarkItem, QuickShortcut } from '../model/BrowserTypes';
import { createDefaultLayoutMetrics, LayoutMetrics } from '../model/LayoutMetrics';
import { BrowserPalette, fastMotion, fireHaptic, HAPTIC_TICK, MOTION_MICRO, RADIUS_ICON_BOX, RADIUS_INPUT, RADIUS_SUBCARD } from '../theme/BrowserTheme';
import { I18n, trLang } from '../theme/I18n';
import { UrlHelper } from '../engine/UrlHelper';
import { ShortcutService } from '../services/ShortcutService';
import { BookmarkFolderSummary, BookmarkPortabilityService } from '../services/BookmarkPortabilityService';
import { ArrayDataSource, BottomSheetShell, EmptyStateView, SearchFilterBar, SiteFavicon } from './OverlayPrimitives';

interface SheetBreadcrumb { label: string; path: string; isCurrent: boolean; }
interface ShortcutPickerEntry {
  kind: 'folder' | 'bookmark';
  key: string;
  folder?: BookmarkFolderSummary;
  bookmark?: BookmarkItem;
  canonicalKey: string;
}

@Component
export struct AddShortcutSheet {
  @StorageProp('appIsZh') @Watch('rebuildList') isZh: boolean = I18n.isZh();
  @Prop palette: BrowserPalette;
  @Prop layout: LayoutMetrics = createDefaultLayoutMetrics();
  @Link @Watch('rebuildList') bookmarks: BookmarkItem[];
  @Link @Watch('syncShortcuts') shortcuts: QuickShortcut[];

  @State mode: 'bookmarks' | 'manual' = 'bookmarks';
  @State @Watch('rebuildList') searchQuery: string = '';
  @State @Watch('onFolderPathChange') currentFolderPath: string = '';
  @State private pickerEntryCount: number = 0;
  @State private shortcutRev: number = 0;
  @State breadcrumbs: SheetBreadcrumb[] = [];
  @State titleDraft: string = '';
  @State urlDraft: string = '';
  @State private closeSeq: number = 0;

  private addedKeySet: Set<string> = new Set<string>();
  private pickerEntriesDS: ArrayDataSource<ShortcutPickerEntry> = new ArrayDataSource<ShortcutPickerEntry>();
  private listScroller: Scroller = new Scroller();

  onAddShortcut: (title: string, url: string) => void = () => {};
  onRemoveShortcutByUrl: (url: string) => void = () => {};
  onDismiss: () => void = () => {};

  aboutToAppear(): void {
    this.syncShortcuts();
    this.mode = this.bookmarks.length > 0 ? 'bookmarks' : 'manual';
    this.rebuildList();
  }

  private syncShortcuts(): void {
    const next = new Set<string>();
    for (let i = 0; i < this.shortcuts.length; i++) {
      const k = ShortcutService.canonicalKey(this.shortcuts[i].url);
      if (k.length > 0) { next.add(k); }
    }
    this.addedKeySet = next;
    this.shortcutRev++;
  }

  private isKeyAdded(canonicalKey: string): boolean {
    return this.shortcutRev >= 0 && canonicalKey.length > 0 && this.addedKeySet.has(canonicalKey);
  }

  private isSearching(): boolean { return this.searchQuery.trim().length > 0; }

  private t(zh: string, en: string): string { return trLang(this.isZh, zh, en); }

  private folderSubtitle(folder: BookmarkFolderSummary): string {
    if (folder.subfolderCount > 0) {
      return this.t(
        `${folder.subfolderCount} 个子文件夹 · ${folder.bookmarkCount} 条书签`,
        `${folder.subfolderCount} ${folder.subfolderCount === 1 ? 'folder' : 'folders'} · ${folder.bookmarkCount} ${folder.bookmarkCount === 1 ? 'bookmark' : 'bookmarks'}`
      );
    }
    return this.t(`${folder.bookmarkCount} 条书签`, `${folder.bookmarkCount} ${folder.bookmarkCount === 1 ? 'bookmark' : 'bookmarks'}`);
  }

  private bookmarkSubtitle(item: BookmarkItem, showFolderPath: boolean): string {
    const host = UrlHelper.formatDisplayHost(item.url) || item.url;
    if (showFolderPath && item.folder && item.folder.length > 0) {
      const pretty = BookmarkPortabilityService.formatFolderBreadcrumb(item.folder);
      return pretty.length > 0 ? `${pretty} · ${host}` : host;
    }
    return host;
  }

  private toggleBookmark(item: BookmarkItem, canonicalKey: string): void {
    fireHaptic(HAPTIC_TICK);
    if (this.isKeyAdded(canonicalKey)) {
      this.onRemoveShortcutByUrl(item.url);
    } else {
      this.onAddShortcut(UrlHelper.displayTitle(item.title, item.url, item.url), item.url);
    }
  }

  private onFolderPathChange(): void {
    this.rebuildList();
    try { this.listScroller.scrollTo({ xOffset: 0, yOffset: 0 }); } catch (_e) {}
  }

  private rebuildList(): void {
    const q = this.searchQuery.trim().toLowerCase();
    const entries: ShortcutPickerEntry[] = [];
    if (q.length > 0) {
      for (let i = 0; i < this.bookmarks.length && entries.length < 120; i++) {
        const it = this.bookmarks[i];
        if (UrlHelper.displayTitle(it.title, it.url).toLowerCase().indexOf(q) >= 0 ||
          it.url.toLowerCase().indexOf(q) >= 0 ||
          (it.folder && it.folder.toLowerCase().indexOf(q) >= 0)) {
          entries.push({
            kind: 'bookmark',
            key: `s_${it.id}_${it.folder || ''}`,
            bookmark: it,
            canonicalKey: ShortcutService.canonicalKey(it.url)
          });
        }
      }
      this.breadcrumbs = [];
      this.pickerEntryCount = entries.length;
      this.pickerEntriesDS.setData(entries);
      return;
    }

    const normPath = BookmarkPortabilityService.normalizeFolderPath(this.currentFolderPath);
    const view = BookmarkPortabilityService.listFolderContents(this.bookmarks, normPath);
    for (let i = 0; i < view.folders.length; i++) {
      const f = view.folders[i];
      entries.push({
        kind: 'folder',
        key: `f_${f.path}_${f.bookmarkCount}_${f.subfolderCount}`,
        folder: f,
        canonicalKey: ''
      });
    }
    const maxBm = Math.min(view.bookmarks.length, 120);
    for (let i = 0; i < maxBm; i++) {
      const bm = view.bookmarks[i];
      entries.push({
        kind: 'bookmark',
        key: `b_${bm.id}_${bm.folder || ''}`,
        bookmark: bm,
        canonicalKey: ShortcutService.canonicalKey(bm.url)
      });
    }

    const crumbs: SheetBreadcrumb[] = [];
    if (normPath.length > 0) {
      const segs = BookmarkPortabilityService.folderSegments(normPath);
      crumbs.push({ label: this.t('全部书签', 'All Bookmarks'), path: '', isCurrent: false });
      let acc = '';
      for (let i = 0; i < segs.length; i++) {
        acc = acc.length > 0 ? `${acc}/${segs[i]}` : segs[i];
        crumbs.push({ label: segs[i], path: acc, isCurrent: i === segs.length - 1 });
      }
    }
    this.breadcrumbs = crumbs;
    this.pickerEntryCount = entries.length;
    this.pickerEntriesDS.setData(entries);
  }

  private submitManual(): void {
    const u = this.urlDraft.trim();
    if (u.length === 0 || this.closeSeq > 0) { return; }
    const t = this.titleDraft.trim();
    fireHaptic(HAPTIC_TICK);
    this.closeSeq++;
    this.onAddShortcut(t.length > 0 ? t : u, u);
  }

  @Builder private BookmarkFolderPickRow(folder: BookmarkFolderSummary) {
    Row({ space: 10 }) {
      Stack({ alignContent: Alignment.Center }) {
        Image($r('app.media.ic_folder')).width(19).height(19).fillColor(this.palette.accent)
      }.width(36).height(36).borderRadius(RADIUS_ICON_BOX).backgroundColor(this.palette.accentSoftBg)

      Column({ space: 2 }) {
        Text(folder.name)
          .fontSize(14.5).fontWeight(FontWeight.Medium).fontColor(this.palette.textPrimary)
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(this.folderSubtitle(folder))
          .fontSize(11.5).fontColor(this.palette.textSecondary)
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
      }.alignItems(HorizontalAlign.Start).layoutWeight(1)

      Image($r('app.media.ic_chevron_right')).width(18).height(18).fillColor(this.palette.textSecondary)
    }
    .width('100%').padding({ left: 16, right: 16, top: 10, bottom: 10 }).alignItems(VerticalAlign.Center)
    .onClick(() => {
      fireHaptic(HAPTIC_TICK);
      this.currentFolderPath = folder.path;
    })
  }

  @Builder private BookmarkPickRow(item: BookmarkItem, canonicalKey: string, showFolderPath: boolean) {
    Row({ space: 10 }) {
      SiteFavicon({ palette: this.palette, url: item.url, title: item.title, boxSize: 36, iconSize: 22, radius: RADIUS_ICON_BOX, solidMonogramBg: true })
      Column({ space: 2 }) {
        Text(UrlHelper.displayTitle(item.title, item.url, item.url))
          .fontSize(14.5).fontWeight(FontWeight.Medium).fontColor(this.palette.textPrimary)
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(this.bookmarkSubtitle(item, showFolderPath))
          .fontSize(11.5).fontColor(this.palette.textSecondary)
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
      }.alignItems(HorizontalAlign.Start).layoutWeight(1)

      Button(this.isKeyAdded(canonicalKey) ? this.t('已添加', 'Added') : this.t('添加', 'Add'), { type: ButtonType.Capsule, stateEffect: true })
        .height(30).fontSize(12.5).fontWeight(FontWeight.Medium)
        .fontColor(this.isKeyAdded(canonicalKey) ? this.palette.success : this.palette.accent)
        .backgroundColor(this.isKeyAdded(canonicalKey) ? this.palette.successSoftBg : this.palette.accentSoftBg)
        .padding({ left: 13, right: 13 }).flexShrink(0)
        .animation(fastMotion(MOTION_MICRO))
        .onClick(() => this.toggleBookmark(item, canonicalKey))
    }
    .width('100%').padding({ left: 16, right: 16, top: 10, bottom: 10 }).alignItems(VerticalAlign.Center)
    .onClick(() => this.toggleBookmark(item, canonicalKey))
  }

  build() {
    BottomSheetShell({
      palette: this.palette,
      maxWidth: this.layout.sheetMaxWidth,
      title: this.t('添加主页快捷方式', 'Add Home Shortcut'),
      subtitle: this.mode === 'bookmarks' ? this.t(`点选收藏即可添加或取消 · 当前 ${this.shortcuts.length}/24`, `Tap bookmarks to toggle · ${this.shortcuts.length}/24`) : this.t('自定义名称与网址添加到主页', 'Add a custom name and URL to Home'),
      showCloseButton: true,
      closeSeq: this.closeSeq,
      onDismiss: () => this.onDismiss()
    }) {
      Column() {
        Column() {
          Row({ space: 6 }) {
            Text(this.bookmarks.length > 0 ? this.t(`从收藏夹选择 (${this.bookmarks.length})`, `Bookmarks (${this.bookmarks.length})`) : this.t('从收藏夹选择', 'Bookmarks'))
              .fontSize(13).fontWeight(this.mode === 'bookmarks' ? FontWeight.Medium : FontWeight.Normal)
              .fontColor(this.mode === 'bookmarks' ? this.palette.accent : this.palette.textPrimary)
              .layoutWeight(1).height(34).padding({ left: 6, right: 6 }).textAlign(TextAlign.Center).borderRadius(17)
              .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
              .backgroundColor(this.mode === 'bookmarks' ? this.palette.accentSoftBg : Color.Transparent)
              .border({ width: this.mode === 'bookmarks' ? 1 : 0, color: this.palette.accent })
              .animation(fastMotion(MOTION_MICRO))
              .onClick(() => { this.mode = 'bookmarks'; })

            Text(this.t('手动输入', 'Manual'))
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
              placeholder: this.t('搜索收藏夹（标题、网址或文件夹）...', 'Search bookmarks by title, URL, or folder...'),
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
            }.scrollable(ScrollDirection.Horizontal).scrollBar(BarState.Off).edgeEffect(EdgeEffect.Spring).align(Alignment.Start).width('100%')
          }

          if (this.pickerEntryCount === 0) {
            Column() {
              EmptyStateView({
                palette: this.palette,
                icon: this.isSearching() ? $r('app.media.ic_search') : $r('app.media.ic_bookmarks'),
                title: this.isSearching() ? this.t('未找到匹配收藏', 'No matching bookmarks') : this.t('收藏夹还是空的', 'No bookmarks yet'),
                subtitle: this.isSearching() ? this.t('换个关键词试试', 'Try a different keyword') : this.t('可切换到「手动输入」，或在书签页一键导入通用 HTML 书签', 'Switch to Manual or import HTML bookmarks in Bookmarks')
              })
            }.width('100%').height(220)
          } else {
            List({ scroller: this.listScroller }) {
              LazyForEach(this.pickerEntriesDS, (entry: ShortcutPickerEntry) => {
                ListItem() {
                  if (entry.kind === 'folder' && entry.folder !== undefined) {
                    this.BookmarkFolderPickRow(entry.folder)
                  } else if (entry.bookmark !== undefined) {
                    this.BookmarkPickRow(entry.bookmark, entry.canonicalKey, this.isSearching())
                  }
                }
              }, (e: ShortcutPickerEntry) => e.key)
            }
            .width('100%')
            .constraintSize({ maxHeight: 420 })
            .cachedCount(6)
            .divider({ strokeWidth: 0.5, color: this.palette.divider, startMargin: 62, endMargin: 16 })
            .scrollBar(BarState.Off)
            .edgeEffect(EdgeEffect.Spring)
            .nestedScroll({ scrollForward: NestedScrollMode.PARENT_FIRST, scrollBackward: NestedScrollMode.SELF_FIRST })
          }
        } else {
          Column({ space: 12 }) {
            TextInput({ text: this.titleDraft, placeholder: this.t('名称（如：豆瓣）', 'Name (e.g. GitHub)') })
              .height(44).fontSize(14.5).fontColor(this.palette.textPrimary).placeholderColor(this.palette.textSecondary)
              .backgroundColor(this.palette.omniboxBg).border({ width: 0.6, color: this.palette.divider }).borderRadius(RADIUS_INPUT).padding({ left: 14, right: 14 })
              .onChange((v: string) => { this.titleDraft = v; })
            TextInput({ text: this.urlDraft, placeholder: this.t('网址（如：https://m.douban.com）', 'URL (e.g. https://github.com)') })
              .height(44).fontSize(14.5).fontColor(this.palette.textPrimary).placeholderColor(this.palette.textSecondary)
              .backgroundColor(this.palette.omniboxBg).border({ width: 0.6, color: this.palette.divider }).borderRadius(RADIUS_INPUT).padding({ left: 14, right: 14 })
              .enterKeyType(EnterKeyType.Done)
              .onChange((v: string) => { this.urlDraft = v; })
              .onSubmit(() => this.submitManual())
            Button(this.t('添加到主页', 'Add to Home'), { type: ButtonType.Capsule, stateEffect: true })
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
