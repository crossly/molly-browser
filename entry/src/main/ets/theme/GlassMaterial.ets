import { uiMaterial } from '@kit.ArkUI';
import { deviceInfo } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { BrowserPalette, isReducedMotion } from './BrowserTheme';

const LOG_DOMAIN = 0x2026;
const LOG_TAG = 'MollyGlass';

/**
 * Semantic Liquid Glass tiers shared across Molly Browser.
 * Keeps optical blur radius, saturation boost, specular rim, and text legibility consistent everywhere.
 */
export enum GlassSurface {
  /** Floating bottom/side toolbar capsules & tab switcher bottom dock. */
  FLOATING_BAR = 'floating_bar',
  /** Compact floating pills: scroll-to-top FAB, pull hints, pull-to-refresh puck, find bar, undo snackbar. */
  FLOATING_PILL = 'floating_pill',
  /** Popover menus with dense readable action rows (OverflowMenu, SiteInfoSheet). */
  MENU_POPOVER = 'menu_popover',
  /** Modal center dialogs requiring crisp legal/form/permission text legibility. */
  MODAL_SHEET = 'modal_sheet'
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
  let saturation = isDark ? 1.72 : 1.85;
  let brightness = isDark ? 0.96 : 1.06;
  let color = isIncognito ? '#C4241F30' : (isDark ? '#B823252A' : '#B8FFFFFF');
  let shadowRadius = 26;
  let shadowOffsetY = 8;

  if (tier === GlassSurface.FLOATING_PILL) {
    radius = 30;
    saturation = isDark ? 1.78 : 1.9;
    brightness = isDark ? 0.98 : 1.08;
    color = isIncognito ? '#BE241F30' : (isDark ? '#B025272C' : '#B0FFFFFF');
    shadowRadius = 18;
    shadowOffsetY = 5;
  } else if (tier === GlassSurface.MENU_POPOVER) {
    radius = 46;
    saturation = isDark ? 1.65 : 1.75;
    brightness = isDark ? 0.97 : 1.04;
    color = isIncognito ? '#D8252130' : (isDark ? '#D624262B' : '#D6FFFFFF');
    shadowRadius = 28;
    shadowOffsetY = 8;
  } else if (tier === GlassSurface.MODAL_SHEET) {
    radius = 52;
    saturation = isDark ? 1.55 : 1.65;
    brightness = isDark ? 0.98 : 1.03;
    color = isIncognito ? '#E4252130' : (isDark ? '#E224262B' : '#E2FFFFFF');
    shadowRadius = 32;
    shadowOffsetY = 10;
  }

  if (tintOverride.length > 0) {
    color = tintOverride;
  }
  if (shadowRadiusOverride !== undefined) {
    shadowRadius = shadowRadiusOverride;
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
      .border({ width: 0.8, color: this.spec.borderColor })
      .shadow({
        radius: this.spec.shadowRadius,
        color: this.shadowColor,
        offsetX: 0,
        offsetY: this.spec.shadowOffsetY
      });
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
