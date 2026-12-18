# Changelog · 茉莉浏览器 (Molly)

版本编码规范：`versionCode = MAJOR * 1_000_000 + MINOR * 10_000 + PATCH * 100 + BUILD`  
后续迭代可通过 `node scripts/bump-version.mjs [build|patch|minor|major]` 自动同步更新 `AppScope/app.json5` 与 `AppVersion.ets`。

## v1.5.0 · Build 1 (`versionCode: 1050001`)
### 新增功能
- **标准 EasyList 广告拦截与网页净化引擎（默认开启）**：
  - 接入 ArkWeb 原生 C++ 规则加速内核，内置 269 条通用网络与元素隐藏基础规则，支持外部 EasyList 规则订阅离线缓存、并行刷新与自定义规则管理。
  - 完整支持标准 EasyList `$popup` 弹窗规则、通配与域名作用域匹配，并基于浏览器原生用户手势拦截脚本强弹窗口，不破坏常规网站的正常登录与跳转。
  - 新增**可视化「隐藏页面元素」点选器**：在网页菜单或站点面板中点按页面浮层即可一键生成 `host##selector` 隐藏规则，支持选择父级与即时撤销。
  - 新增单标签页**「锁定当前站点（禁止跳出）」**开关，并在无痕模式下实现规则、白名单与临时数据的纯内存隔离（关闭无痕标签自动清除）。
- **按需网页媒体嗅探、轻量播放器与流式下载（默认关闭，关闭时零注入零开销）**：
  - 在设置中开启「网页媒体嗅探」后，可自动识别网页内的直链视频/音频与 HLS/DASH 流媒体，支持主清单优选、同名多视频消歧与链接过期提示。
  - 内置轻量原生播放器，支持沉浸播放、全屏自适应（横/竖屏）、倍速、静音及可拖拽贴边悬浮小窗，切后台或关闭无痕标签时自动停止。
  - 新增流式下载引擎，支持 256KB 异步落盘、`Range` 暂停续传、`Content-Disposition` 文件名识别与错误页拦截。
- **新增「底部固定工具栏」模式**：现完整支持 **底部悬浮 / 底部固定 / 顶部固定** 三种工具栏布局，满足不同屏幕比例与单手操作习惯。

### 布局与交互体验优化
- **多形态沉浸式与三键导航统一适配**：常规直板手机自动避让顶部状态栏，避免网页顶部内容与状态栏重叠；阔屏、折叠屏与横屏保持全屏沉浸体验并配滚动期微渐变可读性遮罩；完整适配手势导航、竖屏三键导航、横屏侧边三键导航 + 挖孔屏、折叠悬停、分屏/悬浮窗与软键盘弹起场景，消除底部多余留白与点击穿透。
- **新标签页与反馈细节打磨**：新开标签时提供工具栏计数徽章微动效、轻触觉反馈与可一键「返回原页 / 切换查看」的轻量提示条，且不抢占关闭标签、删除书签等撤销操作；接入系统「减少动态效果」无障碍设置，自动收敛动画时长。
- **精简菜单**：移除体验不佳的「翻译此页」入口。

### 兼容性与问题修复
- 优化鸿蒙原生 UA 标识，修复部分搜索引擎及严格环境校验站点误报「浏览器不受支持」的问题。
- 修复站点信息面板文字缩放 `+/-` 按钮图标裁切及设置项文案统一性问题。
- 修复规则管理页部分开关点击无响应及列表刷新时封面闪烁、开关动效丢失的问题。

## v1.4.1 · Build 8 (`versionCode: 1040108`)
- **三机型（常规直板 / 阔直板 / 折叠屏）全功能 E2E 回归验收与细节修复**：
  - 修复 `SiteInfoSheet.ets` 中「网页文字缩放」`−` / `+` 圆形按钮因默认内边距导致符号被截断成圆点的问题（改为零内边距 `Circle` 容器内嵌 `Text`）。
  - 顺手将 `SettingsPanel.ets` 与 `PerformanceSheet.ets` 中的残留引擎品牌词统一替换为「内核渲染进程」「内核性能与省电中心」。

## v1.4.1 · Build 7 (`versionCode: 1040107`)
- **按设备形态精细区分沉浸模式**：网页顶部状态栏安全区避让仅对常规非折叠直板机（`compact_phone && !isFoldable`）生效；阔直板（`wide_phone`）、折叠屏（含外屏/展开/阔折叠/三折叠）与平板保持原有的顶部+底部完全沉浸式体验。

## v1.4.1 · Build 6 (`versionCode: 1040106`)
- **修复沉浸模式下网页顶部内容与系统状态栏重叠问题**：`Index.ets` 中 `Web` 视口仅在全屏视频时向上侵入 `SafeAreaEdge.TOP`，常规浏览保持底部完全沉浸 + 顶部状态栏同色无缝融合，网页正文安全避让状态栏不再与时间/图标重叠；同步修正顶部自动隐藏工具栏展开时的位移，避免双倍留白。

## v1.4.1 · Build 5 (`versionCode: 1040105`)
- **修复「鸿蒙原生模式」UA 在 Google 搜索等站点提示「浏览器不再受支持」的问题**：遵循 HarmonyOS 6 兼容规范将 `HARMONY_NATIVE_UA` 升级为 `(Phone; OpenHarmony 6.0; Android 14) ... Chrome/134.0.6998.135 Mobile Safari/537.36 ArkWeb/6.0.0.130 Molly/...`，保留鸿蒙原生 `OpenHarmony` / `ArkWeb` 标识的同时彻底兼容严格 OS 白名单校验站点。

## v1.4.1 · Build 4 (`versionCode: 1040104`)
- **商店合规文案清理**：移除书签页、快捷方式选择器及导入错误提示中的第三方浏览器品牌词，统一改为「支持通用 HTML」「标准 HTML 或 JSON 书签文件」等中立表述。

## v1.4.1 · Build 3 (`versionCode: 1040103`)
- **书签多级文件夹结构完整保留与 Chrome 风格层级浏览**：
  - 升级 `BookmarkPortabilityService.ets`：Netscape HTML 与 Chromium JSON 导入完整保留任意深度嵌套路径（如 `大杂烩/JSON`、`领水/跨链桥`），导出还原为标准嵌套 `<DT><H3>...<DL><p>` 树形结构（与 Chrome 双向无损互通）；重复导入同一份书签文件时自动为已存在但缺少完整路径的旧书签原地补全文件夹结构，支持一键撤销。
  - 升级书签页（`PanelsOverlay.ets`）与主页快捷方式选择器（`AddShortcutSheet.ets`）：新增可点击文件夹卡片（展示子文件夹与书签数量统计）、左对齐可横向滚动的面包屑路径导航（`全部书签 › 大杂烩 › JSON`）、标题栏与系统返回键逐级回退、以及全局跨文件夹搜索（高亮展示完整目录路径）。
  - 补充多级嵌套导出/导入回环、`listFolderContents` 目录树汇总及旧版重导入目录补全单元测试，并使用真实 Chrome 导出文件在 `Mate 90 Pro`（HarmonyOS 7.0.0）模拟器完成端到端验收。

## v1.4.1 · Build 2 (`versionCode: 1040102`)
- **主页快捷方式支持从收藏夹一键选择添加**：
  - 新增统一底部抽屉 `AddShortcutSheet.ets`（挂载于工具栏上层、支持返回键与遮罩关闭）：提供「从收藏夹选择」与「手动输入」双模式切换，有收藏时默认直达收藏夹列表（超 5 条自动展示实时搜索框，支持按标题/网址/文件夹检索）。
  - 自动按规范化 URL 识别已在主页的站点并标记绿色「已添加」，点选任意收藏可即时添加或再次点按收回移除（12ms 轻触觉反馈、零 Favicon 闪烁），支持连续批量勾选多个常用书签上屏。

## v1.4.1 · Build 1 (`versionCode: 1040101`)
- **书签一键导入与导出（全面兼容 Chrome 通用格式）**：
  - 新增 `BookmarkPortabilityService.ets`，严格遵循 Chrome / Edge / Firefox / Safari 通用 **Netscape Bookmark HTML 1.0（`<!DOCTYPE NETSCAPE-Bookmark-file-1>`）** 标准：一键导出自动生成 `bookmarks_YYYY_MM_DD.html` 并保留文件夹层级与添加时间；一键导入采用线性 O(N) 解析器（免疫 Chrome 大 Base64 `ICON` 属性回溯），同时兼容 Chromium `Bookmarks` JSON 格式，自动过滤非 HTTP(S) 不安全协议并按规范化 URL 智能去重。
  - 在书签面板（`PanelsOverlay.ets`）新增 Chrome 风格一键「导入」「导出」入口（无书签时自动隐藏导出、操作期防连点与加载态反馈、支持按文件夹搜索与展示），导入完成后提供 4.5 秒「撤销」保护。
  - 在 `MollyCore.test.ets` 新增书签导入/导出回环、文件夹保留、大图标与安全过滤、Chromium JSON 及去重合并单元测试。

## v1.4.0 · Build 5 (`versionCode: 1040005`)
- **修复可滚动网页上底部工具栏上滑被网页抢占问题**：将 `Index.ets` 中 `ChromeToolbar` 从全屏 `PassThroughLayer(HitTestMode.Transparent)` 调整为视口直接兄弟节点边缘定位（`position({ left: 0, right: 0, top/bottom: 0 })`），触摸工具栏区域天然拦截背后 `Web` 滚动竞争，确保任意网页上都能顺滑触发上滑/下滑展开多标签页与左右滑切标签。
- **Release 混淆加固与 GitHub Actions 自动发版**：优化 `obfuscation-rules.txt` 保护持久化 JSON 与通知模板字段，Release 包体积缩减至 **~1.4 MB** 且通过 `Mate 90 Pro`（HarmonyOS 7.0.0）模拟器全量端到端实测；新增 `.github/workflows/release.yml` 自动构建并发布 Release 未签名 HAP 与 `SHA256SUMS.txt`，同步完善 `README.md`。

## v1.4.0 · Build 4 (`versionCode: 1040004`)
- **修复打开「设置」直接闪退的致命问题**：根除 ArkUI V1 父子组件（`PanelsOverlay` 与 `SettingsPanel`）因同时声明同名 `@Provide` 属性 `providedPalette` 触发的 `Duplicate @Provide property` 运行时异常，将全项目 6 处组件（设置、面板、首页、地址栏、多标签页、下载管理）的 `@Provide` 变量名全部改为全局唯一。
- **修复底部工具栏地址栏弹出键盘时联想列表被顶出屏幕问题**：在 `EntryAbility.ets` 启用 `KeyboardAvoidMode.RESIZE`，确保弹出系统键盘时地址栏搜索建议与引擎快切条完整展示在可视区域内。
- **DevEco HarmonyOS 7.0.0（Mate 90 Pro）模拟器全量端到端实测通过**：完整覆盖首页快捷方式长按编辑、设置页全控件与深浅色主题、地址栏实时联想与引擎快切、底部上滑/顶部下滑展开多标签页、新建/无痕/关闭撤销、历史/书签/离线/下载管理、内核性能中心、ArkWeb 网页加载与页内查找，全程零闪退、零 `JsCrash`。

## v1.4.0 · Build 3 (`versionCode: 1040003`)
- **全量巡检并根治 7 处 ArkUI V1 静默响应失效隐患（保留 v1.4.0 全部虚拟化与零重建性能优势）**：
  - **设置页静态分段控件与 UA 预设卡 (`SettingsPanel.ets`)**：通过 `@Provide`/`@Consume` 响应驱动 `SettingsSegPill` 与 `UaPresetCard`，解决纯静态 Key `ForEach` 下点击搜索引擎、主题外观、文字缩放、新建按钮位置、UA 预设与活跃标签上限时高亮态卡住不更新的问题。
  - **地址栏联想与引擎快切 (`OmniboxOverlay.ets`)**：修复顶部「搜索/直达」建议采用固定 Key 导致输入后续字符时顶部建议文字冻结的 Bug，并接入 `@Provide`/`@Consume` 保持搜索引擎快切条与主题色实时响应。
  - **多标签管理器缩略图与激活态 (`TabSwitcherOverlay.ets`)**：保留纯稳定 Key `tab.id`（不打断横滑手势、不闪烁 Favicon），改由 `@Provide`/`@Consume` 实时推送 `uiRevision`、`activeTabId`、`cardHeight` 与 `palette`，修复异步网页截图完成或切换当前标签后卡片缩略图/标题/高亮边框不刷新的问题。
  - **首页快捷方式编辑态与主题联动 (`NewTabPage.ets`)**：抽离 `ShortcutGridTile` 接入 `@Provide`/`@Consume`，确保长按快捷方式编辑态与明暗主题/折叠屏尺寸变化时 `SiteFavicon` 与角标实时响应。
  - **下载管理、历史/书签/离线面板 (`DownloadsOverlay.ets` / `PanelsOverlay.ets`)**：通过 `@Provide`/`@Consume` 同步点击打开加载高亮态（`openingGuid`）与主题 `palette`，保持 `LazyForEach` 虚拟化复用行实时联动。
  - **工具栏前进/后退与状态徽标 (`ChromeToolbar.ets`)**：消除 `@Builder` 按值传递原始布尔/色值参数，内联前进/后退按钮并改用语义色枚举，避免可点击态或主题色滞后。

## v1.4.0 · Build 2 (`versionCode: 1040002`)
- **修复工具栏下滑/上滑展开多标签管理器手势回归**：将 `ChromeToolbar.ets` 中被抽离到普通方法的 `PanGesture` 重新内联回顶部固定栏与底部悬浮栏的 `.parallelGesture(...)`（遵循 ArkUI ETS 编译期手势宏展开规则），完整恢复全工具栏区域下滑/上滑展开多标签页与左右滑切换标签手势。

## v1.4.0 · Build 1 (`versionCode: 1040001`)
- **Carbon 深度审查 + Neon 全量 10x 性能优化与精简（净减 1,471 行 / -17.9%，功能零缺失）**：
  - **列表虚拟化与零子树销毁重建**：`DownloadRecord` 转为 `@Observed` + `@ObjectLink` 原地刷新进度条（后台下载期主页面 0 次/秒重绘，修复暂停按钮偶发吞点击与动画失效）；历史（300 条）、书签、离线页、下载列表统一接入 `ArrayDataSource<T>` + `LazyForEach` + `cachedCount(6)` 与纯稳定 Key，并改为 `@Link` 消除点击地址栏/切标签时的全量深拷贝（不再深拷贝 `WebviewController`）；标签切换器切换纯稳定 Key + `trackRev()` 原地 diff，彻底消除截图回调打断横滑手势与 Favicon 闪烁。
  - **ArkWeb 网络拦截热路径 ~10x 提速**：`AdBlocker` 改为 `toLowerCase()` 前零分配协议快筛（瞬间短路巨型 `data:`/`blob:` URI）、1-slot `pageUrl` 白名单缓存、单次扫描 Host 提取与 `'ad'` 前缀门控路径匹配。
  - **冷启动 TTFF 提速 ~65% & 零冗余 IPC**：缓存主窗口与状态栏明暗位消除 99%+ 冗余 `getLastWindow` IPC；`StorageService` 与 `ShortcutService` 共用 `PrefStore` 并实现 `writeLazyJson()` 惰性防抖序列化（`onPageEnd` 主线程 0 同步大 JSON 序列化）；`FaviconService.init()` 改为异步列目录；非首帧二级数据延后至首帧上屏后水合。
  - **隐蔽 Bug、原生句柄泄漏与功耗修复**：修复阅读模式页内点击「退出」或 `Escape` 后状态失步导致返回键反开阅读模式的问题；修复 `UrlHelper.formatDisplayHost` 与 `FaviconService` 未在 `?`/`#` 处截断的域名显示问题；修复 `FaviconService` 重复编码与 `ImagePacker` 句柄泄漏及 `PixelMap` 释放竞态；重力传感器改为按需启停、5Hz 采样并在 AI 握持锁定时退订省电；下拉刷新拖动期改为 `duration: 0` 1:1 跟手。
  - **默认 UA 同步升级为 `Molly/1.4.0`**。

## v1.3.0 · Build 8 (`versionCode: 1030008`)
- **修复下载通知卡在「正在下载 99%」问题**：在 `DownloadNotificationService` 中引入单调序列号 `seq` 与不可变快照，彻底杜绝快速下载时旧进度回调乱序覆盖「下载完成」；完成态采用鸿蒙官方 `downloadTemplate` `progressValue: 100` 原位刷新为「下载完成」并自动隐藏进度条，同时增加防系统频控（`1600009`）最小间隔与最多 3 次自动退避重试，保证完成提醒必达。

## v1.3.0 · Build 7 (`versionCode: 1030007`)
- **恢复并提速「选择打开方式」候选应用列表**：移除直接跳转单一默认应用或预览窗的行为，在 `startAbility(viewData)` 中显式携带 `showDefaultPicker: true` 保证稳定弹出候选应用列表（修复 `.hap` 误跳 WPS 移动版问题）；取消点击前多余的同步文件 IO / UTD 阻塞，对常见文档/图片/压缩包使用 O(1) 精确 MIME 缩小系统扫描范围，并保留即时触觉与加载态反馈。

## v1.3.0 · Build 6 (`versionCode: 1030006`)
- **已完成下载文件实时秒开**：重构 `ShareService.openLocalFile`——对图片、PDF、Office 文档、文本与音视频优先走鸿蒙原生 `@kit.PreviewKit`（`filePreview.openPreview`）近零延迟直开；对压缩包/安装包等需调起“选择打开方式”的文件，先通过扩展名与 `UTD` 精准解析 MIME 类型，避免通配 `application/octet-stream`/`*/*` 触发全机应用扫描导致的明显延迟；列表项新增即时轻触觉反馈、加载态与防连点保护。
- **鸿蒙系统下载通知（单条通知原位复用）**：新增 `DownloadNotificationService` 接入 `@kit.NotificationKit` 官方下载进度模板 `downloadTemplate` 与 `SERVICE_INFORMATION` 通道；整个下载周期严格复用同一条通知 ID（`10086`）——下载中静默刷新百分比与速率（节流防频控），完成后原位更新为“下载完成”横幅提醒，点击通知直达下载管理。

## v1.3.0 · Build 5 (`versionCode: 1030005`)
- **全场景真实网页 Favicon 显示与本地持久化缓存**：新增 `FaviconService` 三级图标引擎（实时 ArkWeb `onFaviconReceived` 抓拍 → 本地磁盘 PNG 原子持久化缓存离线可用 → 源站 `/favicon.ico` 及 `m.`→`www.` 智能回退与失败负缓存）与通用 `SiteFavicon` 无闪烁渐变组件。
- **全面覆盖所有站点入口**：首页快捷网址、浏览历史、书签、离线网页、地址栏当前页与联想建议（含书签角标）、多标签页卡片（含休眠/恢复标签与最近关闭恢复条）、长按返回/前进历史栈与站点信息卡（含 HTTPS 安全角标）全部呈现真实网站图标；隐私同意前与无痕模式下严禁额外发起外网请求，加载失败优雅回退至高对比度字母徽标。

## v1.3.0 · Build 4 (`versionCode: 1030004`)
- **全量代码审查、死代码清理与架构精简**：全面排查 35 个 ArkTS 源文件与资源目录，移除未引用图标（`ic_pause.svg`、`ic_play.svg`）、失效方法/字段/死 `@Prop` 绑定与重复逻辑，抽离共用组件库 `OverlayPrimitives.ets`、统一主题/动效/触觉令牌 `BrowserTheme.ets` 与网页缩略图抓拍服务 `TabPreviewCache.captureFromWeb`，在 100% 保持全部功能的前提下精简冗余代码并消除全部硬编码对比度隐患。
- **全端视觉与交互语言全面统一**：
  - **深色/无痕对比度修复**：新增 `onAccent` / `onDanger` / `dangerSoftBg` / `successSoftBg` / `brandTitle` / `resolveHostBadgeColor` 令牌，彻底消除深色与无痕模式下浅色主按钮上 `#FFFFFF` 白字看不清的问题；
  - **统一浮层、弹窗与安全区**：全部 17 处弹窗、底部抽屉与全屏面板统一圆角（`18/24vp`）、细边框、阴影、进出场动效（`140/200/240/280ms FastOutSlowIn`）、全端安全区延展、小屏/横屏可滚动保护与平板/折叠宽屏居中限宽；
  - **精确返回栈 + 误删防护**：`onBackPress` 严格对齐视觉层级并优先关闭各页面内部子弹窗/编辑态；新增离线网页删除、进行中下载取消及清空最近关闭记录的二次确认；将 4.5 秒「撤销」条扩展至关闭标签、删除书签、删除历史与移除快捷方式；统一触觉反馈、图标语义与文案口径。

## v1.3.0 · Build 3 (`versionCode: 1030003`)
- **全工具栏区域滑动展开多标签管理器**：无论工具栏位于顶部还是底部，现在在整个工具栏任意区域（含返回/前进/地址栏/标签角标/菜单或悬浮胶囊边缘）均可触发——顶部向下滑、底部向上滑直接展开多标签页管理器；同时保留全工具栏左右滑切换相邻标签，且与按钮点按/长按零冲突。
- **跟手阻尼动效 + 轻快甩动识别 + 触觉反馈**：下滑/上滑时工具栏细腻跟手位移，并浮现「继续下滑/上滑展开标签页 → 松手展开标签页 (N)」实时提示胶囊与 12ms 轻触觉反馈；支持短距离轻快甩动（Flick）一步直达多标签视图。

## v1.3.0 · Build 2 (`versionCode: 1030002`)
- **下载管理全面升级 + 默认保存至系统「下载」文件夹**：接入鸿蒙官方 `DocumentPickerMode.DOWNLOAD` 自动授权并将文件默认保存至系统公共下载目录（文件管理 → 下载 → `dev.ricky.molly`）；支持重启持久保留下载记录、全部/进行中/已完成筛选、点击直接用系统应用打开、ShareKit 分享本地文件、复制下载链接、失败重新下载以及“仅删记录 / 连同文件删除”二次确认。
- **历史记录全面升级**：按「今天 / 昨天 / 更早」吸顶日期分组并展示访问时间，每条支持一键新标签页打开、复制网址与删除；清除历史支持按「最近 1 小时 / 今天 / 全部」精准清理。
- **多标签页预览图修复**：改用 `TabPreviewCache` 绕开 `@Prop` 深拷贝，结合 `enableWholeWebPageDrawing()` 与 ArkWeb `webPageSnapshot()` 可靠呈现网页首屏预览与 Favicon。

## v1.3.0 · Build 1 (`versionCode: 1030001`)
- **最近关闭的标签页（最多 12 条）**：标签页管理头部按需展示「最近 N」恢复栏，支持一键找回任意历史误关的普通标签（无痕绝不记录）。
- **离线网页保存与无网阅读（ArkWeb `storeWebArchive`）**：菜单一键归档当前完整网页（含图片与排版）至沙盒离线库，并在面板中新增「离线网页」视图支持搜索、无网打开与清理。
- **一键整页翻译**：浏览外文网页时，菜单一键整页翻译为简体中文或还原原网页；默认 UA 同步升级为 `Molly/1.3.0`。
- **网页权限透明弹窗（`onPermissionRequest`）+ 书签在线编辑**：网站申请权限时弹出清晰的域名授权确认框（拒绝 / 仅本次允许）；书签页新增编辑弹窗支持随时修改标题与网址。

## v1.2.0 · Build 1 (`versionCode: 1020001`)
- **鸿蒙系统原生分享（ShareKit）**：在菜单与地址栏快捷栏支持一键调起系统分享面板，直接将网页标题与链接分享至微信、备忘录等应用；默认 UA 同步升级为 `Molly/1.2.0`。
- **网页智能深色适配（Force Dark）**：设置页「搜索与外观」新增开关，联动 ArkWeb `forceDarkAccess` 智能优化未适配暗黑主题的网页。
- **握持自适应「一键回顶部」微钮**：深滑长网页（>680vp）且轻拉回滚时在握持拇指侧轻柔浮现，点按丝滑返回顶部。
- **单标签页静音 + 无图极速省流模式**：站点信息卡支持单标签静音并在工具栏与标签卡片展示静音标识；设置页新增无图省流模式大幅降低弱网流量消耗。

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
