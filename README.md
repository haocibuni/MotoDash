# MotoDash

摩托车智能圆形仪表盘（ESP32-S3 固件 + iOS / Android 伴侣 App）。

## 效果预览

### 1.75 寸小圆屏固件（导航小地图 / 压弯倾角与 G 值仪表 / 桌面专注）

![MotoDash 小圆屏界面](docs/images/round-screen.jpg)

### iOS 伴侣端（SwiftUI）

![MotoDash iOS 伴侣端](docs/images/ios-app.png)

### Android 伴侣端（Standard / Countdown）

![MotoDash Android 伴侣端](docs/images/android-app.png)

## 当前基准版本

| 模块 | 版本 / 构建 | 说明 |
| --- | --- | --- |
| **iOS App** | `0.16.2-build28-layout16` | 最新 UI 布局重构与导航联调版 |
| **ESP32 固件** | `v7.12.10-pages.4-local.18`（1.75 寸屏 `panel0`） | 包含倾角仪表、TPMS 胎压监测、桌面宠物、专注计时器、NWG150 像素精灵等定制页面 |
| **Android App** | 保留 `standard` / `countdown` 源码 | 便于后续按需打包 |

## 目录结构

```text
MotoDash/
├── ios/                 # iOS 伴侣端源码（Xcode Workspace + CocoaPods）
├── firmware/            # ESP32-S3 固件源码、依赖库与单元测试
│   ├── boards/175/      # 1.75 寸圆屏主固件（当前主力）
│   ├── boards/185b/     # 1.85 寸屏板型源码
│   ├── libraries/       # 固件依赖库
│   └── tests/           # 固件主机端单元测试
├── android/             # Android 端源码（standard / countdown）
├── releases/            # 最新已编译产物（仅保留当前基准版）
│   ├── ios/             # MotoNav-0.16.2-build28-layout16-unsigned.ipa
│   └── firmware/        # 1.75 寸 panel0 full / app 固件 bin
├── scripts/             # iOS 打包与 macOS 烧录脚本
├── docs/                # 安装文档与展示图
└── licenses/            # 第三方开源协议
```

## 快速开始

### 1. 直接使用最新产物
- **iOS 安装**：使用自签工具（AltStore / SideStore / Sideloadly / 巨魔等）安装 `releases/ios/MotoNav-0.16.2-build28-layout16-unsigned.ipa`。
- **固件烧录**：使用 `releases/firmware/` 下的 `full_0x0.bin`（全量烧录至 `0x0`）或 `app_0x10000.bin`（应用区更新至 `0x10000`），也可直接通过浏览器打开 [ESP Web Tools 在线烧录页](docs/flasher/index.html)（开启 GitHub Pages 后支持 Chrome/Edge 一键烧录），或在 macOS 下参考 `scripts/一键烧录固件.command` / `firmware/flash_macos.py`。

### 2. 本地源码构建
- **iOS**：首次拉取后在 `ios/` 目录执行 `pod install`，然后打开 `ios/MotoNav.xcworkspace` 或运行 `scripts/build-ios.sh`。
- **固件**：参考 `firmware/README.md` 与 `firmware/build.py`。
