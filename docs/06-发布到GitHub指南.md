# 06 · 发布到 GitHub 指南

> 本仓库已按可公开发布的标准整理完毕：代码 / 文档分离、无第三方二进制、含 LICENSE 与 CHANGELOG。

---

## 1. 发布前自检清单

| # | 项目 | 状态 |
|---|---|---|
| 1 | 全部脚本语法校验通过 | ✅ |
| 2 | `.ps1` 全部 UTF-8 **with BOM** | ✅ |
| 3 | `.cmd` 全部纯 ASCII | ✅ |
| 4 | 脚本文件名全 ASCII | ✅ |
| 5 | 无第三方二进制入库（`.gitignore` 已排除） | ✅ |
| 6 | 含 MIT LICENSE | ✅ |
| 7 | 含中英双语 README | ✅ |
| 8 | 含 CHANGELOG | ✅ |
| 9 | 外部下载链接全部可达 | ✅ |
| 10 | 文档中不含个人设备序列号等隐私 | ✅ |

---

## 2. 建仓步骤

```bash
cd Meizu-18X-GSI-Guide

git init
git add .
git status          # 确认没有 .img / .elf / .bin / .zip 等大文件被 add 进来
git commit -m "feat: Meizu 18X (M2172) free bootloader unlock + GSI flashing guide"
```

### 推送

```bash
# GitHub 上先建一个空仓库（不要勾选 README/.gitignore/LICENSE），然后：
git remote add origin https://github.com/<你的用户名>/Meizu-18X-GSI-Guide.git
git branch -M main
git push -u origin main
```

### 检查大文件是否误入

```bash
# 列出最大的 10 个文件
git ls-files -s | awk '{print $4}' | xargs -I{} du -k {} 2>/dev/null | sort -nr | head -10
```

任何 > 5 MB 的文件都应从仓库移除（保留在本地并由 `.gitignore` 排除）。

---

## 3. 仓库命名与描述

| 项 | 建议值 |
|---|---|
| 名称 | `Meizu-18X-GSI-Guide` |
| Description | `Meizu 18X (M2172) — free bootloader unlock via frp flag + GSI flashing guide (Windows)` |
| Topics | `meizu` `meizu-18x` `m2172` `bootloader-unlock` `gsi` `treble` `pixelos` `android-16` `fastboot` `frp` `qualcomm` `edl-9008` |
| Website | （可选） |

### 建议的 Topics（10 个上限）

```
meizu, meizu-18x, m2172, bootloader-unlock, gsi, treble, fastboot, frp, qualcomm, android
```

---

## 4. 打 Release

```bash
git tag -a v1.0.0 -m "First release: verified Flyme 10.5 -> PixelOS 16.2"
git push origin v1.0.0
```

然后在 GitHub 页面 → `Releases` → `Draft a new release` → 选择 tag `v1.0.0`。

**Release 说明建议：**

```markdown
## Meizu 18X (M2172) — 免费解锁 BL + 刷入类原生 Android

实测路径：Flyme 10.5.0.0A (Android 13) → PixelOS 16.2 (Android 16)

### 亮点
- **完全免费**：不依赖已停服的 meizubl，不花钱
- **纯本地**：9008 EDL + firehose 直读写 frp 分区，全程命令行
- **无需 TWRP**：18X 无 TWRP 适配，本方案按 AOSP 官方 GSI 流程纯 fastboot 完成
- **已验证**：解锁后 4 个标志位全部翻转，GSI 实机启动成功

### 核心发现
魅族 18X 的 frp 分区结构为
`[0x00..0x1F] = SHA256(整分区, 摘要字段置0)`、`[0x7FFFF] = 解锁标志`。
只需置末字节为 0x01 并**重算摘要**，bootloader 即放行解锁。

现有社区教程的机型名单均不含 18X，故普遍认为该机型「无解」。

### 使用
1. `scripts\00_install-toolchain.cmd`
2. `scripts\02_unlock-bl.cmd`
3. `scripts\03_flash-gsi.cmd`

⚠️ 解锁会清空所有数据，务必先跑 `scripts\07_backup-userdata.ps1`。
```

---

## 5. 后续可补充的内容

| 优先级 | 内容 | 说明 |
|---|---|---|
| ⭐⭐⭐ | 截图 | `assets/` 放解锁确认界面、fastbootd 输出、PixelOS 桌面 |
| ⭐⭐⭐ | `docs/07-实机刷写日志.md` | 完整命令输出流水账，可信度最高 |
| ⭐⭐ | 视频 | YouTube/B 站刷机全过程录屏，README 顶部嵌入 |
| ⭐⭐ | 更多机型 | frp 摘要算法可能通用，可加 `supported_devices.md` |
| ⭐ | Linux/macOS 版脚本 | `adb`/`fastboot`/`fh_loader` 都有 Linux 版，原理完全一致 |
| ⭐ | `docs/08-常见GSI镜像对比.md` | 各 GSI 在 18X 上的实际兼容性测试矩阵 |
| ☆ | CI | GitHub Actions 跑 PowerShell 语法校验 + 链接检查 |
| ☆ | Magisk 自动打补丁脚本 | 调用 Magisk APK 的 CLI 批处理 |

---

## 6. 推广渠道

| 平台 | 说明 |
|---|---|
| XDA | `[ROM][UNOFFICIAL] PixelOS GSI for Meizu 18X` 帖 |
| 酷安 | 「魅族 18X 类原生」相关话题 |
| 吾爱破解 | 逆向 / 刷机 版块 |
| 4pda | 俄罗斯社区，对 frp 类技术细节接受度高 |
| Reddit | r/AndroidQuestions、r/GSIHacks |

> 建议在帖子里**强调"免费、本地、可复现"** —— 这是与现有付费解锁教程最大的差异点。

---

## 7. 合规提醒

| 事项 | 说明 |
|---|---|
| **不分发原厂固件** | 魅族版权；仓库只给 needrom 下载指引 |
| **不分发 GSI 镜像** | PixelOS / PixelExperience 作者版权；仓库只给 release 链接 |
| **不分发 Qualcomm 工具** | QPST 版权归 Qualcomm；脚本自动下载官方包 |
| **不承诺 100% 成功** | 变砖风险自负，README 顶部保留免责声明 |
| **保留 LICENSE** | MIT |
| **标注致敬来源** | sukanka / alephsecurity / AOSP / ponces / Doze-off 等（README 已有） |

---

## 8. 一键打包脚本

发布前跑一次，确保 zip 内容与仓库一致：

```powershell
$Proj = "D:\path\to\Meizu-18X-GSI-Guide"
$zip  = "D:\path\to\Meizu-18X-GSI-Guide.zip"
Remove-Item $zip -Force -ErrorAction SilentlyContinue
Compress-Archive -Path "$Proj\*" -DestinationPath $zip -Force
Get-Item $zip | Select-Object Name,@{n='MB';e={[math]::Round($_.Length/1MB,2)}}
```

> 仓库 zip 里会包含 `firmware/` 下的本地素材（已 `.gitignore` 排除，但仍会进 zip）。
> 若要发布纯净 zip，先清空 `firmware/` 下的 `.bin` / `.elf` 文件。
