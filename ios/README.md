# 观月 · 原生 iOS / iPadOS 应用

**版本 1.0.0（Build 1）** · 2026-12-09

这是 Web 版「观月」的原生 Apple 客户端。它保留了三页结构、真实月面光照、程序化星空与分享长图，并把界面整体换成 iOS 26 的 Liquid Glass。

## 打开与运行

1. 用 **Xcode 26**（含 iOS 26 SDK）打开 `ios/MoonPhase.xcodeproj`。
2. 在 `MoonPhase` target 的 Signing & Capabilities 里选择你的开发团队；Bundle ID 默认是 `com.oooq18.MoonPhase`，可改成自己的。
3. 选择 iPhone / iPad 模拟器或真机运行。

- 部署目标：iOS 18.0
- 设备：iPhone 与 iPad 原生
- 语言：简体中文，深色外观
- 显示名：观月（产品名 `MoonPhase`）

## Liquid Glass 适配

- 底部三页导航、日期胶囊、日期选择、主分享按钮都使用 iOS 26 的 `glassEffect` / `GlassEffectContainer` / `.buttonStyle(.glass)` / `.glassProminent`。
- 旧系统用 `.ultraThinMaterial` 与细描边保持同样的轮廓，不会出现无底色的悬浮按钮。
- 页面内容在玻璃上使用高对比的暖白文字；星空、暗角、胶片颗粒仍铺满全屏，玻璃只出现在交互层。
- 「日子」页是一张完整的大玻璃卡片：单月/双月切换、姓名、日期、月龄/亮面/地月距离都在同一表面内，避免玻璃叠玻璃。

## 与 Web 版一致的行为

- 上海时区（固定 UTC+8）解析所有「今天」、日期和农历。
- 月面是真实球体网格，按太阳方向打光；换日期时月球不自转，只有光在固定近面缓动。
- 单月显示月相名、一句真实古诗与日期；中秋换成中秋诗句池，并在月相名上方显示「中秋」。
- 双月并排、共用一个星空；两颗月亮分别按各自日期打光，双月不显示诗句。
- 月龄、亮面、地月距离只在「日子」页。
- 日期范围 1000-01-01 至 9999-12-31，支持前后一天与「今天」。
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
│   │   ├── StarField.swift      # 约 4.5 万颗程序化星
│   │   └── Shaders.metal
│   ├── UI/
│   │   ├── RootView.swift       # 星空底、品牌、三页、玻璃 TabBar
│   │   ├── ObserveView.swift    # 月相名、诗句、日期胶囊
│   │   ├── DatesView.swift      # 单月/双月、姓名、日期、三项指标
│   │   ├── ShareView.swift      # 预览与系统分享
│   │   ├── PosterComposer.swift # 2160/2880 长图文字合成
│   │   ├── MoonStore.swift      # 状态、日期步进、诗句分配
│   │   ├── LiquidGlass.swift    # iOS 26 玻璃封装与旧系统回退
│   │   └── Theme.swift
│   └── Resources/               # NASA LROC 彩色图、LOLA 高程、诗句 JSON
└── generate_project.rb          # 重新生成工程（xcodeproj gem）
```

## 校验说明

- Swift 天文层已在 Linux Swift 5.10 下编译并与 JS/Python 基准对照：2026-09-25 中秋 `phase=161.0850°`、`illum=0.973027`、`dist=385986 km`；2026-12-09 新月 `phase=1.4079°`、`illum=0.001728`、农历十一月一日。
- 本环境没有 Xcode，最终的 Asset Catalog 编译、Metal shader 编译与真机手势需要在 Xcode 26 里完成一次；工程已按 `bgra8Unorm_srgb`、4×MSAA、`.depth32Float` 配好。
- 月面贴图来自 NASA SVS-4720 CGI Moon Kit（LROC / LOLA，公有领域），见 `Resources/ATTRIBUTION.txt`。

## 许可

代码沿用仓库原许可；NASA 贴图为美国政府作品，NASA 不代表或背书本项目。
