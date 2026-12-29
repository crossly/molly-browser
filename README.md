<p align="center">
  <img src="assets/molly_icon.png" width="92" height="92" alt="Molly Browser Icon">
</p>

<h1 align="center">茉莉浏览器 · Molly Browser</h1>

<p align="center">
  面向 <strong>HarmonyOS NEXT / HarmonyOS 7.0</strong> 多形态设备的轻量级原生浏览器（内置端侧 AI 净盾模型，未签名约 <strong>2.9 MB</strong>）<br>
  基于 <strong>ArkUI Stage 模型</strong>、<strong>原生液态玻璃材质</strong> 与 <strong>ArkWeb（原生 Chromium Blink + V8 内核）</strong> 构建
</p>

<p align="center">
  <a href="https://github.com/crossly/molly-browser/releases">
    <img src="https://img.shields.io/github/v/release/crossly/molly-browser?label=Release&color=185EA8" alt="GitHub Release">
  </a>
  <a href="https://github.com/crossly/molly-browser/actions/workflows/release.yml">
    <img src="https://img.shields.io/github/actions/workflow/status/crossly/molly-browser/release.yml?label=Release%20Build" alt="Release Build">
  </a>
  <img src="https://img.shields.io/badge/HarmonyOS-API%2012%20~%2026%20(7.0)-0A59F7" alt="HarmonyOS API 12 ~ 26">
  <img src="https://img.shields.io/badge/Engine-ArkWeb%20Chromium-185EA8" alt="ArkWeb Chromium">
  <img src="https://img.shields.io/badge/Size-~2.9%20MB-185EA8" alt="Package Size ~2.9 MB">
  <a href="https://t.me/mollybroswer">
    <img src="https://img.shields.io/badge/Telegram-%E8%AE%A8%E8%AE%BA%E7%BB%84-26A5E4?logo=telegram&logoColor=white" alt="Telegram 讨论组">
  </a>
</p>

<p align="center">
  <a href="https://mart.qabc.net/apps/molly">
    <picture>
      <source media="(prefers-color-scheme: dark)" srcset="https://mart.qabc.net/badges/qmart-badge-zh-CN-light.svg" />
      <img alt="在 Qmart 下载 Molly 茉莉浏览器" src="https://mart.qabc.net/badges/qmart-badge-zh-CN-dark.svg" height="54" />
    </picture>
  </a>
</p>

---

## 界面预览

### 直板手机（HarmonyOS · 5 张）

<table>
  <tr>
    <td align="center">
      <img src="assets/store-screenshots/01_phone_home.png" width="180" alt="纯净浅色主页与原生液态玻璃底部悬浮栏"><br>
      <sub><b>纯净主页 · 液态玻璃悬浮栏</b></sub>
    </td>
    <td align="center">
      <img src="assets/store-screenshots/02_phone_web_fusion.png" width="180" alt="动态状态栏色彩融合与极速浏览"><br>
      <sub><b>动态状态栏色彩融合</b></sub>
    </td>
    <td align="center">
      <img src="assets/store-screenshots/03_phone_tabs.png" width="180" alt="多标签预览与标签页防误关锁定"><br>
      <sub><b>多标签预览 · 防误关锁定</b></sub>
    </td>
    <td align="center">
      <img src="assets/store-screenshots/04_phone_settings.png" width="180" alt="四种工具栏布局与全局握持自适应"><br>
      <sub><b>四种工具栏 · 握持自适应</b></sub>
    </td>
    <td align="center">
      <img src="assets/store-screenshots/05_phone_dark_home.png" width="180" alt="深色模式黑曜石纯净主页"><br>
      <sub><b>深色模式纯净主页</b></sub>
    </td>
  </tr>
</table>

### 阔直板（16:9.5 阔屏 · 3 张）

<table>
  <tr>
    <td align="center">
      <img src="assets/store-screenshots/06_wide_home_capsule.png" width="230" alt="阔直板纯净主页与液态玻璃侧边悬浮胶囊"><br>
      <sub><b>阔屏主页 · 侧边悬浮胶囊</b></sub>
    </td>
    <td align="center">
      <img src="assets/store-screenshots/07_wide_web_capsule.png" width="230" alt="阔直板全屏沉浸浏览与侧边悬浮胶囊"><br>
      <sub><b>全屏沉浸阅读 · 释放纵向视野</b></sub>
    </td>
    <td align="center">
      <img src="assets/store-screenshots/08_wide_tabs.png" width="230" alt="阔直板多标签页预览与拇指热区自适应"><br>
      <sub><b>阔屏多标签 · 拇指热区</b></sub>
    </td>
  </tr>
</table>

### 双折叠屏展开态（2 张）

<table>
  <tr>
    <td align="center">
      <img src="assets/store-screenshots/09_fold_home_capsule.png" width="320" alt="折叠屏展开态五列宽屏主页与侧边悬浮胶囊"><br>
      <sub><b>展开态五列主页 · 侧边悬浮胶囊</b></sub>
    </td>
    <td align="center">
      <img src="assets/store-screenshots/10_fold_web_fusion.png" width="320" alt="折叠屏展开态沉浸浏览与原生液态玻璃悬浮栏"><br>
      <sub><b>展开态沉浸浏览 · 液态玻璃悬浮栏</b></sub>
    </td>
  </tr>
</table>

---

## 核心特性

### 1. 多设备形态深度适配与全端沉浸体验
按**常规直板 / 阔直板 / 折叠屏展开态 / 平板 / 分屏与悬停**精细化设计交互，而非简单等比拉伸：
- **四种工具栏形态（含阔屏/折叠屏专属「侧边悬浮胶囊」）**：
  - 完整支持 **底部悬浮（默认）/ 底部固定 / 顶部固定 / 侧边悬浮** 四种布局，常规模式支持滚动自动隐藏与跟手呼出。
  - **侧边悬浮胶囊**专为阔直板、折叠屏展开态与平板打造：采用纤薄通透的 `46vp` 纯竖向液态玻璃悬浮坞（搜索直达地址栏 / 网页态「刷新↔停止↔回顶」原位变形钮 / 站点安全与拦截盾 / 多标签 / 更多，并按需显示媒体嗅探徽章），释放纵向阅读视野；支持上下自由拖拽并记忆停靠高度，自动避让软键盘与屏幕挖孔；合盖或常规窄直板屏自动无缝回退常规工具栏。
- **三层 AI 握持手自适应**：结合鸿蒙 AI 握持状态、按需重力姿态采样与触控分布，自动镜像单手工具栏、侧边悬浮胶囊停靠侧、菜单与站点面板方向以及多标签新建按钮位置。
- **动态状态栏色彩融合**：
  - 保持原生安全区无遮挡布局，彻底避免网页顶部按钮被状态栏遮挡无法点击；
  - 通过通用 W3C 顶缘 7 点视觉采样与透明根背景融合（视觉顶边优先），实时贴合网页顶栏底色（兼容纯色、线性渐变、CSS Color 4、透明顶栏、原生暗色与网页强制深色感知反演），依据 WCAG 2.1 双端精确对比度自动反色状态栏黑白图标，并与底部三键导航栏解耦、零 WebView 重排。
- **全工具栏滑动手势、标签防误关锁定与通用防误触下拉刷新**：
  - **纵向滑展开多标签页**（自动定位至当前活跃标签；支持**标签页防误关锁定**，锁定后禁止单页关闭与滑删并在清空同组时自动保留）；**横向滑切换标签**；长按后退/前进呼出历史栈、长按标签数弹快捷操作。
  - **通用防误触深度下拉刷新**：基于 W3C 标准（`VisualViewport` 缩放、`overscroll-behavior-y`、`touch-action`、嵌套可滚容器与 Shadow DOM 遍历）前置判定，大幅减少内滚页面与复杂 Web 应用中的误刷新。
- **鸿蒙 7.0 原生液态玻璃与无障碍动效**：悬浮工具栏、侧边胶囊、半屏面板、更多菜单、站点浮层与弹窗全面接入系统原生液态玻璃材质（API 12–25 平滑降级光学玻璃）、温暖瓷白 / 黑曜石卡片质感、`SymbolGlyph` 系统图标、原生 `LoadingProgress` 与 120Hz 弹簧动效，全链路贯通系统「减少动态效果」无障碍设置。

### 2. 极致轻量、端侧 AI 智能净盾与 ArkWeb 内核优化
- **约 2.9 MB 轻量原生包体，纯净零 Logo 冷启动**：纯血 ArkTS + ArkWeb 原生实现，高清莫比乌斯环 WebP 分层图标、白名单属性混淆精简，并直接内置仅 `847 KB` 的蒸馏量化端侧 AI 模型（无重型推理框架依赖），极简主题色启动页无闪烁上屏。
- **L1–L3 EasyList 规则引擎 + L4 端侧 AI 智能去广告（默认开启）**：接入 ArkWeb 原生 C++ 规则加速内核与 `TaskPool` 后台异步规则编译，支持外部 EasyList 订阅、自定义规则、`$popup`/`$document` 拦截、可视化「隐藏页面元素」点选器与单标签「锁定当前站点」；叠加 **L4 端侧 INT8 神经网络净盾**（DOM + 第三方网络双模型，`精准`/`均衡`/`强力`三档灵敏度，流媒体自动豁免、站点面板支持一键零刷新「撤销本页 AI 隐藏」），纯本地推理零云端上传，无痕会话纯内存隔离。
- **低内存渲染、泄漏治理与全列表虚拟化**：默认 `RenderProcessMode.SINGLE` 单渲染进程 + `BackForwardCache` 瞬时前进/后退；内置 **Memory Saver（内存省电模式）**按 LRU 自动休眠超限后台标签（上限可设 2～8），完善 JS Bridge / `PixelMap` 引用计数 / 流式下载连接全生命周期回收；多标签、历史、书签、离线页、下载、媒体嗅探与站点权限全面接入 `LazyForEach` 虚拟化。

### 3. 按需网页视频嗅探、轻量播放器与流式下载（默认关闭）
默认关闭以保证**零脚本注入、零额外开销**，可在设置中随时按需开启：
- **通用媒体嗅探**：自动识别网页直链音视频与 HLS / DASH 流媒体，支持主清单清晰度优选、同名多视频智能消歧与直链过期提示。
- **轻量原生播放器**：一键接管网页视频，支持沉浸播放、横/竖屏自适应全屏、倍速、静音及**可拖拽贴边悬浮小窗**（边看视频边刷网页）；退后台或关闭无痕标签时自动停止保护隐私。
- **原页面内页内播放**：嗅探到视频后可原地接管页面内 `<video>` 播放器——原生浮层按视频元素位置精准覆盖，原视频自动隐藏，滚动实时跟随；失败时自动回退全屏播放器。
- **原生异步流式下载**：支持 256KB 分块异步落盘、`Range` 断点暂停续传、`Content-Disposition` 真实文件名识别与错误页拦截。

### 4. 网页权限中心、弹窗管理与日常浏览能力
- **网页权限中心与弹出式窗口管理**：提供「网站设置」全量权限管理，支持地理位置、摄像头、麦克风、屏幕共享、剪贴板、媒体自动播放与弹出式窗口的全局默认策略、单站独立覆盖与一键重置（支持撤销）；被拦截弹窗收纳至工具栏轻量计数徽章，支持随时查看、单次打开或信任当前站点；无痕模式下全部权限与记录走纯内存隔离。
- **地址栏、WebDAV 云同步与多端书签互通**：点击搜索自动激活输入光标，空态优先展示近期通过地址栏搜索与直达的记录；内置百度、必应、搜狗、360、夸克、Google、Google 香港、DuckDuckGo、Yahoo 输入期一键快切，并支持自定义搜索引擎（搜索地址用 `%s` 代表搜索词）；支持 **WebDAV 跨设备书签双向同步**（坚果云 / Nextcloud / NAS，单文件 ETag 增量检测、墓碑防复活、系统安全库加密存密）以及 **Chrome 通用 Netscape HTML / Chromium JSON 多级文件夹无损导入与导出**（自动去重并支持 4.5 秒撤销），主页快捷方式支持从收藏夹直接批量勾选。
- **全场景真实 Favicon 缓存**：三级图标引擎（ArkWeb 实时抓拍 → 本地磁盘持久化离线复用 → 源站智能回退），覆盖首页、历史、书签、离线页、地址栏、多标签卡片与站点面板。
- **系统公共下载目录、直链自动关页 + 单通知进度提醒**：接入 `DocumentPickerMode.DOWNLOAD` 默认保存至系统「下载」目录，配合 `@kit.NotificationKit` 官方下载模板单条原位更新进度；打开直链下载并由下载管理接管后，自动关闭未渲染网页的临时空白标签并返回原页面；点击已下载文件直接唤起系统「选择打开方式」或 ShareKit 分享。
- **阅读模式、可选深色适配与纯本地隐私**：内置极简阅读模式、网页文字缩放（85%～130%）、MHTML 离线网页归档、页内查找、无图模式、标签静音与无痕浏览；**「网页智能深色适配」默认关闭**作为可选项尊重网页原生配色；全应用零账号、零第三方统计/广告 SDK，首次隐私同意前零外网请求。

---

## 下载与安装

### 方式一：通过 Qmart 商店获取

<a href="https://mart.qabc.net/apps/molly">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="https://mart.qabc.net/badges/qmart-badge-zh-CN-light.svg" />
    <img alt="在 Qmart 下载 Molly 茉莉浏览器" src="https://mart.qabc.net/badges/qmart-badge-zh-CN-dark.svg" height="54" />
  </picture>
</a>

### 方式二：GitHub Releases（未签名 HAP）

前往 **[Releases 页面](https://github.com/crossly/molly-browser/releases)** 下载最新版本的未签名 Release 安装包（`Molly-v<version>-b<build>-release-unsigned.hap`）与 `SHA256SUMS.txt`。

> **安装说明**：GitHub Actions 发布的产物为 **Release 未签名包（unsigned HAP）**，不包含维护者私钥。下载后请使用您自己的 HarmonyOS 开发者证书 / Profile 通过 DevEco Studio 或 `hap-sign-tool` 签名，再使用 `hdc install -r <signed.hap>` 安装到真机或模拟器。

---

## 本地构建

### 方式一：DevEco Studio
1. 使用 **DevEco Studio**（Target SDK 26.0.1 / HarmonyOS 7.0，向下兼容 API 12+）打开项目根目录。
2. 在 `File → Project Structure → Signing Configs` 中配置您的自动签名（请勿将 `.sign/` 等签名文件提交到仓库）。
3. 连接真机或启动模拟器，直接点击运行。

### 方式二：命令行构建 HAP
```bash
export DEVECO_SDK_HOME="/Applications/DevEco-Studio.app/Contents/sdk"
export PATH="/Applications/DevEco-Studio.app/Contents/tools/node/bin:/Applications/DevEco-Studio.app/Contents/tools/ohpm/bin:/Applications/DevEco-Studio.app/Contents/tools/hvigor/bin:$PATH"

ohpm install --all

# 构建 Debug 包（本地联调）
hvigorw assembleHap --mode module -p module=entry@default -p product=default -p buildMode=debug --no-daemon

# 构建 Release 未签名包（体积约 2.9 MB，含端侧 AI 模型并开启白名单属性混淆优化）
hvigorw assembleHap --mode module -p module=entry@default -p product=default -p buildMode=release --no-daemon
```

产物位于 `entry/build/default/outputs/default/entry-default-unsigned.hap`（配置本地签名后同步生成 `entry-default-signed.hap`）。

### 版本号管理
项目采用 [CalVer](https://calver.org/) 日历版本号规范 **`YYYY.0M.0D.MICRO`**（如 `2026.12.29.0`），对应单调递增 32 位 `versionCode = YYYY * 1_000_000 + MM * 10_000 + DD * 100 + MICRO`，可通过脚本自动同步更新 `AppScope/app.json5` 与 `entry/src/main/ets/model/AppVersion.ets`：

```bash
node scripts/bump-version.mjs              # 自动按当天日期生成 YYYY.0M.0D.0（当日已有版本则 MICRO + 1）
node scripts/bump-version.mjs micro        # 当前日期下 MICRO + 1
```

---

## 自动发布（GitHub Actions）

项目已配置 [`.github/workflows/release.yml`](.github/workflows/release.yml)：
- **触发方式**：推送形如 `v*` 的版本 Tag（如 `v2026.12.29.0`），或在 GitHub Actions 页面手动触发 `workflow_dispatch`。
- **自动产出**：在 `ubuntu-latest` 上安装 HarmonyOS CLI 工具链，执行 `ohpm install --all` 与 `hvigorw assembleHap ... -p buildMode=release --no-daemon`，生成 **Release 未签名包**（`Molly-v<version>-release-unsigned.hap`）与 `SHA256SUMS.txt`，自动创建/更新对应的 GitHub Release 并附带对应版本变更日志。

---

## 项目结构

```text
molly-browser/
├── AppScope/                     # 应用全局配置（app.json5、多语言名称、晴空霁蓝莫比乌斯 WebP 分层图标）
├── assets/                       # 应用图标（1024×1024 晴空霁蓝莫比乌斯主视觉）与多形态商店预览截图
├── docs/                         # 晴空霁蓝莫比乌斯图标视觉与高锐度渐变分层规范（ICON_DESIGN_SPEC.md）
├── entry/src/main/ets/
│   ├── entryability/             # EntryAbility（窗口安全区/键盘避让、减少动态效果、内核预热）
│   ├── pages/                    # Index.ets（浏览器主容器、状态栏融合层、ArkWeb 多标签与返回栈）
│   ├── components/               # 单栏/侧边悬浮工具栏、地址栏、多标签、设置、站点权限、广告规则、媒体播放器等
│   ├── engine/                   # 内核优化、EasyList 规则/广告拦截、媒体嗅探、状态栏采色、下拉防护、站点权限、手势与阅读模式
│   ├── services/                 # 存储、流式下载、系统权限、规则订阅、通知、Favicon/缩略图缓存、AI 握持感知与书签互通
│   ├── model/                    # 数据模型、多形态响应式布局指标、版本元数据
│   └── theme/                    # 统一浅色/深色/无痕配色令牌、原生液态玻璃材质（GlassMaterial）与系统栏/动效/触觉工具
├── entry/src/test/               # 核心引擎与布局/规则/采色/权限单元测试（MollyCore.test.ets）
├── scripts/                      # 版本号同步脚本（bump-version.mjs）
├── .github/workflows/            # GitHub Actions 自动构建与 Release 工作流
└── CHANGELOG.md                  # 完整版本更新日志
```

---

## 社区交流

- **Telegram 讨论组**：[https://t.me/mollybroswer](https://t.me/mollybroswer)（欢迎反馈体验建议、交流多形态设备适配与新版本测试）
- **问题反馈**：[GitHub Issues](https://github.com/crossly/molly-browser/issues)

---

## 变更日志

完整迭代记录请查看 [CHANGELOG.md](CHANGELOG.md)。
