# Molly Browser · Agent 工作与验收规范

本文档定义在 `molly-browser` 仓库开展开发、构建、测试与发版验收时必须遵循的工程约定。

---

## 一、三设备全形态强制验收规范

**强制要求：凡涉及 UI、布局、手势、动效、核心功能改动及发版前验收，均必须使用以下全部 3 台模拟器逐一完成验收**（覆盖主流直板、16:10 宽屏直板、大折叠屏内外屏与分屏形态），不得仅以单台设备通过代替全形态验收。

| 实例名 | 快捷别名 | 形态 / 测试定位 | 内存上限 | 精简后分辨率（保持逻辑 `vp` 一致） | 宿主机实测内存 | 磁盘占用 | 状态 | 配置文件 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| **Mate 90 Pro** | `m90` / `mate90` | 主力直板旗舰（含已装应用） | `2560 MB` | `960×2124 @ 420 dpi`（0.75×，像素 -43.8%） | ~2.9 GB | 2.2 GB | **已精简 · 就绪** | [config.ini](file:///Users/ricky/.Huawei/Emulator/deployed/Mate%2090%20Pro/config.ini) |
| **Pura X View** | `purax` / `pxv` | 16:10 宽屏直板适配测试 | `2560 MB` | `992×1676 @ 360 dpi`（0.75×，像素 -43.6%） | ~2.9 GB | 1.4 GB | **已精简 · 就绪** | [config.ini](file:///Users/ricky/.Huawei/Emulator/deployed/Pura%20X%20View/config.ini) |
| **Mate X8** | `x8` / `matex8` | 大折叠屏内外屏 / 分屏适配测试 | `2560 MB` | 外 `816×1760` / 内 `1684×1744 @ 360 dpi`（0.72×，展开态像素 -48.2%） | ~2.9–3.1 GB | 1.4 GB | **已精简 · 就绪** | [config.ini](file:///Users/ricky/.Huawei/Emulator/deployed/Mate%20X8/config.ini) |

### 验收执行要点
1. **覆盖范围**：
   - **Mate 90 Pro（`m90`）**：标准直板（`compact_phone`）底部悬浮 / 固定 / 顶部工具栏、手势导航条避让、地址栏与核心浏览链路；
   - **Pura X View（`purax`）**：16:10 宽屏直板（`wide_phone`）侧边液态玻璃悬浮坞、全局握持自适应（Snackbar / 悬浮坞）、多列网格与弹窗锚点；
   - **Mate X8（`x8`）**：折叠外屏与展开内屏（`fold_expanded`）动态切换、分屏与横竖屏自适应布局。
2. **资源与收尾**：
   - 每台模拟器实测占用约 `2.9–3.1 GB` 宿主机内存，建议**逐台串行启停**（或按宿主机内存余量分批执行）；
   - 每台设备验收需留存截屏并结合 `hilog` 审计（确认 0 崩溃、0 `JSERROR`、无安全区遮挡或文字截断）；
   - 全部 3 台设备验收完毕后及时关闭模拟器，释放宿主机内存。

---

## 二、构建、门禁与核心工程守则

### 1. 双渠道 Release 构建与手势门禁
```bash
export DEVECO_SDK_HOME="/Applications/DevEco-Studio.app/Contents/sdk"
export PATH="/Applications/DevEco-Studio.app/Contents/tools/node/bin:/Applications/DevEco-Studio.app/Contents/tools/hvigor/bin:$PATH"
hvigorw assembleHap -p product=default -p buildMode=release --no-daemon
hvigorw assembleHap -p product=appgallery -p buildMode=release --no-daemon
node scripts/check-arkui-gestures.mjs --verify-compiled
```
- **手势门禁必过**：每次改动 ArkUI 组件后必须通过 `node scripts/check-arkui-gestures.mjs --verify-compiled`。
- **双渠道隔离**：`appgallery` 渠道（`ENABLE_MEDIA_SNIFFER = false`）编译产物严禁残留任何媒体嗅探功能或入口。
- **版本号同步（CalVer `YYYY.0M.0D.MICRO`）**：遵循 [calver.org](https://calver.org/) 规范（`versionCode = YYYY * 1_000_000 + MM * 10_000 + DD * 100 + MICRO`），使用 `node scripts/bump-version.mjs`（当日多次发布自动 `MICRO + 1`，或 `micro` / `--set=YYYY.0M.0D.MICRO`）同步更新 `AppScope/app.json5` 与 `entry/src/main/ets/model/AppVersion.ets`，并在 `CHANGELOG.md` 补充对应 `## v<version>` 段落供 GitHub Actions 自动发布 Release。

### 2. 关键质量红线
- **混淆安全**：在 ArkUI 组件中新增任何 `@Watch` 回调方法时，必须同步写入 `entry/obfuscation-rules.txt` 防止 Release 混淆破坏响应式绑定。
- **拒绝硬编码补丁**：AI 广告检测模型的误杀/漏杀应通过模型侧样本重训迭代解决，不在浏览器特征提取层写死域名或文件扩展名特判；默认 UA 保持官方纯正鸿蒙原生 UA（可选「鸿蒙融合模式」保持 `OpenHarmony` 在前、`Android` 在后且不含 `Linux`）。
