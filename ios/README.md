# 观月 · 原生 iOS / iPadOS 应用

**版本 1.1.0（Build 7）** · 2026-12-10

这是 Web 版「观月」的原生 Apple 客户端。SwiftUI 负责界面与状态，Metal 负责月面、星空和离屏长图。界面使用 iOS 26 的 Liquid Glass，并保留 iOS 18 起的材质回退。

## 打开与运行

1. 用 **Xcode 26**（含 iOS 26 SDK）打开 `ios/MoonPhase.xcodeproj`。
2. 在 `MoonPhase` target 的 Signing & Capabilities 里选择你的开发团队；Bundle ID 默认是 `com.oooq18.MoonPhase`，可改成自己的。
3. 选择 iPhone / iPad 模拟器或真机运行。

- 部署目标：iOS 18.0
- 设备：iPhone 与 iPad 原生，支持竖屏与横屏
- 语言：简体中文，深色外观
- 显示名：观月（产品名 `MoonPhase`）

## Liquid Glass 适配

- 底部三页导航是真正的 SwiftUI `TabView` + `.tabItem`，在 iOS 26 上由系统绘制浮动玻璃胶囊；iPhone 在底部，iPad 在顶部。`TabViewChromeFix` 只清空 `UITabBarController` 容器的底色，让共享的 Metal 星空透出来，不改动系统 tab bar 本身。
- 日期胶囊、日期选择 sheet、日子卡片、主分享按钮使用 `glassEffect` / `GlassEffectContainer` / `.buttonStyle(.glass)` / `.glassProminent`；日期胶囊与「观月」页日期条使用系统 `.ultraThinMaterial`，保证在深色星空上仍然可见。
- 通过 `@Environment(\.accessibilityReduceTransparency)` 与 `colorSchemeContrast` 跟随系统的「降低透明度 / 增强对比度」：开启降低透明度时，玻璃退为深色实心表面并保留细描边。
- 旧系统使用 `.ultraThinMaterial` 与细描边，保持同样的轮廓，不会出现无底色的悬浮按钮。

## 星空

- 银河底图来自 NASA SVS-4851（`milkyway_2020_4k.exr`）的线性色调映射，输出为黑底、可辨认银河结构的 `starmap_2020_4k.jpg`；shader 用两档采样做 unsharp，并去饱和、轻微冷色化，避免「彩色云团」的假星云感。
- 恒星来自 HYG v4 星表（mag ≤ 7.5，25,791 颗），运行时生成面向相机的公告牌四边形，不依赖 Metal point 图元；亮星更大、更白，带柔和 wing 与 veil，暗星保持细小。
- 天空按恒星时缓慢转动，月亮保持固定近面，只有太阳方向变化。
- 数据与图源见 `MoonPhase/Resources/ATTRIBUTION.txt`（NASA 公有领域；HYG v4.0 CC BY-SA 4.0）。

## 与 Web 版一致的行为

- 上海时区（固定 UTC+8）解析所有「今天」、日期和农历。
- 月面是真实球体网格，按太阳方向打光；换日期时月球不自转，只有光在固定近面缓动。
- 单月显示月相名、一句真实古诗与日期；中秋换成中秋诗句池，并在月相名上方显示「中秋」。
- 双月并排、共用一个星空；两颗月亮分别按各自日期打光，双月不显示诗句。
- 月龄、亮面、地月距离只在「日子」页。
- 日期范围 1000-01-01 至 9999-12-31。点日期胶囊弹出滚轮选择器，带「今天 / 取消 / 完成」；「观月」页也支持前后一天与回今天。
- 分享图：单月 2160×3840（9:16），双月 2880×3840（3:4）；单月带诗，双月左右各写月相、姓名、日期。
- 分享页生成的文件名与 Web 版一致：`moon-YYYY-MM-DD.png` 或 `moon-YYYY-MM-DD_YYYY-MM-DD.png`。

## 工程结构

```
ios/
├── MoonPhase.xcodeproj
├── MoonPhase/
│   ├── MoonPhaseApp.swift
│   ├── Astronomy/
│   │   ├── Astronomy.swift      # 上海民用时、Meeus 月/日位置、相位、农历、中秋
│   │   └── Poems.swift          # 诗句池、月相/双月排序、中秋池
│   ├── Renderer/
│   │   ├── MoonRenderer.swift   # Metal 渲染器、星空/月球、动画、离屏海报
│   │   ├── MoonSphere.swift     # 256×128 UV 球体
│   │   ├── StarField.swift      # HYG v4 星表 → 公告牌四边形
│   │   └── Shaders.metal
│   ├── UI/
│   │   ├── RootView.swift       # 星空底、原生 TabView、TabViewChromeFix
│   │   ├── ObserveView.swift    # 月相名、诗句、日期条
│   │   ├── DatesView.swift      # 单月/双月、姓名、日期胶囊、三项指标
│   │   ├── ShareView.swift      # 预览与系统分享
│   │   ├── PosterComposer.swift # 2160/2880 长图文字合成
│   │   ├── MoonStore.swift      # 状态、日期步进、诗句分配
│   │   ├── LiquidGlass.swift    # iOS 26 玻璃封装与降低透明度回退
│   │   └── Theme.swift
│   └── Resources/
│       ├── starmap_2020_4k.jpg  # NASA 银河底图（4K）
│       ├── bright_stars.json    # HYG v4，25,791 颗
│       ├── moon_color_4k.jpg    # NASA LROC 彩色图
│       ├── moon_height.png      # LOLA 高程
│       ├── poems.json
│       └── ATTRIBUTION.txt
└── generate_project.rb          # 重新生成工程（xcodeproj gem）
```

## 校验说明

- Swift 天文层已在 Linux Swift 5.10 下编译，并与 JS/Python 基准对照：2026-09-25 中秋 `phase=161.0850°`、`illum=0.973027`、`dist=385986 km`；2026-12-09 新月 `phase=1.4079°`、`illum=0.001728`、农历十一月一日。
- CI 在 `macos-26` + Xcode 26 上完成模拟器构建、无签名真机 Archive、IPA 打包与 iPhone/iPad 截图；截图脚本覆盖观月、日子、日期选择、分享、长图与降低透明度回退。
- iOS 26 的「降低透明度」系统开关无法由 `simctl` 可靠切换；代码路径使用 `accessibilityReduceTransparency`，CI 用 `MOON_REDUCE_TRANSPARENCY=1` 验证回退外观，真机会跟随系统设置。
- 月面贴图来自 NASA SVS-4720 CGI Moon Kit（LROC / LOLA，公有领域），见 `Resources/ATTRIBUTION.txt`。

## 许可

代码沿用仓库原许可；NASA 贴图为美国政府作品，NASA 不代表或背书本项目。HYG 星表按 CC BY-SA 4.0 使用。
