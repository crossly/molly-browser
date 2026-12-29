import {
  buildSearchUrl, CN_SEARCH_ENGINES, getOverseasGlobalSearchEngines, getSearchEngineLabel, GLOBAL_SEARCH_ENGINES,
  HistoryItem, isValidCustomSearchTemplate, OmniboxRecentEntry, OmniboxSuggestion, resolveSearchEngineOption,
  SearchEngineId, SearchEngineOption, ToolbarPosition
} from '../model/BrowserTypes';
import { AppConfig } from '../model/AppConfig';
import { createDefaultLayoutMetrics, createDefaultWindowSafeInsets, LayoutMetrics, WindowSafeInsets } from '../model/LayoutMetrics';
import { BrowserPalette, fastMotion, fireHaptic, fullPageTransition, HAPTIC_TICK, MOTION_MICRO } from '../theme/BrowserTheme';
import { I18n, trLang } from '../theme/I18n';
import { UrlHelper } from '../engine/UrlHelper';
import { CircleIconBtn, ConfirmDialog, EmptyStateView, SiteFavicon } from './OverlayPrimitives';

@Component
export struct OmniboxOverlay {
  @StorageProp('windowSafeInsets') windowSafeInsets: WindowSafeInsets = createDefaultWindowSafeInsets();
  @StorageProp('appIsZh') @Watch('rebuildSuggestions') isZh: boolean = I18n.isZh();
  @StorageProp('appIsMainlandCn') isMainlandCn: boolean = I18n.isMainlandChina();
  @Prop palette: BrowserPalette; @Prop toolbarPosition: ToolbarPosition = ToolbarPosition.BOTTOM;
  @Prop layout: LayoutMetrics = createDefaultLayoutMetrics(); @Prop initialUrl: string = ''; @Prop currentTitle: string = '';
  @Prop isIncognito: boolean = false; @Prop @Watch('onEngineChange') searchEngine: SearchEngineId = SearchEngineId.BAIDU;
  @Prop @Watch('onEngineChange') customSearchEngineName: string = '';
  @Prop @Watch('onEngineChange') customSearchEngineTemplate: string = '';
  @Link @Watch('rebuildSuggestions') omniboxRecent: OmniboxRecentEntry[];
  @Link @Watch('rebuildSuggestions') history: HistoryItem[];
  @State @Watch('onSearchQueryChange') inputText: string = '';
  @State suggestions: OmniboxSuggestion[] = [];
  @State inputLooksLikeUrl: boolean = false;
  @State showingRecentHeader: boolean = false;
  @State confirmingClearRecent: boolean = false;

  private inputController: TextInputController = new TextInputController();
  private focusTimerId: number = -1;
  private suggestTimerId: number = -1;

  onSubmit: (rawInput: string, queryHint?: string) => void = () => {};
  onCopyUrl: (url: string) => void = () => {};
  onShareUrl: (title: string, url: string) => void = () => {};
  onDeleteRecent: (id: string) => void = () => {};
  onClearRecent: () => void = () => {};
  onDismiss: () => void = () => {};
  onRegisterBack: (handler: (() => boolean) | undefined) => void = () => {};

  aboutToAppear(): void {
    this.inputText = this.initialUrl;
    this.rebuildSuggestions();
    this.onRegisterBack((): boolean => {
      if (this.confirmingClearRecent) { this.confirmingClearRecent = false; return true; }
      return false;
    });
  }

  aboutToDisappear(): void {
    this.onRegisterBack(undefined);
    this.clearSuggestDebounce();
    if (this.focusTimerId !== -1) { clearTimeout(this.focusTimerId); this.focusTimerId = -1; }
  }

  private t(zh: string, en: string): string { return trLang(this.isZh, zh, en); }

  private clearSuggestDebounce(): void {
    if (this.suggestTimerId !== -1) { clearTimeout(this.suggestTimerId); this.suggestTimerId = -1; }
  }

  private activateInputCursor(selectAll: boolean): void {
    try { this.getUIContext().getFocusController().requestFocus('molly_omnibox_input'); } catch (_e) {}
    try {
      if (selectAll && this.inputText.length > 0) {
        this.inputController.setTextSelection(0, this.inputText.length);
      } else {
        this.inputController.caretPosition(this.inputText.length);
      }
    } catch (_e) {}
  }

  private scheduleInitialFocus(): void {
    this.activateInputCursor(true);
    if (this.focusTimerId !== -1) { clearTimeout(this.focusTimerId); }
    this.focusTimerId = setTimeout(() => {
      this.focusTimerId = -1;
      this.activateInputCursor(true);
    }, 80);
  }

  private onEngineChange(): void { this.rebuildSuggestions(); }

  private onSearchQueryChange(): void {
    const query = this.inputText.trim();
    this.inputLooksLikeUrl = UrlHelper.looksLikeUrl(query);
    this.clearSuggestDebounce();
    if (query.length === 0) { this.rebuildSuggestions(); return; }
    this.suggestTimerId = setTimeout(() => { this.suggestTimerId = -1; this.rebuildSuggestions(); }, 80);
  }

  private rebuildSuggestions(): void {
    this.clearSuggestDebounce();
    const query = this.inputText.trim();
    const untouchedInitial = this.initialUrl.length > 0 && query === this.initialUrl.trim();
    const isFiltering = query.length > 0 && !untouchedInitial;
    const isUrl = UrlHelper.looksLikeUrl(query);
    this.inputLooksLikeUrl = isUrl;

    const list: OmniboxSuggestion[] = [];
    const engine = resolveSearchEngineOption(this.searchEngine, this.customSearchEngineName, this.customSearchEngineTemplate);
    const engineLabel = getSearchEngineLabel(engine, this.isZh);
    if (isFiltering) {
      if (isUrl) {
        const resolved = UrlHelper.resolveInput(query, this.searchEngine, this.customSearchEngineName, this.customSearchEngineTemplate);
        list.push({ kind: 'url', title: query, subtitle: this.t(`直接访问 ${resolved}`, `Go to ${resolved}`), targetUrl: resolved, fillText: query });
      }
      list.push({
        kind: 'search', title: query, subtitle: this.t(`使用 ${engineLabel} 搜索`, `Search with ${engineLabel}`),
        targetUrl: buildSearchUrl(engine, query), fillText: query
      });
    }

    const lower = isFiltering ? query.toLowerCase() : '';
    const seen = new Set<string>();
    let addedRecent = 0;

    // Prioritize recent entries submitted through this Omnibox (never suggest bookmarks here)
    for (let i = 0; i < this.omniboxRecent.length && list.length < 12; i++) {
      const rec = this.omniboxRecent[i];
      const match = lower.length === 0 ||
        rec.query.toLowerCase().indexOf(lower) >= 0 ||
        rec.targetUrl.toLowerCase().indexOf(lower) >= 0;
      const dedupeKey = rec.kind === 'search' ? `s:${rec.query.toLowerCase()}` : `u:${rec.targetUrl}`;
      if (match && !seen.has(dedupeKey)) {
        seen.add(dedupeKey);
        addedRecent++;
        if (rec.kind === 'search') {
          list.push({
            id: rec.id, kind: 'recent_search', title: rec.query, subtitle: this.t(`最近搜索 · ${engineLabel}`, `Recent search · ${engineLabel}`),
            targetUrl: buildSearchUrl(engine, rec.query), fillText: rec.query
          });
        } else {
          list.push({
            id: rec.id, kind: 'recent_url', title: rec.query || UrlHelper.formatDisplayHost(rec.targetUrl) || rec.targetUrl,
            subtitle: rec.targetUrl, targetUrl: rec.targetUrl, fillText: rec.targetUrl
          });
        }
      }
    }

    // When actively typing to filter, also match recent visited history URLs (still excluding bookmarks)
    if (isFiltering) {
      for (let i = 0; i < this.history.length && list.length < 10; i++) {
        const h = this.history[i];
        const dedupeKey = `u:${h.url}`;
        if ((h.title.toLowerCase().indexOf(lower) >= 0 || h.url.toLowerCase().indexOf(lower) >= 0) && !seen.has(dedupeKey)) {
          seen.add(dedupeKey);
          list.push({ kind: 'history', title: UrlHelper.displayTitle(h.title, h.url), subtitle: h.url, targetUrl: h.url, fillText: h.url });
        }
      }
    }

    this.showingRecentHeader = !isFiltering && addedRecent > 0;
    this.suggestions = list;
  }

  private submitSuggestion(item: OmniboxSuggestion): void {
    if (item.kind === 'search' || item.kind === 'recent_search') {
      this.onSubmit(item.targetUrl, item.title);
    } else {
      this.onSubmit(item.targetUrl);
    }
  }

  @Builder private InputHeader() {
    Row({ space: 8 }) {
      CircleIconBtn({ icon: $r('app.media.ic_back'), iconColor: this.palette.iconPrimary, btnSize: 36, iconSize: 20, onTap: () => this.onDismiss() })
      Row({ space: 6 }) {
        Image(this.inputLooksLikeUrl ? $r('app.media.ic_globe') : $r('app.media.ic_search')).width(16).height(16).fillColor(this.palette.accent).margin({ left: 10 })
        TextInput({ text: this.inputText, placeholder: this.t('搜索或输入网址', 'Search or enter URL'), controller: this.inputController })
          .id('molly_omnibox_input').defaultFocus(true).fontSize(15)
          .fontColor(this.palette.textPrimary).placeholderColor(this.palette.textSecondary).caretColor(this.palette.accent).backgroundColor(Color.Transparent)
          .enterKeyType(EnterKeyType.Go).layoutWeight(1).height(40).padding({ left: 2, right: 2 })
          .onAppear(() => this.scheduleInitialFocus())
          .onChange((val: string) => { this.inputText = val; })
          .onSubmit(() => { if (this.inputText.trim().length > 0) { this.onSubmit(this.inputText); } })
        if (this.inputText.length > 0) {
          CircleIconBtn({
            icon: $r('app.media.ic_close'), iconColor: this.palette.iconPrimary, btnSize: 34, iconSize: 16,
            onTap: () => { this.inputText = ''; this.activateInputCursor(false); }
          })
        }
      }.height(42).layoutWeight(1).padding({ right: 4 }).borderRadius(21).backgroundColor(this.palette.omniboxFocusedBg).border({ width: 1.5, color: this.palette.accent })
    }.width('100%').padding({ left: Math.max(8, this.windowSafeInsets.safeLeft), right: Math.max(12, this.windowSafeInsets.safeRight), top: 8, bottom: 8 }).backgroundColor(this.palette.toolbarBg)
  }

  @Builder private CurrentPageQuickBar() {
    if (this.initialUrl.length > 0) {
      Row({ space: 10 }) {
        SiteFavicon({ palette: this.palette, url: this.initialUrl, title: this.currentTitle, isIncognito: this.isIncognito, boxSize: 34, iconSize: 20, radius: 10 })
        Column({ space: 2 }) {
          Text(UrlHelper.displayTitle(this.currentTitle, this.initialUrl)).fontSize(13).fontWeight(FontWeight.Medium).fontColor(this.palette.textPrimary).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          Text(this.initialUrl).fontSize(11).fontColor(this.palette.textSecondary).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        }.alignItems(HorizontalAlign.Start).layoutWeight(1)
        CircleIconBtn({ icon: $r('app.media.ic_share'), iconColor: this.palette.iconPrimary, btnBg: this.palette.chipBg, btnSize: 34, iconSize: 17, onTap: () => { this.onDismiss(); this.onShareUrl(this.currentTitle, this.initialUrl); } })
        CircleIconBtn({ icon: $r('app.media.ic_copy'), iconColor: this.palette.iconPrimary, btnBg: this.palette.chipBg, btnSize: 34, iconSize: 18, onTap: () => this.onCopyUrl(this.initialUrl) })
      }.width('100%').padding({ left: 16, right: 14, top: 10, bottom: 10 }).backgroundColor(this.palette.surfaceElevated).border({ width: { bottom: 0.5 }, color: this.palette.divider })
    }
  }

  @Builder private EngineQuickChip(eng: SearchEngineOption) {
    Text(getSearchEngineLabel(eng, this.isZh))
      .fontSize(12.5)
      .fontWeight(this.searchEngine === eng.id ? FontWeight.Medium : FontWeight.Normal)
      .fontColor(this.searchEngine === eng.id ? this.palette.accent : this.palette.textPrimary)
      .padding({ left: 12, right: 12, top: 6, bottom: 6 }).borderRadius(15)
      .backgroundColor(this.searchEngine === eng.id ? this.palette.accentSoftBg : this.palette.chipBg)
      .border({ width: this.searchEngine === eng.id ? 0.8 : 0, color: this.palette.accent })
      .animation(fastMotion(MOTION_MICRO))
      .onClick(() => { const q = this.inputText.trim(); if (q.length > 0) { this.onSubmit(buildSearchUrl(eng, q), q); } })
  }

  private quickEngines(): SearchEngineOption[] {
    const list: SearchEngineOption[] = [];
    if (this.isMainlandCn) {
      for (let i = 0; i < CN_SEARCH_ENGINES.length; i++) { list.push(CN_SEARCH_ENGINES[i]); }
      for (let i = 0; i < GLOBAL_SEARCH_ENGINES.length; i++) { list.push(GLOBAL_SEARCH_ENGINES[i]); }
    } else if (AppConfig.IS_APPGALLERY) {
      const globalList = getOverseasGlobalSearchEngines(this.isZh);
      for (let i = 0; i < globalList.length; i++) { list.push(globalList[i]); }
    } else {
      const globalList = getOverseasGlobalSearchEngines(this.isZh);
      for (let i = 0; i < globalList.length; i++) { list.push(globalList[i]); }
      for (let i = 0; i < CN_SEARCH_ENGINES.length; i++) {
        if (CN_SEARCH_ENGINES[i].id !== SearchEngineId.BING) { list.push(CN_SEARCH_ENGINES[i]); }
      }
    }
    if (isValidCustomSearchTemplate(this.customSearchEngineTemplate)) {
      list.push(resolveSearchEngineOption(SearchEngineId.CUSTOM, this.customSearchEngineName, this.customSearchEngineTemplate));
    }
    return list;
  }

  @Builder private EngineQuickStrip() {
    if (this.inputText.trim().length > 0) {
      Scroll() {
        Row({ space: 6 }) {
          ForEach(this.quickEngines(), (eng: SearchEngineOption) => {
            this.EngineQuickChip(eng)
          }, (eng: SearchEngineOption) => `${eng.id}_${this.isZh ? 1 : 0}`)
        }.padding({ left: 14, right: 14, top: 7, bottom: 7 })
      }.scrollable(ScrollDirection.Horizontal).scrollBar(BarState.Off).width('100%').backgroundColor(this.palette.surfaceElevated)
        .border({ width: { bottom: 0.5 }, color: this.palette.divider }).transition(TransitionEffect.OPACITY.animation(fastMotion(MOTION_MICRO)))
    }
  }

  @Builder private SuggestionRow(item: OmniboxSuggestion) {
    Row({ space: 12 }) {
      if (item.kind === 'recent_url' || item.kind === 'history') {
        SiteFavicon({ palette: this.palette, url: item.targetUrl, title: item.title, boxSize: 34, iconSize: 20, radius: 10 })
      } else if (item.kind === 'recent_search') {
        Stack({ alignContent: Alignment.Center }) {
          Image($r('app.media.ic_history')).width(17).height(17).fillColor(this.palette.accent)
        }.width(34).height(34).borderRadius(17).backgroundColor(this.palette.accentSoftBg)
      } else {
        Stack({ alignContent: Alignment.Center }) {
          Image(item.kind === 'url' ? $r('app.media.ic_globe') : $r('app.media.ic_search')).width(17).height(17).fillColor(this.palette.textSecondary)
        }.width(34).height(34).borderRadius(17).backgroundColor(this.palette.chipBg)
      }
      Column({ space: 2 }) {
        Text(item.title).fontSize(14).fontColor(this.palette.textPrimary).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(item.subtitle).fontSize(12).fontColor(this.palette.textSecondary).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
      }.alignItems(HorizontalAlign.Start).layoutWeight(1)
      CircleIconBtn({
        icon: $r('app.media.ic_arrow_up_left'), iconColor: this.palette.textSecondary, btnSize: 34, iconSize: 16,
        onTap: () => {
          this.inputText = item.fillText || (item.kind === 'search' || item.kind === 'recent_search' ? item.title : item.targetUrl);
          this.activateInputCursor(false);
        }
      })
      if ((item.kind === 'recent_search' || item.kind === 'recent_url') && item.id && item.id.length > 0) {
        CircleIconBtn({
          icon: $r('app.media.ic_close'), iconColor: this.palette.textSecondary, btnSize: 34, iconSize: 14,
          onTap: () => { fireHaptic(HAPTIC_TICK); this.onDeleteRecent(item.id || ''); }
        })
      }
    }.width('100%').padding({ left: 14, right: 10, top: 10, bottom: 10 }).onClick(() => this.submitSuggestion(item))
  }

  @Builder private SuggestionList() {
    if (this.suggestions.length === 0) {
      EmptyStateView({
        palette: this.palette,
        icon: $r('app.media.ic_search'),
        title: this.t('搜索或输入网址', 'Search or enter URL'),
        subtitle: this.t('最近通过这里搜索或直接访问的页面将展示在此处', 'Recent searches and visited sites will appear here')
      })
    } else {
      Column() {
        if (this.showingRecentHeader) {
          Row() {
            Text(this.t('最近搜索与访问', 'Recent searches & visits')).fontSize(12).fontWeight(FontWeight.Medium).fontColor(this.palette.textSecondary).layoutWeight(1)
            Text(this.t('清空', 'Clear')).fontSize(12).fontWeight(FontWeight.Medium).fontColor(this.palette.danger)
              .padding({ left: 8, right: 4, top: 4, bottom: 4 })
              .onClick(() => {
                fireHaptic(HAPTIC_TICK);
                if (this.omniboxRecent.length > 1) {
                  this.confirmingClearRecent = true;
                } else {
                  this.onClearRecent();
                }
              })
          }.width('100%').padding({ left: 16, right: 14, top: 10, bottom: 4 }).alignItems(VerticalAlign.Center)
        }
        List() {
          ForEach(this.suggestions, (item: OmniboxSuggestion) => {
            ListItem() {
              this.SuggestionRow(item)
            }
          }, (item: OmniboxSuggestion) => item.id
            ? `${item.kind}_${item.id}_${this.searchEngine}_${this.isZh ? 1 : 0}`
            : ((item.kind === 'search' || item.kind === 'url') ? `${item.kind}_${item.title}_${this.searchEngine}_${this.isZh ? 1 : 0}` : `${item.kind}_${item.targetUrl}_${this.isZh ? 1 : 0}`))
        }.width('100%').layoutWeight(1).edgeEffect(EdgeEffect.Spring).divider({ strokeWidth: 0.5, color: this.palette.divider, startMargin: 60, endMargin: 16 })
      }.width('100%').layoutWeight(1)
    }
  }

  build() {
    Stack() {
      Column() {
        Column() {
          if (this.toolbarPosition === ToolbarPosition.TOP) {
            this.InputHeader(); Divider().strokeWidth(0.5).color(this.palette.divider); this.EngineQuickStrip(); this.CurrentPageQuickBar(); this.SuggestionList()
          } else {
            this.CurrentPageQuickBar(); this.SuggestionList(); this.EngineQuickStrip(); Divider().strokeWidth(0.5).color(this.palette.divider); this.InputHeader(); Blank().height(4)
          }
        }.width('100%').height('100%').constraintSize({ maxWidth: this.layout.settingsMaxWidth })
      }.width('100%').height('100%').backgroundColor(this.palette.pageBg).alignItems(HorizontalAlign.Center)

      if (this.confirmingClearRecent) {
        ConfirmDialog({
          palette: this.palette,
          title: this.t('清空最近搜索与访问？', 'Clear recent searches & visits?'),
          message: this.t(`将清除全部 ${this.omniboxRecent.length} 条最近搜索与访问记录，清除后无法恢复。`, `This will permanently clear all ${this.omniboxRecent.length} recent items.`),
          confirmLabel: this.t('确认清空', 'Clear'),
          danger: true,
          onCancel: () => { this.confirmingClearRecent = false; },
          onConfirm: () => { this.confirmingClearRecent = false; this.onClearRecent(); }
        })
      }
    }.width('100%').height('100%').backgroundColor(this.palette.pageBg)
      .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM]).transition(fullPageTransition())
  }
}
