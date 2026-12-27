<p align="center">
  <img src="src/PinyinPatch/Assets/Logo.png" width="88" alt="">
</p>

<h1 align="center">拼好英 · PinyinPatch</h1>

<p align="center"><strong>给微软拼音打个补丁，切换窗口不再重置中英文状态。</strong></p>
<p align="center">Windows 11 x64 · 登录后运行一次 · 无常驻进程 · MIT</p>
<p align="center">
  <a href="https://github.com/yiming564/PinyinPatch/releases/latest">下载最新版</a> ·
  <a href="#快速开始">快速开始</a> ·
  <a href="docs/troubleshooting.md">故障排查</a>
</p>

写代码时，我经常在 VS Code 和浏览器之间来回切。明明在 VS Code 里按 Shift 切到了英文，去浏览器查个资料，再切回来，微软拼音就把输入状态重置成了中文。**每次都这样。** 回回都得再按一次 Shift，实在让人恼火。于是我写了拼好英。

拼好英在登录后打开任务视图，切换一次微软拼音的中英文模式，随即退出。这样一来，写代码的窗口可以继续用英文，聊天的窗口也能保留中文。通常运行一次就能用到下次重启。

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/panel-dark.png">
    <img src="docs/images/panel-light.png" width="640" alt="拼好英管理面板，显示上次运行结果和实际操作耗时，可手动运行、设置自启动、运行诊断和检查更新">
  </picture>
</p>

## 快速开始

适用于 **Windows 11 x64 和新版微软拼音**。使用日常登录的账户即可，无需管理员权限。

### 选择获取方式

从 [GitHub Releases](https://github.com/yiming564/PinyinPatch/releases/latest) 下载，或[从源码构建](docs/development.md)。以下三种方式任选一种。

| 方式 | 文件或包标识 | 如何启动 |
| --- | --- | --- |
| **安装包** | `PinyinPatch-Setup-v…-win-x64.exe` | 仅为当前用户安装，完成后可直接打开面板 |
| **WinGet** | `yiming564.PinyinPatch` | 社区源收录后可用，安装同一份安装包 |
| **便携版** | `PinyinPatch-v…-win-x64.zip` | 完整解压到固定目录，保留两个 EXE，打开 `PinyinPatch.exe` |

如果只想手动运行或通过脚本调用，可选独立便携包 `PinyinPatch.Core-v…-win-x64.zip`。它不含面板。

**下载安全**　请用发布页的 `SHA256SUMS.txt` [核对文件](docs/development.md#产物与核验)。安装程序和两个 EXE 目前均未签名，Windows 可能提示“无法验证发布者”。如果勾选了“打开此文件前总是询问”，点击“运行”只同意这一次。确认来源可信后，可按[安全警告说明](docs/troubleshooting.md#每次打开都提示无法验证发布者)选择是否记住决定。

**通过 WinGet 安装**　先查询社区源。若还没有匹配项或版本尚未同步，可直接使用发布页的安装包。WinGet 会按清单核对安装包的 SHA-256。

```powershell
winget show --id yiming564.PinyinPatch --exact --source winget
winget install --id yiming564.PinyinPatch --exact --source winget --scope user
```

### 安装选项

首次安装可以选择本地新文件夹或空文件夹。默认位置是 `%LOCALAPPDATA%\Programs\PinyinPatch`。以下三项默认勾选，可分别取消。

- **登录时自动运行**　从下次登录起，运行一次 Core，完成后退出。不会打开面板。
- **桌面快捷方式**　从桌面打开管理面板。
- **开始菜单快捷方式**　在开始菜单中搜索“拼好英”或 `PinyinPatch` 即可打开面板。

升级时会沿用原来的目录和当前设置。已有便携版登录任务时，安装程序会保留它。[命令行安装选项](docs/development.md#安装命令行选项)也适用于静默安装。

从 0.2.0 升级时，如果原来没有开启自启动，也没有桌面快捷方式，这两项会保持关闭。你可以在升级时勾选。

### 第一次运行

1. 切换到新版微软拼音，打开面板，点击 **运行一次**。首次打开面板时会解压自带的运行库。
2. 等任务视图自动关闭。**操作期间的按键和点击会被忽略**，最长 2 秒。
3. 在 VS Code 里切到英文，在浏览器里切到中文。用 Alt+Tab 来回切换，分别打几个字，看看两个窗口是否保留了各自的输入状态。

在面板中可以随时开启或关闭 **登录时自动运行**。便携版需要手动开启。设置完成后直接关闭面板即可，无需常驻托盘。

仅使用 Core 时，双击 `PinyinPatch.Core.exe` 即可执行一次。程序没有控制台窗口，最近一次执行结果保存在 `%LOCALAPPDATA%\PinyinPatch\last-run.json`。命令行参数、JSON 示例和退出码见 [Core 调用约定](docs/core.md)。

## 登录后会发生什么

- 当前用户的登录任务直接启动约 **200 KiB** 的 C++ Core。零触发延时，无需加载 .NET 或 WinUI。实际启动顺序由 Windows 调度。
- 锁屏时等待解锁，按住修饰键或鼠标按钮时等待释放。普通交互桌面、Explorer 和微软拼音就绪后立即继续，无需等待输入空闲。
- 仅在操作期间启用输入过滤，上限为 2 秒。若窗口、焦点或输入法不符合预期，Core 停止操作，只清理能确认属于本次执行的界面。
- 运行成功后，首页显示实际操作耗时。**查看详情** 可核对含等待在内的总耗时、切换前后的输入模式、桌面名称是否保留，以及任务视图是否退出。**运行诊断** 可检查当前环境、登录任务路径和上次调度结果。

实测中，按需触发的登录任务在已就绪的桌面上约半秒完成。这个数字不含开机或等待解锁的时间。[实测环境与记录](docs/plans/pinyinpatch.md)列出了样本和未覆盖的场景。

## 原理与边界

手动做法是 **Win+Tab → Tab → F2 → Shift → Esc → Esc**。Core 通过 Windows UI Automation 定位选中的虚拟桌面，确认重命名框和 IME 归属后，用 `WM_IME_CONTROL` 在 `0` 与 `0x401` 间切换一次，并回读结果。F2 和 Esc 只发给核验过的目标。原桌面名称仅在内存中用于比较。

拼好英自动完成这组操作，不修改微软拼音的文件。任务视图的控件标识和输入法的模式值可能随 Windows 更新改变。**上次运行成功**表示已确认模式切换、桌面名称未变且任务视图已关闭。实际效果请在常用应用中验证。如果操作失败或登录后没有效果，请看[故障排查](docs/troubleshooting.md)。

程序不记录键鼠内容，不上传诊断数据，也不修改输入法默认设置。面板只在你点击“复制诊断”时写入剪贴板。复制内容不含账户名、桌面名称或程序完整路径。

## 更新、移动与移除

打开 **关于拼好英 → 检查更新**，可比较当前版本和 GitHub 最新稳定版，并前往发布页下载。只有主动检查时面板才会查询版本，不发送本地诊断、输入内容或运行记录。关闭对话框可取消查询。Core 从不检查更新。

升级或卸载前，请退出面板并等待 Core 结束。

- **安装版**　运行新版安装包即可升级。若要更换目录，请先在 Windows **设置 → 应用 → 安装的应用** 中卸载再安装。卸载时仅清理属于这份安装的登录任务和快捷方式。
- **WinGet**　社区源收录后，用 `winget upgrade --id yiming564.PinyinPatch --exact --source winget` 升级，或用 `winget uninstall --id yiming564.PinyinPatch --exact --source winget` 卸载。
- **便携版**　更新时一起替换同一版本的全部文件。移除前先在这份面板中关闭登录任务，再删除便携目录。
- **从便携版迁移**　先保留便携版目录，将安装版装到其他位置。打开新面板的 **运行诊断**，核对两份 Core 的路径，选择 **切换并启用**。确认配置正确后再移除旧文件。不同副本共用一个登录任务。

所有版本共用最近一次结果，卸载会保留它。如不需要，可删除 `%LOCALAPPDATA%\PinyinPatch\last-run.json`。关闭登录任务不会撤销本次会话已经完成的初始化。

## 开发与贡献

使用 Visual Studio 的 C++ 桌面工具、Windows SDK、.NET SDK 和 PowerShell 7。按[开发指南](docs/development.md)准备好环境后，在仓库根目录执行以下命令。

```powershell
./eng/Install-InnoSetup.ps1
./eng/Build.ps1 -Target Package
```

生成的程序在 `artifacts/PinyinPatch-win-x64/`，安装程序、两个压缩包与 `SHA256SUMS.txt` 在 `artifacts/packages/`。

如果拼好英让你少按了几次 Shift，欢迎在 [GitHub](https://github.com/yiming564/PinyinPatch) 给项目点个 Star。

[文档地图](docs/README.md) · [架构决策](docs/adrs/README.md) · [更新日志](CHANGELOG.md) · [反馈问题](https://github.com/yiming564/PinyinPatch/issues) · [MIT 许可证](LICENSE)
