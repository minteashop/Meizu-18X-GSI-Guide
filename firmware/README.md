# 原厂固件（提供 firehose programmer）

> 本仓库**不分发**魅族原厂固件（版权原因）。本文说明获取方式与所需文件。

---

## 1. 为什么必须要原厂固件

进入 9008 EDL 后，设备处于 **Sahara 模式**，必须先上传 **firehose programmer**
才能切换到 firehose 协议，进而读写分区。

`prog_firehose_ddr.elf` 就是这个 programmer，**它是唯一入口**。

---

## 2. 获取方式

### 方式 A：needrom（推荐）

```
https://www.needrom.com/download/meizu-18x-m2172-2/
```

| 项 | 值 |
|---|---|
| 内容 | Meizu 18X M2172 官方 **Flyme 9.2.3.1A** 线刷包 |
| 大小 | 5.2 GB（压缩 2.6 GB） |
| 目录结构 | `18X.M2172.M172Q.9.2.3.1A\` |
| 访问 | 需免费注册账号 |

### 方式 B：魅族官网 OTA（**不含 programmer**，不适用）

```
https://www.flyme.com/firmwarelist-190.html
```

> 官方 OTA 是 `payload.bin` 格式的 A/B 增量包，**不含 firehose programmer**，
> 且无法用于 9008 引导。仅在需要纯官方系统文件时使用。

---

## 3. 需要的文件

从线刷包中取出（**只有这两个必需**）：

```
18X.M2172.M172Q.9.2.3.1A\prog_firehose_ddr.elf     ← 主用
18X.M2172.M172Q.9.2.1A\prog_firehose_lite.elf    ← 备用
```

放置位置（**纯 ASCII 路径**）：

```
%LOCALAPPDATA%\Meizu18X\firmware\prog_firehose_ddr.elf
```

### 校验值

| 文件 | 大小 | MD5 |
|---|---|---|
| `prog_firehose_ddr.elf` | 681,400 | `D18600C032595A5E868CDBC6446FA545` |
| `prog_firehose_lite.elf` | 681,288 | `16C5E93FCBC46FF533C41C0CBEE812B3` |

格式：`ELF 64-bit LSB executable, ARM aarch64`

```powershell
Get-FileHash prog_firehose_ddr.elf -Algorithm MD5
```

---

## 4. 完整线刷包内容（用于救砖）

若需要整机恢复（BL 锁死也能救），原厂包内含全部：

```
prog_firehose_ddr.elf      prog_firehose_lite.elf
rawprogram0..5_unsparse.xml  patch0..5.xml
super_1..6.img             ← 动态分区容器（合计 ~4.85 GB）
boot.img  boot-debug.img
recovery.img
ramdisk.img  ramdisk-recovery.img  ramdisk-debug.img
odm.img  persist.img  prebuilt_dtbo.img
vbmeta.img  vbmeta_system.img
xbl.elf  xbl_config.elf  tz.mbn  hyp.mbn  devcfg.mbn
storsec.mbn  imagefv.elf  qupv3fw.elf  uefi_sec.mbn
km4.mbn  km41.mbn  multi_image.mbn  spunvm.bin
NON-HLOS.bin                ← 基带
gpt_main0.bin  gpt_backup0.bin
```

**线刷方式**：QFIL → Flat Build → 选 programmer → Load XML 载入 `rawprogram0_unsparse.xml` + `patch0.xml` → Download

---

## 5. 分区布局备忘（由 rawprogram0 反推）

| 关键分区 | LUN | 起始扇区 | 长度 | 用途 |
|---|---|---|---|---|
| **frp** | 0 | **8584** | 128 扇区 (512 KB) | ⭐ **解锁标志所在** |
| **devinfo** | 4 | **341742** | 1 扇区 (4 KB) | 标准 `ANDROID-BOOT!`（魅族不读其解锁位） |
| super | 0 | 151368 | 2,771,440 扇区 (10 GB) | 动态分区容器 |
| metadata | 0 | 2824040 | 4096 扇区 (16 MB) | 快照元数据 |
| userdata | 0 | 2926440 | 59,033,747 扇区 (230 GB) | |
| vm-system_a/b | 0 | 2828136 / 2860904 | 128 MB each | 虚拟 A/B 的 COW 槽 |

---

## 6. 本仓库自行生成的备份（无需原厂包）

`scripts/02_unlock-bl.ps1` 会在解锁过程中自动备份到 `%LOCALAPPDATA%\Meizu18X\firmware\`：

| 文件 | 说明 |
|---|---|
| `frp.bin` | frp 分区原始镜像（512 KB） |
| `frp_UNLOCK.bin` | 解锁补丁 |
| `frp_read.xml` / `frp_write.xml` | 读写用 XML |
| `devinfo_ORIGINAL.bin` | devinfo 原始镜像（4 KB） |
| `gpt_main0.bin` / `gpt_backup0.bin` | 当前设备 GPT 主/备表 |
| `prog_firehose_ddr.elf` | programmer（需自行从原厂包取出） |

> ⚠️ **务必保留 `frp.bin` 原始备份** —— 回滚（恢复锁定）时需要它。
