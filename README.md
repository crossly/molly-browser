<img src="assets/molly_icon.png" width="72" height="72" alt="Molly Browser Icon">

# Molly Browser (Molly)

一款面向 **HarmonyOS NEXT** 的原生 Chrome 风格浏览器，基于 **ArkUI Stage 模型**与 **ArkWeb（原生 Chromium Blink + V8 内核）**构建，针对鸿蒙设备进行了启动、渲染进程、广告拦截、缓存与多标签内存的深度优化。

## 核心特性

### 1. 原生 Chrome 单栏工具栏 + 手势交互（核心设计）
所有高频控制（**后退、前进、地址/搜索胶囊栏、安全锁/拦截盾牌、刷新/停止、标签页计数方块、三点菜单**）高度集成于单栏之中，最大化纵向网页可视面积：
- **底部悬浮模式（默认）**：胶囊悬浮于底部安全区上方，单手触达友好；下滑平滑缩放收起，上滑立即呼出；地址栏编辑、站点信息与菜单同步锚定底部。
- **顶部固定模式**：贴顶固定于状态栏下方；下滑平滑隐藏并释放完整纵向视口，上滑或回到顶部自动复现。
- **原生 Chrome 工具栏手势**：
  - **左右滑动地址栏**：带橡皮筋跟手阻尼，流畅切换相邻标签页（自动按普通/无痕分组切换）。
  - **纵向拉动地址栏**：顶部模式下下滑 / 底部悬浮模式下上拉，直接呼出标签页网格视图。
- **点击安全锁图标**：呼出原生 Chrome 风格 **站点安全与控制面板**（HTTPS 状态、当前页广告拦截计数与站点白名单开关、阅读模式一键切换、桌面版 Chrome UA 切换、单站缓存清理）。

### 2. 原生 Chromium 内核（ArkWeb）与鸿蒙深度优化
- **内核级广告与追踪拦截加速（210 条规则）**：在 ArkWeb `onInterceptRequest` 网络层直接拦截主流移动广告与追踪脚本（204 空响应零流量放行），支持按域名一键加白名单；在 `onLoadIntercept` 拦截恶意外部 App 强制唤起协议（如 `baiduboxapp://`、`intent://`）。
- **冷启动预热与连接预热**：`EntryAbility.onCreate()` 同步调用 `initializeWebEngine()`，并预连接常用站点与默认搜索引擎。
- **轻载渲染进程 + BFCache**：默认 `RenderProcessMode.SINGLE` 降低内存与发热（可在设置中切多进程），启用 `BackForwardCache` 实现 0ms 前进后退。
- **内存省电模式（Memory Saver）与性能中心**：LRU 管控活跃 Web 实例上限（默认 4，可设 2~8），超限后台标签自动休眠释放内存；内置 **内核性能与省电中心**实时查看活跃/休眠标签数、拦截计数、页面平均耗时与估算节省内存，并支持一键深度释放与连接预热。

### 3. 完整浏览器套件
- **标准 Chrome 134 User-Agent**（移动版 / 桌面版按标签随时切换）。
- **极简无干扰阅读模式**：零依赖正文提取与浅/深色护眼排版，支持字体缩放与返回键一键退出。
- **下载管理器**：基于 ArkWeb `WebDownloadDelegate`，支持实时下载进度/速度、暂停/继续/重试/取消与完成记录清理。
- **可自定义新标签页**：长按编辑快捷导航、支持自定义添加/删除站点，以及完整书签、历史记录、页内查找与无痕浏览。

## 运行与构建

### 方式一：DevEco Studio
使用 DevEco Studio 打开本项目根目录，配置自动签名后直接运行至鸿蒙真机或模拟器。

### 方式二：命令行构建 HAP
```bash
export DEVECO_SDK_HOME="/Applications/DevEco-Studio.app/Contents/sdk"
export PATH="/Applications/DevEco-Studio.app/Contents/tools/node/bin:/Applications/DevEco-Studio.app/Contents/tools/ohpm/bin:/Applications/DevEco-Studio.app/Contents/tools/hvigor/bin:$PATH"
ohpm install --all
hvigorw assembleHap --mode module -p module=entry@default -p product=default -p buildMode=debug --no-daemon
```
