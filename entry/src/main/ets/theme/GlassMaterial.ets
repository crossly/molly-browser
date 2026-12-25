import { uiMaterial } from '@kit.ArkUI';
import { deviceInfo } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { BrowserPalette, isReducedMotion } from './BrowserTheme';

const LOG_DOMAIN = 0x2026;
const LOG_TAG = 'MollyGlass';

/** Shared top-rim specular arc linear gradient stops for floating optical Liquid Glass capsules. */
export const GLASS_SPECULAR_ARC_LIGHT: Array<[ResourceColor, number]> = [
  ['#48FFFFFF', 0.0],
  ['#14FFFFFF', 0.35],
  ['#00FFFFFF', 1.0]
];
export const GLASS_SPECULAR_ARC_DARK: Array<[ResourceColor, number]> = [
  ['#22FFFFFF', 0.0],
  ['#08FFFFFF', 0.32],
  ['#00FFFFFF', 1.0]
];

/**
 * Semantic Liquid Glass tiers shared across Molly Browser.
 * Keeps optical blur radius, saturation boost, specular rim, and text legibility consistent everywhere.
 */
export enum GlassSurface {
  /** Floating bottom/side toolbar capsules & tab switcher bottom dock. */
  FLOATING_BAR = 'floating_bar',
  /** Compact floating pills: scroll-to-top FAB, pull hints, pull-to-refresh puck, find bar, undo snackbar. */
  FLOATING_PILL = 'floating_pill',
  /** Translucent floating top header bar for full-screen scrollable overlays (Bookmarks/History/Settings/Downloads). */
  HEADER_BAR = 'header_bar'
}

export interface GlassSurfaceOptions {
  /** Optional translucent tint override (e.g. pull-ready accent state). Never pass an opaque hex. */
  tintColor?: string;
  /** Optional shadow radius override (e.g. tucked side dock). */
  shadowRadius?: number;
}

interface OpticalGlassSpec {
  radius: number;
  saturation: number;
  brightness: number;
  color: string;
  borderColor: string;
  shadowRadius: number;
  shadowOffsetY: number;
}

/**
 * High-contrast dark violet tint (~88% alpha) for native API 26 Incognito sheets so
 * `#A8ABB3` secondary text maintains >= 4.9:1 WCAG AA contrast even over a Light-mode OS + `#FFFFFF` page.
 */
const INCOGNITO_NATIVE_SHEET_TINT = '#E01E1A2A';
/** Solid-rich dark violet surface for API 12-25 Incognito sheets to avoid Light-mode BlurStyle white wash. */
const INCOGNITO_FALLBACK_SHEET_BG = '#F2252130';

class GlassCapability {
  private static supported: boolean | null = null;
  private static logged: boolean = false;

  public static isNativeSupported(): boolean {
    if (GlassCapability.supported !== null) {
      return GlassCapability.supported;
    }
    let ok = false;
    try {
      if (deviceInfo.sdkApiVersion >= 26 && deviceInfo.apiAvailable('26.0.0')) {
        ok = uiMaterial.isImmersiveMaterialSupported();
        if (!GlassCapability.logged) {
          GlassCapability.logged = true;
          const level = uiMaterial.getGlobalMaterialLevel();
          const info = uiMaterial.getMaterialInfo();
          hilog.info(
            LOG_DOMAIN,
            LOG_TAG,
            'Native Liquid Glass probe: api=%{public}d supported=%{public}s level=%{public}d state=%{public}d',
            deviceInfo.sdkApiVersion,
            ok ? 'true' : 'false',
            level,
            info.state
          );
        }
      }
    } catch (_e) {
      ok = false;
    }
    GlassCapability.supported = ok;
    return ok;
  }
}

function resolveOpticalSpec(
  tier: GlassSurface,
  palette: BrowserPalette,
  tintOverride: string,
  shadowRadiusOverride?: number
): OpticalGlassSpec {
  const isDark = palette.isDark;
  const isIncognito = palette.isIncognito;

  let radius = 36;
  let saturation = isDark ? 1.65 : 1.85;
  let brightness = isDark ? 0.90 : 1.06;
  let color = isIncognito ? '#DE1E1A2A' : (isDark ? '#D816161C' : '#CCFFFFFF');
  let shadowRadius = 28;
  let shadowOffsetY = 10;

  if (tier === GlassSurface.FLOATING_PILL) {
    radius = 28;
    saturation = isDark ? 1.55 : 1.75;
    brightness = isDark ? 0.92 : 1.08;
    color = isIncognito ? '#DE1E1A2A' : (isDark ? '#D81C1C24' : '#D0FFFFFF');
    shadowRadius = 24;
    shadowOffsetY = 8;
  } else if (tier === GlassSurface.HEADER_BAR) {
    radius = 40;
    saturation = isDark ? 1.58 : 1.72;
    brightness = isDark ? 0.96 : 1.04;
    color = isIncognito ? '#D40E0C12' : (isDark ? '#CC0B0B0D' : '#D4F7F5F4');
    shadowRadius = 0;
    shadowOffsetY = 0;
  }

  if (tintOverride.length > 0) {
    color = tintOverride;
  }
  if (shadowRadiusOverride !== undefined) {
    shadowRadius = shadowRadiusOverride;
    shadowOffsetY = shadowRadiusOverride <= 0
      ? 0
      : Math.min(shadowOffsetY, Math.max(3, Math.round(shadowRadiusOverride * 0.35)));
  }

  return {
    radius,
    saturation,
    brightness,
    color,
    borderColor: palette.glassBorder,
    shadowRadius,
    shadowOffsetY
  };
}

/**
 * Hardware-accelerated GPU optical Liquid Glass modifier for floating custom containers over ArkWeb.
 *
 * HarmonyOS 7.0 (API 26) `systemMaterial` is scoped to native system overlays (bindSheet, Dialog, Toast,
 * Menu, Toggle, Slider, Navigation/Tabs bars) and renders ordinary content-area Stack/Column/Row
 * containers transparent. Using `backgroundEffect` (GPU backdrop blur + saturation lift + luminance + translucent
 * tint) with an optical specular rim border delivers crisp, unified Liquid Glass across API 12-26 at 120fps.
 */
export class GlassSurfaceModifier implements AttributeModifier<CommonAttribute> {
  private readonly spec: OpticalGlassSpec;
  private readonly shadowColor: string;

  constructor(
    tier: GlassSurface,
    palette: BrowserPalette,
    tintOverride: string,
    shadowRadiusOverride?: number
  ) {
    this.spec = resolveOpticalSpec(tier, palette, tintOverride, shadowRadiusOverride);
    this.shadowColor = palette.shadowColor;
  }

  applyNormalAttribute(instance: CommonAttribute): void {
    instance
      .backgroundColor(Color.Transparent)
      .backgroundEffect({
        radius: this.spec.radius,
        saturation: this.spec.saturation,
        brightness: this.spec.brightness,
        color: this.spec.color,
        adaptiveColor: AdaptiveColor.DEFAULT
      })
    if (this.spec.shadowRadius > 0) {
      instance
        .border({ width: 1, color: this.spec.borderColor })
        .shadow({
          radius: this.spec.shadowRadius,
          color: this.shadowColor,
          offsetX: 0,
          offsetY: this.spec.shadowOffsetY
        });
    }
  }
}

const MODIFIER_CACHE: Map<string, GlassSurfaceModifier> = new Map<string, GlassSurfaceModifier>();
const NATIVE_MATERIAL_CACHE: Map<string, Object> = new Map<string, Object>();

/**
 * Returns a cached zero-allocation `GlassSurfaceModifier` for floating custom containers.
 */
export function glassSurface(
  tier: GlassSurface,
  palette: BrowserPalette,
  options?: GlassSurfaceOptions
): GlassSurfaceModifier {
  // Probe native capability once so hilog records the device's API 26 Liquid Glass status at boot.
  GlassCapability.isNativeSupported();
  const tint = options?.tintColor ? options.tintColor : '';
  const shadowR = options?.shadowRadius !== undefined ? options.shadowRadius : -1;
  const key = `${tier}_${palette.isDark ? 1 : 0}_${palette.isIncognito ? 1 : 0}_${tint}_${shadowR}`;

  const existing = MODIFIER_CACHE.get(key);
  if (existing !== undefined) {
    return existing;
  }
  if (MODIFIER_CACHE.size >= 64) {
    MODIFIER_CACHE.clear();
  }
  const created = new GlassSurfaceModifier(
    tier,
    palette,
    tint,
    options?.shadowRadius
  );
  MODIFIER_CACHE.set(key, created);
  return created;
}

/**
 * Builds and applies native HarmonyOS 7.0 (API 26+) `uiMaterial.ImmersiveMaterial` onto native
 * overlay options (`SheetOptions`) with full `apiAvailable('26.0.0')` safety and API 12-25 fallback.
 */
export function applyNativeSheetMaterial(
  sheetOptions: SheetOptions,
  palette: BrowserPalette,
  reducedMotion?: boolean
): SheetOptions {
  if (GlassCapability.isNativeSupported() && deviceInfo.sdkApiVersion >= 26) {
    if (deviceInfo.apiAvailable('26.0.0')) {
      const reduced = isReducedMotion(reducedMotion);
      const key = `sheet_${palette.isDark ? 1 : 0}_${palette.isIncognito ? 1 : 0}_${reduced ? 1 : 0}`;
      let mat = NATIVE_MATERIAL_CACHE.get(key) as uiMaterial.ImmersiveMaterial | undefined;
      if (mat === undefined) {
        const opts: uiMaterial.ImmersiveOptions = {
          style: uiMaterial.ImmersiveStyle.THICK,
          applyShadow: true,
          interactive: false,
          lightEffect: reduced ? null : {}
        };
        if (palette.isIncognito) {
          opts.materialColor = INCOGNITO_NATIVE_SHEET_TINT;
        }
        mat = new uiMaterial.ImmersiveMaterial(opts);
        if (NATIVE_MATERIAL_CACHE.size >= 32) { NATIVE_MATERIAL_CACHE.clear(); }
        NATIVE_MATERIAL_CACHE.set(key, mat);
      }
      sheetOptions.systemMaterial = mat;
      return sheetOptions;
    }
  }

  // API 12-25 / non-ImmersiveMaterial fallback:
  // In Incognito mode, avoid Light-OS BlurStyle white wash that would make `#F1F3F4` text illegible.
  if (palette.isIncognito) {
    sheetOptions.backgroundColor = INCOGNITO_FALLBACK_SHEET_BG;
    sheetOptions.blurStyle = BlurStyle.NONE;
  } else {
    sheetOptions.backgroundColor = palette.glassFallbackBg;
    sheetOptions.blurStyle = BlurStyle.COMPONENT_ULTRA_THICK;
  }
  return sheetOptions;
}

/**
 * Applies native HarmonyOS 7.0 (API 26+) `uiMaterial.ImmersiveMaterial` onto native
 * `CustomDialogControllerOptions` (used by ModalDialogShell, OverflowMenu, and SiteInfoSheet),
 * with WCAG-compliant Incognito tinting and full API 12-25 translucent blur fallback.
 */
export function applyNativeDialogMaterial(
  dialogOptions: CustomDialogControllerOptions,
  palette: BrowserPalette,
  tier: 'modal' | 'popover',
  reducedMotion?: boolean
): CustomDialogControllerOptions {
  if (GlassCapability.isNativeSupported() && deviceInfo.sdkApiVersion >= 26) {
    if (deviceInfo.apiAvailable('26.0.0')) {
      const reduced = isReducedMotion(reducedMotion);
      const key = `dlg_${tier}_${palette.isDark ? 1 : 0}_${palette.isIncognito ? 1 : 0}_${reduced ? 1 : 0}`;
      let mat = NATIVE_MATERIAL_CACHE.get(key) as uiMaterial.ImmersiveMaterial | undefined;
      if (mat === undefined) {
        const opts: uiMaterial.ImmersiveOptions = {
          style: tier === 'modal' ? uiMaterial.ImmersiveStyle.ULTRA_THICK : uiMaterial.ImmersiveStyle.THICK,
          applyShadow: true,
          interactive: false,
          lightEffect: (tier === 'popover' && !reduced) ? {} : null
        };
        if (palette.isIncognito) {
          opts.materialColor = tier === 'modal' ? '#E81E1A2A' : INCOGNITO_NATIVE_SHEET_TINT;
        }
        mat = new uiMaterial.ImmersiveMaterial(opts);
        if (NATIVE_MATERIAL_CACHE.size >= 32) { NATIVE_MATERIAL_CACHE.clear(); }
        NATIVE_MATERIAL_CACHE.set(key, mat);
      }
      dialogOptions.systemMaterial = mat;
      return dialogOptions;
    }
  }

  // API 12-25 / non-ImmersiveMaterial fallback
  if (palette.isIncognito) {
    dialogOptions.backgroundColor = INCOGNITO_FALLBACK_SHEET_BG;
    dialogOptions.backgroundBlurStyle = BlurStyle.NONE;
  } else {
    dialogOptions.backgroundColor = Color.Transparent;
    dialogOptions.backgroundBlurStyle = tier === 'modal' ? BlurStyle.COMPONENT_ULTRA_THICK : BlurStyle.COMPONENT_THICK;
    if (deviceInfo.sdkApiVersion >= 19) {
      if (deviceInfo.apiAvailable(19)) {
        dialogOptions.backgroundBlurStyleOptions = {
          colorMode: palette.isDark ? ThemeColorMode.DARK : ThemeColorMode.LIGHT,
          adaptiveColor: AdaptiveColor.DEFAULT
        };
      }
    }
  }
  return dialogOptions;
}

/**
 * Returns whether HarmonyOS 7.0 (API 26+) native `uiMaterial.ImmersiveMaterial` is available on this device.
 */
export function isNativeLiquidGlassSupported(): boolean {
  return GlassCapability.isNativeSupported();
}

/**
 * Returns a cached HarmonyOS 7.0 (API 26+) `uiMaterial.ImmersiveMaterial` for direct `.systemMaterial(...)`
 * application on floating toolbar capsules (bottom floating bar, side vertical dock, side expanded capsule).
 *
 * NOTE: `.systemMaterial(...)` must be called directly on the ArkUI component in `build()` — NOT inside
 * `AttributeModifier<CommonAttribute>` (where ArkUI does not forward native immersive material filters).
 */
export function getNativeFloatingBarMaterial(
  palette: BrowserPalette,
  reducedMotion?: boolean,
  interactive: boolean = true,
  tintOverride: string = ''
): SystemUiMaterial | undefined {
  if (GlassCapability.isNativeSupported() && deviceInfo.sdkApiVersion >= 26) {
    if (deviceInfo.apiAvailable('26.0.0')) {
      const reduced = isReducedMotion(reducedMotion);
      const enableInteractive = interactive && !reduced;
      const key = `fbar_${palette.isDark ? 1 : 0}_${palette.isIncognito ? 1 : 0}_${reduced ? 1 : 0}_${enableInteractive ? 1 : 0}_${tintOverride}`;
      let mat = NATIVE_MATERIAL_CACHE.get(key) as uiMaterial.ImmersiveMaterial | undefined;
      if (mat === undefined) {
        const opts: uiMaterial.ImmersiveOptions = {
          style: uiMaterial.ImmersiveStyle.THIN,
          applyShadow: true,
          interactive: enableInteractive,
          lightEffect: reduced ? null : {}
        };
        if (tintOverride.length > 0) {
          opts.materialColor = tintOverride;
        } else if (palette.isIncognito) {
          opts.materialColor = '#DE1E1A2A';
        } else if (palette.isDark) {
          opts.materialColor = '#CC16161C';
        } else {
          opts.materialColor = '#B8FFFFFF';
        }
        mat = new uiMaterial.ImmersiveMaterial(opts);
        if (NATIVE_MATERIAL_CACHE.size >= 32) { NATIVE_MATERIAL_CACHE.clear(); }
        NATIVE_MATERIAL_CACHE.set(key, mat);
      }
      return mat;
    }
  }
  return undefined;
}
