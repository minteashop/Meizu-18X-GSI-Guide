[English](README.md) · **简体中文**

# 魅族18X（Meizu 18X / M2172）— 解锁 BL 并刷入类原生 Android（GSI）

> 一套**完全免费、纯本地、可复现**的魅族 18X 解锁 + GSI 刷机方案。
> 全流程实测通过：官方 Flyme 10.5.0.0A (Android 13) ➜ **PixelOS 16.2 (Android 16)**。

[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE)
[![Platform: Windows](https://img.shields.io/badge/Platform-Windows%2010%2F11-blue.svg)]()
[![Device: Meizu 18X](https://img.shields.io/badge/Device-Meizu%2018X%20(M2172)-green.svg)]()
[![Android: 11~16](https://img.shields.io/badge/Android-11~16-green.svg)]()

---

## 这是什么

魅族 18X（M2172）官方**从不提供** Bootloader 解锁通道，社区长期认为该机型「BL 无解」或「只能付费远程解锁」。

本仓库给出的是**基于设备实测逆向得出的免费方案**：

1. **破解 `frp` 分区的真实结构**（含 SHA256 摘要自洽校验）
2. **定位解锁标志位并正确重算摘要**，使 bootloader 放行解锁
3. **纯 fastboot（fastbootd）刷入通用系统镜像（GSI）**，无需 TWRP、无需付费工具

> 关键发现：`sukanka/MEIZU16S_unlock_tutorial` 中的 FRP 解锁法，其 ODM 机型名单里**没有 18X**，
> 因此社区普遍认为 18X 不适用。**实测同一套逻辑在 18X 上完全可用**，只是需要重算摘要。
> 这正是本仓库与既有教程的差异所在。

---

## 实测结果

| 项目 | 解锁前 | 解锁后 |
|---|---|---|
| `ro.boot.flash.locked` | `1` | **`0`** |
| `sys.oem_unlock_allowed` | `0` | **`1`** |
| `ro.boot.bl_unlock` | `0` | **`1`** |
| `ro.meizu.bl_unlock` | `0` | **`1`** |
| `fastboot getvar unlocked` | `no` | **`yes`** |
| `fastboot flashing get_unlock_ability` | `0` | **`1`** |
| `(bootloader) Device unlocked` | `false` | **`true`** |

最终系统：**PixelOS 16.2 / Android 16**（SDK 36，GSI，arm64 + A/B）。

> ⚠️ **重要：刷完 GSI 后，上面几个 `ro.boot.*` 属性会"变回锁定值"** ——
> `ro.boot.flash.locked` 变回 `1`、`ro.boot.verifiedbootstate` 变回 `green`。
> 这是**魅族 bootloader 的迷惑行为**，不代表又锁上了。
>
> 判断解锁状态请看 **TEE/Keymaster** 的值：
>
> | 可信属性 | 解锁值 | 含义 |
> |---|---|---|
> | `ro.boot.bl_unlock` | `1` | 魅族解锁标志 |
> | `ro.keymaster.xxx.vbmeta_state` | `unlocked` | TEE 读真实 vbmeta |
> | `ro.keymaster.xxx.verifiedbootstate` | `orange` | TEE 判定已解锁 |
>
> 详见 [`docs/07-PixelOS验收报告.md`](docs/07-PixelOS验收报告.md)。

---

## 设备规格（实测）

| 项目 | 值 |
|---|---|
| 机型 | 魅族 18X |
| 型号 / 代号 | `M2172` / `meizu18X` / `meizu_18X_CN` |
| 芯片 | 骁龙 870（SM8250-AC，kona） |
| 存储 | UFS 3.1 |
| 官方系统 | Flyme 10.5.0.0A（Android 13，SDK 33） |
| Treble | ✅ `ro.treble.enabled=true` |
| VNDK | 30（Android 11 世代） |
| 分区 | A/B 双槽 + **虚拟 A/B（COW 快照）** + 动态分区（super 10 GB） |
| `vendor_boot` | ❌ 不存在（单 ramdisk，厂商 boot.img 可直接带起 GSI） |
| 安全分区 | `abl` / `xbl` / `devcfg` / `tz` / `hyp` / `storsec` … |

完整原始数据见 [`docs/01-设备规格与实测数据.md`](docs/01-设备规格与实测数据.md)。

---

## 快速开始

### 前置条件

- Windows 10 / 11，**管理员权限**（装驱动需要）
- 数据线（**必须支持数据传输**，充电线无法进 fastboot）
- 完整备份（**解锁会清空所有数据**）

### 完整流程（7 步）

```powershell
# 0) 安装全部工具链（platform-tools / QPST / 9008 驱动 / fastboot 驱动）
.\scripts\00_install-toolchain.cmd

# 1) 设备体检：确认 Treble / 分区 / BL 状态
.\scripts\01_check-device.cmd

# 2) ⚠️ 备份数据（解锁会清空手机）
.\scripts\07_backup-userdata.cmd

# 3) 解锁 Bootloader（自动完成 9008 → dump frp → 打补丁 → 写回 → 解锁）
.\scripts\02_unlock-bl.cmd

# 4) 刷入 GSI（自动完成 fastbootd → 腾空间 → 写入 → 擦数据 → 关 AVB → 重启）
.\scripts\03_flash-gsi.cmd

# 5) 出问题看排错手册
.\docs\05-排错手册.md

# 6) （可选）装 Magisk 拿 root —— 纯 fastbootd，无需 TWRP、无需 bootloader 驱动
.\scripts\10_install-magisk.cmd

# 7) 想回退官方 Flyme
.\scripts\08_restore-stock-flyme.cmd
```

> 所有脚本均为 **ASCII 文件名 + UTF-8 BOM**，双击 `.cmd` 即可运行，路径不含中文亦可正常工作。

> 🔓 **想要 root？** 见 [`docs/10-安装Magisk.md`](docs/10-安装Magisk.md)：
> 从官方 OTA 抽原厂 `boot.img` → 手机端打 Magisk 补丁 → `adb reboot fastboot` 进 fastbootd 刷入。
> **无需 TWRP，也无需 bootloader fastboot 的驱动**（`PID_D00D` 在 Windows 上无可用 INF）。
>
> 🧩 **拿到 root 之后？** VoLTE overlay、状态栏网速统计、王者荣耀热更新这三项系统修补，
> 见 [`docs/11-系统修补记录.md`](docs/11-系统修补记录.md)（全部为可卸载 Magisk 模块）。

> 📱 **刷完进不去 adb？** 看 [`docs/06-开启USB调试与连接ADB.md`](docs/06-开启USB调试与连接ADB.md)。
> 关键点：**开发者选项默认隐藏**，必须先在「关于手机」里连点 **版本号 7 次** 才会出现。
> PixelOS 的路径是 `设置 → 关于手机 → 版本号×7 → 系统 → 开发者选项 → USB调试`。

### ⏱ 全程实测耗时

| 阶段 | 耗时 |
|---|---|
| 安装工具链 | ~10 分钟（含 QPST GUI 安装） |
| 9008 进 EDL + 加载 programmer | ~1 分钟 |
| dump frp + 打补丁 + 写回 + 校验 | ~2 分钟 |
| `fastboot flashing unlock` | ~30 秒（需屏幕确认） |
| 刷 GSI（3.3 GB 写入） | **95 秒** |
| 擦数据 + 关 AVB + 重启 | ~1 分钟 |
| **合计** | **约 20 分钟** |

---

## 全过程实录

完整的分阶段实录（每步实际命令 / 实际输出 / 实际耗时）见：
**[`docs/00-全过程总结.md`](docs/00-全过程总结.md)**

包含 16 个阶段：环境准备 → 设备体检 → 数据备份 → 进 9008 → 加载 programmer
→ dump frp → **破解 frp 结构** → 打补丁 → 写回 → 验证放行 → 执行解锁
→ 进 fastbootd → 腾空间 → 刷 GSI → 擦数据 → 关 AVB → 重启启动。

---

## 刷完之后的系统修补

刷入 GSI 之后还有几处「不是刷机脚本能解决」的系统级问题。本仓库把每一项都做成了
**可独立卸载的 Magisk 模块**，完整排查过程与命令见
**[`docs/11-系统修补记录.md`](docs/11-系统修补记录.md)**。

| 修补 | 模块 | 解决的问题 | 状态 |
|---|---|---|---|
| VoLTE / IMS overlay | `mz18x_ims` | PHH GSI 默认禁用 cafims RRO，且重启后丢失 | ✅ 已落地（插卡后验收通话） |
| 状态栏网速恒 0 | `mz18x_bpf` | 4.19 内核 + `kver_override` 伪装 → BTF 加载失败 → per-UID 统计缺失 | ✅ 已修复并验证 |
| 王者荣耀热更新失败 | `mz18x_cdn` | 路由器 DNS 指向极慢 CDN 节点，分包截断 → MD5 校验失败 | ✅ 已修复并进入游戏 |
| NFC | — | 机型无 NFC 硬件 / 内核未编 NFC 子系统 | ❌ 不可修复 |

> 三项修补都只涉及 `/data/adb/modules` 与运行时 `iptables`，**不改分区**；
> 回滚 = 删除对应模块目录 + 重启。

---

## 目录结构

```
Meizu-18X-GSI-Guide/
├── README.md                       英文版（主版本）
├── README.zh-CN.md                 简体中文版（本文件）
├── CHANGELOG.md                    变更记录
├── LICENSE                         MIT
├── docs/
│   ├── 00-全过程总结.md             ⭐ 16 阶段完整实录（命令/输出/耗时）
│   ├── 01-设备规格与实测数据.md      全部 getprop / 分区表 / GPT 原始数据
│   ├── 02-BL解锁原理与实现.md        frp 结构破解过程与代码级说明
│   ├── 03-刷入GSI教程.md            完整刷机步骤与命令
│   ├── 04-踩坑记录.md               本次实战中所有真实踩到的坑
│   ├── 05-排错手册.md               常见报错对照表
│   ├── 06-开启USB调试与连接ADB.md     ⭐ PixelOS 正确开调试路径 + 3 条备选路线
│   ├── 07-PixelOS验收报告.md          ⭐ 实机采集：系统/解锁/硬件/GMS 全量数据
│   ├── 08-实机getprop快照.md           ⭐ 747 条属性原始存档（可逐条核验）
│   ├── 09-安装谷歌相机.md              ⭐ GCam 在 GSI 上安装与调优
│   ├── 10-安装Magisk.md                ⭐ Magisk root（OTA 取 boot.img / fastbootd 刷入）
│   └── 11-系统修补记录.md               ⭐ 刷后修补：VoLTE / 网速统计 / 游戏 CDN / NFC 判定
├── scripts/
│   ├── 00_install-toolchain.cmd/.ps1     安装 platform-tools / QPST / 驱动
│   ├── 01_check-device.cmd/.ps1          设备体检
│   ├── 02_unlock-bl.cmd/.ps1             ⭐ 解锁 BL（frp 标志位法）
│   ├── 03_flash-gsi.cmd/.ps1             ⭐ 刷入 GSI
│   ├── 04_install-fastboot-driver.cmd/.ps1  fastboot USB 驱动安装/修复
│   ├── 05_download-gsi.ps1               多线程分段下载器
│   ├── 06_make-frp-patch.ps1             独立生成 frp 解锁补丁
│   ├── 07_backup-userdata.ps1            备份 /data
│   ├── 08_restore-stock-flyme.ps1        回退官方 Flyme（两种方式）
│   ├── 09_install-gcam.ps1               安装 Google Camera 移植版
│   ├── 10_install-magisk.cmd/.ps1        ⭐ 安装 Magisk（纯 fastbootd 路线）
│   └── lib/common.ps1                   公共函数库
├── tools/README.md                 第三方工具下载地址与校验值
├── firmware/README.md              原厂固件获取方式与校验值
└── assets/README.md                截图清单与命名规范
```

---

## 需要的外部资源（仓库不含二进制，版权归原作者）

| 资源 | 来源 | 说明 |
|---|---|---|
| `platform-tools` | https://dl.google.com/android/repository/platform-tools-latest-windows.zip | adb / fastboot |
| QPST 2.7.474 | https://qpsttool.com/wp-content/uploads/QPST_2.7.474.zip | 提供 `fh_loader.exe` / `QSaharaServer.exe` |
| Qualcomm HS-USB QDLoader 9008 驱动 | https://qdloader9008.com/qualcomm-qdloader-9008-driver-v1-00-25/ | 9008 EDL 驱动 |
| Google USB 驱动 | https://dl.google.com/android/repository/latest_usb_driver_windows.zip | fastboot 接口驱动 |
| **18X 原厂固件**（含 programmer） | https://www.needrom.com/download/meizu-18x-m2172-2/ | 提供 `prog_firehose_ddr.elf` |
| **GSI 镜像** | https://github.com/Doze-off/PixelOS_GSI_treble/releases | PixelOS 16.2 |
| **18X 官方 OTA** | https://www.flyme.com/firmwarelist-190.html | 提供 `payload.bin` → 抽原厂 `boot.img`（Magisk 用） |
| **payload-dumper-go** | https://github.com/ssut/payload-dumper-go/releases | 从 `payload.bin` 抽取单个分区 |
| **Magisk** | https://github.com/topjohnwu/Magisk/releases | 提供 `magiskboot` 与 `boot_patch.sh` |

详见 [`tools/README.md`](tools/README.md) 与 [`firmware/README.md`](firmware/README.md)。

---

## 核心原理速览

### 1. `frp` 分区结构

```
偏移 0x00000 - 0x0001F   SHA256 摘要（对整分区计算，摘要字段本身置 0）
偏移 0x00020 - ...        其余数据
偏移 0x7FFFF（末字节）    解锁标志位：0x00 = 锁定，0x01 = 已解锁
```

验证（对 18X 实测，字节级完全一致）：

```powershell
$b = [IO.File]::ReadAllBytes("frp.bin")
$copy = [byte[]]$b.Clone(); 0..31 | % { $copy[$_] = 0 }
$calc = [SHA256]::Create().ComputeHash($copy)
# $calc 与 $b[0..31] 完全相同
```

### 2. 修改步骤

```
① 末字节 0x7FFFF: 0x00 → 0x01
② 摘要字段 0x00..0x1F 清零
③ 对整个分区（摘要字段为零）计算 SHA256
④ 把新摘要写回 0x00..0x1F
⑤ 通过 9008 firehose 写回 frp 分区
⑥ fastboot flashing unlock  → 屏幕确认
```

### 3. 为什么需要摘要重算

`frp` 分区带完整性校验。若只改末字节而不重算摘要，
bootloader 会判定 frp 损坏并忽略解锁标志 —— 这正是社区教程失败的主因。

---

## 已知限制

| 限制 | 说明 |
|---|---|
| **Windows only** | 脚本依赖 PowerShell + Windows 驱动模型；Linux/macOS 未适配（但原理通用） |
| **需管理员** | 安装驱动、写入受保护分区需要提权 |
| **解锁会清空数据** | 不可避免 |
| **GSI 相机/指纹可能降级** | GSI 与厂商 HAL 的兼容性限制，非刷机脚本问题 |
| **NFC 不可用** | 魅族 18X 无 NFC 硬件，内核也未编 NFC 子系统；详见 [`docs/11`](docs/11-系统修补记录.md) §4 |
| **银行类 App 设备认证** | 部分银行 App 会因非官方系统拒绝运行 |
| **失去保修** | 魅族官方不提供 BL 解锁，第三方解锁不在保修范围 |
| **不保证刷 GSI 一定成功** | 本方案在 PixelOS 16.2 上实测通过；其他 GSI 变体可能因 VNDK 不匹配失败 |

---

## 致谢与参考

- [sukanka/MEIZU16S_unlock_tutorial](https://github.com/sukanka/MEIZU16S_unlock_tutorial) — FRP 解锁法原始思路
- [elelement/Meizu-M2-ROOT-tips](https://github.com/elelement/Meizu-M2-ROOT-tips) — `unlock_bootloader.sh` 揭示了 frp 摘要机制
- [alephsecurity — Exploiting Qualcomm EDL Programmers (2)](https://alephsecurity.com/2018/01/22/qualcomm-edl-2/) — devinfo 结构与 `0x10`/`0x18` 解锁位
- [AOSP — Generic System Image](https://source.android.com/docs/core/tests/vts/gsi) — GSI 刷入官方流程
- [AdaUnlocked/2026-All-Brands-Bootloader-Unlock-Status](https://github.com/AdaUnlocked/2026-All-Brands-Bootloader-Unlock-Status) — 各品牌 BL 现状汇总
- [Doze-off/PixelOS_GSI_treble](https://github.com/Doze-off/PixelOS_GSI_treble) — PixelOS GSI 构建
- [ponces/treble_build_pe](https://github.com/ponces/treble_build_pe) — PixelExperience GSI

---

## 免责声明

本仓库仅提供**技术研究与自用教程**，所有操作风险由使用者自行承担。
刷机有变砖风险，请务必完整备份。魅族原厂固件与 GSI 镜像版权归各自作者，
本仓库不分发任何第三方二进制文件，仅提供下载指引。

---

[English](README.md) · **简体中文**
