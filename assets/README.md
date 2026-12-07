# assets · 截图与媒体

> 建议补充以下截图，README 顶部插入效果最好。

## 需要哪些图

| 文件名 | 内容 | 用在 |
|---|---|---|
| `01-device-info.png` | `fastboot getvar all` 或手机「关于手机」页面 | README 设备规格 |
| `02-unlock-ability-0.png` | 解锁前 `get_unlock_ability: 0` | 文档 02 |
| `03-unlock-ability-1.png` | 解锁后 `get_unlock_ability: 1` | 文档 02 |
| `04-unlock-confirm.png` | 手机屏幕 `UNLOCK THE BOOTLOADER` 确认界面 | README 主图 |
| `05-unlocked-yes.png` | `fastboot getvar unlocked` → `unlocked: yes` | 文档 02 |
| `06-fastbootd.png` | fastbootd 刷 system 进度（`Sending sparse ... 14/14`） | 文档 03 |
| `07-delete-logical.png` | `delete-logical-partition product_a` 成功输出 | 文档 03 |
| `08-pixelos-desktop.png` | PixelOS 桌面 | README 封面 |
| `09-pixelos-about.png` | 关于手机页（显示 PixelOS 16.2） | README |

## 怎么截

```powershell
# PowerShell 全屏截图（Windows 10/11）
Add-Type -AssemblyName System.Windows.Forms,System.Drawing
$b = New-Object System.Drawing.Bitmap([System.Windows.Forms.Screen]::PrimaryScreen.Bounds.Width,
                                      [System.Windows.Forms.Screen]::PrimaryScreen.Bounds.Height)
$g = [System.Drawing.Graphics]::FromImage($b)
$g.CopyFromScreen(0, 0, 0, 0, $b.Size)
$b.Save("$PSScriptRoot\08-pixelos-desktop.png")
```

或者直接用 `Win + Shift + S` 截图后手动保存到本目录。

## 命名规范

- 全部小写 + 连字符
- 带序号前缀，README 里按顺序引用
- PNG 格式，宽度建议 ≤ 1200 px（GitHub 会缩放）
- 每张控制在 500 KB 内

## README 引用示例

```markdown
![解锁确认界面](assets/04-unlock-confirm.png)
![PixelOS 桌面](assets/08-pixelos-desktop.png)
```
