import { ThemeMode } from '../model/BrowserTypes';

export interface BrowserPalette {
  isDark: boolean;
  isIncognito: boolean;
  pageBg: string;
  toolbarBg: string;
  floatingBarBg: string;
  floatingBorder: string;
  omniboxBg: string;
  omniboxFocusedBg: string;
  surfaceElevated: string;
  cardBg: string;
  cardBorder: string;
  textPrimary: string;
  textSecondary: string;
  iconPrimary: string;
  iconDisabled: string;
  accent: string;
  accentSoftBg: string;
  progressColor: string;
  divider: string;
  scrim: string;
  danger: string;
  success: string;
  chipBg: string;
  shadowColor: string;
}

const LIGHT: BrowserPalette = {
  isDark: false, isIncognito: false,
  pageBg: '#FFFFFF', toolbarBg: '#FFFFFF', floatingBarBg: '#F7F9FC', floatingBorder: '#E1E6EE',
  omniboxBg: '#EFF3F8', omniboxFocusedBg: '#E8EEF6', surfaceElevated: '#FFFFFF',
  cardBg: '#F8F9FA', cardBorder: '#DADCE0', textPrimary: '#1F1F1F', textSecondary: '#5F6368',
  iconPrimary: '#3C4043', iconDisabled: '#C4C7C5', accent: '#1A73E8', accentSoftBg: '#E8F0FE',
  progressColor: '#1A73E8', divider: '#E8EAED', scrim: '#66000000',
  danger: '#D93025', success: '#188038', chipBg: '#F1F3F4', shadowColor: '#24000000'
};

const DARK: BrowserPalette = {
  isDark: true, isIncognito: false,
  pageBg: '#202124', toolbarBg: '#202124', floatingBarBg: '#2B2D31', floatingBorder: '#3E4147',
  omniboxBg: '#303134', omniboxFocusedBg: '#3C4043', surfaceElevated: '#292A2D',
  cardBg: '#292A2D', cardBorder: '#3C4043', textPrimary: '#E8EAED', textSecondary: '#9AA0A6',
  iconPrimary: '#E8EAED', iconDisabled: '#5F6368', accent: '#8AB4F8', accentSoftBg: '#1F3A5F',
  progressColor: '#8AB4F8', divider: '#35373B', scrim: '#99000000',
  danger: '#F28B82', success: '#81C995', chipBg: '#303134', shadowColor: '#66000000'
};

const INCOGNITO: BrowserPalette = {
  isDark: true, isIncognito: true,
  pageBg: '#1F2023', toolbarBg: '#242529', floatingBarBg: '#2C2D33', floatingBorder: '#43454E',
  omniboxBg: '#35363C', omniboxFocusedBg: '#3F4148', surfaceElevated: '#2A2B30',
  cardBg: '#2B2C32', cardBorder: '#44464F', textPrimary: '#F1F3F4', textSecondary: '#A8ABB3',
  iconPrimary: '#E8EAED', iconDisabled: '#61646C', accent: '#C58AF9', accentSoftBg: '#3A2A4D',
  progressColor: '#C58AF9', divider: '#383A42', scrim: '#A6000000',
  danger: '#F28B82', success: '#81C995', chipBg: '#35363C', shadowColor: '#7A000000'
};

export function resolvePalette(mode: ThemeMode, systemDark: boolean, incognito: boolean): BrowserPalette {
  if (incognito) { return INCOGNITO; }
  return (mode === ThemeMode.DARK || (mode === ThemeMode.SYSTEM && systemDark)) ? DARK : LIGHT;
}
