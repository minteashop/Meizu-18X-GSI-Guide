**English (primary)** · [简体中文](README.zh-CN.md)

# Meizu 18X (M2172) — Unlock Bootloader & Flash Generic Android (GSI)

> A **completely free, fully local, reproducible** bootloader-unlock + GSI-flashing workflow
> for the Meizu 18X.
> Verified end-to-end: official Flyme 10.5.0.0A (Android 13) ➜ **PixelOS 16.2 (Android 16)**.

[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE)
[![Platform: Windows](https://img.shields.io/badge/Platform-Windows%2010%2F11-blue.svg)]()
[![Device: Meizu 18X](https://img.shields.io/badge/Device-Meizu%2018X%20(M2172)-green.svg)]()
[![Android: 11~16](https://img.shields.io/badge/Android-11~16-green.svg)]()

---

## What Is This

Meizu **never** provides an official bootloader-unlock channel for the 18X (M2172), and the community has long considered this model either *unlockable only via paid remote services* or *not unlockable at all*.

This repository documents a **free method derived from reverse-engineering and testing on a real device**:

1. Recover the **true structure of the `frp` partition** (including its self-consistent SHA-256 digest);
2. **Locate the unlock flag byte and recompute the digest correctly** so the bootloader accepts the unlock;
3. Flash a Generic System Image (GSI) with **pure fastboot (fastbootd)** — no TWRP and no paid tooling required.

> Key finding: the FRP unlock method in `sukanka/MEIZU16S_unlock_tutorial` lists ODM models that
> **do not include the 18X**, which is why the community generally assumes it does not apply here.
> **The same logic works perfectly on the 18X in real testing** — the digest simply has to be recomputed.
> This is exactly what sets this repository apart from existing tutorials.

---

## Verified Results

| Item | Before unlock | After unlock |
|---|---|---|
| `ro.boot.flash.locked` | `1` | **`0`** |
| `sys.oem_unlock_allowed` | `0` | **`1`** |
| `ro.boot.bl_unlock` | `0` | **`1`** |
| `ro.meizu.bl_unlock` | `0` | **`1`** |
| `fastboot getvar unlocked` | `no` | **`yes`** |
| `fastboot flashing get_unlock_ability` | `0` | **`1`** |
| `(bootloader) Device unlocked` | `false` | **`true`** |

Final system: **PixelOS 16.2 / Android 16** (SDK 36, GSI, arm64 + A/B).

> ⚠️ **Important: after flashing a GSI, the `ro.boot.*` properties above "revert" to locked values** —
> `ro.boot.flash.locked` goes back to `1`, and `ro.boot.verifiedbootstate` goes back to `green`.
> This is a **quirky behavior of Meizu's bootloader** and does not mean the device is locked again.
>
> To determine the unlock state, check the **TEE/Keymaster** values:
>
> | Trusted property | Unlocked value | Meaning |
> |---|---|---|
> | `ro.boot.bl_unlock` | `1` | Meizu unlock flag |
> | `ro.keymaster.xxx.vbmeta_state` | `unlocked` | TEE reads the real vbmeta |
> | `ro.keymaster.xxx.verifiedbootstate` | `orange` | TEE reports unlocked |
>
> For details, see [`docs/07-PixelOS验收报告.md`](docs/07-PixelOS验收报告.md).

---

## Device Specs (Measured)

| Item | Value |
|---|---|
| Device | Meizu 18X |
| Model / codename | `M2172` / `meizu18X` / `meizu_18X_CN` |
| SoC | Snapdragon 870 (SM8250-AC, kona) |
| Storage | UFS 3.1 |
| Stock OS | Flyme 10.5.0.0A (Android 13, SDK 33) |
| Treble | ✅ `ro.treble.enabled=true` |
| VNDK | 30 (Android 11 generation) |
| Partitions | A/B dual-slot + **virtual A/B (COW snapshots)** + dynamic partitions (super 10 GB) |
| `vendor_boot` | ❌ Absent (single ramdisk; the vendor `boot.img` can bring up a GSI directly) |
| Secure partitions | `abl` / `xbl` / `devcfg` / `tz` / `hyp` / `storsec` … |

Full raw data: [`docs/01-设备规格与实测数据.md`](docs/01-设备规格与实测数据.md).

---

## Quick Start

### Prerequisites

- Windows 10 / 11 with **administrator privileges** (required for driver installation)
- A USB cable that **supports data transfer** (charge-only cables cannot enter fastboot)
- A full backup (**unlocking wipes all data**)

### Full Workflow (7 Steps)

```powershell
# 0) Install the complete toolchain (platform-tools / QPST / 9008 driver / fastboot driver)
.\scripts\00_install-toolchain.cmd

# 1) Device check: confirm Treble / partitions / BL state
.\scripts\01_check-device.cmd

# 2) ⚠️ Back up data (unlocking wipes the phone)
.\scripts\07_backup-userdata.cmd

# 3) Unlock the bootloader (automatic: 9008 → dump frp → patch → write back → unlock)
.\scripts\02_unlock-bl.cmd

# 4) Flash the GSI (automatic: fastbootd → free space → write → wipe data → disable AVB → reboot)
.\scripts\03_flash-gsi.cmd

# 5) If anything goes wrong, see the troubleshooting guide
.\docs\05-排错手册.md

# 6) (Optional) Install Magisk for root — pure fastbootd, no TWRP, no bootloader driver needed
.\scripts\10_install-magisk.cmd

# 7) Restore stock Flyme if desired
.\scripts\08_restore-stock-flyme.cmd
```

> All scripts use **ASCII filenames + UTF-8 BOM**. Double-click the `.cmd` files to run them; non-Chinese paths also work normally.

> 🔓 **Want root?** See [`docs/10-安装Magisk.md`](docs/10-安装Magisk.md):
> extract the stock `boot.img` from the official OTA → patch it with Magisk on the phone → `adb reboot fastboot` into fastbootd and flash.
> **No TWRP and no bootloader fastboot driver required** (`PID_D00D` has no usable INF on Windows).

> 🧩 **After getting root?** For the three system patches — VoLTE overlay, status-bar network speed, and Honor of Kings hot-update —
> see [`docs/11-系统修补记录.md`](docs/11-系统修补记录.md) (all are removable Magisk modules).

> 📱 **No adb after flashing?** See [`docs/06-开启USB调试与连接ADB.md`](docs/06-开启USB调试与连接ADB.md).
> Key point: **Developer options are hidden by default**; you must first tap **Build number 7 times** in "About phone" for them to appear.
> On PixelOS the path is `Settings → About phone → Build number ×7 → System → Developer options → USB debugging`.

### ⏱ Measured Timings (End-to-End)

| Stage | Time |
|---|---|
| Install toolchain | ~10 min (including QPST GUI installation) |
| Enter 9008 EDL + load programmer | ~1 min |
| Dump frp + patch + write back + verify | ~2 min |
| `fastboot flashing unlock` | ~30 s (requires on-screen confirmation) |
| Flash GSI (3.3 GB write) | **95 s** |
| Wipe data + disable AVB + reboot | ~1 min |
| **Total** | **about 20 minutes** |

---

## Full Session Log

A complete phase-by-phase log (actual commands / actual output / actual timings for every step) is available in:
**[`docs/00-全过程总结.md`](docs/00-全过程总结.md)**

It covers 16 stages: environment setup → device check → data backup → enter 9008 → load programmer
→ dump frp → **reverse-engineer the frp structure** → patch → write back → verify acceptance → run unlock
→ enter fastbootd → free space → flash GSI → wipe data → disable AVB → reboot.

---

## Post-Flash System Fixes

After flashing a GSI, a few system-level issues remain that the flashing scripts cannot solve. This repository packages each one as an
**independently removable Magisk module**; the full troubleshooting process and commands are in
**[`docs/11-系统修补记录.md`](docs/11-系统修补记录.md)**.

| Fix | Module | Problem Solved | Status |
|---|---|---|---|
| VoLTE / IMS overlay | `mz18x_ims` | PHH GSI disables the cafims RRO by default and loses it after reboot | ✅ Applied (verify calls after inserting a SIM) |
| Status-bar network speed stuck at 0 | `mz18x_bpf` | 4.19 kernel + `kver_override` spoofing → BTF load fails → per-UID stats missing | ✅ Fixed and verified |
| Honor of Kings hot-update failure | `mz18x_cdn` | Router DNS resolves to a very slow CDN node, packets truncated → MD5 verification fails | ✅ Fixed and verified, game enters |
| NFC | — | Device has no NFC hardware / kernel has no NFC subsystem | ❌ Not fixable |

> All three fixes touch only `/data/adb/modules` and runtime `iptables`; **no partition is modified**.
> Rollback = delete the corresponding module directory + reboot.

---

## Repository Layout

```
Meizu-18X-GSI-Guide/
├── README.md                       English version (primary, this file)
├── README.zh-CN.md                 Simplified Chinese version
├── CHANGELOG.md                    Change log
├── LICENSE                         MIT
├── docs/
│   ├── 00-全过程总结.md             ⭐ Full 16-stage log (commands / output / timings)
│   ├── 01-设备规格与实测数据.md       All getprop / partition table / GPT raw data
│   ├── 02-BL解锁原理与实现.md        frp structure reverse-engineering and code-level notes
│   ├── 03-刷入GSI教程.md            Full flashing steps and commands
│   ├── 04-踩坑记录.md               Every real pitfall hit in this run
│   ├── 05-排错手册.md               Common error reference table
│   ├── 06-开启USB调试与连接ADB.md     ⭐ Correct debugging path on PixelOS + 3 fallback routes
│   ├── 07-PixelOS验收报告.md          ⭐ On-device data: system / unlock / hardware / GMS
│   ├── 08-实机getprop快照.md           ⭐ Raw archive of 747 properties (verifiable item by item)
│   ├── 09-安装谷歌相机.md              ⭐ Installing and tuning GCam on a GSI
│   ├── 10-安装Magisk.md                ⭐ Magisk root (extract boot.img from OTA / flash via fastbootd)
│   └── 11-系统修补记录.md               ⭐ Post-flash fixes: VoLTE / network speed / game CDN / NFC
├── scripts/
│   ├── 00_install-toolchain.cmd/.ps1     Install platform-tools / QPST / drivers
│   ├── 01_check-device.cmd/.ps1          Device check
│   ├── 02_unlock-bl.cmd/.ps1             ⭐ Unlock BL (frp flag method)
│   ├── 03_flash-gsi.cmd/.ps1             ⭐ Flash the GSI
│   ├── 04_install-fastboot-driver.cmd/.ps1  Install/repair the fastboot USB driver
│   ├── 05_download-gsi.ps1               Multi-threaded segmented downloader
│   ├── 06_make-frp-patch.ps1             Generate the frp unlock patch separately
│   ├── 07_backup-userdata.ps1            Back up /data
│   ├── 08_restore-stock-flyme.ps1        Restore official Flyme (two methods)
│   ├── 09_install-gcam.ps1               Install the Google Camera port
│   ├── 10_install-magisk.cmd/.ps1        ⭐ Install Magisk (pure fastbootd route)
│   └── lib/common.ps1                    Shared helper library
├── tools/README.md                 Third-party tool download links and checksums
├── firmware/README.md              How to obtain stock firmware and its checksums
└── assets/README.md                Screenshot checklist and naming conventions
```

---

## External Resources (No Binaries in This Repo; Copyright Belongs to the Original Authors)

| Resource | Source | Notes |
|---|---|---|
| `platform-tools` | https://dl.google.com/android/repository/platform-tools-latest-windows.zip | adb / fastboot |
| QPST 2.7.474 | https://qpsttool.com/wp-content/uploads/QPST_2.7.474.zip | provides `fh_loader.exe` / `QSaharaServer.exe` |
| Qualcomm HS-USB QDLoader 9008 driver | https://qdloader9008.com/qualcomm-qdloader-9008-driver-v1-00-25/ | 9008 EDL driver |
| Google USB driver | https://dl.google.com/android/repository/latest_usb_driver_windows.zip | fastboot interface driver |
| **18X stock firmware** (including programmer) | https://www.needrom.com/download/meizu-18x-m2172-2/ | provides `prog_firehose_ddr.elf` |
| **GSI images** | https://github.com/Doze-off/PixelOS_GSI_treble/releases | PixelOS 16.2 |
| **18X official OTA** | https://www.flyme.com/firmwarelist-190.html | provides `payload.bin` → extract stock `boot.img` (for Magisk) |
| **payload-dumper-go** | https://github.com/ssut/payload-dumper-go/releases | extract a single partition from `payload.bin` |
| **Magisk** | https://github.com/topjohnwu/Magisk/releases | provides `magiskboot` and `boot_patch.sh` |

See [`tools/README.md`](tools/README.md) and [`firmware/README.md`](firmware/README.md) for details.

---

## Core Principles at a Glance

### 1. `frp` Partition Structure

```
Offset 0x00000 - 0x0001F   SHA-256 digest (computed over the whole partition with the digest field zeroed)
Offset 0x00020 - ...        remaining data
Offset 0x7FFFF (last byte)  unlock flag: 0x00 = locked, 0x01 = unlocked
```

Verification (byte-for-byte identical on a real 18X):

```powershell
$b = [IO.File]::ReadAllBytes("frp.bin")
$copy = [byte[]]$b.Clone(); 0..31 | % { $copy[$_] = 0 }
$calc = [SHA256]::Create().ComputeHash($copy)
# $calc is identical to $b[0..31]
```

### 2. Modification Steps

```
① Last byte 0x7FFFF: 0x00 → 0x01
② Zero the digest field 0x00..0x1F
③ Compute SHA-256 over the whole partition (with the digest field zeroed)
④ Write the new digest back to 0x00..0x1F
⑤ Write the frp partition back via 9008 firehose
⑥ fastboot flashing unlock  → confirm on screen
```

### 3. Why the Digest Must Be Recomputed

The `frp` partition carries an integrity check. If only the last byte is changed without recomputing the digest,
the bootloader treats frp as corrupted and ignores the unlock flag — this is the main reason community tutorials fail.

---

## Known Limitations

| Limitation | Notes |
|---|---|
| **Windows only** | Scripts rely on PowerShell + the Windows driver model; Linux/macOS are not adapted (though the principles carry over) |
| **Administrator required** | Installing drivers and writing protected partitions require elevation |
| **Unlocking wipes data** | Unavoidable |
| **GSI camera/fingerprint may degrade** | GSI vs vendor HAL compatibility limits, not a flashing-script issue |
| **NFC unavailable** | Meizu 18X has no NFC hardware, and the kernel has no NFC subsystem; see [`docs/11`](docs/11-系统修补记录.md) §4 |
| **Banking app device attestation** | Some banking apps refuse to run on non-official systems |
| **Warranty voided** | Meizu provides no official BL unlock; third-party unlocking is outside warranty |
| **GSI flashing is not guaranteed** | This method was verified on PixelOS 16.2; other GSI variants may fail due to VNDK mismatch |

---

## Credits and References

- [sukanka/MEIZU16S_unlock_tutorial](https://github.com/sukanka/MEIZU16S_unlock_tutorial) — original FRP-unlock idea
- [elelement/Meizu-M2-ROOT-tips](https://github.com/elelement/Meizu-M2-ROOT-tips) — `unlock_bootloader.sh` revealed the frp digest mechanism
- [alephsecurity — Exploiting Qualcomm EDL Programmers (2)](https://alephsecurity.com/2018/01/22/qualcomm-edl-2/) — devinfo structure and the `0x10`/`0x18` unlock bits
- [AOSP — Generic System Image](https://source.android.com/docs/core/tests/vts/gsi) — official GSI flashing flow
- [AdaUnlocked/2026-All-Brands-Bootloader-Unlock-Status](https://github.com/AdaUnlocked/2026-All-Brands-Bootloader-Unlock-Status) — cross-brand BL status summary
- [Doze-off/PixelOS_GSI_treble](https://github.com/Doze-off/PixelOS_GSI_treble) — PixelOS GSI builds
- [ponces/treble_build_pe](https://github.com/ponces/treble_build_pe) — PixelExperience GSI

---

## Disclaimer

This repository provides **technical research and personal-use guides only**; all risk from any operation is borne by the user.
Flashing carries a risk of bricking — always make a complete backup. Meizu stock firmware and GSI images remain the copyright of their respective authors;
this repository does not distribute any third-party binary files and only provides download pointers.

---

**English (primary)** · [简体中文](README.zh-CN.md)
