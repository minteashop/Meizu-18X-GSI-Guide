# 03 · 刷入 GSI 通用系统镜像教程

> 前置条件：**BL 已解锁**（见 [`02-BL解锁原理与实现.md`](02-BL解锁原理与实现.md)）

## 0. 为什么不需要 TWRP

社区普遍认为刷第三方系统必须先刷 TWRP。但 **18X 没有任何 TWRP 适配**，
而且本机是**虚拟 A/B + 动态分区**架构，TWRP 反而容易出各种问题。

实际上 **AOSP 官方 GSI 流程本身就是纯 fastboot**：

> AOSP — *Generic System Image*：
> "Erase the current system partition, then flash the GSI to the system partition.
>  Wipe the user data... Disable the Verified Boot verification while flashing the provided vbmeta."

本方案完全遵循该流程，且**额外处理了 18X 特有的空间不足问题**。

---

## 1. 前置检查

| 项目 | 要求 | 检查方法 |
|---|---|---|
| BL 已解锁 | ✅ 必须 | `fastboot getvar unlocked` → `yes` |
| 镜像格式 | **ext4 raw**（非 sparse） | 校验 `0x438` 处为 `53 EF` |
| 镜像命名 | 含 `_arm64-ab_` | A/B 分区变体 |
| 镜像体积 | ≤ 3.4 GB | 本机 system 扩容上限 |
| USB 调试 | 已开启 | 解锁后 wipe 会重置设置 |
| 电量 | > 50% | |

```powershell
# 校验镜像格式
$b = [IO.File]::ReadAllBytes("system.img")
$b[0x438..0x439] -join ' '    # 应为 "83 239" (0x53 0xEF) = ext4
```

---

## 2. 镜像选择

### 2.1 版本匹配原则

本机 `ro.vndk.version = 30`（Android 11 世代 vendor），
**GSI 的 Android 版本不得明显高于 vendor**，否则开机即崩。

| GSI | Android | 风险 | 备注 |
|---|---|---|---|
| **PixelExperience 13** | 13 | ⭐ 低 | 与 vendor 同代，最稳 |
| PixelOS 13 | 13 | ⭐ 低 | |
| PixelOS 14 / 15 | 14/15 | ⚠️ 中 | 建议用 `vndklite` 变体 |
| PixelOS 16 / LineageOS 24 | 16 | ⚠️ 中高 | 本机实测可启动，但非保证 |

### 2.2 推荐镜像

| 镜像 | 文件名 | 大小 | 来源 |
|---|---|---|---|
| PixelExperience 13 | `PixelExperience_arm64-ab-13.0-20230914-UNOFFICIAL.img.xz` | 1.27 GB | [ponces/treble_build_pe](https://github.com/ponces/treble_build_pe) |
| PixelExperience 13 (vndklite) | `..._arm64-ab-vndklite-...img.xz` | 1.23 GB | 同上 |
| PixelOS 16.2 | `PixelOS-16.2-GSI_treble_arm64-ab-20260628.img.xz` | 1.38 GB | [Doze-off/PixelOS_GSI_treble](https://github.com/Doze-off/PixelOS_GSI_treble) |

> `arm64-ab` = arm64 架构 + A/B 分区变体。`vndklite` = 面向老 vendor 的兼容变体。
> PixelExperience / PixelOS 的 GSI **自带 GMS**，无需另刷 GApps。

---

## 3. 下载

GitHub Release 直链通常被限速到 ~120 KB/s。用仓库自带的多线程分段下载器：

```powershell
.\scripts\05_download-gsi.ps1
# 或指定：
.\scripts\05_download-gsi.ps1 -Url "<直链>" -Name "system.img.xz" -Connections 10
```

解压：
```powershell
7z x system.img.xz -o<目录>
```

---

## 4. 刷入步骤

### 完整自动流程
```powershell
.\scripts\03_flash-gsi.cmd
```

### 手动命令等价流程

```powershell
# ① 进入 fastbootd（动态分区操作必须在 fastbootd 中进行）
adb reboot fastboot
#    注意：fastbootd 基于 ADB 协议实现，先 adb kill-server 避免抢占
adb kill-server

# ② 释放逻辑分区空间（关键！本机 /system 仅 3.17 GB，GSI 需 3.33 GB）
fastboot delete-logical-partition product_a       # 释放 587 MB
fastboot delete-logical-partition system_ext_a    # 释放 545 MB

# ③ 写入 GSI（fastboot 会自动扩容 system_a）
fastboot flash system system.img
#    实测：Sending sparse 'system_a' 1/14..14/14，耗时 95 秒

# ④ 擦除数据（同时清理 COW 快照）
fastboot -w

# ⑤ 关闭 AVB 校验
fastboot reboot-bootloader
fastboot --disable-verity --disable-verification flash vbmeta_a vbmeta_empty.img
fastboot --disable-verity --disable-verification flash vbmeta_b vbmeta_empty.img

# ⑥ 重启
fastboot reboot
```

### 实测数据

```
Step 3  Sending sparse 'system_a' 1/14 ... 14/14   OKAY
        Writing 'system_a'                          OKAY
        Finished. Total time: 95.006s

刷前 system_a : 0xCB038000 = 3.17 GB
刷后 system_a : 0xD538B000 = 3.33 GB   ← fastboot 用腾出的空间自动扩容
```

---

## 5. 首次开机

### ⚠️ 两条硬性要求

1. **不要插 SIM 卡**
2. **不要连接 WiFi**

否则系统会尝试联网校验，直接卡在谷歌验证界面，后面很难解开。

### 跳过谷歌验证（卡住时用）

```powershell
adb shell settings put global device_provisioned 1
adb shell settings put global secure_user_setup_complete 1
adb shell settings put system user_setup_complete 1
adb reboot
```

> ⚠️ **若 adb 连不上**：新系统里 USB 调试是默认关闭的，
> 而且**开发者选项默认隐藏**。正确路径见
> [`06-开启USB调试与连接ADB.md`](06-开启USB调试与连接ADB.md)。
>
> ```
> 设置 → 关于手机 → 版本号 连点 7 次 → 返回 → 系统 → 开发者选项 → USB调试
> ```
>
> 找不到就用设置顶部搜索栏搜「开发者」。也可以用**无线调试**绕过 USB。

---

## 6. 刷完自检

```powershell
adb shell getprop ro.build.display.id         # 期望 PixelOS / LineageOS 之类
adb shell getprop ro.build.version.release   # 期望 13 / 16
adb shell getprop ro.product.device
adb shell pm list packages | grep -E 'com.android.vending|com.google.android.gms'
```

| 检查项 | 期望 |
|---|---|
| 开机动画 | 正常进入桌面 |
| Play 商店 | 可登录、可下载 |
| 通话 / 短信 | 正常 |
| 相机 | GSI 下可能降级（HAL 兼容限制） |
| 指纹 | 大概率可用，小概率不可 |
| 充电 / 息屏 | 正常 |
| 银行类 App | **可能因设备认证失败而拒绝运行** |

---

## 7. 回退到官方 Flyme

GSI 是"旁挂"在 `system` 分区上的，回退很方便：

### 方式 A：fastboot 线刷（需 BL 已解锁）
```powershell
fastboot flash system <原厂 system.img>
fastboot -w
```
或用原厂固件中的 `super_*.img` 整包恢复（见 `firmware/README.md`）。

### 方式 B：9008 线刷（原厂整包，BL 锁死也能救）
用原厂 rawprogram + super + 全部分区镜像通过 QFIL 线刷。

### 方式 C：卡在开机动画时的紧急恢复
```powershell
fastboot reboot fastboot
fastboot erase system
fastboot reboot
```

---

## 8. 刷其他 GSI 变体

解锁完成后，换系统只是换镜像，极快：

```powershell
.\scripts\03_flash-gsi.cmd -Image "C:\path\to\other-system.img"
```

> 每次换系统都要重新 `delete-logical-partition` + `flash system` + `-w`，
> 因为 `product_a` / `system_ext_a` 已被删除，需要时 fastboot 会自动重建逻辑分区。

---

## 9. Magisk ROOT（可选）

GSI 刷完后若需 ROOT。本机**无 TWRP 适配**、也**不存在 `vendor_boot` 分区**
（单 ramdisk 架构，厂商 `boot.img` 直接带起 GSI），
所以只有一条路：**修补原厂 `boot.img` → `fastboot flash boot`**。

> ✅ 本节流程已于 2026-12-08 在实机上完整跑通并验证（`magiskd` 常驻、`su` 生效）。
> 完整分步实录见 [`docs/10-安装Magisk.md`](docs/10-安装Magisk.md)，
> 一键脚本见 `scripts/10_install-magisk.cmd`。

### 9.1 先弄清三件事（否则一定踩坑）

| # | 坑 | 说明 |
|---|---|---|
| 1 | **`boot.img` 来源不是 needrom 线刷包** | 本机现役 boot 编译于 **2024-03-26**，对应 **Flyme 10.5.0.0A**（2024-03-29 发布）。needrom 上的 9.2.3.1A 线刷包是**另一个版本**，取错会版本不匹配 |
| 2 | **`magiskboot repack` 不覆盖原文件** | 输出到 **`new-boot.img`**。脚本里是 `magiskboot repack "$BOOTIMAGE"`，但产物落在 `new-boot.img` —— **拉错文件等于没打补丁** |
| 3 | **bootloader fastboot 没有驱动** | 魅族 bootloader 暴露 `PID_D00D`，Google 现行 `android_winusb.inf` **不含 `D00D`**（只有 `4EE0`）。**改用 fastbootd**，零驱动且同样能刷 `boot` 物理分区 |

### 9.2 取原厂 boot.img（OTA → payload-dumper-go）

GSI 镜像**不含 boot 分区**（只是 system/product/system_ext 的合并 ext4），
必须自己从原厂固件取。

```powershell
# ① 官方 OTA 直链（必须带 Referer，否则 403）
$ua  = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) Chrome/126.0 Safari/537.36"
$ref = "https://www.flyme.com/firmwarelist-190.html"
$url = (curl.exe -sIL -A $ua "https://www.flyme.com/zh/download?key=5TG6gkig" |
        Select-String "^location:" | Select-Object -Last 1) -replace "location:\s*",""
curl.exe -L -C - --retry 8 -A $ua -e $ref -o update.zip $url

# ② 解 payload.bin
7z x -y -o.\payload update.zip payload.bin payload_properties.txt

# ③ 只抽 boot（96 MB），不要全量解
payload-dumper-go.exe -o . -p boot .\payload\payload.bin
```

> `payload-dumper-go` 加 `-l` 可先看分区表，确认存在 `boot (101 MB)`。
> 下载：<https://github.com/ssut/payload-dumper-go/releases>

### 9.3 在手机上打 Magisk 补丁（不要在 Windows 上做）

Magisk APK 自带 **arm64 `magiskboot`** 与 **`assets/boot_patch.sh`**，
直接在手机上跑即可 —— 不需要 root，也不需要 Windows 版 magiskboot
（APK 里的 `lib/*.so` 是 Android ELF，Windows 执行会报「不是有效的应用程序」）。

```powershell
# ① 从 Magisk APK 里取出工具
#    lib/arm64-v8a/libmagiskboot.so  -> magiskboot
#    lib/arm64-v8a/libmagiskinit.so  -> magiskinit
#    lib/arm64-v8a/libmagisk.so      -> magisk
#    lib/arm64-v8a/libinit-ld.so     -> init-ld
#    assets/boot_patch.sh + assets/util_functions.sh

# ② 推上手机并执行
adb shell mkdir -p /data/local/tmp/magiskpatch
adb push .\patch\. /data/local/tmp/magiskpatch/
adb push .\boot.img /data/local/tmp/magiskpatch/boot.img
adb shell "cd /data/local/tmp/magiskpatch && chmod 755 * && ./boot_patch.sh boot.img"

# ③ 产物是 new-boot.img（不是 boot.img！）
adb pull /data/local/tmp/magiskpatch/new-boot.img .\magisk_patched.img
```

**必须做的校验**（USB 抖动会让 `adb pull` 静默截断）：

```powershell
(Get-Item .\magisk_patched.img).Length    # 必须 == 100663296
(Get-FileHash .\magisk_patched.img -Algorithm SHA1).Hash
adb shell "cd /data/local/tmp/magiskpatch && sha1sum new-boot.img"   # 两者必须一致
```

> 实测：原厂 `boot.img` SHA1 = `032245f3…`，补丁后 `new-boot.img` SHA1 = `340b210c…`。
> **两者必须不同** —— 相同就说明你拉错了文件。

### 9.4 用 fastbootd 刷入（关键：别用 bootloader fastboot）

```powershell
adb reboot fastboot          # 进 fastbootd，接口 PID_4EE0，驱动已在
adb kill-server              # fastbootd 与 adb server 抢同一接口，必须先放掉
fastboot devices             # 期望看到 <serial>  fastboot
fastboot getvar product      # 期望 product: meizu18X
fastboot flash boot .\magisk_patched.img
#  实测：Sending 'boot_a' (98304 KB)  OKAY [  2.174s]
#        Writing 'boot_a'             OKAY [  0.353s]
fastboot reboot
```

> **为什么不用 bootloader fastboot？**
> 魅族 bootloader 暴露 `USB\VID_18D1&PID_D00D`，而 Google 现行 `android_winusb.inf`
> 只覆盖 `4EE0` / `4EE7` / `0D02`，**不含 `D00D`** → 设备管理器显示「无驱动」，
> `fastboot devices` 永远为空。手动指派 WinUSB 能解决，但**没必要**：
> `adb reboot fastboot` 直达 fastbootd，驱动零配置，而且 fastbootd 一样能刷
> `boot` 这个物理分区。

### 9.5 验证与授权

```powershell
adb shell "magisk -v"                      # 期望 31.1:MAGISK:R
adb shell "ps -A -o NAME | grep magisk"     # 期望有 magiskd
adb shell "mount | grep magisk"             # 期望 magisk on /debug_ramdisk
```

**`su` 报 `Permission denied`？这不是失败，是还没授权。**

本机 initramds 挂在 `/debug_ramdisk`（不是根目录），所以 `su` 在
`/debug_ramdisk/su`（符号链接 → `./magisk`），**不在 shell 的 PATH 里**，
`/system/bin/su` 也不存在。

处理办法：

1. **先在手机上打开一次 Magisk 管理器 App**（策略库为空时默认拒绝 shell）
2. 若弹出授权请求 → 允许
3. 之后 `adb shell su -c id` 即返回 `uid=0`

```powershell
# 也可显式调用，不依赖 PATH
adb shell "/debug_ramdisk/su -c id"
```

> ⚠️ `boot_patch.sh` 流程**不会安装管理器 App**（App 不是补丁的一部分），
> 需要单独 `adb install Magisk-v31.1.apk`。

### 9.6 拿到 root 之后的几处收益

| 用途 | 说明 |
|---|---|
| 修 `ro.build.fingerprint` | 刷完 GSI 后指纹仍是原厂 Android 13 的（`meizu/meizu_18X_CN/meizu18X:13/TKQ1.221114.001`），与实际 SDK 36 不符 → **Play Integrity 设备认证失败**，银行/支付类 App 会拒绝运行。用 `resetprop` 或 LSPosed 修正 |
| ~~补 NFC~~ | **不可修复（机型限制）**：魅族 18X 官方规格无 NFC，内核 `CONFIG_NFC` 未开启、`qcom,nq-nci` 无驱动绑定、也无芯片固件 —— 不是「缺模块」能解决的。四条证据见 [`docs/11-系统修补记录.md`](11-系统修补记录.md) §4 |
| 装 LSPosed | 框架类模块 |
| 真正的模块盘点 | 有 root 后才能读 `/data/adb/modules` —— 在此之前无法确认机器上是否残留过 Magisk 模块 |
