# 观月 iOS 版本记录

## 1.1.0 — Build 7 — 2026-12-10

按 1.0.0 验收反馈重做导航、玻璃、星空与日期。

### 原生导航
- 底部/顶部导航改为真正的 SwiftUI `TabView` + `.tabItem`，由系统绘制 iOS 26 Liquid Glass tab bar；iPhone 底部浮动胶囊，iPad 顶部居中原生 tab bar。
- `TabViewChromeFix` 仅清空 `UITabBarController` 容器背景，让共享 Metal 星空透出，不改动系统 tab bar。
- 移除 1.0.0 的自绘 tab bar 与调试浮层。

### Liquid Glass
- `MoonGlassModifier` 使用 `glassEffect` / `GlassEffectContainer`；按钮使用 `.glass` / `.glassProminent`。
- 读取 `accessibilityReduceTransparency` 与 `colorSchemeContrast`；降低透明度时退为深色实心表面，保留描边与文字对比。
- 日期胶囊与「观月」日期条使用 `.ultraThinMaterial`，确保在深色星空上可见。
- 日期 sheet 使用 `.ultraThinMaterial`，wheel 选择器与「今天 / 取消 / 完成」按钮完整可点。

### 星空
- 删除 1.0.0 的 4.5 万颗程序化随机星与灰色 plate carrée 星图。
- 银河底图改用 NASA SVS-4851 线性 EXR 色调映射的 4K 黑底图；两档采样 unsharp、去饱和、轻微冷色化。
- 恒星改用 HYG v4 星表（mag ≤ 7.5，25,791 颗），面向相机的公告牌四边形绕开 Metal point 图元的兼容问题；亮星带 wing/veil 光晕，暗星细小。
- 修复 `flicker` 未初始化导致全部恒星 `discard` 的 bug。

### 日期
- 1.0.0 把 DatePicker 以 2.5% 透明度埋在文字下，实际点不到。
- 1.1.0 改为日期胶囊点击弹出 `MoonDatePickerSheet`，范围 1000-01-01 至 9999-12-31，含今天/取消/完成。
- 「观月」页日期条同样可点，前后一天与回今天保留。

### 布局与可读性
- iPad 日子卡片加宽至 500pt 并上移，避免底部裁切；指标字号按 iPad 放大。
- 次级文字对比度提高：`muted` 0.46→0.56，`faint` 0.28→0.38。
- 页面文案、分享长图在 iPhone/iPad 上重新截图验收。

### 工程与 CI
- GitHub Actions 改用 `macos-26` + Xcode 26；模拟器构建、无签名 Archive、IPA、截图全流程通过。
- 截图脚本修复 `simctl launch` 挂死、`terminate` 超时、`bootstatus`/`install` 超时，并加 `--terminate-running-process` 保证日期环境变量生效。
- 移除 12MB 的烘焙星图，IPA 约 8.2MB。

## 1.0.0 — 2026-12-09

首个原生 Apple 客户端。

- SwiftUI + 自建 Metal 渲染器，真实球体月面，按太阳方向光照。
- 上海时区月相、月龄、亮面、地月距离、农历与中秋判断。
- 三页：观月、日子、分享；单月与双月并排，共用一片程序化星空。
- iOS 26 Liquid Glass：玻璃 TabBar、日期胶囊、日子卡片、分享主按钮；iOS 18–25 使用薄材质回退。
- 分享长图：单月 2160×3840，双月 2880×3840，含诗句与中文年月日。
- 原生 AppIcon、NASA LROC / LOLA 贴图、零第三方依赖。
