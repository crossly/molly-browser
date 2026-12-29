# Molly Browser — Huawei AppGallery Overseas Release Guide

## 1. Build Channel Differentiation (`build-profile.json5` + Target `sourceRoots`)

Molly Browser uses HarmonyOS Stage Model `buildProfileFields` combined with per-target `sourceRoots` (`entry/src/channel_default` vs `entry/src/channel_appgallery`) so the media sniffer, player, and capture scripts are completely excluded from compilation and `modules.abc` in the AppGallery build:

| Build Product | Command | `DISTRIBUTION_CHANNEL` | `ENABLE_MEDIA_SNIFFER` | Target & Output |
| :--- | :--- | :--- | :--- | :--- |
| **`default`** | `hvigorw assembleHap --mode module -p product=default -p buildMode=release --no-daemon` | `'default'` | `true` | `entry-default-signed.hap` — GitHub Releases / Self-use / Qmart |
| **`appgallery`** | `hvigorw assembleApp --mode project -p product=appgallery -p buildMode=release --no-daemon` (or `assembleHap --mode module -p product=appgallery -p buildMode=release`) | `'appgallery'` | `false` | `entry-appgallery-signed.hap` / `.app` — **Huawei AppGallery Overseas** (media sniffer & video player excluded at compile time; zero sniffer bytecode/strings in `modules.abc`) |

> **Before uploading `.app` to AGC**:
> 1. Configure your official AGC Release signing certificate & profile in DevEco Studio (`File -> Project Structure -> Signing Configs`, never commit signing keys to Git).
> 2. Verify whether AGC Overseas currently accepts `targetSdkVersion: "26.0.1"` in `build-profile.json5`; if AGC requires a lower GA API level at upload time, adjust `targetSdkVersion` accordingly while keeping `compatibleSdkVersion: "5.0.0(12)"`.

---

## 2. Privacy Policy & Developer Metadata

- **Developer**: `Ricky`
- **Contact Email**: `pub2free@gmail.com`
- **AGC App Name / APP ID**: `Molly Browser` / `6917625785314002506` (Project: `MollyStudio`)
- **Package Name (AppGallery Overseas)**: `dev.mollystudio.browser` (configured per-product in `build-profile.json5`; `default` GitHub/third-party edition remains `dev.ricky.molly`)
- **Standalone Privacy Policy HTML**: `docs/privacy-policy.html` (bilingual EN/ZH; publish via GitHub Pages to `https://crossly.github.io/molly-browser/privacy-policy.html` or your own HTTPS host and enter that URL in AGC).
- **In-App Controls**:
  - First-launch consent gate blocks all ArkWeb initialization, network requests, remote favicons, and sensors until **Agree & Continue**.
  - Settings -> **Privacy Policy & Permissions** provides full details, HTTPS link, and a 2-step **Withdraw Privacy Consent** button.

---

## 3. Store Listing Copy (English — Global Regions)

- **App Name**: `Molly` (or `Molly Browser`)
- **One-line Introduction (<= 80 chars)**:
  `Light, private HarmonyOS browser with Liquid Glass UI & on-device AI shield.`
- **Full Description**:
  ```text
  Molly is a lightweight, local-first native browser crafted exclusively for HarmonyOS phones, wide-screen displays, and foldables. Built on ArkUI Stage and the native ArkWeb Chromium engine, Molly delivers fluid 120Hz performance in around 3 MB.

  Key Highlights:
  • HarmonyOS Liquid Glass & Multi-Form Adaptation: Native translucent floating toolbars, a sleek 46vp side glass dock for foldables and tablets, adaptive status bar color fusion, and on-device left/right holding-hand ergonomics.
  • On-Device Privacy, Popup & Redirect Shield: Combines EasyList filtering with bundled compact INT8 AI models running 100% locally on your device to guard against trackers, intrusive popups, and deceptive redirects—zero cloud upload, zero tracking, with instant one-tap Undo per page.
  • WebDAV Bookmark Sync: Sync bookmarks directly with your own Nextcloud, personal NAS, or standard RFC 4918 WebDAV server using ETag incremental updates and hardware-encrypted Asset Store credentials.
  • Local-First Privacy: Zero accounts, zero third-party analytics or ad SDKs, strict HTTPS certificate enforcement, per-site permission controls, one-tap consent withdrawal with full local erasure, and memory-isolated Incognito tabs.
  • Thoughtful Everyday Browsing: Swipe toolbars to switch or collapse tabs, tab lock against accidental closing, Reader Mode, Chrome HTML/JSON bookmark import & export, and customizable global search engines (Google, Bing, DuckDuckGo, Yahoo, and custom).
  ```
- **What's New**:
  ```text
  • CalVer release (v2026.12.29.1) with full English & Chinese support and clean overseas defaults (Google, international Bing, DuckDuckGo, Yahoo, global speed-dial shortcuts, Nextcloud-first WebDAV presets).
  • Upgraded on-device AI Privacy & Anti-Hijack Shield (v13 zero-hardcode compact INT8 models, ~1.00 MB total) with 3 sensitivity levels and instant one-tap Undo.
  • WebDAV Bookmark Sync with ETag incremental sync, conflict merging, and hardware-encrypted Asset Store credentials.
  • Enhanced GDPR/CCPA Privacy Consent withdrawal with one-tap local data & credential erasure.
  ```

---

## 3.5 Age Rating / IARC & Distribution Regions (CRITICAL)

- **Age Rating**: NEVER choose `3+` / All Ages. Because Molly is a general-purpose web browser with unrestricted access to the Internet, accurately check **"Unrestricted Internet / Web Browser Access"** in the IARC / AppGallery rating questionnaire so the system assigns `12+` / `16+` / Parental Guidance.
- **Distribution Regions**: Select overseas regions only (do **NOT** check Mainland China).
- **Export Compliance**: Standard OS TLS/HTTPS & `@kit.AssetStoreKit` only — no proprietary or custom encryption algorithms.

---

## 4. Store Listing Copy (Traditional Chinese — HK / MO / TW)

- **App Name**: `Molly` / `茉莉瀏覽器`
- **One-line Introduction**:
  `輕快純淨的鴻蒙原生瀏覽器，支援液態玻璃、端側 AI 淨盾與 WebDAV 書籤同步。`

---

## 5. Reviewer Notes for AGC Submission (Copy into AGC Review Comments)

```text
1. No Account / No Login Required:
   Molly Browser is a local-first HarmonyOS native web browser with zero user accounts and zero third-party analytics/ad SDKs. All features can be tested immediately after tapping "Agree & Continue" on the first-launch privacy dialog.

2. Pre-Consent Gate & Post-Consent Favicon/Preconnect Traffic:
   Before the user taps "Agree & Continue", zero WebViews are initialized, zero sensors are subscribed, and zero network requests are made. After consent, the New Tab Page loads favicons for the visible speed-dial shortcuts and pre-connects to the default search engine for faster browsing (disclosed in the Privacy Policy).

3. General Web Browsing & Cleartext HTTP (network_config.json):
   As a general-purpose web browser and standard RFC 4918 WebDAV bookmark sync client, `cleartextTrafficPermitted: true` is permitted solely so users can open standard http:// websites on the Internet or connect to their own self-hosted LAN NAS WebDAV servers when explicitly entered. All built-in shortcuts and search engines use HTTPS, and invalid SSL/TLS certificates are strictly blocked (`handler.handleCancel()`).

4. On-Device Motion / Holding Hand Permission (DETECT_GESTURE / ACCELEROMETER / VIBRATE):
   Processed strictly on-device after privacy consent to detect left/right hand ergonomics and automatically mirror the one-handed floating toolbar and tab button. Zero sensor data is logged or transmitted.

5. Sensitive Permissions (LOCATION / CAMERA / MICROPHONE):
   Never requested at launch. Requested only on-demand when a webpage asks and the user explicitly clicks Allow in our in-app permission prompt first.
```

---

## 6. Store Visual Assets

- **App Icons (PNG, RGB)**:
  - `assets/molly_icon_512.png` (`512 × 512` — AGC primary icon)
  - `assets/molly_icon_216.png` (`216 × 216` — compact store icon)
- **English Promotional Banners (Zero Chinese, Zero Third-Party Logos)**:
  - `assets/store_banner_50x29_en_1500x870.png` (`1500 × 870`, exact `50:29` header banner)
  - `assets/store_banner_1280x720_en.png` (`1280 × 720`, `16:9` showcase banner)
- **English Overseas Store Screenshots (`assets/store-screenshots-en/`)**:
  - **Phone / Wide Display (5 screenshots)**: `01_phone_liquid_glass_menu_en.png`, `02_phone_global_search_settings_en.png`, `03_phone_webdav_sync_en.png`, `04_phone_one_handed_toolbar_en.png`, `05_wide_screen_menu_en.png`
  - **Foldable / Tablet (3 screenshots — satisfies AGC >= 3 minimum)**: `06_foldable_settings_en.png`, `07_foldable_menu_en.png`, `08_foldable_webdav_en.png`
- **Chinese Banners (Optional / Reference)**:
  - `assets/store_banner_50x29_1500x870.png` (`1500 × 870`, exact `50:29`)
  - `assets/store_banner_1280x720.png` (`1280 × 720`)
