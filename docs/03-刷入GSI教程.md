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
> [`07-开启USB调试与连接ADB.md`](07-开启USB调试与连接ADB.md)。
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

GSI 刷完后若需 ROOT：

```powershell
# 1) 从原厂固件取出 boot.img
#    firmware/.../boot.img  (96 MB)
# 2) 手机安装 Magisk App -> "修补并修补" -> 选择 boot.img -> 得出 magisk_patched.img
# 3) 刷入
fastboot flash boot magisk_patched.img
fastboot reboot
```

> Android 13 机型若提示需修补 ramdisk，请使用 Magisk App 的
> 「修补 Boot Image」功能（会自动处理 ramdisk）。

> ⚠️ `vendor_boot` 分区不存在于本机，故只需修补 `boot.img`。
