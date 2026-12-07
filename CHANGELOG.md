# Changelog

All notable changes to this project are documented here.
鏍煎紡鍙傝€?[Keep a Changelog](https://keepachangelog.com/zh-CN/1.1.0/)銆?
## [1.0.4] - 2026-12-07

### Added

- `docs/10-安装谷歌相机.md` — GCam 在 GSI 上的安装、兼容性实测、Lib Patcher 调优与排错
- `scripts/09_install-gcam.ps1` / `.cmd` — 一键检测相机 HAL 能力 + 下载 + 安装 + 启动验证
  支持 `-Variant MGC/ENG/snap/meitu/aweme` 五种包名、`-Uninstall` 卸载

### Verified

- 本机相机 HAL 实测：`supportedHardwareLevel = 3 (LEVEL_3)`、
  支持 `RAW` / `BURST_CAPTURE` / `MANUAL_SENSOR` / `MANUAL_POST_PROCESSING`
- 主摄实测：4640×3472（64 MP 四合一 → 16.11 MP），物理尺寸 6.496×4.861 mm（1/1.97"），
  f/1.79 / 4.70 mm，与 Samsung ISOCELL GW3 规格吻合
- BSG MGC 9.4.103_V42（minSdk 30 / targetSdk 34）安装成功并成功打开相机：
  `CameraService::connect ... Camera API version 2` +
  `Start camera streaming` + CamX `close() ... success`

### Fixed

- `09_install-gcam.ps1`：`Test-Path $apk -and ...` 缺少括号导致参数绑定异常
- `09_install-gcam.ps1`：`supportedHardwareLevel` 正则未容忍 `[3 ]` 中的空格，
  导致误判为 LEGACY
## [1.0.3] - 2026-12-07

### Added

- `docs/08-PixelOS验收报告.md` — 刷机完成后实机采集的完整验收数据
  （系统身份 / Treble / 解锁判据 / 相机 / 指纹 / 显示 / 存储 / 电池 / GMS / 分区节点映射）
- `docs/09-实机getprop快照.md` — 747 条 getprop 原始存档，可被第三方逐条核验
- `scripts/01_check-device.ps1`：`4/5` 与 `5/5` 改为用 **TEE/Keymaster** 判据判断解锁状态

### Fixed

- `lib/common.ps1`：`Get-Count` 对 `$null` 返回 1 而非 0（导致 `vendor_boot` 误报"存在"）
- `scripts/01_check-device.ps1`：分区表解析丢失分区名（`ls -l` 输出字段数假设错误）
- `scripts/01_check-device.ps1`：`df` 输出被 `/system` 符号链接污染

### Discovered

- **刷入 GSI 后 `ro.boot.flash.locked` 会变回 `1`、`ro.boot.verifiedbootstate` 会变回 `green`**，
  这是魅族 bootloader 的固定上报值，**不代表解锁失效**。
  真实判据在 TEE：`ro.keymaster.xxx.vbmeta_state = unlocked`、
  `ro.keymaster.xxx.verifiedbootstate = orange`。
- 实测分区节点：`frp` = `/dev/block/sda5`、`devinfo` = `/dev/block/sde47`、
  `super` = `/dev/block/sda17`、`userdata` = `/dev/block/sda26`
- 确认 **无 `vendor_boot` 分区**（109 个分区节点中不存在）
## [1.0.2] - 2026-12-07

### Added

- `docs/07-开启USB调试与连接ADB.md` — PixelOS/AOSP 正确开 USB 调试路径 + 3 条备选路线
  （含「开发者选项默认隐藏」这一关键坑）
- `scripts/01_check-device.ps1`：新增 `0/5 USB 接口状态诊断` 段
  —— 不连手机也能从 Windows PnP 节点判断问题在手机端还是电脑端
- `scripts/01_check-device.ps1`：新增 `5/5 GSI 运行状态验证` 段（版本 / Treble / VNDK / GMS 组件）

### Fixed

- 文档中「开启 USB 调试」的路径描述遗漏了**先连点版本号 7 次解锁开发者选项**这一步
- 补全 PixelOS 与原生 Pixel 的菜单位置差异（Android 12+ 在「系统」下，11 及以下在主页底部）
## [1.0.1] - 2026-12-07

### Added

- `docs/00-鍏ㄨ繃绋嬫€荤粨.md` 鈥?16 闃舵瀹屾暣瀹炲綍锛氭瘡姝ョ殑瀹為檯鍛戒护銆佸疄闄呰緭鍑恒€佸疄闄呰€楁椂
- `docs/06-鍙戝竷鍒癎itHub鎸囧崡.md` 鈥?鍙戜粨娴佺▼銆佽嚜妫€娓呭崟銆丷elease 璇存槑妯℃澘銆佹帹骞挎笭閬?- `assets/README.md` 鈥?鎴浘娓呭崟涓庡懡鍚嶈鑼?- `scripts/07_backup-userdata.ps1` 鈥?澶囦唤 / 鎭㈠ /data
- `scripts/08_restore-stock-flyme.ps1` 鈥?鍥為€€瀹樻柟 Flyme锛坒astboot 绾垮埛 / 9008 鍏ㄩ噺绾垮埛锛?
### Fixed

- `lib/common.ps1`锛歚Get-AdbPath` / `Get-FastbootPath` 鍦?`Set-StrictMode` 涓嬪 null 鍙?`.Source` 浼氱‖宕?- `lib/common.ps1`锛氭柊澧?`Wait-Exit`锛堥潪浜や簰鐜鑷姩璺宠繃鏆傚仠锛岄伩鍏嶈嚜鍔ㄥ寲鎵ц鎸傛锛?- `lib/common.ps1`锛氭柊澧?`Get-Count`锛坄Set-StrictMode` 涓嬫爣閲?`.Count` 浼氭姏寮傚父锛?- `02_unlock-bl.ps1`锛歚Write-Info "fmt" -f ...` 鍙傛暟缁戝畾閿欒锛坄-f` 涓嶆槸 `Write-Info` 鐨勫弬鏁帮級
- `06_make-frp-patch.ps1`锛氬樊寮傚瓧鑺傛暟缁熻鍦?StrictMode 涓嬪穿婧?- `01_check-device.ps1`锛歚$names.Count` / `$vendorBoot` 鍦ㄦ爣閲忓満鏅笅宕╂簝
- `03_flash-gsi.ps1`锛歷bmeta 鏀逛负鍦?**fastbootd 鍐呯洿鍒?*锛屼笉鍐?`reboot-bootloader`
  锛堥瓍鏃?bootloader 鏆撮湶鏃犻┍鍔ㄧ殑 `PID_D00D`锛屽洖閫€鍒?bootloader 浼氬鑷村悗缁懡浠ゅ叏閮ㄥけ璐ワ級

## [1.0.0] - 2026-12-07

棣栦釜鍏紑鐗堟湰銆傚熀浜庡榄呮棌 18X (M2172) 鐨勫疄鏈洪€嗗悜锛屽畬鏁存墦閫氬厤璐硅В閿佷笌 GSI 鍒锋満娴佺▼銆?
### Added

- `scripts/00_install-toolchain.ps1` 鈥?涓€閿畨瑁?platform-tools / QPST 2.7.474 / 9008 椹卞姩 / Google fastboot 椹卞姩
- `scripts/01_check-device.ps1` 鈥?璁惧浣撴锛氬睘鎬с€佸垎鍖鸿〃銆佸閲忋€佸埛鏈哄墠缃潯浠跺垽瀹?- `scripts/02_unlock-bl.ps1` 鈥?瀹屾暣瑙ｉ攣閾捐矾锛?008 鈫?dump frp 鈫?鎵撹ˉ涓?鈫?鍐欏洖 鈫?瑙ｉ攣锛?- `scripts/03_flash-gsi.ps1` 鈥?绾?fastboot/fastbootd 鍒峰叆 GSI锛堣吘绌洪棿 鈫?鍐欏叆 鈫?鎿︽暟鎹?鈫?鍏?AVB 鈫?閲嶅惎锛?- `scripts/04_install-fastboot-driver.ps1` 鈥?fastboot USB 椹卞姩瀹夎涓庝慨澶?- `scripts/05_download-gsi.ps1` 鈥?澶氱嚎绋嬪垎娈典笅杞藉櫒锛堢獊鐮?GitHub Release 闄愰€燂級
- `scripts/06_make-frp-patch.ps1` 鈥?鐙珛鐢熸垚 frp 瑙ｉ攣琛ヤ竵锛堝惈鎽樿鑷唇鎬ч獙璇侊級
- `scripts/lib/common.ps1` 鈥?鍏叡鍑芥暟搴?- `docs/01-璁惧瑙勬牸涓庡疄娴嬫暟鎹?md` 鈥?瀹屾暣 getprop / 鍒嗗尯琛?/ GPT / USB 鎺ュ彛鏁版嵁
- `docs/02-BL瑙ｉ攣鍘熺悊涓庡疄鐜?md` 鈥?frp 缁撴瀯鐮磋В杩囩▼涓庡彲澶嶇幇绠楁硶
- `docs/03-鍒峰叆GSI鏁欑▼.md` 鈥?鍒锋満娴佺▼銆侀暅鍍忛€夊瀷銆佽嚜妫€涓庡洖閫€
- `docs/04-韪╁潙璁板綍.md` 鈥?瀹炴垬涓亣鍒扮殑 14 绫荤湡瀹為棶棰樺強瑙ｆ硶
- `docs/05-鎺掗敊鎵嬪唽.md` 鈥?鐥囩姸 鈫?鍘熷洜 鈫?瑙ｅ喅 瀵圭収琛?- `tools/README.md` / `firmware/README.md` 鈥?绗笁鏂硅祫婧愪笅杞芥寚寮曚笌鏍￠獙鍊?
### Key findings

- 榄呮棌 18X 鐨?`frp` 鍒嗗尯缁撴瀯涓猴細`[0x00..0x1F] = SHA256(鏁村垎鍖? 鎽樿瀛楁缃?)`锛宍[0x7FFFF] = 瑙ｉ攣鏍囧織`
- 鍙渶鎶婃湯瀛楄妭缃?`0x01` 骞堕噸绠楁憳瑕侊紝bootloader 鍗虫斁琛岃В閿侊紙`get_unlock_ability` 0 鈫?1锛?- 鐜版湁绀惧尯鏁欑▼锛堝惈 sukanka wiki銆丷OM涔愬洯/鍩哄湴锛夊潎鏈敹褰?18X锛屾晠鏅亶璁や负璇ユ満鍨嬨€屾棤瑙ｃ€?- 鍒?GSI 鏃犻渶 TWRP锛欰OSP 瀹樻柟娴佺▼鏈韩鍗崇函 fastboot
- 鏈満 `/system` 浠?3.17 GB锛岄渶鍏?`delete-logical-partition product_a` / `system_ext_a` 鑵惧嚭绌洪棿

### Verified

- Flyme 10.5.0.0A (Android 13) 鈫?PixelOS 16.2 (Android 16) 瀹炴満鍒峰啓鎴愬姛
- 瑙ｉ攣鍚?4 涓爣蹇椾綅鍏ㄩ儴缈昏浆锛坄flash.locked` / `oem_unlock_allowed` / `bl_unlock` / `meizu.bl_unlock`锛