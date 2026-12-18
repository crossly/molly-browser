// Single source of truth for Molly Browser release version & build metadata.
// Maintained in lockstep with AppScope/app.json5 via scripts/bump-version.mjs.
export class AppVersion {
  public static readonly APP_NAME_EN: string = 'Molly';
  public static readonly APP_NAME_ZH: string = '茉莉浏览器';
  public static readonly VERSION_NAME: string = '1.4.0';
  public static readonly BUILD_NUMBER: number = 4;
  public static readonly VERSION_CODE: number = 1040004;
  public static readonly UA_TOKEN: string = `Molly/${AppVersion.VERSION_NAME}`;
  public static readonly DISPLAY_VERSION: string = `v${AppVersion.VERSION_NAME} (Build ${AppVersion.VERSION_CODE})`;
}
