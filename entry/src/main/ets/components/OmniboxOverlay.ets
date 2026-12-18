import {
  BookmarkItem,
  getSearchEngineOption,
  HistoryItem,
  OmniboxSuggestion,
  SEARCH_ENGINES,
  SearchEngineId,
  SearchEngineOption,
  ToolbarPosition
} from '../model/BrowserTypes';
import { createDefaultLayoutMetrics, LayoutMetrics } from '../model/LayoutMetrics';
import { BrowserPalette, fullPageTransition, MOTION_MICRO } from '../theme/BrowserTheme';
import { UrlHelper } from '../engine/UrlHelper';
import { CircleIconBtn, EmptyStateView, SiteFavicon } from './OverlayPrimitives';

@Component
export struct OmniboxOverlay {
  @Prop palette: BrowserPalette;
  @Prop toolbarPosition: ToolbarPosition = ToolbarPosition.BOTTOM;
  @Prop layout: LayoutMetrics = createDefaultLayoutMetrics();
  @Prop initialUrl: string = '';
  @Prop currentTitle: string = '';
  @Prop isIncognito: boolean = false;
  @Prop searchEngine: SearchEngineId = SearchEngineId.BAIDU;
  @Prop bookmarks: BookmarkItem[] = [];
  @Prop history: HistoryItem[] = [];
  @State inputText: string = '';
  onSubmit: (rawInput: string) => void = () => {};
  onCopyUrl: (url: string) => void = () => {};
  onShareUrl: (title: string, url: string) => void = () => {};
  onDismiss: () => void = () => {};

  aboutToAppear(): void { this.inputText = this.initialUrl; }

  private getSuggestionIcon(kind: string): Resource {
    if (kind === 'bookmark') { return $r('app.media.ic_star_filled'); }
    if (kind === 'history') { return $r('app.media.ic_history'); }
    return kind === 'url' ? $r('app.media.ic_globe') : $r('app.media.ic_search');
  }

  private buildSuggestions(): OmniboxSuggestion[] {
    const query = this.inputText.trim();
    const list: OmniboxSuggestion[] = [];
    const engine = getSearchEngineOption(this.searchEngine);
    if (query.length > 0) {
      if (UrlHelper.looksLikeUrl(query)) {
        const resolved = UrlHelper.resolveInput(query, this.searchEngine);
        list.push({ kind: 'url', title: query, subtitle: `直接访问 ${resolved}`, targetUrl: resolved });
      }
      list.push({ kind: 'search', title: query, subtitle: `使用 ${engine.name} 搜索`, targetUrl: `${engine.queryPrefix}${encodeURIComponent(query)}` });
    }
    const lower = query.toLowerCase();
    const seen = new Set<string>();
    for (let i = 0; i < this.bookmarks.length && list.length < 7; i++) {
      const bm = this.bookmarks[i];
      if ((lower.length === 0 || bm.title.toLowerCase().indexOf(lower) >= 0 || bm.url.toLowerCase().indexOf(lower) >= 0) && !seen.has(bm.url)) {
        seen.add(bm.url);
        list.push({ kind: 'bookmark', title: UrlHelper.displayTitle(bm.title, bm.url), subtitle: UrlHelper.formatDisplayHost(bm.url), targetUrl: bm.url });
      }
    }
    for (let i = 0; i < this.history.length && list.length < 9; i++) {
      const h = this.history[i];
      if ((lower.length === 0 || h.title.toLowerCase().indexOf(lower) >= 0 || h.url.toLowerCase().indexOf(lower) >= 0) && !seen.has(h.url)) {
        seen.add(h.url);
        list.push({ kind: 'history', title: UrlHelper.displayTitle(h.title, h.url), subtitle: h.url, targetUrl: h.url });
      }
    }
    return list;
  }

  @Builder
  private InputHeader() {
    Row({ space: 8 }) {
      CircleIconBtn({ icon: $r('app.media.ic_back'), iconColor: this.palette.iconPrimary, btnSize: 36, iconSize: 20, onTap: () => this.onDismiss() })

      Row({ space: 6 }) {
        Image(UrlHelper.looksLikeUrl(this.inputText) ? $r('app.media.ic_globe') : $r('app.media.ic_search'))
          .width(16).height(16).fillColor(this.palette.accent).margin({ left: 10 })
        TextInput({ text: this.inputText, placeholder: '搜索或输入网址' })
          .id('molly_omnibox_input').defaultFocus(true).fontSize(15)
          .fontColor(this.palette.textPrimary).placeholderColor(this.palette.textSecondary)
          .caretColor(this.palette.accent).backgroundColor(Color.Transparent)
          .enterKeyType(EnterKeyType.Go).layoutWeight(1).height(40).padding({ left: 2, right: 2 })
          .onChange((val: string) => { this.inputText = val; })
          .onSubmit(() => { if (this.inputText.trim().length > 0) { this.onSubmit(this.inputText); } })
        if (this.inputText.length > 0) {
          CircleIconBtn({ icon: $r('app.media.ic_close'), iconColor: this.palette.iconPrimary, btnSize: 30, iconSize: 16, onTap: () => { this.inputText = ''; } })
        }
      }.height(42).layoutWeight(1).padding({ right: 4 }).borderRadius(21).backgroundColor(this.palette.omniboxFocusedBg)
        .border({ width: 1.5, color: this.palette.accent })
    }.width('100%').padding({ left: 8, right: 12, top: 8, bottom: 8 }).backgroundColor(this.palette.toolbarBg)
  }

  @Builder
  private CurrentPageQuickBar() {
    if (this.initialUrl.length > 0) {
      Row({ space: 10 }) {
        SiteFavicon({
          palette: this.palette, url: this.initialUrl, title: this.currentTitle,
          isIncognito: this.isIncognito, boxSize: 34, iconSize: 20, radius: 10
        })
        Column({ space: 2 }) {
          Text(UrlHelper.displayTitle(this.currentTitle, this.initialUrl))
            .fontSize(13).fontWeight(FontWeight.Medium).fontColor(this.palette.textPrimary).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          Text(this.initialUrl).fontSize(11).fontColor(this.palette.textSecondary).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        }.alignItems(HorizontalAlign.Start).layoutWeight(1)
        CircleIconBtn({
          icon: $r('app.media.ic_share'), iconColor: this.palette.iconPrimary, btnBg: this.palette.chipBg, btnSize: 34, iconSize: 17,
          onTap: () => { this.onDismiss(); this.onShareUrl(this.currentTitle, this.initialUrl); }
        })
        CircleIconBtn({
          icon: $r('app.media.ic_copy'), iconColor: this.palette.iconPrimary, btnBg: this.palette.chipBg, btnSize: 34, iconSize: 18,
          onTap: () => this.onCopyUrl(this.initialUrl)
        })
      }.width('100%').padding({ left: 16, right: 14, top: 10, bottom: 10 })
        .backgroundColor(this.palette.surfaceElevated).border({ width: { bottom: 0.5 }, color: this.palette.divider })
    }
  }

  @Builder
  private EngineQuickStrip() {
    if (this.inputText.trim().length > 0) {
      Scroll() {
        Row({ space: 6 }) {
          ForEach(SEARCH_ENGINES, (eng: SearchEngineOption) => {
            Text(eng.name)
              .fontSize(12)
              .fontWeight(eng.id === this.searchEngine ? FontWeight.Medium : FontWeight.Normal)
              .fontColor(eng.id === this.searchEngine ? this.palette.accent : this.palette.textPrimary)
              .padding({ left: 12, right: 12, top: 6, bottom: 6 })
              .borderRadius(14)
              .backgroundColor(eng.id === this.searchEngine ? this.palette.accentSoftBg : this.palette.chipBg)
              .border({ width: eng.id === this.searchEngine ? 0.8 : 0, color: this.palette.accent })
              .animation({ duration: MOTION_MICRO, curve: Curve.FastOutSlowIn })
              .onClick(() => {
                const q = this.inputText.trim();
                if (q.length > 0) { this.onSubmit(`${eng.queryPrefix}${encodeURIComponent(q)}`); }
              })
          }, (eng: SearchEngineOption) => `${eng.id}_${eng.id === this.searchEngine}_${this.palette.isDark}`)
        }.padding({ left: 14, right: 14, top: 7, bottom: 7 })
      }
      .scrollable(ScrollDirection.Horizontal).scrollBar(BarState.Off)
      .width('100%').backgroundColor(this.palette.surfaceElevated)
      .border({ width: { bottom: 0.5 }, color: this.palette.divider })
      .transition(TransitionEffect.OPACITY.animation({ duration: MOTION_MICRO, curve: Curve.FastOutSlowIn }))
    }
  }

  @Builder
  private SuggestionList() {
    if (this.inputText.trim().length === 0 && this.bookmarks.length === 0 && this.history.length === 0) {
      EmptyStateView({
        palette: this.palette,
        icon: $r('app.media.ic_search'),
        title: '搜索或输入网址',
        subtitle: '输入关键词快速搜索，或直接访问网址'
      })
    } else {
      List() {
        ForEach(this.buildSuggestions(), (item: OmniboxSuggestion, idx: number) => {
          ListItem() {
            Row({ space: 12 }) {
              if (item.kind === 'bookmark' || item.kind === 'history') {
                Stack({ alignContent: Alignment.BottomEnd }) {
                  SiteFavicon({
                    palette: this.palette, url: item.targetUrl, title: item.title,
                    boxSize: 34, iconSize: 20, radius: 10
                  })
                  if (item.kind === 'bookmark') {
                    Stack({ alignContent: Alignment.Center }) {
                      Image($r('app.media.ic_star_filled')).width(9).height(9).fillColor(this.palette.accent)
                    }.width(14).height(14).borderRadius(7).backgroundColor(this.palette.surfaceElevated)
                      .border({ width: 0.6, color: this.palette.divider })
                  }
                }
              } else {
                Stack({ alignContent: Alignment.Center }) {
                  Image(this.getSuggestionIcon(item.kind)).width(17).height(17).fillColor(this.palette.textSecondary)
                }.width(34).height(34).borderRadius(17).backgroundColor(this.palette.chipBg)
              }
              Column({ space: 2 }) {
                Text(item.title).fontSize(14).fontColor(this.palette.textPrimary).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
                Text(item.subtitle).fontSize(12).fontColor(this.palette.textSecondary).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
              }.alignItems(HorizontalAlign.Start).layoutWeight(1)
              CircleIconBtn({
                icon: $r('app.media.ic_arrow_up_left'), iconColor: this.palette.textSecondary, btnSize: 32, iconSize: 16,
                onTap: () => { this.inputText = item.kind === 'search' ? item.title : item.targetUrl; }
              })
            }.width('100%').padding({ left: 14, right: 10, top: 10, bottom: 10 }).onClick(() => this.onSubmit(item.targetUrl))
          }
        }, (item: OmniboxSuggestion, idx: number) => `${item.kind}_${item.targetUrl}_${idx}`)
      }.width('100%').layoutWeight(1).divider({ strokeWidth: 0.5, color: this.palette.divider, startMargin: 60, endMargin: 16 })
    }
  }

  build() {
    Column() {
      Column() {
        if (this.toolbarPosition === ToolbarPosition.TOP) {
          this.InputHeader()
          Divider().strokeWidth(0.5).color(this.palette.divider)
          this.EngineQuickStrip()
          this.CurrentPageQuickBar()
          this.SuggestionList()
        } else {
          this.CurrentPageQuickBar()
          this.SuggestionList()
          this.EngineQuickStrip()
          Divider().strokeWidth(0.5).color(this.palette.divider)
          this.InputHeader()
          Blank().height(4)
        }
      }
      .width('100%').height('100%').constraintSize({ maxWidth: this.layout.settingsMaxWidth })
    }
    .width('100%').height('100%').backgroundColor(this.palette.pageBg).alignItems(HorizontalAlign.Center)
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
    .transition(fullPageTransition())
  }
}
