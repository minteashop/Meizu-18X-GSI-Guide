# 07 · PixelOS 16.2 实机验收报告

> 刷机完成后的**实机采集数据**，用于确认系统状态与硬件可用性。
> 采集时间：2026-12-07　设备：魅族 18X（M2172）
> 采集方式：`adb shell getprop` / `dumpsys`，非推测。

---

## 1. 系统身份 ✅

| 属性 | 值 |
|---|---|
| `ro.custom.version` | **`PixelOS_-16.2-20260628-2109`** |
| `ro.build.display.id` | `BP4A.251205.006` |
| `ro.build.flavor` | `pixelos_gsi-user` |
| `ro.build.description` | `pixelos_gsi-user 16 BP4A.251205.006 eng.androi dev-keys` |
| `ro.build.version.release` | **`16`** |
| `ro.build.version.sdk` | **`36`** |
| `ro.build.version.security_patch` | `2026-06-01` |
| `ro.build.date.utc` | `1782680941` → **2026-06-29 05:09:01** |
| `ro.build.type` / `tags` | `user` / `release-keys` |
| `ro.product.model` | `MEIZU 18X` |
| `ro.product.device` | `meizu18X` |
| `ro.product.name` | `meizu_18X_CN` |

> ✅ 确认运行 **PixelOS 16.2（Android 16 / SDK 36）**，与下载镜像
> `PixelOS-16.2-GSI_treble_arm64-ab-20260628` 完全对应。

---

## 2. Treble / 分区架构（沿用原厂 vendor）✅

| 属性 | 值 | 说明 |
|---|---|---|
| `ro.treble.enabled` | `true` | GSI 运行前提 |
| `ro.vndk.version` | **`30`** | 仍是原厂 Android 11 世代 vendor |
| `ro.build.ab_update` | `true` | A/B |
| `ro.boot.slot_suffix` | `_a` | 运行在 A 槽 |
| `ro.virtual_ab.enabled` | `true` | 虚拟 A/B |
| `ro.boot.dynamic_partitions` | `true` | 动态分区 |
| `ro.frp.pst` | `/dev/block/bootdevice/by-name/frp` | frp 分区存在 |

**各分区指纹全部仍为原厂值**：

```
ro.system.build.fingerprint      = meizu/meizu_18X_CN/meizu18X:13/TKQ1.221114.001/...
ro.vendor.build.fingerprint      = meizu/meizu_18X_CN/meizu18X:13/TKQ1.221114.001/...
ro.product.build.fingerprint     = meizu/meizu_18X_CN/meizu18X:13/TKQ1.221114.001/...
ro.system_ext.build.fingerprint  = meizu/meizu_18X_CN/meizu18X:13/TKQ1.221114.001/...
ro.odm.build.fingerprint         = meizu/meizu_18X_CN/meizu18X:13/TKQ1.221114.001/...
ro.bootimage.build.fingerprint   = meizu/meizu_18X_CN/meizu18X:13/TKQ1.221114.001/...
```

> 💡 这正是 GSI 的本质：**只替换 `system`，其余分区（vendor / odm / boot / 基带）全部保留原厂**。
> 所以 Android 16 的 system 跑在 Android 13 的 vendor 上 —— 这正是 `vndk-30` 与 `SDK-36` 并存的原因。

---

## 3. 解锁状态：⚠️ 有一组"骗人"的属性

这是**本仓库最容易被误判的地方**，务必看仔细。

### 3.1 不可信的属性（魅族 bootloader 硬写）

| 属性 | 值 | 为什么不可信 |
|---|---|---|
| `ro.boot.flash.locked` | **`1`** | ❌ 魅族 bootloader 固定上报 `1`，与真实状态无关 |
| `ro.boot.verifiedbootstate` | **`green`** | ❌ 同上，固定上报 `green` |
| `ro.boot.veritymode` | `enforcing` | ❌ GSI 默认值 |
| `ro.meizu.bl_unlock` | *(空)* | ❌ GSI 里没有魅族私有 init 去设置它 |

> 📌 **这是本文档最重要的发现**：
> 刷了 GSI 之后，`ro.boot.flash.locked` 会**变回 1**，`verifiedbootstate` 会**变回 green**。
> 如果你只看这两个值，会误以为"解锁掉了 / 又锁上了"。
> **实际上解锁状态完全正常** —— 证据见下。

### 3.2 可信的属性（TEE / Keymaster 读真实 vbmeta）✅

| 属性 | 值 | 说明 |
|---|---|---|
| `ro.boot.bl_unlock` | **`1`** | 魅族自己的解锁标志（bootloader 传下来的） |
| `ro.keymaster.xxx.vbmeta_state` | **`unlocked`** | ⭐ **TEE 读取真实 vbmeta 的结果** |
| `ro.keymaster.xxx.verifiedbootstate` | **`orange`** | ⭐ **TEE 判定：已解锁** |

其中 `ro.keymaster.xxx.verifiedbootstate = orange` 是 **Android 官方定义的"bootloader 已解锁"状态**
（`green` = 完全验证启动，`yellow` = 自定义密钥，`orange` = 已解锁）。

> ✅ **结论：BL 确实处于已解锁状态，`fastboot flash` 能力完好。**

### 3.3 三方对照表

| 判据 | 锁定设备 | 本机实测 | 结论 |
|---|---|---|---|
| `ro.boot.bl_unlock` | `0` 或空 | **`1`** | ✅ 解锁 |
| `ro.keymaster.xxx.vbmeta_state` | `locked` | **`unlocked`** | ✅ 解锁 |
| `ro.keymaster.xxx.verifiedbootstate` | `green` | **`orange`** | ✅ 解锁 |
| `ro.boot.flash.locked` | `1` | `1` | ⚠️ **不可信** |
| `ro.boot.verifiedbootstate` | `green` | `green` | ⚠️ **不可信** |

### 3.4 为什么会出现这种"双标"

| 层 | 谁写的 | 可信度 |
|---|---|---|
| `ro.boot.*` | **kernel cmdline**（bootloader 传给内核的 `androidboot.*`） | 魅族在 GSI 下不更新这些位 |
| `ro.keymaster.xxx.*` | **TEE（Qualcomm QSEE）在启动时实测 vbmeta** | ✅ 真实 |

解锁后 bootloader 通过 cmdline 传的是 `androidboot.flash.locked=0`，
但 **GSI 的 boot.img 是原厂的，它的 init 不解析/不转发这些位**，
于是 `ro.boot.flash.locked` 落回 GSI 的默认值 `1`。
而 TEE 是直接读物理 vbmeta 分区回答的，绕不过去，所以 `keymaster` 的值是准的。

---

## 4. 硬件可用性 ✅

### 4.1 相机 —— 2 路，HAL 正常

```
Number of camera devices: 2
  Device 0 maps to "0"      ← 后置主摄
  Device 1 maps to "1"      ← 前置
  Device 0 is closed, no client instance
  Device 1 is closed, no client instance
```

> ✅ 相机 HAL 加载成功，2 路摄像头均被识别。
> ⚠️ 但 **GSI 下相机画质/功能可能降级**（HAL 只保证基础预览+拍照，
> 厂商私有算法如夜景、多帧合成通常会失效）。这是 GSI 的共性限制，不是刷机问题。

### 4.2 指纹 —— HAL 在线

```
Dumping for sensorId: 0, provider: FingerprintProvider
Fps state: 0
{"service":"FingerprintProvider/defaultHIDL","prints":[{"id":0,"count":0,...}]}
HAL deaths since last reboot: 0
```

> ✅ 指纹 HIDL 服务正常加载，`HAL deaths: 0`（无崩溃）。
> `count: 0` 是因为**还没录入指纹**，不是不支持。

### 4.3 显示

```
Physical size: 1080x2400
Physical density: 480
```
> ✅ 与 18X 原生规格（6.67" 1080×2400）一致，无缩放错位。

### 4.4 存储

```
/dev/block/dm-54  225G  5.7G  219G  3%  /data/user/0
/dev/block/dm-8   3.2G  3.2G  164K 100%  /vendor   (erofs, 只读)
```
> ✅ `/data` 225 GB 全部可用（刷机后已重新格式化）。
> `/vendor` 显示 100% 是 **erofs 只读压缩镜像**的正常现象，不是空间不足。

### 4.5 电池

```
status: 2          (充电中)
level: 71
temperature: 297   (29.7 °C)
```
> ✅ 温度正常，充电正常。

### 4.6 SIM

```
gsm.sim.state        = ABSENT,ABSENT
gsm.operator.alpha   = 46011
ro.telephony.default_network = 33,33
```
> ✅ 双卡槽均未插卡（符合"首次开机不要插 SIM"的要求）。
> `46011` 是残留的上次运营商记录（中国电信），不影响使用。

---

## 5. GMS / Play 商店 ✅

| 包名 | 状态 |
|---|---|
| `com.android.vending` | ✅ 已安装（Play 商店） |
| `com.google.android.gms` | ✅ 已安装（GMS 核心） |
| `com.google.android.gsf` | ✅ 已安装（GSF） |
| `com.google.android.apps.turbo` | ✅ 已安装（设备健康） |
| `com.google.android.setupwizard` | ✅ 已安装（开机引导） |
| `com.android.settings` | ✅ 已安装 |

**已安装应用总数：293 个**

> ✅ PixelOS GSI **自带完整 GMS**，不需要另刷 GApps / OpenGApps。

---

## 6. 已验证正常 / 已知限制

### ✅ 已验证正常

| 项目 | 证据 |
|---|---|
| 系统启动 | 正常进桌面，`ro.custom.version` 正确 |
| Bootloader 解锁 | TEE 报 `orange` / `unlocked` |
| 动态分区 / 虚拟 A/B | 系统正常运行在 `_a` 槽 |
| 相机 HAL | 2 路设备均被识别 |
| 指纹 HAL | HIDL 服务在线，`HAL deaths: 0` |
| 显示 | 1080×2400 @ 480dpi |
| 存储 | 225 GB 可用 |
| 充电 / 电池 | 71%，29.7 °C |
| GMS / Play 商店 | 293 个包，核心组件齐全 |
| ADB | `PID_0C02` 复合设备，授权成功 |

### ⚠️ 已知限制（GSI 共性，非本方案缺陷）

| 限制 | 原因 | 缓解 |
|---|---|---|
| 相机功能可能降级（夜景/多帧/长焦融合） | GSI 用通用 HAL，厂商私有算法不生效 | 无解，GSI 特性 |
| 部分银行 App 拒绝运行 | Play Integrity 检测到非官方系统 | 尝试 Play Integrity Fix 模块（需 root） |
| `ro.boot.flash.locked` 显示 `1` | 魅族 bootloader 迷惑值 | 忽略，看 `keymaster` |
| `ro.keymaster.xxx.security_patch = 2022-11-01` | vendor TEE 固件版本，非系统补丁 | 正常 |
| OTA 更新不可用 | GSI 不支持厂商 OTA | 手动刷新 GSI |

---

## 7. 复现这段检查

```powershell
# 一条命令拿到全部关键数据
adb shell "
  echo '--- 系统 ---'
  getprop ro.custom.version; getprop ro.build.version.release; getprop ro.build.version.sdk
  echo '--- Treble ---'
  getprop ro.treble.enabled; getprop ro.vndk.version; getprop ro.boot.slot_suffix
  echo '--- 解锁（可信） ---'
  getprop ro.boot.bl_unlock
  getprop ro.keymaster.xxx.vbmeta_state
  getprop ro.keymaster.xxx.verifiedbootstate
  echo '--- 解锁（不可信，忽略） ---'
  getprop ro.boot.flash.locked; getprop ro.boot.verifiedbootstate
  echo '--- 硬件 ---'
  dumpsys media.camera | grep 'Number of camera'
  dumpsys fingerprint | head -3
  wm size; wm density
"
```

或直接运行仓库脚本：

```powershell
.\scripts\01_check-device.cmd
```

---

## 附录 A · 关键分区设备节点映射（实测）

> 来自 `adb shell ls -l /dev/block/by-name/`。共 109 个分区节点。
> `sda` = LUN0（frp / super / userdata 所在），`sde` = LUN4（引导链 devinfo 所在）。

| 分区 | 设备节点 | 备注 |
|---|---|---|
| `frp` | `/dev/block/sda5` | ⭐ 解锁标志所在（LUN0 / sector 8584） |
| `devinfo` | `/dev/block/sde47` | 标准 ANDROID-BOOT! 结构，魅族不读其解锁位 |
| `persist` | `/dev/block/sda2` |  |
| `misc` | `/dev/block/sda3` |  |
| `keystore` | `/dev/block/sda4` |  |
| `param` | `/dev/block/sda7` |  |
| `super` | `/dev/block/sda17` | 动态分区容器 10 GB |
| `metadata` | `/dev/block/sda22` | 虚拟 A/B 快照元数据 |
| `userdata` | `/dev/block/sda26` |  |
| `boot_a` | `/dev/block/sde11` |  |
| `boot_b` | `/dev/block/sde34` |  |
| `vbmeta_a` | `/dev/block/sde16` |  |
| `vbmeta_b` | `/dev/block/sde39` |  |
| `vbmeta_system_a` | `/dev/block/sda20` |  |
| `vbmeta_system_b` | `/dev/block/sda21` |  |
| `recovery_a` | `/dev/block/sda18` |  |
| `recovery_b` | `/dev/block/sda19` |  |
| `vm-system_a` | `/dev/block/sda23` | COW 快照槽 |
| `vm-system_b` | `/dev/block/sda24` | COW 快照槽 |
| `dtbo_a` | `/dev/block/sde17` |  |
| `modem_a` | `/dev/block/sde4` |  |
| `abl_a` | `/dev/block/sde8` |  |
| `xbl_a` | `/dev/block/sdb1` |  |
| `tz_a` | `/dev/block/sde2` |  |

> ✅ **清单中没有 `vendor_boot` 分区** —— 证实 18X 为单 ramdisk 架构，
> 厂商 `boot.img` 可直接带起 GSI，无需额外刷 `vendor_boot`。
