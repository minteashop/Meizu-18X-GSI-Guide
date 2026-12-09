# Meizu 18X (M2172) — Unlock Bootloader & Flash Generic Android (GSI)

> A **completely free, fully local, reproducible** bootloader-unlock + GSI-flashing workflow
> for the Meizu 18X.
> Verified end-to-end: stock Flyme 10.5.0.0A (Android 13) ➜ **PixelOS 16.2 (Android 16)**.

[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE)
[![Platform: Windows](https://img.shields.io/badge/Platform-Windows%2010%2F11-blue.svg)]()
[![Device: Meizu 18X](https://img.shields.io/badge/Device-Meizu%2018X%20(M2172)-green.svg)]()
[![Android: 11~16](https://img.shields.io/badge/Android-11~16-green.svg)]()

---

## What is this

Meizu has **never** offered an official bootloader-unlock channel.
The community generally considers the 18X (M2172) either *unsolvable* or *paid-remote-unlock only*.

This repository documents a **free method derived from reverse-engineering a real device**:

1. Recover the true structure of the `frp` partition (including its SHA-256 self-digest)
2. Locate the unlock flag byte and **recompute the digest** so the bootloader accepts it
3. Flash a Generic System Image with **pure fastboot/fastbootd** — no TWRP, no paid tooling

> The key difference from existing guides: the well-known
> [sukanka/MEIZU16S_unlock_tutorial](https://github.com/sukanka/MEIZU16S_unlock_tutorial)
> FRP method lists ODM models that **do not include the 18X**, which is why most guides
> claim it does not work here. The same logic *does* work — you just have to recompute the digest.

---

## Verified results

| Property | Before | After |
|---|---|---|
| `ro.boot.flash.locked` | `1` | **`0`** |
| `sys.oem_unlock_allowed` | `0` | **`1`** |
| `ro.boot.bl_unlock` | `0` | **`1`** |
| `ro.meizu.bl_unlock` | `0` | **`1`** |
| `fastboot getvar unlocked` | `no` | **`yes`** |
| `fastboot flashing get_unlock_ability` | `0` | **`1`** |
| `(bootloader) Device unlocked` | `false` | **`true`** |

Final system: **PixelOS 16.2 / Android 16** (GSI, arm64 + A/B).

---

## Device specs (measured)

| Item | Value |
|---|---|
| Model / codename | `M2172` / `meizu18X` / `meizu_18X_CN` |
| SoC | Snapdragon 870 (SM8250-AC, `kona`) |
| Storage | UFS 3.1 |
| Stock OS | Flyme 10.5.0.0A (Android 13, SDK 33) — **final release** |
| Treble | ✅ `ro.treble.enabled=true` |
| VNDK | 30 (Android 11-generation vendor) |
| Partitions | A/B + **virtual A/B (COW snapshots)** + dynamic partitions (super, 10 GB) |
| `vendor_boot` | ❌ absent — single-ramdisk layout |

Full raw data: [`docs/01-设备规格与实测数据.md`](docs/01-设备规格与实测数据.md).

---

## Quick start

### Requirements

- Windows 10 / 11 with **administrator rights** (driver installation)
- A **data-capable** USB cable (charge-only cables cannot enter fastboot)
- A full backup (**unlocking wipes all data**)

### Three steps

```powershell
# 1) Install the whole toolchain
.\scripts\00_install-toolchain.cmd

# 2) Unlock the bootloader
#    (9008 -> dump frp -> patch -> write back -> unlock)
.\scripts\02_unlock-bl.cmd

# 3) Flash the GSI
#    (fastbootd -> free space -> write -> wipe -> disable AVB -> reboot)
.\scripts\03_flash-gsi.cmd
```

> All scripts use **ASCII filenames** and are saved as **UTF-8 with BOM**.
> Double-click the `.cmd` files. Non-ASCII working-directory paths are handled automatically.

---

## The `frp` partition structure (measured)

```
0x00000 - 0x0001F   (32 B)  SHA-256 digest
0x00020 - ...                other data
0x7FFFF        (1 B)   ★ unlock flag  (0x00 = locked, 0x01 = unlocked)
```

Digest rule:

```
digest = SHA256( whole frp partition, with the digest field itself zeroed )
```

Verified byte-for-byte on the 18X:

```
computed : 2213C89577F3FD3B0DE9CDFF74B19D09EEA34548D047F566E088224D8C1B8973
in file  : 2213C89577F3FD3B0DE9CDFF74B19D09EEA34548D047F566E088224D8C1B8973
match    : ✅
```

### Patch algorithm

```
① set byte 0x7FFFF = 0x01
② zero bytes 0x00..0x1F
③ SHA-256 over the whole partition
④ write the new digest back into 0x00..0x1F
⑤ flash the modified frp back over 9008 firehose
⑥ fastboot flashing unlock  (confirm on screen)
```

> ⚠️ **Skipping step ③–④ silently fails**: the partition carries an integrity
> digest, and a stale digest makes the bootloader ignore the flag entirely.
> This is the single most common reason community attempts fail.

---

## Post-flash system fixes

Some issues after flashing a GSI cannot be fixed by the flashing script itself.
Each fix ships as an **independently removable Magisk module**; full write-up (Chinese) in
[`docs/11-系统修补记录.md`](docs/11-系统修补记录.md).

| Fix | Module | Problem | Status |
|---|---|---|---|
| VoLTE / IMS overlay | `mz18x_ims` | PHH GSI disables cafims RRO by default and does not persist it | ✅ applied (needs a SIM to verify calls) |
| Status-bar speed stuck at 0 | `mz18x_bpf` | 4.19 kernel + spoofed `kver` → BTF load fails → no per-UID stats | ✅ fixed & verified |
| Honor of Kings hot-update fails | `mz18x_cdn` | router DNS picks very slow CDN edges; truncated packs → MD5 check fail | ✅ fixed & game launches |
| NFC | — | no NFC hardware / kernel subsystem on the 18X | ❌ not fixable |

> All three only touch `/data/adb/modules` and runtime `iptables` — **no partition is modified**.
> Rollback = delete the module directory + reboot.

---

## Repository layout

```
Meizu-18X-GSI-Guide/
├── README.md / README_EN.md
├── CHANGELOG.md
├── LICENSE                        MIT
├── docs/
│   ├── 00-全过程总结.md             full 16-stage log (commands / output / timings)
│   ├── 01-设备规格与实测数据.md      device specs, full partition table, raw getprop dump
│   ├── 02-BL解锁原理与实现.md        frp reverse-engineering write-up
│   ├── 03-刷入GSI教程.md            flashing walkthrough
│   ├── 04-踩坑记录.md               every real pitfall hit during the session
│   ├── 05-排错手册.md               symptom → cause → fix tables
│   ├── 06-开启USB调试与连接ADB.md    USB debugging path + 3 fallbacks + PID cheatsheet
│   ├── 07-PixelOS验收报告.md         on-device acceptance data (system / unlock / hardware / GMS)
│   ├── 08-实机getprop快照.md         raw dump of 747 system properties
│   ├── 09-安装谷歌相机.md            GCam on GSI: compatibility & tuning
│   ├── 10-安装Magisk.md              Magisk root via OTA boot.img + fastbootd
│   └── 11-系统修补记录.md             post-flash fixes: VoLTE / net stats / game CDN / NFC
├── scripts/
│   ├── 00_install-toolchain.cmd/.ps1
│   ├── 01_check-device.cmd/.ps1
│   ├── 02_unlock-bl.cmd/.ps1
│   ├── 03_flash-gsi.cmd/.ps1
│   ├── 04_install-fastboot-driver.cmd/.ps1
│   ├── 05_download-gsi.ps1
│   ├── 06_make-frp-patch.ps1
│   ├── 07_backup-userdata.ps1
│   ├── 08_restore-stock-flyme.ps1
│   └── lib/common.ps1
├── tools/README.md                 third-party download links + checksums
├── firmware/README.md              stock firmware: how to obtain the programmer
└── assets/README.md                screenshot checklist & naming conventions
```

---

## External resources (not redistributed here)

| Resource | Source |
|---|---|
| platform-tools | https://dl.google.com/android/repository/platform-tools-latest-windows.zip |
| QPST 2.7.474 | https://qpsttool.com/wp-content/uploads/QPST_2.7.474.zip |
| QDLoader 9008 driver | https://qdloader9008.com/qualcomm-qdloader-9008-driver-v1-00-25/ |
| Google USB driver | https://dl.google.com/android/repository/latest_usb_driver_windows.zip |
| Stock 18X firmware (programmer) | https://www.needrom.com/download/meizu-18x-m2172-2/ |
| PixelOS 16.2 GSI | https://github.com/Doze-off/PixelOS_GSI_treble/releases |
| PixelExperience 13 GSI | https://github.com/ponces/treble_build_pe/releases |

See [`tools/README.md`](tools/README.md) and [`firmware/README.md`](firmware/README.md).

---

## Known limitations

| Limitation | Notes |
|---|---|
| Windows only | Scripts rely on PowerShell + Windows driver model |
| Administrator required | Driver install and protected-partition writes |
| Unlock wipes data | Unavoidable |
| GSI camera / fingerprint may degrade | Generic-kernel HAL compatibility limit |
| NFC unavailable | The 18X has no NFC hardware and the kernel has no NFC subsystem; see [`docs/11`](docs/11-系统修补记录.md) §4 |
| Banking apps may refuse to run | Device-integrity / Play certification checks |
| Warranty voided | Meizu offers no official unlock path |
| A GSI may fail to boot | Verified with PixelOS 16.2; other variants may mismatch VNDK |

---

## Credits

- [sukanka/MEIZU16S_unlock_tutorial](https://github.com/sukanka/MEIZU16S_unlock_tutorial) — original FRP-unlock idea
- [elelement/Meizu-M2-ROOT-tips](https://github.com/elelement/Meizu-M2-ROOT-tips) — `unlock_bootloader.sh` revealed the digest mechanism
- [alephsecurity — Exploiting Qualcomm EDL Programmers (2)](https://alephsecurity.com/2018/01/22/qualcomm-edl-2/) — devinfo layout and unlock bits
- [AOSP — Generic System Image](https://source.android.com/docs/core/tests/vts/gsi) — official GSI flashing flow
- [AdaUnlocked/2026-All-Brands-Bootloader-Unlock-Status](https://github.com/AdaUnlocked/2026-All-Brands-Bootloader-Unlock-Status) — cross-brand BL status
- [Doze-off/PixelOS_GSI_treble](https://github.com/Doze-off/PixelOS_GSI_treble) — PixelOS GSI builds
- [ponces/treble_build_pe](https://github.com/ponces/treble_build_pe) — PixelExperience GSI

---

## Disclaimer

For **research and personal use only**. Flashing carries a risk of bricking.
Back up everything first. Meizu firmware and GSI images remain the property of their
respective authors; this repository distributes no third-party binaries.
