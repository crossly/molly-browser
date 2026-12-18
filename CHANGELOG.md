# Changelog · 茉莉浏览器 (Molly)

版本编码规范：`versionCode = MAJOR * 1_000_000 + MINOR * 10_000 + PATCH * 100 + BUILD`  
后续迭代可通过 `node scripts/bump-version.mjs [build|patch|minor|major]` 自动同步更新 `AppScope/app.json5` 与 `AppVersion.ets`。

## v1.1.0 · Build 4 (`versionCode: 1010004`)
- **标签页管理真实页面预览与 Favicon**：通过 ArkUI `getComponentSnapshot`（0.30x 缩放轻内存抓拍）与 ArkWeb `onFaviconReceived` 渲染真实网页首屏缩略图与网站图标，顶部对齐完整展示网页头部内容；无痕页面自动隐藏预览保护隐私；支持标签页实时搜索筛选与最多 16 张缩略图自动内存回收。

## v1.1.0 · Build 3 (`versionCode: 1010003`)
- **DevEco 全形态机型响应式尺寸适配**：读取 DevEco Studio 官方机型库（API 12–26.0.1），构建统一断点与形态适配引擎 `LayoutMetrics.ets`，联动 `GripAwarenessService` 完整适配方屏外屏（327×327）、直板/窄外屏（346–388vp）、16:9.5/16:10 阔屏（440vp）、手机横屏（744–809×376–440vp）、大折叠/三折双屏（712vp `md`）、折叠悬停与三折全展/平板（1024–1138vp `lg`），自动调节工具栏尺寸与侧边停靠、新标签页 3–6 列快捷网格、标签页管理 1–4 列卡片布局、设置页 1–3 列 UA 卡片及弹窗宽度。

## v1.1.0 · Build 2 (`versionCode: 1010002`)
- **顶部工具栏隐藏防闪白修复**：消除顶部工具栏自动隐藏时的 `Web` 容器重排与 `expandSafeArea` 动态切换，改为全屏恒定画布 + 纯 GPU `translate({ y })` 像素锁步联动，彻底杜绝隐藏瞬间底部闪白与画面跳动。

## v1.1.0 · Build 1 (`versionCode: 1010001`)
- **默认 User-Agent 附带 Molly 标识**：默认移动版与桌面版 Chrome 兼容 UA 末尾追加 `Molly/1.1.0`，同步接入全局版本单源 `AppVersion.ets`。
- **规范中英文应用名**：英文/默认环境为 `Molly`，简体中文环境为 `茉莉浏览器`。
- **完整日常主力体验**：
  - 标签页会话自动恢复（后台标签默认休眠零额外内存开销）与关闭标签 4.5 秒「撤销」条；
  - 原生 Chrome 长按链接/图片上下文菜单、网页 `alert`/`confirm`/`prompt` 弹窗引擎；
  - 网页全屏视频真沉浸与自动横屏、网页 `<input type="file">` 系统文件选择器、SSL 安全证书拦截；
  - 工具栏长按返回/前进历史栈直跳、长按 `[N]` 快捷标签菜单、标签页管理卡片左右滑关闭；
  - 地址栏输入时单次临时切换国内外 8 款搜索引擎（百度[默认]、必应、搜狗、360、夸克、Google、DuckDuckGo、Yahoo）；
  - 网页文字缩放（75%–150%）、设置页全项响应式实时切换与鸿蒙应用市场上架合规隐私指引。

## v1.0.0 · Build 0 (`versionCode: 1000000`)
- 初始版本：基于鸿蒙原生 ArkWeb Chromium 内核与 ArkUI 构建，支持顶部固定/底部悬浮工具栏切换、全屏沉浸、16:9.5 阔直屏与折叠屏三层握持自适应、多 UA 切换、深度下拉刷新、阅读模式、下载管理与 Memory Saver 内存省电中心。
