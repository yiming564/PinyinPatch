# 更新日志

## Unreleased

## 0.2.0 - 2026-12-26

PinyinPatch 0.2.0 支持当前用户安装、便携使用和手动检查更新。适用于 Windows 11 x64 和新版微软拼音。

### 下载与使用

| 文件 | 用途 |
| --- | --- |
| `PinyinPatch-Setup-v0.2.0-win-x64.exe` | 简体中文安装包，从开始菜单启动。无需管理员权限，不自动开启登录任务 |
| `PinyinPatch-v0.2.0-win-x64.zip` | 完整便携版，解压后打开 `PinyinPatch.exe` |
| `PinyinPatch.Core-v0.2.0-win-x64.zip` | 独立 Core，适合只需手动执行或脚本调用的用户 |

安装程序和应用均未签名。请对照 `SHA256SUMS.txt` 核对下载文件。Windows 若提示“无法验证发布者”，请先取消并核实来源。保持勾选“打开此文件前总是询问”时，点击“运行”仅同意本次。[查看安全提示说明](https://github.com/yiming564/PinyinPatch/blob/v0.2.0/docs/troubleshooting.md#每次打开都提示无法验证发布者)。

### 新增

- 提供 Windows 11 x64 简体中文安装程序。仅为当前用户安装，可从开始菜单打开、从系统设置卸载。升级保留已有的登录任务。
- 增加 WinGet 多文件清单和安装验证流程。社区源收录后可使用 `winget install --id yiming564.PinyinPatch --exact --source winget --scope user`。若暂时查不到，请下载本页的安装包。
- 在“关于 PinyinPatch”中手动检查 GitHub 最新稳定版，按数字比较版本并查看官方发布说明。检查不会自动下载或安装，登录时不联网。

### 变更

- 从便携版迁移时，在新面板的“运行诊断”中核对两个 Core 路径，选择“切换并启用”。新面板不会通过普通开关移除另一份程序的登录任务。
- 在快速开始、便携包说明和故障排查中解释“打开文件 - 安全警告”，说明如何核验下载文件以及为什么面板和 Core 可能分别询问。

## 0.1.0 - 2026-12-26

PinyinPatch 首个公开版本，适用于 **Windows 11 x64 和新版微软拼音**。用于缓解在编辑器里切到英文、快速切换窗口后又变回中文的问题。登录后初始化一次即可，无需常驻。

### 下载与使用

- **完整便携包** `PinyinPatch-v0.1.0-win-x64.zip`。解压到固定目录，打开 `PinyinPatch.exe`，点击“运行一次”。在两个应用中分别切到中英文，来回切换验证效果。需要自动执行时，再打开“登录时自动运行”。
- **独立 Core 包** `PinyinPatch.Core-v0.1.0-win-x64.zip`。只有原生执行程序和说明文件。可双击执行，也可通过 `--check`、`--run`、`--logon` 调用。
- 下载后可对照 `SHA256SUMS.txt` 核对文件。两个包都未进行代码签名。

### 新增

- 中文 WinUI 3 管理面板，支持深浅色、高 DPI、最近结果、耗时、诊断与登录任务修复。
- 当前用户的零延迟登录任务直接启动 C++ Core，无需加载面板。锁屏时等待解锁，按住修饰键或鼠标按钮时等待释放。
- 在已确认的任务视图中切换一次微软拼音，回读模式，取消重命名并核对桌面名称和退出状态。只保存本机最近一次执行结果。
- 提供开源代码、中文使用与开发文档、非交互测试、可选实机测试及 Windows 构建和发布工作流。

### 使用限制

操作会短暂打开任务视图。输入过滤期间的按键和点击会被丢弃，过滤最长 2 秒。任务视图标识可能随 Windows 更新变化。若手动运行成功但登录任务返回 14，建议在任务栏显示任务视图按钮后重试。

[使用说明](https://github.com/yiming564/PinyinPatch/blob/v0.1.0/README.md) · [故障排查](https://github.com/yiming564/PinyinPatch/blob/v0.1.0/docs/troubleshooting.md) · [Core 协议](https://github.com/yiming564/PinyinPatch/blob/v0.1.0/docs/core.md)
