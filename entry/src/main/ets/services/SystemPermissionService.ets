import { abilityAccessCtrl, bundleManager, common, Permissions } from '@kit.AbilityKit';
import { SitePermissionType } from '../engine/SitePermissionManager';

export interface SystemPermissionCheckResult {
  granted: boolean;
  deniedPermissions: Permissions[];
  permanentlyDenied: boolean;
}

export class SystemPermissionService {
  private static cachedTokenId: number = -1;

  private static getSelfTokenId(): number {
    if (SystemPermissionService.cachedTokenId > 0) {
      return SystemPermissionService.cachedTokenId;
    }
    try {
      const info = bundleManager.getBundleInfoForSelfSync(bundleManager.BundleFlag.GET_BUNDLE_INFO_WITH_APPLICATION);
      if (info?.appInfo?.accessTokenId && info.appInfo.accessTokenId > 0) {
        SystemPermissionService.cachedTokenId = info.appInfo.accessTokenId;
        return SystemPermissionService.cachedTokenId;
      }
    } catch (_e) {}
    return -1;
  }

  public static mapToOhosPermissions(types: SitePermissionType[]): Permissions[] {
    const out: Permissions[] = [];
    const addUnique = (p: Permissions): void => {
      if (out.indexOf(p) < 0) { out.push(p); }
    };
    for (let i = 0; i < types.length; i++) {
      const t = types[i];
      if (t === 'location') {
        addUnique('ohos.permission.APPROXIMATELY_LOCATION');
        addUnique('ohos.permission.LOCATION');
      } else if (t === 'camera') {
        addUnique('ohos.permission.CAMERA');
      } else if (t === 'microphone') {
        addUnique('ohos.permission.MICROPHONE');
      }
    }
    return out;
  }

  public static isPermissionGranted(perm: Permissions): boolean {
    const tokenId = SystemPermissionService.getSelfTokenId();
    if (tokenId <= 0) { return false; }
    try {
      const atManager = abilityAccessCtrl.createAtManager();
      return atManager.checkAccessTokenSync(tokenId, perm) === abilityAccessCtrl.GrantStatus.PERMISSION_GRANTED;
    } catch (_e) {
      return false;
    }
  }

  public static async ensureSystemPermissions(
    context: common.UIAbilityContext | null,
    types: SitePermissionType[]
  ): Promise<SystemPermissionCheckResult> {
    const required = SystemPermissionService.mapToOhosPermissions(types);
    if (required.length === 0) {
      return { granted: true, deniedPermissions: [], permanentlyDenied: false };
    }

    const missing: Permissions[] = [];
    for (let i = 0; i < required.length; i++) {
      if (!SystemPermissionService.isPermissionGranted(required[i])) {
        missing.push(required[i]);
      }
    }
    if (missing.length === 0) {
      return { granted: true, deniedPermissions: [], permanentlyDenied: false };
    }
    if (context === null) {
      return { granted: false, deniedPermissions: missing, permanentlyDenied: false };
    }

    try {
      const atManager = abilityAccessCtrl.createAtManager();
      const res = await atManager.requestPermissionsFromUser(context, missing);
      const denied: Permissions[] = [];
      let permanentlyDenied = false;
      for (let i = 0; i < res.permissions.length; i++) {
        const perm = res.permissions[i] as Permissions;
        const status = res.authResults[i];
        if (status !== abilityAccessCtrl.GrantStatus.PERMISSION_GRANTED) {
          denied.push(perm);
          if (res.dialogShownResults && res.dialogShownResults[i] === false) {
            permanentlyDenied = true;
          }
        }
      }
      // For location, granting APPROXIMATELY_LOCATION alone is sufficient for coarse geolocation
      if (denied.length === 1 && denied[0] === 'ohos.permission.LOCATION' &&
        SystemPermissionService.isPermissionGranted('ohos.permission.APPROXIMATELY_LOCATION')) {
        return { granted: true, deniedPermissions: [], permanentlyDenied: false };
      }
      return { granted: denied.length === 0, deniedPermissions: denied, permanentlyDenied };
    } catch (_e) {
      return { granted: false, deniedPermissions: missing, permanentlyDenied: false };
    }
  }

  public static async requestPermissionInSettings(
    context: common.UIAbilityContext | null,
    permissions: Permissions[]
  ): Promise<boolean> {
    if (context === null || permissions.length === 0) { return false; }
    try {
      const atManager = abilityAccessCtrl.createAtManager();
      const statuses = await atManager.requestPermissionOnSetting(context, permissions);
      for (let i = 0; i < statuses.length; i++) {
        if (statuses[i] === abilityAccessCtrl.GrantStatus.PERMISSION_GRANTED) {
          return true;
        }
      }
      return false;
    } catch (_e) {
      return false;
    }
  }
}
