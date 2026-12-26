import { AbilityConstant, Configuration, ConfigurationConstant, systemConfiguration, UIAbility, Want } from '@kit.AbilityKit';
import { deviceInfo, settings } from '@kit.BasicServicesKit';
import { display, KeyboardAvoidMode, window } from '@kit.ArkUI';
import { KernelOptimizer } from '../engine/KernelOptimizer';
import { AdBlocker } from '../engine/AdBlocker';
import { UserAgentManager } from '../engine/UserAgentManager';
import { StorageService } from '../services/StorageService';
import { ShortcutService } from '../services/ShortcutService';
import { DownloadNotificationService } from '../services/DownloadNotificationService';
import { applySystemBarStyle, resolvePalette, syncAppColorMode } from '../theme/BrowserTheme';
import { I18n } from '../theme/I18n';
import { ThemeMode } from '../model/BrowserTypes';
import {
  buildWindowSafeInsets, createDefaultWindowSafeInsets, WindowSafeInsets, windowSafeInsetsEqual
} from '../model/LayoutMetrics';

export default class EntryAbility extends UIAbility {
  private mainWindow: window.Window | null = null;
  private isMultiWindow: boolean = false;
  private foldListening: boolean = false;
  private sysConfigCallback: systemConfiguration.UpdatedCallback | null = null;
  private lastInsets: WindowSafeInsets = createDefaultWindowSafeInsets();
  private lastReducedMotionSyncMs: number = 0;

  private onFoldStatusChange = (status: display.FoldStatus): void => {
    AppStorage.setOrCreate<boolean>('isHalfFolded', status === display.FoldStatus.FOLD_STATUS_HALF_FOLDED);
    if (this.mainWindow) {
      this.updateWindowMetrics(this.mainWindow);
    }
  };

  onCreate(want: Want, _launchParam: AbilityConstant.LaunchParam): void {
    I18n.init(this.context.config.language);
    const isDark = this.context.config.colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK;
    AppStorage.setOrCreate<boolean>('systemDarkMode', isDark);
    this.syncReducedMotion();
    AppStorage.setOrCreate<boolean>('appInForeground', true);
    AppStorage.setOrCreate<WindowSafeInsets>('windowSafeInsets', this.lastInsets);
    AppStorage.setOrCreate<number>('windowWidthVp', 0);
    AppStorage.setOrCreate<number>('windowHeightVp', 0);
    AppStorage.setOrCreate<boolean>('isHalfFolded', false);
    AppStorage.setOrCreate<string>('incomingUrl', this.extractUrl(want));
    AppStorage.setOrCreate<number>('openDownloadsRequest', this.isOpenDownloadsWant(want) ? Date.now() : 0);

    StorageService.initSync(this.context);
    ShortcutService.initSync(this.context);
    const saved = StorageService.loadSettings();
    UserAgentManager.setGlobalPreset(saved.userAgentPreset, saved.customUserAgent, false);
    AdBlocker.setEnabled(saved.adBlockEnabled);
    AdBlocker.loadWhitelist(StorageService.loadAdBlockWhitelist());
    AppStorage.setOrCreate<boolean>('storageReady', true);
    this.registerSystemColorModeListener();
    // Keep onCreate free of blocking ArkWeb engine init so pages/Index paints its first frame immediately
    // and dismisses the system start window without stall. Index warms up KernelOptimizer right after first frame.
  }

  onDestroy(): void {
    this.unregisterSystemColorModeListener();
    DownloadNotificationService.detachContext();
    ShortcutService.detachContext();
  }

  private registerSystemColorModeListener(): void {
    if (this.sysConfigCallback !== null) { return; }
    try {
      if (deviceInfo.sdkApiVersion >= 26) {
        if (deviceInfo.apiAvailable('26.0.0')) {
          const cb: systemConfiguration.UpdatedCallback = {
            onColorModeUpdated: (colorMode: ConfigurationConstant.ColorMode) => {
              if (colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK ||
                colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT) {
                AppStorage.setOrCreate<boolean>('systemDarkMode', colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK);
              }
            }
          };
          this.context.getApplicationContext().onSystemConfigurationUpdated(cb);
          this.sysConfigCallback = cb;
        }
      }
    } catch (_e) {}
  }

  private unregisterSystemColorModeListener(): void {
    if (this.sysConfigCallback === null) { return; }
    const cb = this.sysConfigCallback;
    this.sysConfigCallback = null;
    try {
      if (deviceInfo.sdkApiVersion >= 26) {
        if (deviceInfo.apiAvailable('26.0.0')) {
          this.context.getApplicationContext().offSystemConfigurationUpdated(cb);
        }
      }
    } catch (_e) {}
  }

  onNewWant(want: Want, _launchParam: AbilityConstant.LaunchParam): void {
    const url = this.extractUrl(want);
    if (url.length > 0) { AppStorage.setOrCreate<string>('incomingUrl', url); }
    if (this.isOpenDownloadsWant(want)) { AppStorage.setOrCreate<number>('openDownloadsRequest', Date.now()); }
  }

  onConfigurationUpdate(cfg: Configuration): void {
    const lang = cfg.language && cfg.language.length > 0 ? cfg.language : this.context.config.language;
    I18n.updateFromLanguage(lang);
    const savedTheme = StorageService.loadSettings().themeMode;
    if (savedTheme === ThemeMode.SYSTEM &&
      cfg.colorMode !== undefined &&
      cfg.colorMode !== ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET) {
      AppStorage.setOrCreate<boolean>('systemDarkMode', cfg.colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK);
    }
    this.syncReducedMotion(true);
    if (this.mainWindow) { this.updateWindowMetrics(this.mainWindow); }
  }

  onWindowStageCreate(stage: window.WindowStage): void {
    stage.loadContent('pages/Index', (err) => {
      if (err && err.code) { return; }
      try {
        const win = stage.getMainWindowSync();
        if (win) { this.setupWindow(win); return; }
      } catch (_syncErr) {}
      stage.getMainWindow((winErr, win) => {
        if ((!winErr || !winErr.code) && win) { this.setupWindow(win); }
      });
    });
  }

  onWindowStageDestroy(): void {
    if (this.foldListening) {
      this.foldListening = false;
      try { display.off('foldStatusChange', this.onFoldStatusChange); } catch (_e) {}
    }
    if (this.mainWindow) {
      try { this.mainWindow.off('avoidAreaChange'); } catch (_e) {}
      try { this.mainWindow.off('windowSizeChange'); } catch (_e) {}
      try { this.mainWindow.off('windowStatusChange'); } catch (_e) {}
    }
    this.mainWindow = null;
  }

  onForeground(): void {
    I18n.updateFromLanguage(this.context.config.language);
    AppStorage.setOrCreate<boolean>('appInForeground', true);
    this.syncReducedMotion();
    if (this.mainWindow) { this.updateWindowMetrics(this.mainWindow); }
    if (StorageService.isPrivacyAccepted()) {
      KernelOptimizer.onAppForeground();
    }
  }

  private syncReducedMotion(force: boolean = false): void {
    const now = Date.now();
    if (!force && this.lastReducedMotionSyncMs > 0 && now - this.lastReducedMotionSyncMs < 500) {
      return;
    }
    this.lastReducedMotionSyncMs = now;
    let reduced = false;
    try {
      const animScale = Number(settings.getValueSync(this.context, 'animator_duration_scale', '1'));
      const transScale = Number(settings.getValueSync(this.context, 'transition_animation_scale', '1'));
      reduced = (!isNaN(animScale) && animScale <= 0) || (!isNaN(transScale) && transScale <= 0);
    } catch (_e) {}
    AppStorage.setOrCreate<boolean>('reducedMotion', reduced);
  }

  onBackground(): void {
    AppStorage.setOrCreate<boolean>('appInForeground', false);
    StorageService.flushNow();
    KernelOptimizer.onAppBackground();
  }

  private setupWindow(win: window.Window): void {
    this.mainWindow = win;
    const systemDark = this.context.config.colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK;
    const savedTheme = StorageService.loadSettings().themeMode;
    syncAppColorMode(this.context, savedTheme);
    const initialPalette = resolvePalette(savedTheme, systemDark, false);
    try {
      // Keep native safe-area layout (ignoreSafeArea=0) so ArkUI natively handles
      // status bar, 3-button navigation, gesture indicator, and soft keyboard RESIZE.
      try { win.getUIContext().setKeyboardAvoidMode(KeyboardAvoidMode.RESIZE); } catch (_ke) {}
      applySystemBarStyle(win, initialPalette.isDark, initialPalette.textPrimary);
      this.startFoldListener();
      this.updateWindowMetrics(win);
      win.on('avoidAreaChange', () => this.updateAvoid(win));
      win.on('windowSizeChange', (size: window.Size) => {
        if (size && size.width > 0 && size.height > 0) {
          this.publishWindowSize(win, size.width, size.height);
        }
        this.updateAvoid(win);
      });
      win.on('windowStatusChange', (status: window.WindowStatusType) => {
        this.isMultiWindow = status === window.WindowStatusType.SPLIT_SCREEN || status === window.WindowStatusType.FLOATING;
        this.updateAvoid(win);
      });
    } catch (_e) {}
  }

  private startFoldListener(): void {
    if (this.foldListening) { return; }
    try {
      if (display.isFoldable()) {
        const s = display.getFoldStatus();
        AppStorage.setOrCreate<boolean>('isHalfFolded', s === display.FoldStatus.FOLD_STATUS_HALF_FOLDED);
        display.on('foldStatusChange', this.onFoldStatusChange);
        this.foldListening = true;
      }
    } catch (_e) {}
  }

  private updateWindowMetrics(win: window.Window): void {
    try {
      const status = win.getWindowStatus();
      this.isMultiWindow = status === window.WindowStatusType.SPLIT_SCREEN || status === window.WindowStatusType.FLOATING;
    } catch (_se) {}
    try {
      const rect = win.getWindowProperties().windowRect;
      if (rect && rect.width > 0 && rect.height > 0) {
        this.publishWindowSize(win, rect.width, rect.height);
      }
    } catch (_e) {}
    this.updateAvoid(win);
  }

  private publishWindowSize(win: window.Window, widthPx: number, heightPx: number): void {
    const wVp = this.pxToVp(win, widthPx);
    const hVp = this.pxToVp(win, heightPx);
    if (wVp > 0 && hVp > 0) {
      AppStorage.setOrCreate<number>('windowWidthVp', wVp);
      AppStorage.setOrCreate<number>('windowHeightVp', hVp);
    }
  }

  private pxToVp(win: window.Window, px: number): number {
    if (px <= 0) { return 0; }
    try { return Math.round(win.getUIContext().px2vp(px)); } catch (_e) {}
    try {
      const d = display.getDefaultDisplaySync().densityPixels;
      return d > 0 ? Math.round(px / d) : Math.round(px / 3);
    } catch (_e) { return Math.round(px / 3); }
  }

  private updateAvoid(win: window.Window): void {
    try {
      const sysArea = win.getWindowAvoidArea(window.AvoidAreaType.TYPE_SYSTEM);
      const navArea = win.getWindowAvoidArea(window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR);
      let cutoutTop = 0; let cutoutLeft = 0; let cutoutRight = 0;
      try {
        const cutoutArea = win.getWindowAvoidArea(window.AvoidAreaType.TYPE_CUTOUT);
        cutoutTop = this.pxToVp(win, cutoutArea.topRect.height);
        cutoutLeft = this.pxToVp(win, cutoutArea.leftRect.width);
        cutoutRight = this.pxToVp(win, cutoutArea.rightRect.width);
      } catch (_ce) {}
      const next = buildWindowSafeInsets(
        this.pxToVp(win, sysArea.topRect.height),
        this.pxToVp(win, sysArea.bottomRect.height),
        this.pxToVp(win, sysArea.leftRect.width),
        this.pxToVp(win, sysArea.rightRect.width),
        this.pxToVp(win, navArea.bottomRect.height),
        cutoutTop, cutoutLeft, cutoutRight,
        this.isMultiWindow
      );
      if (!windowSafeInsetsEqual(this.lastInsets, next)) {
        this.lastInsets = next;
        AppStorage.setOrCreate<WindowSafeInsets>('windowSafeInsets', next);
      }
    } catch (_e) {}
  }

  private extractUrl(want: Want): string {
    return want?.uri && (want.uri.startsWith('http://') || want.uri.startsWith('https://')) ? want.uri : '';
  }

  private isOpenDownloadsWant(want: Want): boolean {
    const params = want?.parameters as Record<string, Object> | undefined;
    return params !== undefined && params['mollyAction'] === 'open_downloads';
  }
}
