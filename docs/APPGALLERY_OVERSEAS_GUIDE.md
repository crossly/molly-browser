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
- **Package Name**: `dev.ricky.molly`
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
  Molly is a lightweight, local-first native browser crafted exclusively for HarmonyOS phones, wide-screen displays, and foldables. Built on ArkUI Stage and the native ArkWeb Chromium engine, Molly delivers fluid 120Hz performance in under 3 MB.

  Key Highlights:
  • HarmonyOS Liquid Glass & Multi-Form Adaptation: Native translucent floating toolbars, a sleek 46vp side glass dock for foldables and tablets, adaptive status bar color fusion, and on-device left/right holding-hand ergonomics.
  • On-Device AI Content Blocker & Popup Guard: Combines EasyList filtering with bundled compact INT8 AI models running 100% locally on your device—zero cloud upload, zero tracking, with instant one-tap Undo per page.
  • WebDAV Bookmark Sync: Sync bookmarks directly with your own Nextcloud, personal NAS, or standard RFC 4918 WebDAV server using ETag incremental updates and hardware-encrypted Asset Store credentials.
  • Local-First Privacy: Zero accounts, zero third-party analytics or ad SDKs, strict HTTPS certificate enforcement, per-site permission controls, and memory-isolated Incognito tabs.
  • Thoughtful Everyday Browsing: Swipe toolbars to switch or collapse tabs, tab lock against accidental closing, Reader Mode, Chrome HTML/JSON bookmark import & export, and customizable search engines (Google, DuckDuckGo, Bing, and custom).
  ```
- **What's New**:
  ```text
  • Full English & Chinese bilingual experience with automatic overseas defaults (Google Search, global speed-dial shortcuts, Nextcloud-first WebDAV presets).
  • New WebDAV Bookmark Sync with ETag incremental sync, conflict merging, and hardware-encrypted credential storage.
  • On-device AI Anti-Ads Shield (v11 ultra-compact INT8 models, 597 KB total) with 3 sensitivity levels and instant one-tap Undo.
  • Redesigned 46vp Liquid Glass Side Floating Dock for foldables and tablets.
  ```

---

## 4. Store Listing Copy (Traditional Chinese — HK / MO / TW)

- **App Name**: `Molly` / `茉莉瀏覽器`
- **One-line Introduction**:
  `輕快純淨的鴻蒙原生瀏覽器，支援液態玻璃、端側 AI 淨盾與 WebDAV 書籤同步。`

---

## 5. Reviewer Notes for AGC Submission (Copy into AGC Review Comments)

```text
1. General Web Browsing & Cleartext HTTP (network_config.json):
   Molly is a general-purpose web browser. `cleartextTrafficPermitted: true` is required so users can visit standard http:// websites on the Internet and connect to their own self-hosted LAN NAS WebDAV servers when explicitly configured. All built-in endpoints and default shortcuts use HTTPS, and invalid HTTPS certificates are strictly blocked (never bypassed).

2. On-Device Motion / Holding Hand Permission (DETECT_GESTURE / ACCELEROMETER):
   Used strictly on-device after privacy consent to detect left/right hand ergonomics and automatically mirror the one-handed floating toolbar and tab button. No sensor data is logged or transmitted.

3. Sensitive Permissions (LOCATION / CAMERA / MICROPHONE):
   Never requested at launch. Requested only on-demand when a webpage asks and the user explicitly clicks Allow in our in-app permission prompt first.

4. No Login Required:
   Molly has zero accounts and zero third-party analytics/ad SDKs. All features can be tested immediately after accepting the first-launch privacy guide.
```

---

## 6. Store Visual Assets

- **English 50:29 Header Banner**: `assets/store_banner_50x29_en_1500x870.png` (`1500 × 870`, exact `50:29`)
- **Chinese 50:29 Header Banner**: `assets/store_banner_50x29_1500x870.png` (`1500 × 870`, exact `50:29`)
- **16:9 Banner**: `assets/store_banner_1280x720.png` (`1280 × 720`)
