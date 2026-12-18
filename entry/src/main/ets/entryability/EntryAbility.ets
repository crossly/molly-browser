import { AbilityConstant, Configuration, ConfigurationConstant, UIAbility, Want } from '@kit.AbilityKit';
import { display, KeyboardAvoidMode, window } from '@kit.ArkUI';
import { KernelOptimizer } from '../engine/KernelOptimizer';
import { AdBlocker } from '../engine/AdBlocker';
import { UserAgentManager } from '../engine/UserAgentManager';
import { StorageService } from '../services/StorageService';
import { ShortcutService } from '../services/ShortcutService';
import { applySystemBarStyle } from '../theme/BrowserTheme';

export default class EntryAbility extends UIAbility {
  onCreate(want: Want, _launchParam: AbilityConstant.LaunchParam): void {
    const isDark = this.context.config.colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK;
    AppStorage.setOrCreate<boolean>('systemDarkMode', isDark);
    AppStorage.setOrCreate<boolean>('appInForeground', true);
    AppStorage.setOrCreate<number>('topAvoidHeight', 36);
    AppStorage.setOrCreate<number>('bottomAvoidHeight', 16);
    AppStorage.setOrCreate<string>('incomingUrl', this.extractUrl(want));
    AppStorage.setOrCreate<number>('openDownloadsRequest', this.isOpenDownloadsWant(want) ? Date.now() : 0);

    StorageService.initSync(this.context);
    ShortcutService.initSync(this.context);
    const saved = StorageService.loadSettings();
    const privacyOk = StorageService.isPrivacyAccepted();
    UserAgentManager.setGlobalPreset(saved.userAgentPreset, saved.customUserAgent);
    AdBlocker.setEnabled(saved.adBlockEnabled);
    AdBlocker.loadWhitelist(StorageService.loadAdBlockWhitelist());
    AppStorage.setOrCreate<boolean>('storageReady', true);

    // Strictly skip network preconnect until user accepts Privacy Policy
    KernelOptimizer.bootKernel(saved.renderMode, privacyOk);
  }

  onNewWant(want: Want, _launchParam: AbilityConstant.LaunchParam): void {
    const url = this.extractUrl(want);
    if (url.length > 0) { AppStorage.setOrCreate<string>('incomingUrl', url); }
    if (this.isOpenDownloadsWant(want)) { AppStorage.setOrCreate<number>('openDownloadsRequest', Date.now()); }
  }

  onConfigurationUpdate(cfg: Configuration): void {
    AppStorage.setOrCreate<boolean>('systemDarkMode', cfg.colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK);
  }

  onWindowStageCreate(stage: window.WindowStage): void {
    stage.loadContent('pages/Index', (err) => {
      if (err.code) { return; }
      stage.getMainWindow((winErr, win) => {
        if (!winErr && win) { this.setupWindow(win); }
      });
    });
  }

  onForeground(): void {
    AppStorage.setOrCreate<boolean>('appInForeground', true);
    KernelOptimizer.onAppForeground();
  }

  onBackground(): void {
    AppStorage.setOrCreate<boolean>('appInForeground', false);
    StorageService.flushNow();
    ShortcutService.flushNow();
    KernelOptimizer.onAppBackground();
  }

  private setupWindow(win: window.Window): void {
    const isDark = this.context.config.colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK;
    try {
      win.setWindowLayoutFullScreen(true).then(() => {
        try { win.getUIContext().setKeyboardAvoidMode(KeyboardAvoidMode.RESIZE); } catch (_ke) {}
        applySystemBarStyle(win, isDark);
        this.updateAvoid(win);
      }).catch(() => this.updateAvoid(win));
      win.on('avoidAreaChange', () => this.updateAvoid(win));
    } catch (_e) {}
  }

  private pxToVp(win: window.Window, px: number): number {
    try { return Math.round(win.getUIContext().px2vp(px)); } catch (_e) {}
    try {
      const d = display.getDefaultDisplaySync().densityPixels;
      return d > 0 ? Math.round(px / d) : Math.round(px / 3);
    } catch (_e) { return Math.round(px / 3); }
  }

  private updateAvoid(win: window.Window): void {
    try {
      const top = this.pxToVp(win, win.getWindowAvoidArea(window.AvoidAreaType.TYPE_SYSTEM).topRect.height);
      const bottom = this.pxToVp(win, win.getWindowAvoidArea(window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR).bottomRect.height);
      AppStorage.setOrCreate<number>('topAvoidHeight', top > 0 ? top : 36);
      AppStorage.setOrCreate<number>('bottomAvoidHeight', bottom > 0 ? bottom : 16);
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
