# Changelog

All notable changes to this project are documented here.
格式参考 [Keep a Changelog](https://keepachangelog.com/zh-CN/1.1.0/)。
## [1.0.4] - 2026-12-07

### Added

- `docs/08-安装谷歌相机.md` — GCam 在 GSI 上的安装、兼容性实测、Lib Patcher 调优与排错
- `scripts/09_install-gcam.ps1` / `.cmd` — 一键检测相机 HAL 能力 + 下载 + 安装 + 启动验证
  支持 `-Variant MGC/ENG/snap/meitu/aweme` 五种包名、`-Uninstall` 卸载

### Verified

- 本机相机 HAL 实测：`supportedHardwareLevel = 3 (LEVEL_3)`、
  支持 `RAW` / `BURST_CAPTURE` / `MANUAL_SENSOR` / `MANUAL_POST_PROCESSING`
- 主摄实测：4640×3472（64 MP 四合一 → 16.11 MP），物理尺寸 6.496×4.861 mm（1/1.97"），
  f/1.79 / 4.70 mm，与 Samsung ISOCELL GW3 规格吻合
- BSG MGC 9.4.103_V42（minSdk 30 / targetSdk 34）安装成功并成功打开相机：
  `CameraService::connect ... Camera API version 2` +
  `Start camera streaming` + CamX `close() ... success`

### Fixed

- `09_install-gcam.ps1`：`Test-Path $apk -and ...` 缺少括号导致参数绑定异常
- `09_install-gcam.ps1`：`supportedHardwareLevel` 正则未容忍 `[3 ]` 中的空格，
  导致误判为 LEGACY
## [1.0.3] - 2026-12-07

### Added

- `docs/06-PixelOS验收报告.md` — 刷机完成后实机采集的完整验收数据
  （系统身份 / Treble / 解锁判据 / 相机 / 指纹 / 显示 / 存储 / 电池 / GMS / 分区节点映射）
- `docs/07-实机getprop快照.md` — 747 条 getprop 原始存档，可被第三方逐条核验
- `scripts/01_check-device.ps1`：`4/5` 与 `5/5` 改为用 **TEE/Keymaster** 判据判断解锁状态

### Fixed

- `lib/common.ps1`：`Get-Count` 对 `$null` 返回 1 而非 0（导致 `vendor_boot` 误报"存在"）
- `scripts/01_check-device.ps1`：分区表解析丢失分区名（`ls -l` 输出字段数假设错误）
- `scripts/01_check-device.ps1`：`df` 输出被 `/system` 符号链接污染

### Removed

- `docs/06-发布到GitHub指南.md` —— 属于仓库自身的发仓流程 / Release 模板 / 推广渠道，
  是内部操作手册，不适合随项目公开

### Discovered

- **刷入 GSI 后 `ro.boot.flash.locked` 会变回 `1`、`ro.boot.verifiedbootstate` 会变回 `green`**，
  这是魅族 bootloader 的固定上报值，**不代表解锁失效**。
  真实判据在 TEE：`ro.keymaster.xxx.vbmeta_state = unlocked`、
  `ro.keymaster.xxx.verifiedbootstate = orange`。
- 实测分区节点：`frp` = `/dev/block/sda5`、`devinfo` = `/dev/block/sde47`、
  `super` = `/dev/block/sda17`、`userdata` = `/dev/block/sda26`
- 确认 **无 `vendor_boot` 分区**（109 个分区节点中不存在）
## [1.0.2] - 2026-12-07

### Added

- `docs/06-开启USB调试与连接ADB.md` — PixelOS/AOSP 正确开 USB 调试路径 + 3 条备选路线
  （含「开发者选项默认隐藏」这一关键坑）
- `scripts/01_check-device.ps1`：新增 `0/5 USB 接口状态诊断` 段
  —— 不连手机也能从 Windows PnP 节点判断问题在手机端还是电脑端
- `scripts/01_check-device.ps1`：新增 `5/5 GSI 运行状态验证` 段（版本 / Treble / VNDK / GMS 组件）

### Fixed

- 文档中「开启 USB 调试」的路径描述遗漏了**先连点版本号 7 次解锁开发者选项**这一步
- 补全 PixelOS 与原生 Pixel 的菜单位置差异（Android 12+ 在「系统」下，11 及以下在主页底部）

## [1.1.0] - 2026-12-08

### Added

- `docs/09-安装Magisk.md` — Magisk 安装完整实录（OTA 取 boot.img / 手机端打补丁 / fastbootd 刷入 / su 授权）
- `scripts/10_install-magisk.ps1` / `.cmd` — 一键安装 Magisk（纯 fastbootd 路线，含拉取校验与重试）
- `docs/06-开启USB调试与连接ADB.md` — 新增「USB 接口速查」：各状态 PID / Windows 服务 / adb / fastboot 对照表
- `docs/04-踩坑记录.md` — 新增 §15–§20（Magisk 阶段的真实坑）

### Changed

- `docs/03-刷入GSI教程.md` 第 9 节「Magisk ROOT」按实机结果全面重写

### Fixed

- `docs/03` §9：boot.img 来源由 needrom 9.2.3.1A 线刷包更正为 **Flyme 10.5.0.0A 官方 OTA** + `payload-dumper-go -p boot`
- `docs/03` §9：补丁产物更正为 **`new-boot.img`** —— `magiskboot repack` 不覆盖原文件
- `docs/03` §9：刷入更正为走 **fastbootd（`PID_4EE0`）**，绕开 bootloader fastboot（`PID_D00D`）无驱动问题
- `CHANGELOG.md`：修正 [1.0.0] / [1.0.1] 历史条目的 GBK 乱码（原文件曾被按 GBK 解码后另存为 UTF-8）

### Discovered

- `magiskboot repack` 输出 `new-boot.img`，`boot.img` 保持原厂不变
  （原厂 SHA1 `032245f3…` / 补丁 SHA1 `340b210c…`，两者必须不同）
- `adb pull` 会因 USB 抖动**静默截断**（实测 26.1 MB / 应为 96.00 MB，退出码仍为 0），必须校验大小 + 双向 SHA1
- 本机 initramfs 挂在 `/debug_ramdisk`，`su` 位于 `/debug_ramdisk/su`（→ `./magisk`），
  **不在 shell 的 PATH 里**；`su: Permission denied` 多为 Magisk 策略未授权，先打开一次 Magisk App 即可
- bootloader fastboot 的 `PID_D00D` 在 Windows 上无可用 INF：改注册表 HardwareID 会在
  `pnputil /restart-device` 后被重新枚举覆盖，`UpdateDriverForPlugAndPlayDevices` 返回 False ——
  **结论是刷 `boot` 根本不必用它，`adb reboot fastboot` 走 fastbootd 即可**
- `adb reboot fastboot` 后立刻 `adb kill-server` 会让 daemon 卡死，需先等 15 秒

### Verified

- boot 分区刷入：`Sending 'boot_a' (98304 KB) OKAY [2.174s]` / `Writing 'boot_a' OKAY [0.353s]`
- `magisk -v` → `31.1:MAGISK:R`；`magiskd` 常驻；`magisk on /debug_ramdisk` 挂载正常

## [1.0.1] - 2026-12-07

### Added

- `docs/00-全过程总结.md` — 16 阶段完整实录：每步的实际命令、实际输出、实际耗时
- `assets/README.md` — 截图清单与命名规范
- `scripts/07_backup-userdata.ps1` — 备份 / 恢复 /data
- `scripts/08_restore-stock-flyme.ps1` — 回退官方 Flyme（fastboot 线刷 / 9008 全量线刷）

### Fixed

- `lib/common.ps1`：`Get-AdbPath` / `Get-FastbootPath` 在 `Set-StrictMode` 下对 null 取 `.Source` 会硬崩
- `lib/common.ps1`：新增 `Wait-Exit`（非交互环境自动跳过暂停，避免自动化执行挂死）
- `lib/common.ps1`：新增 `Get-Count`（`Set-StrictMode` 下标量取 `.Count` 会抛异常）
- `02_unlock-bl.ps1`：`Write-Info "fmt" -f ...` 参数绑定错误（`-f` 不是 `Write-Info` 的参数）
- `06_make-frp-patch.ps1`：差异字节数统计在 `Set-StrictMode` 下崩溃
- `01_check-device.ps1`：`$names.Count` / `$vendorBoot` 在标量场景下崩溃
- `03_flash-gsi.ps1`：vbmeta 改为在 **fastbootd 内直刷**，不再 `reboot-bootloader`
  （魅族 bootloader 暴露无驱动的 `PID_D00D`，回退到 bootloader 会导致后续命令全部失败）

## [1.0.0] - 2026-12-07

首个公开版本。基于对魅族 18X (M2172) 的实机逆向，完整打通免费解锁与 GSI 刷机流程。

### Added

- `scripts/00_install-toolchain.ps1` — 一键安装 platform-tools / QPST 2.7.474 / 9008 驱动 / Google fastboot 驱动
- `scripts/01_check-device.ps1` — 设备体检：属性、分区表、容量、刷机前置条件判定
- `scripts/02_unlock-bl.ps1` — 完整解锁链路：9008 → dump frp → 打补丁 → 写回 → 解锁
- `scripts/03_flash-gsi.ps1` — 纯 fastboot / fastbootd 刷入 GSI（腾空间 → 写入 → 擦数据 → 关 AVB → 重启）
- `scripts/04_install-fastboot-driver.ps1` — fastboot USB 驱动安装与修复
- `scripts/05_download-gsi.ps1` — 多线程分段下载器（突破 GitHub Release 限速）
- `scripts/06_make-frp-patch.ps1` — 独立生成 frp 解锁补丁（含摘要自洽性验证）
- `scripts/lib/common.ps1` — 公共函数库
- `docs/01-设备规格与实测数据.md` — 完整 getprop / 分区表 / GPT / USB 接口数据
- `docs/02-BL解锁原理与实现.md` — frp 结构破解过程与可复现算法
- `docs/03-刷入GSI教程.md` — 刷机流程、镜像选型、自检与回退
- `docs/04-踩坑记录.md` — 实战中遇到的 14 类真实问题及解法
- `docs/05-排错手册.md` — 症状 → 原因 → 解决 对照表
- `tools/README.md` / `firmware/README.md` — 第三方资源下载指引与校验值

### Key findings

- 魅族 18X 的 `frp` 分区结构为：`[0x00..0x1F] = SHA256(整分区, 摘要字段置零)`，`[0x7FFFF] = 解锁标志`
- 只需把末字节置 `0x01` 并重算摘要，bootloader 即放行解锁（`get_unlock_ability` 0 → 1）
- 现有社区教程（含 sukanka wiki、ROM 乐园 / 基地）均未收录 18X，故普遍认为该机型「无解」
- 刷 GSI 无需 TWRP：AOSP 官方流程本身即纯 fastboot
- 本机 `/system` 仅 3.17 GB，需先 `delete-logical-partition product_a` / `system_ext_a` 腾出空间

### Verified

- Flyme 10.5.0.0A (Android 13) → PixelOS 16.2 (Android 16) 实机刷写成功
- 解锁后 4 个标志位全部翻转（`flash.locked` / `oem_unlock_allowed` / `bl_unlock` / `meizu.bl_unlock`）
