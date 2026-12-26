# 更新日志

## Unreleased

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
