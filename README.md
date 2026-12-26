<p align="center">
  <img src="src/PinyinPatch/Assets/Logo.png" width="88" alt="">
</p>

<h1 align="center">PinyinPatch</h1>

<p align="center"><strong>切回编辑器时，让微软拼音记住你刚才选的英文。</strong></p>
<p align="center">Windows 11 x64 · 登录后运行一次 · 无常驻进程 · MIT</p>

在 VS Code 里按 Shift 切到英文，立即 Alt+Tab 到 Chrome，再切回来，输入法有时又变成了中文。PinyinPatch 把一个经实机验证的变通操作做成了小工具。它在任务视图中切换一次微软拼音的中英文模式，确认取消重命名后退出。效果通常持续到下次重启，具体取决于 Windows 版本和应用。

<p align="center">
  <img src="docs/images/panel.jpg" width="584" alt="PinyinPatch 中文管理面板，显示最近一次运行结果及耗时，下方可设置登录任务、运行诊断和查看项目说明">
</p>

## 快速开始

适用于 **Windows 11 x64 和新版微软拼音**。请使用日常登录的普通账户，无需以管理员身份运行。

从 [GitHub Releases 下载最新版本](https://github.com/yiming564/PinyinPatch/releases/latest)，或[从源码构建](docs/development.md)。每次发布都附有 `SHA256SUMS.txt`，可用来[核对下载文件](docs/development.md#产物与核验)。

若 Windows 每次都提示“无法验证发布者”，请先核对来源和校验值，再查看[如何处理“打开文件 - 安全警告”](docs/troubleshooting.md#每次打开都提示无法验证发布者)。面板和 Core 的选择各自生效。

| 选择 | 包含内容 | 适合谁 |
| --- | --- | --- |
| `PinyinPatch-…-win-x64.zip` | 中文面板、独立 Core、许可与说明 | 想直接使用或管理登录任务 |
| `PinyinPatch.Core-…-win-x64.zip` | 独立 Core、许可与说明 | 只需双击运行或自行接入脚本 |

1. 将完整包解压到长期保留的本地目录。让两个 EXE 留在一起，打开 **PinyinPatch.exe**。面板自带运行库，首次启动时会解压到本机缓存。
2. 选择新版微软拼音，点击 **运行一次**。任务视图会短暂出现。操作期间会暂停键鼠输入，**这段时间的按键和点击会被丢弃**，请等任务视图退出后再打字。
3. 在两个应用的输入框里分别切到中文和英文，快速来回切换，检查各自是否保留了原来的状态。
4. 效果符合预期后，可打开 **登录时自动运行**。关闭面板即可，系统托盘里不会留下程序。

仅使用 Core 时，双击 `PinyinPatch.Core.exe` 即可执行一次。程序没有控制台窗口，最近一次执行结果保存在 `%LOCALAPPDATA%\PinyinPatch\last-run.json`。命令行参数、JSON 示例和退出码见 [Core 调用约定](docs/core.md)。

## 登录后会发生什么

- 当前用户的登录任务直接启动约 **200 KiB** 的 C++ Core。零触发延时，无需加载 .NET 或 WinUI。实际启动顺序由 Windows 调度。
- 锁屏时等待解锁，按住修饰键或鼠标按钮时等待释放。普通交互桌面、Explorer 和微软拼音就绪后立即继续，无需等待输入空闲。
- 仅在操作期间启用输入过滤，上限为 2 秒。若窗口、焦点或输入法不符合预期，Core 停止操作，只清理能确认属于本次执行的界面。
- 面板的 **查看详情** 显示切换前后的模式、实际操作耗时、名称和退出检查。**运行诊断** 可单独核对当前环境、任务路径和上次调度结果。

实测中，按需触发的登录任务在已就绪的桌面上约半秒完成。这个数字不含开机或等待解锁的时间。[实测环境与记录](docs/plans/pinyinpatch.md)列出了样本和未覆盖的场景。

## 原理与边界

手动做法是 **Win+Tab → Tab → F2 → Shift → Esc → Esc**。Core 通过 Windows UI Automation 定位选中的虚拟桌面，确认重命名框和 IME 归属后，用 `WM_IME_CONTROL` 在 `0` 与 `0x401` 间切换一次，并回读结果。F2 和 Esc 只发给核验过的目标。原桌面名称仅在内存中用于比较。

任务视图的控件标识和微软拼音的模式值可能随系统更新改变。**初始化成功**表示本次切换、名称和退出检查通过。实际效果仍需在常用应用中验证。遇到失败、卡在任务视图或登录后没有效果，请先看[故障排查](docs/troubleshooting.md)。

程序不记录键鼠内容，不上传诊断数据，也不修改输入法默认设置。面板只在你点击“复制诊断”时写入剪贴板。复制内容不含账户名、桌面名称或程序完整路径。

## 更新、移动与移除

打开 **关于 PinyinPatch → 检查更新**，可比较当前版本和 GitHub 最新稳定版，并打开对应发布页。只有主动检查时面板才向 GitHub 请求版本信息，不发送本地诊断、输入内容或运行记录。关闭对话框可取消查询。Core 从不检查更新。

- **更新**　退出面板，等 Core 运行结束后，用同一版本完整包中的文件一起替换原文件。
- **移动**　在新位置打开面板，选择“运行诊断 → 修复并启用”，核对 Core 路径。未开启自启动时无需修复。
- **移除**　先关闭“登录时自动运行”，退出面板，再删除程序目录。如不需要最近结果，可删除 `%LOCALAPPDATA%\PinyinPatch\last-run.json`。关闭登录任务不会撤销本次会话已经完成的初始化。

## 开发与贡献

使用 Visual Studio 的 C++ 桌面工具、Windows SDK、.NET SDK 和 PowerShell 7。在仓库根目录执行以下命令，完成 x64 构建、测试和打包。

```powershell
./eng/Build.ps1 -Target Package
```

生成的程序在 `artifacts/PinyinPatch-win-x64/`，两个压缩包与 `SHA256SUMS.txt` 在 `artifacts/packages/`。完整环境要求、命令和可选实机测试见[开发指南](docs/development.md)。

[文档地图](docs/README.md) · [架构决策](docs/adrs/README.md) · [更新日志](CHANGELOG.md) · [反馈问题](https://github.com/yiming564/PinyinPatch/issues) · [MIT 许可证](LICENSE)
