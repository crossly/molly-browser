<p align="center">
  <img src="assets/molly_icon.png" width="88" height="88" alt="Molly Browser Icon">
</p>

<h1 align="center">茉莉浏览器 · Molly</h1>

<p align="center">
  面向 <strong>HarmonyOS NEXT</strong> 的轻量级原生浏览器<br>
  基于 <strong>ArkUI Stage 模型</strong> 与 <strong>ArkWeb（原生 Chromium Blink + V8 内核）</strong> 构建
</p>

<p align="center">
  <a href="https://github.com/crossly/molly-browser/releases">
    <img src="https://img.shields.io/github/v/release/crossly/molly-browser?label=Release&color=2E7D32" alt="GitHub Release">
  </a>
  <a href="https://github.com/crossly/molly-browser/actions/workflows/release.yml">
    <img src="https://img.shields.io/github/actions/workflow/status/crossly/molly-browser/release.yml?label=Release%20Build" alt="Release Build">
  </a>
  <img src="https://img.shields.io/badge/HarmonyOS-NEXT%20API%2012%2B-0A59F7" alt="HarmonyOS NEXT API 12+">
  <img src="https://img.shields.io/badge/Engine-ArkWeb%20Chromium-1A73E8" alt="ArkWeb Chromium">
</p>

---

## 核心特性

### 1. Chrome 风格单栏工具栏与全端沉浸体验
将高频操作（**后退、前进、地址/搜索胶囊、安全锁/防护盾、刷新/停止、标签页计数、更多菜单**）收敛于单行工具栏，顶部状态栏与底部导航条全场景沉浸，最大化网页纵向可视空间：
- **底部悬浮（默认）/ 底部固定 / 顶部固定三模式**：支持滚动时自动平滑隐藏与跟手呼出，完整适配常规直板、阔屏、折叠屏与系统三键导航安全区，地址栏、站点信息与菜单方向自动随工具栏位置自适应。
- **全工具栏滑动手势**：
  - **纵向滑展开多标签页**：无论工具栏位于底部还是顶部，在工具栏任意区域**底部上滑 / 顶部下滑**即可带实时提示胶囊与轻触觉反馈直达多标签管理器（支持轻快甩动 Flick）。
  - **横向滑切换标签**：左右滑动工具栏带橡皮筋阻尼流畅切换相邻标签（按常规 / 无痕分组独立切换）。
  - **长按快捷操作**：长按后退/前进呼出当前标签历史栈；长按标签计数方块弹出新建/无痕/关闭快捷面板；网页顶部支持可配置的深度下拉刷新。
- **阔屏与折叠屏单手握持自适应**：支持三层握持感知（鸿蒙 AI 握持状态 + 重力姿态按需采样 + 触控分布），自动镜像单手工具栏布局、菜单停靠与多标签新建按钮位置，适配直板、大折叠与平板宽屏。

### 2. 原生 Chromium 内核（ArkWeb）深度性能优化
- **标准 EasyList 广告拦截与可视化元素点选（默认开启）**：接入 ArkWeb 原生 C++ 规则加速内核，内置 269 条通用基础规则并支持外部 EasyList 订阅、自定义规则、`$popup` 弹窗规则、可视化「隐藏页面元素」点选器、单标签「锁定当前站点」与无痕会话纯内存隔离；`onLoadIntercept` 拦截恶意外部 App 强制唤起协议（如 `baiduboxapp://`、`intent://`）。
- **按需网页媒体嗅探与轻量原生播放器（默认关闭，关闭时零注入零开销）**：开启后自动识别网页直链视频/音频与 HLS/DASH 流媒体，内置支持沉浸全屏与悬浮小窗的轻量播放器及支持断点续传的异步流式下载器。
- **低内存渲染与省电中心**：默认 `RenderProcessMode.SINGLE` 单渲染进程优化并启用 `BackForwardCache` 实现瞬时前进/后退；内置 **Memory Saver（内存省电模式）**按 LRU 自动休眠超限后台标签（上限可设 2～8），可在「内核性能与省电中心」实时查看活跃/休眠标签数、拦截计数、页面平均耗时与估算节省内存。
- **列表虚拟化与极速冷启动**：下载列表、历史记录、书签与离线网页全面接入 `LazyForEach` 虚拟化与 `@Observed`/`@Provide` 细粒度局部刷新；异步水合二级数据、惰性防抖落盘与无阻塞冷启动。

### 3. 完整日常浏览能力
- **全场景真实 Favicon 缓存**：三级图标引擎（ArkWeb 实时抓拍 → 本地磁盘 PNG 持久化离线复用 → 源站智能回退），覆盖首页快捷导航、历史记录、书签、离线网页、地址栏联想、多标签卡片、前进/后退历史栈与站点信息面板。
- **默认保存至系统「下载」文件夹 + 单通知进度提醒**：接入 `DocumentPickerMode.DOWNLOAD` 将文件保存至系统公共下载目录；接入鸿蒙 `@kit.NotificationKit` 官方下载模板，单条通知原位实时更新下载进度与完成提醒；点击已完成文件实时唤起系统「选择打开方式」候选列表，支持断点续传、ShareKit 分享与二次确认清理。
- **多端 User-Agent、搜索引擎与书签互通**：默认携带 `Molly/<version>` 标识的 Chrome 兼容 UA，内置多端预设与自定义 UA；支持百度（默认）、必应、搜狗、360、夸克、Google、DuckDuckGo、Yahoo，地址栏输入期一键快切；书签支持 **Chrome 通用 Netscape HTML 格式一键导入/导出**（兼容 Edge/Firefox/Safari 与 Chromium JSON，保留文件夹层级、自动去重并提供 4.5 秒导入撤销）。
- **阅读模式、深色适配与离线保存**：内置零依赖极简阅读模式、网页智能深色适配（Force Dark）、网页文字缩放（85%～130%）、MHTML 离线网页保存、页内查找、无图省流模式、标签静音、全屏横屏视频与无痕浏览。
- **纯本地隐私合规**：零账号体系、零第三方统计/广告 SDK，首次启动完整隐私指引，同意前严禁发起外网预连接与图标拉取；关闭标签、删除书签/历史/快捷方式均提供 4.5 秒「撤销」保护。

---

## 下载与安装（GitHub Releases）

前往 **[Releases 页面](https://github.com/crossly/molly-browser/releases)** 下载最新版本的未签名 Release 安装包（`Molly-v<version>-release-unsigned.hap`）。

> **安装说明**：GitHub Actions 发布的产物为 **Release 未签名包（unsigned HAP）**，不包含维护者私钥。下载后请使用您自己的 HarmonyOS 开发者证书 / Profile 通过 DevEco Studio 或 `hap-sign-tool` 签名，再使用 `hdc install` 安装到真机或模拟器。

---

## 本地构建

### 方式一：DevEco Studio
1. 使用 **DevEco Studio**（兼容 API 12+，推荐 Target API 20 / HarmonyOS 6.0+）打开项目根目录。
2. 在 `File → Project Structure → Signing Configs` 中配置您的自动签名（请勿将 `.sign/` 等签名文件提交到仓库）。
3. 连接真机或启动模拟器，直接点击运行。

### 方式二：命令行构建 HAP
```bash
export DEVECO_SDK_HOME="/Applications/DevEco-Studio.app/Contents/sdk"
export PATH="/Applications/DevEco-Studio.app/Contents/tools/node/bin:/Applications/DevEco-Studio.app/Contents/tools/ohpm/bin:/Applications/DevEco-Studio.app/Contents/tools/hvigor/bin:$PATH"

ohpm install --all

# 构建 Debug 包（本地联调）
hvigorw assembleHap --mode module -p module=entry@default -p product=default -p buildMode=debug --no-daemon

# 构建 Release 未签名包（体积更小，已开启混淆）
hvigorw assembleHap --mode module -p module=entry@default -p product=default -p buildMode=release --no-daemon
```

产物位于 `entry/build/default/outputs/default/entry-default-unsigned.hap`（配置本地签名后同步生成 `entry-default-signed.hap`）。

### 版本号管理
版本编码遵循 `versionCode = MAJOR * 1_000_000 + MINOR * 10_000 + PATCH * 100 + BUILD`，可通过脚本同步更新 `AppScope/app.json5` 与 `entry/src/main/ets/model/AppVersion.ets`：

```bash
node scripts/bump-version.mjs [build|patch|minor|major]
```

---

## 自动发布（GitHub Actions）

项目已配置 [`.github/workflows/release.yml`](.github/workflows/release.yml)：
- **触发方式**：推送形如 `v*` 的版本 Tag（如 `v1.4.0`），或在 GitHub Actions 页面手动触发 `workflow_dispatch`。
- **自动产出**：在 `ubuntu-latest` 上安装 HarmonyOS CLI 工具链，执行 `ohpm install --all` 与 `hvigorw assembleHap ... -p buildMode=release --no-daemon`，生成 **Release 未签名包**（`Molly-v<version>-b<build>-release-unsigned.hap`）与 `SHA256SUMS.txt`，自动创建/更新对应的 GitHub Release 并附带变更日志。

---

## 项目结构

```text
molly-browser/
├── AppScope/                     # 应用全局配置（app.json5、多语言名称、分层图标）
├── entry/src/main/ets/
│   ├── entryability/             # EntryAbility（窗口全屏沉浸、键盘避让、内核预热）
│   ├── pages/                    # Index.ets（浏览器主容器、ArkWeb 多标签调度与返回栈）
│   ├── components/               # 单栏工具栏、地址栏、多标签页、设置、历史/书签/离线/下载等浮层
│   ├── engine/                   # ArkWeb 内核优化、广告拦截、UA 管理、手势控制、阅读模式、URL 工具
│   ├── services/                 # 存储、下载管理、系统通知、Favicon 缓存、缩略图、握持感知、分享打开
│   ├── model/                    # 数据模型、响应式布局指标、版本元数据
│   └── theme/                    # 统一浅色/深色/无痕配色与动效/触觉令牌
├── scripts/                      # 版本号同步脚本（bump-version.mjs）
├── .github/workflows/            # GitHub Actions 自动构建与 Release 工作流
└── CHANGELOG.md                  # 完整版本更新日志
```

---

## 变更日志

完整迭代记录请查看 [CHANGELOG.md](CHANGELOG.md)。
