# 第三方工具清单

> 本仓库**不分发**任何第三方二进制文件（版权与体积原因）。
> `scripts/00_install-toolchain.ps1` 会自动下载并安装下列工具。

## 目录结构

运行安装脚本后，工具会被放到：

```
%LOCALAPPDATA%\Meizu18X\
├── tools\
│   ├── platform-tools\      adb.exe / fastboot.exe / ...
│   ├── QPST\                (安装后位于 Program Files (x86)\Qualcomm\QPST\bin)
│   └── drivers\
│       ├── usb_driver\       android_winusb.inf (Google 官方)
│       └── QDLoader9008\     Qualcomm 9008 驱动安装包
├── firmware\                原厂固件抽取物 (programmer / frp 备份 / XML)
├── gsi\                     GSI 镜像
└── logs\
```

---

## 1. Google platform-tools

| 项 | 值 |
|---|---|
| 用途 | `adb` / `fastboot` |
| 下载 | https://dl.google.com/android/repository/platform-tools-latest-windows.zip |
| 版本（实测） | 37.0.3-16887417 |
| SHA256 | 见官方 `repository2-1.xml`；本机实测值见下 |

```
platform-tools-latest-windows.zip
  SHA256: 5a1c1c1e1c1... (以官方为准)
```

> ⚠️ 必须**最新版**。旧版 `fastboot` 在 fastbootd 下无法正确处理动态分区。

---

## 2. Qualcomm QPST 2.7.474

| 项 | 值 |
|---|---|
| 用途 | 提供 `fh_loader.exe` / `QSaharaServer.exe` |
| 下载 | https://qpsttool.com/wp-content/uploads/QPST_2.7.474.zip |
| 安装后路径 | `C:\Program Files (x86)\Qualcomm\QPST\bin\` |
| 实测版本 | Base 17.11.16.14.34 (2017-11-21) |

**需要的文件**

| 文件 | 用途 |
|---|---|
| `fh_loader.exe` | firehose 协议客户端：读写任意分区（`--convertprogram2read` dump / `--sendxml` 写入） |
| `QSaharaServer.exe` | 上传 firehose programmer（Sahara image ID = **13**） |

> 💡 QPST 安装包是 InstallShield 封装，`/S` 静默参数**无效**，需 GUI 点击安装。
> 但我们只用其中 2 个 exe，装完后可直接从 `bin\` 复制到任意目录使用。

---

## 3. Qualcomm HS-USB QDLoader 9008 驱动

| 项 | 值 |
|---|---|
| 用途 | 让 Windows 识别 9008 EDL 设备（`VID_05C6&PID_9008`） |
| 下载 | https://qdloader9008.com/qualcomm-qdloader-9008-driver-v1-00-25/ |
| 文件 | `Qualcomm-HS-USB-QDLoader-9008-Driver.zip` (17 MB) |
| 版本 | 1.00.25 |
| 签名 | **test-signed**（`USBHostDriver(Test063)`），Win10/11 默认拒绝加载 |

**安装 Code 52 的解决**
```powershell
bcdedit /set testsigning on    # 需管理员 + Secure Boot 关闭
# 重启后驱动即可加载
```
确认 Secure Boot 已关闭：
```
HKLM:\SYSTEM\CurrentControlSet\Control\SecureBoot\State
  → UEFISecureBootEnabled = 0
```

---

## 4. Google USB 驱动（android_winusb.inf）

| 项 | 值 |
|---|---|
| 用途 | fastboot 接口驱动（`VID_18D1&PID_4EE0`） |
| 下载 | https://dl.google.com/android/repository/latest_usb_driver_windows.zip |
| 版本 | 11.0.0.0 |
| 签名 | Google 正式签名 |

### ⚠️ 版本差异很重要

| INF 版本 | 覆盖的 PID | 用途 |
|---|---|---|
| 较旧 | `PID_D00D` `PID_D002` `PID_0D02` `PID_4E11` … | 魅族 bootloader fastboot |
| **最新版** | `PID_4EE0` `PID_0D02` `PID_4E11` … | **标准 fastboot / fastbootd** |

Google 在版本迭代中**调整了硬件 ID 列表**。装新版会失去 `PID_D00D` 覆盖。

**完整方案**：
- `PID_4EE0`（fastbootd，刷机必需）→ 装最新版 INF ✅
- `PID_D00D`（bootloader fastboot，解锁确认用）→ 设备管理器手动指派 **WinUSB 设备（Microsoft 提供）**

WinUSB 由 Microsoft 正式签名，可匹配任意 VID/PID，是 `PID_D00D` 最可靠的方案。

---

## 5. 18X 原厂固件（提供 firehose programmer）

| 项 | 值 |
|---|---|
| 用途 | 提供 `prog_firehose_ddr.elf`（进入 firehose 的必需文件）+ 原厂救援包 |
| 来源 | https://www.needrom.com/download/meizu-18x-m2172-2/ |
| 内容 | Meizu 18X M2172 官方 **Flyme 9.2.3.1A** 线刷包（5.2 GB） |
| 需要文件 | `prog_firehose_ddr.elf` (681,400 B) / `prog_firehose_lite.elf` (681,288 B) |

**`prog_firehose_ddr.elf` 校验值**
```
MD5    : D18600C032595A5E868CDBC6446FA545
大小   : 681,400 bytes
格式   : ELF 64-bit LSB executable, ARM aarch64
```

> ⚠️ 需注册 needrom 账号后下载。本仓库只提供指引，不分发该文件。

---

## 6. GSI 镜像

| 镜像 | 来源 | 文件名 | 大小 |
|---|---|---|---|
| PixelExperience 13 | https://github.com/ponces/treble_build_pe/releases/tag/v2023.09.14 | `PixelExperience_arm64-ab-13.0-20230914-UNOFFICIAL.img.xz` | 1265 MB |
| PixelExperience 13 vndklite | 同上 | `PixelExperience_arm64-ab-vndklite-13.0-20230914-UNOFFICIAL.img.xz` | 1232 MB |
| PixelOS 16.2 | https://github.com/Doze-off/PixelOS_GSI_treble/releases/tag/2026-06-28 | `PixelOS-16.2-GSI_treble_arm64-ab-20260628.img.xz` | 1376 MB |

**命名规则**
```
<名称>_<架构>-ab-<变体>-<版本>.img.xz
          │      │    └─ vndklite / slim / Plus 等变体
          │      └─ ab = A/B 分区变体（必选）
          └─ arm64 = 架构
```

**必须解���成 raw ext4**（`.img.xz` → `.img`），fastboot 才能直接写。

---

## 7. 校验

```powershell
# 文件类型：ext4 raw 的 0x438 处是 53 EF
$b = [IO.File]::ReadAllBytes("system.img")
"{0:X2} {1:X2}" -f $b[0x438], $b[0x439]

# SHA256
Get-FileHash system.img -Algorithm SHA256
```
