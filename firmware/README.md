# 本地 1.75 固件源码 7.12.10-pages.4-local.17

基于 7.12.10-pages.4 快照的个人主题改版。Honda NWG150 首页采用深蓝表盘和暗红车影，显示手机同步的日期、时间和天气。音乐页沿用深蓝与暗红配色，显示圆形封面、播放进度和逐句歌词。真实封面需要支持封面传输的手机 App，取不到封面时圆屏显示唱片占位图。

首页或导航页向下滑进入倾角与 G 值仪表，向上滑返回。看表时导航继续运行。每次进入仪表自动清零本次左右倾角与 G 值峰值，稳定约半秒后建立重力基线并校准陀螺仪零点，无需长按；晃动时继续等待稳定。滑动预览或取消切页不会触发校准。仪表沿用深蓝配色，使用独立的 NWG150 正后视像素车图（横排竖条红色尾灯），以轮胎接地点为轴随实时倾角左右旋转，画面旋转限幅 ±60°，数值保持原始测量值；已移除车图上方红色车型文字。上方显示倾角，下方并排显示实时/峰值 G 值、加减速条与车速。表盘使用板载 QMI8658 和手机传来的 GPS 速度；旧 App 在导航中可提供导航车速，缺少新鲜数据时显示占位符。

[本轮下载与烧录说明](../docs/RELEASE-FIRMWARE-7.12.10-pages.4.md) · [Release](https://github.com/zyn950929/MotoNav/releases/tag/firmware-v7.12.10-pages.4)

桌面页面：主页上滑进入表情时钟，下滑返回；主页下滑进入 G 值，上滑返回。横向页面从左到右为音乐、主页／导航、专注、皮卡丘、天气，手指左滑进入右侧页面，右滑返回。天气上下分支保持实况、降水和预警。

专注页提供 25 分钟专注与 5 分钟休息、开始／暂停／继续／重置和表情陪伴；完成后显示提示，点 BREAK 或 FOCUS 开始下一阶段，不自动连跑。切页、来电或配对期间继续计时，计时中及完成待确认时阻止五分钟闲置关机；重置或暂停后恢复原闲置策略。使用单调时间，不受手机校时影响；重启后从 25 分钟待开始状态恢复，当前计时不持久化。计数为本次开机完成的专注次数。

表情时钟支持眨眼、昼夜表情和点击回应，时间由手机同步；皮卡丘支持喂食、玩耍、睡眠／唤醒和摸头，状态定期保存。本地轻量宠物不是 TamaPoke 完整移植，未包含进化、图鉴或对战。天气沿用手机同步数据，离线无数据时显示缺失提示。

短按 PWR 在音乐、主页、专注、皮卡丘、天气间循环，在时钟或 G 值页返回主页。短按 BOOT 在主页／导航、时钟、G 值之间循环，在天气页循环实况、降水和预警。PWR 长按由电源芯片处理。

修复开机时蓝牙初始化任务栈越界，合入固定页面和大字时间／小字日期；公开动画为通用 MotoNav／品牌，不含个人图片。源码 `boards/175/MotoNav`，依赖 `libraries/MotoNavIpcStackGuard` 和构建脚本中的链接设置。安卓两版可配合使用；本轮不修改 iOS，不等于 iOS 已新增时钟适配。

Windows：下载独立一键烧录 ZIP 完整解压后双击入口，默认应用升级保留设置，首次完整刷写会清空数据。独立镜像和源码 ZIP 一并提供。只适用1.75；1.85B保留原7.12.3-185B。

构建：`./firmware/build.ps1 -Board 175` 或 `python firmware/build.py`。生成独立工具包：`python firmware/package_flasher.py --tools-dir <esptool目录>`。依赖、写入地址和实测边界见本轮说明。

以下为历史说明，版本以上文为准。

---

# 当前 1.75 通用固件：7.12.9-junction.11

[最新通用版、构建方式及验证范围](../docs/RELEASE-FIRMWARE-7.12.9-junction.11.md)。公开源码不含个人 Rebel 500 开机资源。1.85B 保持 7.12.3-185B。**最新成品：[v7.12.9-junction.11 Release](https://github.com/zyn950929/MotoNav/releases/tag/firmware-v7.12.9-junction.11)**。下方 7.12.1 下载是历史版本。

---

# 通用圆屏固件 7.12.1

适用微雪 ESP32-S3-Touch-AMOLED-1.75（466×466），Android 8.3.21 公开源码/分享打包版与 iOS 0.13.8 共用。源码位于 `boards/175/MotoNav`，本次融合不适用于 1.85B 或 M5Stack StopWatch。

本版以 7.12.0 为基础，保留 HID/AMS 音乐、歌词及旋转支持，合入 7.8.13 的五分钟无导航关机和关机崩溃重启修复。导航、巡航中不关机；普通心跳、天气和音乐更新不重置空闲计时。详细兼容范围及实测限制见 [更新说明](../docs/RELEASE-FIRMWARE-7.12.1.md)。

## 下载与安装

从 [firmware-v7.12.1 Release](https://github.com/zyn950929/MotoNav/releases/tag/firmware-v7.12.1) 下载成品。

Windows：完整解压 `MotoNav-1.75-v7.12.1-Universal-Flasher.zip`，双击“一键烧录.bat”，核对板型和 COM 号。默认升级保留设置；完整刷写会整片擦除。

Mac：下载 `MotoNav-universal-firmware-7.12.1.zip`，解压到仓库根目录，保留 `firmware/dist/175/panel0`。已安装 Arduino CLI / ESP32 Core 3.3.10 和 esptool 后，运行根目录 `./一键烧录固件.command --check` 检查，再双击或执行烧录入口。默认写应用到 `0x10000`，要求既有 16 MB / app3M_fat9M_16MB 分区；首次完整安装按原入口提示确认。

## 编译

安装 Arduino CLI 和 Espressif ESP32 Arduino Core 3.3.10：

```sh
python3 firmware/build.py
```

Windows 也可执行 `./firmware/build.ps1 -Board 175`，用 `-CliPath`、`-ConfigFile` 指定工具。镜像与大小/哈希清单位于 `firmware/dist/175/panel0`。清单的 `deviceTested: false` 保持保守标记，具体已完成和未完成的硬件验证以上述更新说明为准。

## 测试

```sh
for test in firmware/tests/*Test.cpp; do g++ -std=c++17 -Ifirmware/tests/fakes "$test" -o /tmp/motonav-test && /tmp/motonav-test || exit 1; done
cc firmware/tests/idle-power-off-test.c -o /tmp/motonav-idle && /tmp/motonav-idle
python3 -m unittest discover -s firmware/tests -p 'test_flash_macos.py'
```

`windows-flasher/` 保存独立包的脚本源码。`releases/7.12.1/` 保存本次已校验包的发布输入分片，发布流程校验并组装原 ZIP；日常下载请使用 Release 成品。

## 7.12.3 本次更新

四种独立地图风格及 1.75 外部供电保护详见 [7.12.3 说明](../docs/RELEASE-FIRMWARE-7.12.3.md)。Android 配套版本为 8.3.23-webmotor.4。iOS 源码/IPA 本次不变，既有 BLE 协议保留；不表示新增 Android 功能已在 iOS 实现。

`boards/185b` 提供 v7.12.3-185B 实验源码，PowerShell 构建可选 `-Board 185b -PanelVariant 0/1/2`；1.75 的外接电源保护未移植过去。不同板型禁止混刷。当前仅源码更新，历史 Release 下载不代表 7.12.3。
