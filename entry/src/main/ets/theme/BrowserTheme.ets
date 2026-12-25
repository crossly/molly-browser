import { curves, window } from '@kit.ArkUI';
import { common, ConfigurationConstant } from '@kit.AbilityKit';
import { vibrator } from '@kit.SensorServiceKit';
import { ThemeMode } from '../model/BrowserTypes';
import { UrlHelper } from '../engine/UrlHelper';

export interface BrowserPalette {
  isDark: boolean; isIncognito: boolean; pageBg: string; toolbarBg: string; floatingBarBg: string; floatingBorder: string;
  glassOmniboxBg: string; glassFallbackBg: string; glassBorder: string;
  omniboxBg: string; omniboxFocusedBg: string; surfaceElevated: string; cardBg: string; cardBorder: string;
  textPrimary: string; textSecondary: string; iconPrimary: string; iconDisabled: string;
  accent: string; onAccent: string; accentSoftBg: string; brandTitle: string; progressColor: string;
  divider: string; scrim: string; danger: string; onDanger: string; dangerSoftBg: string;
  success: string; successSoftBg: string; warning: string; warningSoftBg: string;
  onSolidBadge: string; iconBoxElevatedBg: string; topScrimStart: string;
  chipBg: string; shadowColor: string;
}

export const MOTION_MICRO: number = 140;
export const MOTION_SWIPE_SNAP: number = 160;
export const MOTION_STANDARD: number = 200;
export const MOTION_SHEET: number = 240;
export const MOTION_EMPHASIS: number = 280;

export function isReducedMotion(override?: boolean): boolean {
  if (override !== undefined) { return override; }
  return AppStorage.get<boolean>('reducedMotion') === true;
}

export function resolveMotionDuration(baseMs: number, reducedMotion?: boolean): number {
  return isReducedMotion(reducedMotion) ? Math.min(80, baseMs) : baseMs;
}

export function fastMotion(baseMs: number = MOTION_MICRO, reducedMotion?: boolean): AnimateParam {
  return {
    duration: resolveMotionDuration(baseMs, reducedMotion),
    curve: Curve.FastOutSlowIn,
    expectedFrameRateRange: { min: 60, max: 120, expected: 120 }
  };
}

export function springSnappy(reducedMotion?: boolean): AnimateParam {
  if (isReducedMotion(reducedMotion)) {
    return { duration: 80, curve: Curve.EaseOut };
  }
  return {
    duration: 220,
    curve: curves.springMotion(0.32, 0.86),
    expectedFrameRateRange: { min: 60, max: 120, expected: 120 }
  };
}

export function springSmooth(reducedMotion?: boolean): AnimateParam {
  if (isReducedMotion(reducedMotion)) {
    return { duration: 90, curve: Curve.EaseOut };
  }
  return {
    duration: 320,
    curve: curves.springMotion(0.42, 0.90),
    expectedFrameRateRange: { min: 60, max: 120, expected: 120 }
  };
}

export const RADIUS_ICON_BOX: number = 12;
export const RADIUS_INPUT: number = 14;
export const RADIUS_SUBCARD: number = 16;
export const RADIUS_POPOVER: number = 24;
export const RADIUS_CARD: number = 22;
export const RADIUS_DIALOG: number = 28;

export const PREVIEW_SCRIM_START: string = '#00000000';
export const PREVIEW_SCRIM_END: string = '#9E000000';
export const PREVIEW_ON_SCRIM_TEXT: string = '#FFFFFF';
export const PREVIEW_BADGE_BG: string = '#A61F1F1F';

export const HAPTIC_TICK: number = 10;
export const HAPTIC_THRESHOLD: number = 14;
export const HAPTIC_LONG_PRESS: number = 16;

const LIGHT: BrowserPalette = {
  isDark: false, isIncognito: false, pageBg: '#F7F5F4', toolbarBg: '#F7F5F4', floatingBarBg: '#FFFFFF', floatingBorder: '#12141416',
  glassOmniboxBg: '#09141416', glassFallbackBg: '#C4FFFFFF', glassBorder: '#E6FFFFFF',
  omniboxBg: '#EFECEB', omniboxFocusedBg: '#E7E3E1', surfaceElevated: '#FFFFFF', cardBg: '#FFFFFF', cardBorder: '#10141416',
  textPrimary: '#141416', textSecondary: '#5E5C60', iconPrimary: '#242428', iconDisabled: '#B5B2B8',
  accent: '#185EA8', onAccent: '#FFFFFF', accentSoftBg: '#16185EA8', brandTitle: '#185EA8', progressColor: '#185EA8',
  divider: '#12141416', scrim: '#52141016', danger: '#D93025', onDanger: '#FFFFFF', dangerSoftBg: '#16D93025',
  success: '#0F7650', successSoftBg: '#160F7650', warning: '#B45309', warningSoftBg: '#1AB45309',
  onSolidBadge: '#FFFFFF', iconBoxElevatedBg: '#FFFFFF', topScrimStart: '#61F7F5F4',
  chipBg: '#EFECEB', shadowColor: '#1E141016'
};
const DARK: BrowserPalette = {
  isDark: true, isIncognito: false, pageBg: '#0B0B0D', toolbarBg: '#111115', floatingBarBg: '#16161A', floatingBorder: '#1EFFFFFF',
  glassOmniboxBg: '#24000000', glassFallbackBg: '#D816161C', glassBorder: '#30FFFFFF',
  omniboxBg: '#222228', omniboxFocusedBg: '#2B2B33', surfaceElevated: '#1C1C22', cardBg: '#16161A', cardBorder: '#16FFFFFF',
  textPrimary: '#F7F7FA', textSecondary: '#A8A6B0', iconPrimary: '#EFEFF4', iconDisabled: '#5A5862',
  accent: '#66B8FF', onAccent: '#06203A', accentSoftBg: '#2466B8FF', brandTitle: '#66B8FF', progressColor: '#66B8FF',
  divider: '#1AFFFFFF', scrim: '#8C000000', danger: '#FF5C77', onDanger: '#2A0810', dangerSoftBg: '#24FF5C77',
  success: '#3CD093', successSoftBg: '#243CD093', warning: '#F0C36D', warningSoftBg: '#24F0C36D',
  onSolidBadge: '#0B0B0D', iconBoxElevatedBg: '#222228', topScrimStart: '#610B0B0D',
  chipBg: '#222228', shadowColor: '#59000000'
};
const INCOGNITO: BrowserPalette = {
  isDark: true, isIncognito: true, pageBg: '#0E0C12', toolbarBg: '#14111A', floatingBarBg: '#1C1826', floatingBorder: '#28C58AF9',
  glassOmniboxBg: '#24000000', glassFallbackBg: '#DE1E1A2A', glassBorder: '#3AC58AF9',
  omniboxBg: '#252130', omniboxFocusedBg: '#2F2A3E', surfaceElevated: '#211D2C', cardBg: '#191622', cardBorder: '#1CFFFFFF',
  textPrimary: '#F7F7FA', textSecondary: '#A8ABB3', iconPrimary: '#EFEFF4', iconDisabled: '#5F5B6B',
  accent: '#C58AF9', onAccent: '#231336', accentSoftBg: '#26C58AF9', brandTitle: '#C58AF9', progressColor: '#C58AF9',
  divider: '#1EFFFFFF', scrim: '#99000000', danger: '#FF5C77', onDanger: '#2A0810', dangerSoftBg: '#24FF5C77',
  success: '#4CE09B', successSoftBg: '#224CE09B', warning: '#F0C36D', warningSoftBg: '#24F0C36D',
  onSolidBadge: '#12101A', iconBoxElevatedBg: '#252130', topScrimStart: '#610E0C12',
  chipBg: '#252130', shadowColor: '#66000000'
};

export function resolvePalette(mode: ThemeMode, systemDark: boolean, incognito: boolean): BrowserPalette {
  if (incognito) { return INCOGNITO; }
  return (mode === ThemeMode.DARK || (mode === ThemeMode.SYSTEM && systemDark)) ? DARK : LIGHT;
}

let lastAppliedAppColorMode: ConfigurationConstant.ColorMode | null = null;

/**
 * Keeps HarmonyOS application-level color mode aligned with Molly's theme setting
 * so native Liquid Glass (`uiMaterial.ImmersiveMaterial`), system menus, and toasts
 * always match the active light/dark palette.
 */
export function syncAppColorMode(context: common.Context | undefined, mode: ThemeMode): void {
  if (!context) { return; }
  const target = mode === ThemeMode.DARK
    ? ConfigurationConstant.ColorMode.COLOR_MODE_DARK
    : (mode === ThemeMode.LIGHT
      ? ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT
      : ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET);
  if (lastAppliedAppColorMode === target) { return; }
  try {
    context.getApplicationContext().setColorMode(target);
    lastAppliedAppColorMode = target;
    if (target === ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET) {
      const resolved = (context as common.UIAbilityContext).config?.colorMode;
      if (resolved === ConfigurationConstant.ColorMode.COLOR_MODE_DARK ||
        resolved === ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT) {
        AppStorage.setOrCreate<boolean>('systemDarkMode', resolved === ConfigurationConstant.ColorMode.COLOR_MODE_DARK);
      }
    }
  } catch (_e) {}
}

function fadeEffect(duration: number): TransitionEffect {
  return TransitionEffect.OPACITY.animation({ duration: duration, curve: Curve.FastOutSlowIn });
}
function fadeScale(scale: number, duration: number = MOTION_STANDARD): TransitionEffect {
  return fadeEffect(duration).combine(TransitionEffect.scale({ x: scale, y: scale }).animation({ duration: duration, curve: Curve.FastOutSlowIn }));
}
function fadeSlideY(y: number, duration: number): TransitionEffect {
  return fadeEffect(duration).combine(TransitionEffect.translate({ y: y }).animation({ duration: duration, curve: Curve.FastOutSlowIn }));
}

const T_REDUCED_FADE: TransitionEffect = fadeEffect(70);
const T_INLINE_REVEAL: TransitionEffect = fadeEffect(MOTION_MICRO);
const T_FULL_PAGE: TransitionEffect = fadeEffect(MOTION_STANDARD);
const T_SNACKBAR: TransitionEffect = fadeSlideY(20, MOTION_STANDARD);
const T_POPOVER: TransitionEffect = fadeScale(0.92);

export function fullPageTransition(reduced?: boolean): TransitionEffect { return isReducedMotion(reduced) ? T_REDUCED_FADE : T_FULL_PAGE; }
export function inlineRevealTransition(reduced?: boolean): TransitionEffect { return isReducedMotion(reduced) ? T_REDUCED_FADE : T_INLINE_REVEAL; }
export function snackbarTransition(reduced?: boolean): TransitionEffect { return isReducedMotion(reduced) ? T_REDUCED_FADE : T_SNACKBAR; }
export function popoverTransition(reduced?: boolean): TransitionEffect { return isReducedMotion(reduced) ? T_REDUCED_FADE : T_POPOVER; }

export function fireHaptic(durationMs: number = HAPTIC_TICK): void {
  try { vibrator.startVibration({ type: 'time', duration: durationMs }, { id: 0, usage: 'touch' }).catch(() => {}); } catch (_e) {}
}

export function applySystemBarStyle(
  win: window.Window,
  isDark: boolean,
  contentColor?: string,
  navIsDark?: boolean,
  navContentColor?: string
): void {
  const statusFg = contentColor ?? (isDark ? DARK.textPrimary : LIGHT.textPrimary);
  const resolvedNavDark = navIsDark ?? isDark;
  const navFg = navContentColor ?? (resolvedNavDark ? DARK.textPrimary : LIGHT.textPrimary);
  try {
    win.setWindowSystemBarProperties({
      statusBarColor: '#00000000', statusBarContentColor: statusFg,
      navigationBarColor: '#00000000', navigationBarContentColor: navFg,
      isStatusBarLightIcon: isDark, isNavigationBarLightIcon: resolvedNavDark
    });
  } catch (_e) {}
}

export function formatShortDateTime(ts: number, timeOnly: boolean = false): string {
  const d = new Date(ts);
  const hh = d.getHours().toString().padStart(2, '0');
  const mi = d.getMinutes().toString().padStart(2, '0');
  if (timeOnly) { return `${hh}:${mi}`; }
  return `${(d.getMonth() + 1).toString().padStart(2, '0')}/${d.getDate().toString().padStart(2, '0')} ${hh}:${mi}`;
}

export function getTodayStartMs(): number {
  const d = new Date();
  d.setHours(0, 0, 0, 0);
  return d.getTime();
}

const DARK_HOST_PALETTE: string[] = ['#8AB4F8', '#81C995', '#F28B82', '#FDD663', '#D7AEFB', '#78D9EC', '#AECBFA', '#F6AEA9'];

export function resolveHostBadgeColor(url: string, isDark: boolean, explicitColor?: string): string {
  if (explicitColor && explicitColor.length > 0) {
    if (!isDark) { return explicitColor; }
    const low = explicitColor.toLowerCase();
    return (low === '#1f1f1f' || low === '#24292e' || low === '#000000') ? '#E8EAED' : explicitColor;
  }
  if (!isDark) { return UrlHelper.getAccentForHost(url); }
  return UrlHelper.pickPaletteByHost(url, DARK_HOST_PALETTE);
}

export function resolveExtBadgeColor(ext: string, palette: BrowserPalette): string {
  if (ext === 'PDF') { return palette.danger; }
  if (ext === 'ZIP' || ext === 'RAR' || ext === '7Z') { return palette.warning; }
  if (ext === 'PNG' || ext === 'JPG' || ext === 'JPEG' || ext === 'WEBP') { return palette.success; }
  if (ext === 'MP4' || ext === 'MOV' || ext === 'MP3') { return palette.isDark ? '#D7AEFB' : '#9334E6'; }
  return palette.accent;
}
