# 10 · 安装 Magisk（root）

> 采集时间：2026-12-08　设备：魅族 18X（M2172）　系统：PixelOS 16.2 GSI（Android 16 / SDK 36）
> 本文是 [`docs/03-刷入GSI教程.md`](03-刷入GSI教程.md) 第 9 节的完整展开版。

---

## 0. 为什么这件事在本机格外曲折

刷完 GSI 之后再取 root，看起来只是"刷个 boot.img"，但 18X 上有三个结构性障碍：

| 障碍 | 表现 | 解法 |
|---|---|---|
| **GSI 镜像不含 boot 分区** | GSI 只是 system/product/system_ext 的合并 ext4，没有 boot.img 可借 | 从**官方 OTA** 抽原厂 boot.img（§2） |
| **无 TWRP 适配** | 社区没有 18X 的 TWRP，且本机是虚拟 A/B + 动态分区，TWRP 反而更麻烦 | 纯 fastbootd 路线（§4） |
| **bootloader fastboot 无驱动** | 魅族 bootloader 暴露 `USB\VID_18D1&PID_D00D`，Google 现行 `android_winusb.inf` 只覆盖 `4EE0`，设备管理器显示"无驱动"，`fastboot devices` 永远为空 | **改走 fastbootd**（`PID_4EE0`），驱动零配置，且一样能刷 `boot` 物理分区 |

另有三个"看起来像 bug 其实不是"的坑，见 §3.3 / §3.4 / §5.2。

---

## 1. 前置条件

- 已按 [`docs/03`](03-刷入GSI教程.md) 刷好 GSI 且能进桌面
- **USB 数据线**（能传数据）、**Windows 10/11**、**管理员 PowerShell**
- 手机已开启 **USB 调试**（见 [`docs/06`](06-开启USB调试与连接ADB.md)）
- 磁盘剩余 **≥ 6 GB**（OTA 4.0 GB + 解包 4.0 GB + 镜像）
- 已安装 Magisk 管理器 App（**Magisk App 本身不是补丁的一部分**，需单独装）

---

## 2. 取原厂 boot.img（OTA → payload-dumper-go）

### 2.1 为什么必须是 Flyme 10.5.0.0A

本机现役 boot 分区的编译信息：

```
ro.bootimage.build.date         = Tue Mar 26 22:24:54 CST 2024
ro.bootimage.build.fingerprint = meizu/meizu_18X_CN/meizu18X:13/TKQ1.221114.001/1686879531:user/release-keys
```

对应 **Flyme 10.5.0.0A（2024-03-29 发布）**。

> ⚠️ [`firmware/README.md`](../firmware/README.md) 里 needrom 的 **9.2.3.1A 线刷包**是另一个版本，
> 它的 boot.img 与本机现役的**不是同一个构建**，不要混用。

### 2.2 下载官方 OTA

```powershell
$ua  = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) Chrome/126.0 Safari/537.36"
$ref = "https://www.flyme.com/firmwarelist-190.html"
$url = (curl.exe -sIL -A $ua "https://www.flyme.com/zh/download?key=5TG6gkig" |
        Select-String "^location:" | Select-Object -Last 1) -replace "location:\s*",""
curl.exe -L -C - --retry 8 -A $ua -e $ref -o update.zip $url
```

> 🔑 **两个必须项**：`Referer` 头（否则 403）与 `auth_key`（由跳转链接实时签发，直接复用会过期）。

文件：`update.zip`（4,172,139,039 字节，MD5 `9804902dd2196b9e0d5b5a27720e8593`）。

### 2.3 解出 payload.bin 并只抽 boot

```powershell
7z x -y -o.\payload update.zip payload.bin payload_properties.txt

# 先看分区表，确认有 boot
payload-dumper-go.exe -l .\payload\payload.bin
#   boot (101 MB), dtbo (8.4 MB), odm (1.2 MB), product (628 MB),
#   recovery (105 MB), system (3.4 GB), system_ext (583 MB),
#   vbmeta (8.2 kB), vendor (950 MB), modem (200 MB) ...

# 只抽 boot，不要全量解（省 10 GB）
payload-dumper-go.exe -o . -p boot .\payload\payload.bin
```

产物 `boot.img`：**96.00 MB**，头部 magic = `ANDROID!`。

> [`payload-dumper-go`](https://github.com/ssut/payload-dumper-go/releases) 支持
> `-l`（列分区）、`-p <名字>`（只抽指定分区）、`-o <输出目录>`。

---

## 3. 在手机上打 Magisk 补丁

### 3.1 为什么在手机上做

Magisk APK 内含 **arm64 `magiskboot`** 与 **`assets/boot_patch.sh`**，直接推到手机执行即可：

- 不需要 root（只读写 `/data/local/tmp`）
- 不需要 Windows 版 magiskboot —— **APK 里的 `lib/*.so` 是 Android ELF**，在 Windows 上执行会报
  *"不是有效的应用程序"*
- 顺带规避中文路径问题（脚本全在手机上跑，路径天然 ASCII）

从 Magisk APK（v31.1）里取这 6 个文件：

| 目标名 | 来源 |
|---|---|
| `magiskboot` | `lib/arm64-v8a/libmagiskboot.so` |
| `magiskinit` | `lib/arm64-v8a/libmagiskinit.so` |
| `magisk` | `lib/arm64-v8a/libmagisk.so` |
| `init-ld` | `lib/arm64-v8a/libinit-ld.so` |
| `boot_patch.sh` | `assets/boot_patch.sh` |
| `util_functions.sh` | `assets/util_functions.sh` |

### 3.2 执行

```powershell
adb shell mkdir -p /data/local/tmp/magiskpatch
adb push .\patch\. /data/local/tmp/magiskpatch/
adb push .\boot.img /data/local/tmp/magiskpatch/boot.img
adb shell "cd /data/local/tmp/magiskpatch && chmod 755 * && ./boot_patch.sh boot.img"
```

正常输出：

```
- Unpacking boot image
- Checking ramdisk status
- Stock boot image detected          <- 说明是原厂镜像
- Patching ramdisk
- Repacking boot image
```

### 3.3 🔴 坑一：产物是 `new-boot.img`，不是 `boot.img`

`boot_patch.sh` 里是：

```sh
./magiskboot repack "$BOOTIMAGE"
```

而 **`magiskboot repack` 不覆盖原文件**，它把结果写到 **`new-boot.img`**。所以：

| 文件 | 是什么 | SHA1（实测） |
|---|---|---|
| `boot.img` | **原厂**，未被改动 | `032245f3368dca6d105a4884ebcd6e310dc21b55` |
| `new-boot.img` | **打好的补丁** | `340b210cc9b86a188f353061e002654a487f2511` |
| `stock_boot.img` | `boot_patch.sh` 留的原厂备份 | `032245f3…`（同 `boot.img`） |

**拉错文件 = 刷了个原厂 boot = 白干一场。**

### 3.4 🔴 坑二：`adb pull` 会静默截断

USB 3.0 链路抖动时，`adb pull` 可能只传一部分就"成功"返回。实测被截断到 **26.1 MB / 100,663,296 字节**。

**必须做双向校验**：

```powershell
# 电脑端
(Get-Item .\magisk_patched.img).Length        # 必须 == 100663296
(Get-FileHash .\magisk_patched.img -Algorithm SHA1).Hash.ToLower()

# 手机端（拉完再比一次）
adb shell "cd /data/local/tmp/magiskpatch && sha1sum new-boot.img"
```

另外可交叉验证补丁确实生效：

```powershell
adb shell "cd /data/local/tmp/verify && ./magiskboot unpack new-boot.img && ./magiskboot cpio ramdisk.cpio test; echo RC=\$?"
# RC=1  => 已打 Magisk 补丁
# RC=0  => 还是原厂
```

> 解包产物里应当同时看到 `kernel`（39,741,456 字节）与 `dtb`（1,591,595 字节）。
> 内核**不会丢** —— `boot_patch.sh` 里那行 `$PATCHEDKERNEL || rm -f kernel`
> 只对 GKI 设备生效（内核在 `vendor_boot` 里），本机内核就在 boot.img 内，不受影响。

---

## 4. 进 fastbootd 并刷入

```powershell
adb reboot fastboot          # 进 fastbootd，接口 PID_4EE0
adb kill-server              # fastbootd 与 adb server 抢同一接口，必须先放掉
fastboot devices             # 期望：<serial>  fastboot
fastboot getvar product      # 期望：product: meizu18X
fastboot flash boot .\magisk_patched.img
fastboot reboot
```

实测输出：

```
Sending 'boot_a' (98304 KB)   OKAY [  2.174s]
Writing 'boot_a'              OKAY [  0.353s]
Finished. Total time: 3.643s
```

> ⏱ **`adb reboot fastboot` 之后至少等 15 秒**再 `adb kill-server`。
> 立刻 kill 会让 adb daemon 卡在 *"could not read ok from ADB Server"*，
> 后续 fastbootd 枚举不出来。

### 4.1 各模式 USB 接口一览（本机实测）

| 模式 | USB ID | Windows 侧 | 备注 |
|---|---|---|---|
| Android · 纯 MTP | `2A45&PID_2008` | WUDFWpdMtp | Flyme 默认，**看不到 adb** |
| Android · 纯 ADB | `2A45&PID_0C01` | WINUSB | `sys.usb.config=adb` 时最稳 |
| Android · MTP+ADB | `2A45&PID_0C02` | MI_00=MTP / MI_01=ADB | 复合设备，正常 |
| **fastbootd** | `18D1&PID_4EE0` | WINUSB ✅ | **本方案用这个** |
| bootloader fastboot | `18D1&PID_D00D` | 无驱动 ❌ | 需手动指派 WinUSB |

---

## 5. 验证 root

```powershell
adb shell "magisk -v"                      # 期望 31.1:MAGISK:R
adb shell "ps -A -o NAME | grep magisk"     # 期望 magiskd
adb shell "mount | grep magisk"             # 期望 magisk on /debug_ramdisk
```

实测：

```
31.1:MAGISK:R
magiskd
magisk on /debug_ramdisk type tmpfs (rw,seclabel,relatime,size=3880992k,...)
magisk on /debug_ramdisk/.magisk/worker type tmpfs
devpts on /debug_ramdisk/.magisk/pts type devpts
```

### 5.1 `su` 在哪

本机 initramfs 挂在 **`/debug_ramdisk`**（不是根目录），所以：

- `su` → `/debug_ramdisk/su`（符号链接 → `./magisk`）
- `/system/bin/su`、`/system/xbin/su`、`/sbin/su` **都不存在**
- `/debug_ramdisk` **不在 shell 的 PATH 里**

### 5.2 🔴 坑三：`su` 报 `Permission denied` —— 那不是失败

`Permission denied` 有两种来源，别混淆：

| 来源 | 判据 | 处理 |
|---|---|---|
| **SELinux 拒绝执行** | `logcat` 有对应 avc 拒绝 | 才是真的坏了 |
| **Magisk 授权策略拒绝** | `magisk -v` 正常、`magiskd` 在跑，但 `su` 被拒 | **打开 Magisk App 授权即可** |

本机实测是**后者**：策略库为空时 Magisk 默认拒绝 shell。处理：

1. **在手机上打开一次 Magisk 管理器 App**（这一步不能省）
2. 若弹出授权请求 → 允许
3. 之后即生效：

```powershell
adb shell su -c id                              # uid=0(root) gid=0(root)
adb shell "/debug_ramdisk/su -c id"             # 显式调用，不依赖 PATH
adb shell "magisk --sqlite 'select * from policies'"   # 查授权表
```

> ⚠️ `boot_patch.sh` 流程**不会**安装管理器 App（App 不是补丁的一部分），
> 需要单独 `adb install Magisk-v31.1.apk`。

---

## 6. 常见问题

| 现象 | 原因 | 处理 |
|---|---|---|
| `fastboot devices` 为空 | 停在 bootloader fastboot（`PID_D00D`，无驱动） | 改用 `adb reboot fastboot` 进 fastbootd（§4） |
| `adb reboot fastboot` 后 fastboot 起不来 | 立刻 `adb kill-server` 导致 daemon 卡死 | 先等 15 秒再 kill；或重启手机重来 |
| 拉回来的镜像和原厂 SHA1 一样 | 拉的是 `boot.img` 而不是 `new-boot.img` | §3.3 |
| 拉回来的文件大小对不上 | `adb pull` 被截断 | 加大小 + SHA1 校验并重试（§3.4） |
| `su: Permission denied` | Magisk 策略未授权 | 打开 Magisk App 授权（§5.2） |
| `magisk -v` 报 "Root is required" | 调用者本身不是 root | 正常，用 `su -c` 或先授权 |
| 刷完不开机 | 补丁镜像不完整 | fastboot 再刷一次原厂 boot.img 回退 |

---

## 7. 拿到 root 之后的几处收益

| 用途 | 说明 |
|---|---|
| **修 `ro.build.fingerprint`** | 刷完 GSI 后指纹仍是原厂 Android 13 的（`meizu/meizu_18X_CN/meizu18X:13/TKQ1.221114.001`），与实际 SDK 36 不符 → **Play Integrity 设备认证失败**，银行/支付类 App 会拒绝运行。用 `resetprop` 或 LSPosed 修正 |
| ~~补 NFC~~ | **不可修复（机型限制）**：魅族 18X 官方规格无 NFC，内核 `CONFIG_NFC` 未开启、`qcom,nq-nci` 无驱动绑定、也无芯片固件。四条证据见 [`docs/11-系统修补记录.md`](11-系统修补记录.md) §4 |
| **装 LSPosed** | 框架类模块 |
| **真正的模块盘点** | 有 root 后才能读 `/data/adb/modules` —— 在此之前无法确认机器上是否残留过 Magisk 模块 |

---

## 8. 一键脚本

```powershell
.\scripts\10_install-magisk.cmd
```

脚本会依次完成：校验 boot.img → 推送工具并打补丁 → 拉回并校验 → 进 fastbootd 刷入 → 重启验证。
详见 [`scripts/10_install-magisk.ps1`](../scripts/10_install-magisk.ps1)。
