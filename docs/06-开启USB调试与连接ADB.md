# 06 · 开启 USB 调试 / 连接 ADB

> 刷完 GSI 后最常卡住的一步。**PixelOS 的设置菜单和原生 Pixel 不一样**，
> 而且**开发者选项默认隐藏**，必须先解锁。本文给出 PixelOS 实测路径 + 三条备选路线。

---

## 0. 先确认当前 USB 状态（Windows 侧，不用碰手机）

```powershell
Get-PnpDevice -PresentOnly | Where-Object { $_.InstanceId -like 'USB\VID_2A45*' } | ForEach-Object {
  $_.InstanceId
  (Get-PnpDeviceProperty -InstanceId $_.InstanceId -KeyName 'DEVPKEY_Device_Service').Data
}
```

| 看到什么 | 含义 | 下一步 |
|---|---|---|
| `PID_2008` + `WUDFWpdMtp` | **只有 MTP**，USB 调试关着 | 走第 1 节 |
| `PID_0C02` + 出现 `Android ADB Interface` | MTP+ADB 复合设备 | 走第 3 节（授权） |
| `PID_0C01` | 纯 ADB | 走第 3 节 |
| 完全没有 `VID_2A45` | 线/口/供电问题 | 走第 4 节 |

> 💡 `PID_2008` 只暴露 MTP，**说明手机端 USB 调试确实是关的**——
> 这跟电脑端驱动无关，不用折腾驱动。

---

## 1. 正确路径：PixelOS / AOSP 风格

### ⚠️ 关键：开发者选项默认隐藏，必须先解锁

```
① 设置（齿轮图标，可从下拉通知栏右上角进入）
      ↓
② 关于手机（About phone）
      ↓
③ 【版本号 / Build number / 内核版本】  ← 连点 7 次
      ↓
   提示："你现在是开发人员！"
   （若要求输入锁屏密码/图案，输完再继续点）
      ↓
④ 返回设置主页 → 下滑找到【系统】→ 进入
      ↓
⑤ 开发者选项（Developer options）  ← 在【系统】页面里
      ↓
⑥ 顶部总开关【开发者选项】打开
      ↓
⑦ 【USB 调试】打开 → 弹窗点【确定】
```

### 菜单位置对照

| Android 版本 | 开发者选项在哪儿 |
|---|---|
| **Android 12+（PixelOS 16.2 就是）** | 设置 → **系统** → 开发者选项 |
| Android 11 及以下 | 直接在**设置主页面底部** |

### 找不到时的万能办法 ⭐

**设置顶部有搜索栏，直接搜**：

```
搜 "开发者选项"   → 直接点进去
搜 "版本号"       → 直接跳到需要连点 7 次的那一项
搜 "USB"          → 直接跳到 USB 调试开关
```

这一招对所有 ROM 都管用，**PixelOS 也一样**。

### 中英文对照（防止你的系统是英文界面）

| 中文 | English |
|---|---|
| 设置 | Settings |
| 关于手机 | About phone |
| 版本号 | Build number |
| 系统 | System |
| 开发者选项 | Developer options |
| USB 调试 | USB debugging |
| 无线调试 | Wireless debugging |

---

## 2. 备选路线 A：无线调试（连 USB 都不需要）✅ 最省事

PixelOS 16.2 = Android 16，**原生支持无线调试**。前提是手机连了 WiFi。

```
设置 → 系统 → 开发者选项 → 【无线调试】打开
      ↓
点【使用配对码配对设备】
      ↓
手机显示：IP 地址 + 端口 + 6 位配对码
```

电脑上执行：

```powershell
adb pair <IP>:<配对端口>     # 提示后输入 6 位配对码
adb connect <IP>:<连接端口>  # 注意这是另一个端口（不是配对端口）
adb devices                  # 应显示 device
```

> 💡 无线调试在 AOSP 里**不需要 USB 线**，也**不需要 MTP 模式**，是 GSI 环境下最省事的方式。
> 唯一前提：手机有 WiFi。

---

## 3. 备选路线 B：USB 连接 + 授权

### 3.1 插线后选对 USB 模式

Android 12+ 插上线后会弹通知栏：

```
🔌 通过 USB 充电  →  点它 → 选【传输文件 / File transfer / MTP】
```

> ⚠️ 默认可能是「仅充电」。选错模式时 adb 有时能连、有时连不上，
> 遇到 `adb devices` 空但设备管理器能看到设备，**第一件事就是切这个**。

### 3.2 授权弹窗

手机会弹：

```
允许 USB 调试吗？
[ ] 始终允许使用这台计算机进行调试
        [取消]  [确定]
```

- 勾选 **「始终允许」**
- 点 **「确定」**

### 3.3 验证

```powershell
adb devices -l
```

```
List of devices attached
172QHFZG229VG   device product:... model:... device:... transport_id:1
```

| 输出 | 含义 |
|---|---|
| `device` | ✅ 已授权可用 |
| `unauthorized` | 弹窗没点确定 → 拔线重插 |
| `offline` | adb 通道卡死 → `adb kill-server` 后重插 |
| 空白 | ① USB 模式没选对 ② 调试没开 ③ 线是充电线 ④ USB 3.0 口（换 2.0 口） |

---

## 4. 备选路线 C：电脑侧排查

| 症状 | 原因 | 解决 |
|---|---|---|
| 设备管理器有 `MEIZU 18X`，`adb devices` 空 | USB 模式是「仅充电」 | 通知栏切换 → 传输文件 |
| 设备管理器显示 `PID_2008` 单功能 | USB 调试关着 | 回第 1 节 |
| 设备管理器有黄色感叹号 / Code 28 | 驱动缺失 | Google `android_winusb.inf` 装上（覆盖 `2A45:0C02`） |
| `adb devices` 卡住不动 | adb server 卡死 | `adb kill-server` → 任务管理器结束 adb.exe → 重插 |
| 插上完全没反应 | 充电线 / USB 口 | 换**数据线**、换 **USB 2.0 口** |
| 授权弹窗不出现 | 没解锁屏幕 | 解锁手机屏幕再看 |

### 强制切 USB 配置（部分 ROM 有用）

```powershell
# 若手机已开无线调试，可直接用无线方式，无需 USB
adb connect <IP>:<port>
```

### 重建 adb server

```powershell
adb kill-server
Get-Process adb -EA SilentlyContinue | Stop-Process -Force
adb start-server
adb devices -l
```

---

## 5. 连上之后：验证 GSI 刷成功

```powershell
adb shell getprop ro.build.display.id          # 期望 PixelOS / PixelExperience 之类
adb shell getprop ro.build.version.release    # 期望 13 / 16
adb shell getprop ro.product.device
adb shell getprop ro.treble.enabled           # 期望 true
adb shell getprop ro.boot.flash.locked         # 期望 0（已解锁）
adb shell getprop ro.boot.verifiedbootstate    # 期望 orange（AVB 已关）
adb shell pm list packages | Select-String "com.android.vending|com.google.android.gms"
```

> 仓库自带 `scripts\01_check-device.ps1` 会一次性打印上面全部内容。

---

## 6. 连不上 adb 时的「无 adb 验证」路线

万一 adb 就是连不上，还有办法确认系统状态：

### 6.1 手机屏幕上直接看

```
设置 → 关于手机
```
直接读 **Android 版本** 和 **版本号**，截图即可。这也是最权威的证据。

### 6.2 通过 9008 读回 system 分区验证（无需 adb）

因为 BL 已解锁 + 有 firehose programmer，可以直接从 UFS 把 `system_a` 读回来，
解包后检查 `system/build.prop` / `system/etc/prop.default` 里的版本信息。

```powershell
# 进 EDL
adb reboot edl

# 加载 programmer（image ID 必须是 13）
QSaharaServer.exe -p \\.\COM6 -s 13:prog_firehose_ddr.elf

# dump system_a（LUN0，逻辑分区，需先用 fastboot 查真实 start_sector）
fh_loader.exe --port=\\\.\COM6 --convertprogram2read --sendxml=system_read.xml `
  --mainoutputdir=C:\mz18x --search_path=C:\mz18x `
  --memoryname=ufs --sectorsizeinbytes=4096 --noprompt
```

> 逻辑分区的 `start_sector` 需要从 fastbootd 的
> `fastboot getvar all` → `partition-size:system_a:` / GPT 动态分区表里取。

### 6.3 唯一免打扰的确认方式

**看屏幕**。PixelOS 已经启动成功这件事本身，就是最有力的证明。

---

## 7. 一页速查

```
【PixelOS 正确路径】
设置 → 关于手机 → 版本号 连点7次 → 返回 → 系统 → 开发者选项 → USB调试

【找不到就搜】设置顶部搜索框输 "开发者" / "版本号" / "USB"

【最省事】开发者选项 → 无线调试 → 配对码 → adb pair + adb connect

【插线后】通知栏 USB 图标 → 选「传输文件」→ 弹窗勾「始终允许」→ 确定

【连不上】adb kill-server → 换 USB 2.0 口 → 换数据线 → 确认非「仅充电」模式
```

---

## USB 接口速查（本机实测）

魅族 18X 在不同状态下会暴露**不同的 USB PID**，这直接决定 `adb` / `fastboot` 能不能看到设备。
排查「连不上」时先对照这张表：

| 状态 | USB ID | Windows 服务 | adb | fastboot |
|---|---|---|---|---|
| Android · 纯 MTP | `2A45&PID_2008` | `WUDFWpdMtp` | ❌ | — |
| Android · 纯 ADB | `2A45&PID_0C01` | `WINUSB` | ✅ 最稳 | — |
| Android · MTP+ADB | `2A45&PID_0C02` | `MI_00=MTP` / `MI_01=ADB` | ✅ | — |
| **原厂 recovery** | `18D1&PID_D001` | `Android Composite ADB Interface` | ⚠️ 可见但 `unauthorized` | — |
| **fastbootd** | `18D1&PID_4EE0` | `WINUSB` | — | ✅ |
| bootloader fastboot | `18D1&PID_D00D` | **无驱动** | — | ❌ |

### 一分钟定位

```powershell
Get-PnpDevice -PresentOnly |
  Where-Object { $_.InstanceId -match 'VID_2A45|VID_18D1' } |
  Select-Object Status, Class, FriendlyName, InstanceId | Format-Table -AutoSize -Wrap
```

| 看到什么 | 结论 |
|---|---|
| `PID_2008` + `WUDFWpdMtp` | **手机端 USB 调试没开**（与电脑驱动无关），去开发者选项打开 |
| `PID_0C01` / `PID_0C02` + `ADB Interface` | 复合设备已就绪，剩下只是屏上授权弹窗 |
| `PID_D001` + `Android Composite ADB Interface` | 手机在**原厂 recovery**；adb 会是 `unauthorized`（见文末） |
| `PID_4EE0` + `WINUSB` | fastbootd 就绪，可以 `fastboot flash` |
| `PID_D00D` + `[Error]` + ProblemCode 28 | bootloader fastboot 无驱动 —— **改用 `adb reboot fastboot` 进 fastbootd** |

> 💡 刷完 GSI 重启后若 `adb devices` 变空，先看是不是落回 `PID_2008`。
>
> 💡 **刷 `boot` 分区（装 Magisk）不需要 `PID_D00D`** —— fastbootd（`PID_4EE0`）同样能刷，
> 见 [`docs/10-安装Magisk.md`](10-安装Magisk.md) 第 4 节。


---

### ⚠️ 关于「用 recovery sideload 装 Magisk」

原厂 recovery **确实会枚举 USB**，接口是 `18D1&PID_D001`（Windows 显示
`Android Composite ADB Interface`），但 `adb` 状态是 **`unauthorized`** ——
系统里已经授权过的那把 key 在 recovery 下不生效。

实测（2026-12-08，USB 枚举日志）：

```
13:06:50  USB 枚举: USB\VID_18D1&PID_D001   [OK] "Android Composite ADB Interface"
13:07:02  adb: 172QHFZG229VG  unauthorized
13:07:22  USB 设备消失
```

后果：`adb sideload Magisk-v31.1.apk` 直接失败（`device not found` / `unauthorized`），
而 recovery 里又没有任何 UI 可以确认授权。

> ✅ **结论：装 Magisk 用 [`docs/10-安装Magisk.md`](10-安装Magisk.md) 的 fastbootd 路线，
> 不要指望 recovery sideload。**
>
> 📌 顺带一条排错提示：如果查 PnP 时「什么都没看到」，很可能只是**刚好错开了窗口期** ——
> 手机在模式切换（MTP ↔ 授权 ↔ recovery ↔ fastbootd）之间会短暂掉线。
> 用 `scripts/01_check-device.ps1` 反复采样，比单次查询可靠。
