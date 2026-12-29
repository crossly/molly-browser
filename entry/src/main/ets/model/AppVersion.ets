// Single source of truth for Molly Browser release version & build metadata.
// CalVer (https://calver.org/): YYYY.0M.0D.MICRO, synced with AppScope/app.json5 via scripts/bump-version.mjs.
export class AppVersion {
  public static readonly APP_NAME_EN: string = 'Molly Browser';
  public static readonly APP_NAME_ZH: string = '茉莉浏览器';
  public static readonly VERSION_NAME: string = '2026.12.29.2';
  public static readonly BUILD_NUMBER: number = 2;
  public static readonly VERSION_CODE: number = 2026122902;
  public static readonly UA_TOKEN: string = `Molly/${AppVersion.VERSION_NAME}`;
  public static readonly DISPLAY_VERSION: string = `v${AppVersion.VERSION_NAME} (Build ${AppVersion.VERSION_CODE})`;
}
