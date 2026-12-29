import { APP_BUNDLE_NAME, DISTRIBUTION_CHANNEL, ENABLE_MEDIA_SNIFFER } from 'BuildProfile';

/**
 * Compile-time distribution & compliance configuration driven by build-profile.json5 products:
 * - `-p product=default`: Full edition (`dev.ricky.molly`, GitHub / self-use / Qmart), media sniffer available on demand.
 * - `-p product=appgallery`: Huawei AppGallery Overseas edition (`dev.mollystudio.browser`), media sniffer & video download disabled at build time.
 */
export class AppConfig {
  public static readonly DISTRIBUTION_CHANNEL: string = DISTRIBUTION_CHANNEL;
  public static readonly ENABLE_MEDIA_SNIFFER: boolean = ENABLE_MEDIA_SNIFFER;
  public static readonly IS_APPGALLERY: boolean = AppConfig.DISTRIBUTION_CHANNEL === 'appgallery';
  public static readonly BUNDLE_NAME: string = APP_BUNDLE_NAME;

  public static readonly DEVELOPER_NAME: string = 'Ricky';
  public static readonly CONTACT_EMAIL: string = 'pub2free@gmail.com';
  public static readonly PRIVACY_POLICY_URL: string = 'https://crossly.github.io/molly-browser/privacy-policy.html';
  public static readonly PRIVACY_UPDATED_DATE: string = '2026-12-29';
}
