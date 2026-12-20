import { window } from '@kit.ArkUI';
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
  return { duration: resolveMotionDuration(baseMs, reducedMotion), curve: Curve.FastOutSlowIn };
}

export const RADIUS_ICON_BOX: number = 10;
export const RADIUS_INPUT: number = 12;
export const RADIUS_SUBCARD: number = 14;
export const RADIUS_POPOVER: number = 18;
export const RADIUS_CARD: number = 18;
export const RADIUS_DIALOG: number = 24;

export const PREVIEW_SCRIM_START: string = '#00000000';
export const PREVIEW_SCRIM_END: string = '#9E000000';
export const PREVIEW_ON_SCRIM_TEXT: string = '#FFFFFF';
export const PREVIEW_BADGE_BG: string = '#A61F1F1F';

export const HAPTIC_TICK: number = 10;
export const HAPTIC_THRESHOLD: number = 14;
export const HAPTIC_LONG_PRESS: number = 16;

const LIGHT: BrowserPalette = {
  isDark: false, isIncognito: false, pageBg: '#FFFFFF', toolbarBg: '#FFFFFF', floatingBarBg: '#F7F9FC', floatingBorder: '#E1E6EE',
  glassOmniboxBg: '#12000000', glassFallbackBg: '#C2F7F9FC', glassBorder: '#D9FFFFFF',
  omniboxBg: '#EFF3F8', omniboxFocusedBg: '#E8EEF6', surfaceElevated: '#FFFFFF', cardBg: '#F8F9FA', cardBorder: '#DADCE0',
  textPrimary: '#1F1F1F', textSecondary: '#5F6368', iconPrimary: '#3C4043', iconDisabled: '#C4C7C5',
  accent: '#1A73E8', onAccent: '#FFFFFF', accentSoftBg: '#E8F0FE', brandTitle: '#1B8AC6', progressColor: '#1A73E8',
  divider: '#E8EAED', scrim: '#66000000', danger: '#D93025', onDanger: '#FFFFFF', dangerSoftBg: '#FCE8E6',
  success: '#188038', successSoftBg: '#E6F4EA', warning: '#D97706', warningSoftBg: '#FEF3C7',
  onSolidBadge: '#FFFFFF', iconBoxElevatedBg: '#F1F3F4', topScrimStart: '#61FFFFFF',
  chipBg: '#F1F3F4', shadowColor: '#24000000'
};
const DARK: BrowserPalette = {
  isDark: true, isIncognito: false, pageBg: '#202124', toolbarBg: '#202124', floatingBarBg: '#2B2D31', floatingBorder: '#3E4147',
  glassOmniboxBg: '#1AFFFFFF', glassFallbackBg: '#C226282C', glassBorder: '#33FFFFFF',
  omniboxBg: '#303134', omniboxFocusedBg: '#3C4043', surfaceElevated: '#292A2D', cardBg: '#292A2D', cardBorder: '#3C4043',
  textPrimary: '#E8EAED', textSecondary: '#9AA0A6', iconPrimary: '#E8EAED', iconDisabled: '#5F6368',
  accent: '#8AB4F8', onAccent: '#132642', accentSoftBg: '#1F3A5F', brandTitle: '#8AB4F8', progressColor: '#8AB4F8',
  divider: '#35373B', scrim: '#99000000', danger: '#F28B82', onDanger: '#3B100E', dangerSoftBg: '#3C2220',
  success: '#81C995', successSoftBg: '#1E3326', warning: '#FDD663', warningSoftBg: '#3B2F13',
  onSolidBadge: '#14161A', iconBoxElevatedBg: '#383A40', topScrimStart: '#61202124',
  chipBg: '#303134', shadowColor: '#66000000'
};
const INCOGNITO: BrowserPalette = {
  isDark: true, isIncognito: true, pageBg: '#1F2023', toolbarBg: '#242529', floatingBarBg: '#2C2D33', floatingBorder: '#43454E',
  glassOmniboxBg: '#20FFFFFF', glassFallbackBg: '#CC282433', glassBorder: '#42C58AF9',
  omniboxBg: '#35363C', omniboxFocusedBg: '#3F4148', surfaceElevated: '#2A2B30', cardBg: '#2B2C32', cardBorder: '#44464F',
  textPrimary: '#F1F3F4', textSecondary: '#A8ABB3', iconPrimary: '#E8EAED', iconDisabled: '#61646C',
  accent: '#C58AF9', onAccent: '#231336', accentSoftBg: '#3A2A4D', brandTitle: '#C58AF9', progressColor: '#C58AF9',
  divider: '#383A42', scrim: '#A6000000', danger: '#F28B82', onDanger: '#3B100E', dangerSoftBg: '#3D2322',
  success: '#81C995', successSoftBg: '#1F3327', warning: '#FDD663', warningSoftBg: '#3D3018',
  onSolidBadge: '#16141C', iconBoxElevatedBg: '#3D3E47', topScrimStart: '#611F2023',
  chipBg: '#35363C', shadowColor: '#7A000000'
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
const T_SCRIM: TransitionEffect = fadeEffect(MOTION_STANDARD);
const T_FULL_PAGE: TransitionEffect = fadeEffect(MOTION_STANDARD);
const T_SNACKBAR: TransitionEffect = fadeSlideY(20, MOTION_STANDARD);
const T_CENTER_DIALOG: TransitionEffect = fadeScale(0.94);
const T_POPOVER: TransitionEffect = fadeScale(0.92);

export function scrimTransition(reduced?: boolean): TransitionEffect { return isReducedMotion(reduced) ? T_REDUCED_FADE : T_SCRIM; }
export function fullPageTransition(reduced?: boolean): TransitionEffect { return isReducedMotion(reduced) ? T_REDUCED_FADE : T_FULL_PAGE; }
export function inlineRevealTransition(reduced?: boolean): TransitionEffect { return isReducedMotion(reduced) ? T_REDUCED_FADE : T_INLINE_REVEAL; }
export function snackbarTransition(reduced?: boolean): TransitionEffect { return isReducedMotion(reduced) ? T_REDUCED_FADE : T_SNACKBAR; }
export function centerDialogTransition(reduced?: boolean): TransitionEffect { return isReducedMotion(reduced) ? T_REDUCED_FADE : T_CENTER_DIALOG; }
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
