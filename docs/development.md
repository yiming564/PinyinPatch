# 开发指南

先读[产品需求](specs/pinyinpatch.md)、[架构决策](adrs/README.md)和[协作约定](../AGENTS.md)。本项目按 Windows 11 x64 开发与验收。图形操作与登录任务实测需要普通用户的交互式桌面。

## 准备环境

- Visual Studio 2026 或相应 Build Tools，安装“使用 C++ 的桌面开发”、x64 MSVC 工具和 Windows SDK **10.0.26100.0**。本机构建使用 v145，项目选择本机默认工具集，要求支持 C++23。
- x64 .NET SDK **10.0.401**，与 [global.json](../global.json) 一致。使用 Visual Studio 打开面板时建议安装 WinUI 应用开发组件。
- x64 PowerShell **7.2** 或更高版本、Git。首次还原需访问 NuGet。面板包版本由 [packages.lock.json](../src/PinyinPatch/packages.lock.json) 锁定。

在仓库根目录用 `pwsh` 运行以下命令。构建脚本通过 vswhere 寻找 VS 和 MSBuild，无需手动设置开发者命令提示符。

```powershell
dotnet --version
./eng/Build.ps1 -Target Test
./eng/Build.ps1 -Target Package
```

| 命令选项 | 工作内容 |
| --- | --- |
| `-Target Build` | 编译独立 Core，检查二进制架构、子系统和依赖，再编译面板 |
| `-Target Test`（默认） | 额外编译并运行两套测试。不会安装登录任务、拦截输入或打开任务视图 |
| `-Target Package` | 执行 Release 构建和测试，自包含发布面板，组装两个 ZIP，逐项比对文件和校验值 |
| `-Configuration Debug` | 调试配置，可用于 Build 或 Test |
| `-NoRestore` | 仅在本机已成功还原且依赖未变时使用 |

Visual Studio 中打开 [PinyinPatch.slnx](../PinyinPatch.slnx)，选择 x64。调试面板时将 `PinyinPatch` 设为启动项目。直接启动 `PinyinPatch.Core` 会真实执行，调试只读路径时使用 `--check`。单独运行 `dotnet build` 无法完成原生工具链构建。

## 目录与职责

| 入口 | 说明 |
| --- | --- |
| [Core](../src/PinyinPatch.Core/) | `main.cpp` 解析参数、管理会话互斥与等待。`environment.cpp` 检查桌面、Shell 和输入法。`input_guard.cpp` 限制输入过滤时间。`flow.h` 定义执行顺序，`task_view.cpp` 实现 Windows 操作 |
| [面板](../src/PinyinPatch/) | `MainWindow.xaml` 与 `Dialogs.cs` 展示结果和诊断。`Services/CoreClient.cs` 调用 Core 并校验结果，`LogonDefinition.cs` 定义和核对任务，`StartupTask.cs` 封装本机任务计划程序 |
| [原生测试](../tests/PinyinPatch.Core.Tests/) | 模拟时间、桌面及失败步骤，覆盖等待、模式白名单和清理路径。另有显式启用的双进程窗口测试 |
| [托管测试](../tests/PinyinPatch.Tests/) | 直接编译面板服务源码，测试任务 XML 变体、协议、结果文件和 Core 进程。真实注册需要显式参数 |
| [工程脚本](../eng/) | 构建、打包、验证发布和生成图标。图标资源已提交，正常构建不用重画 |

## 产物与核验

- `artifacts/PinyinPatch-win-x64/` 是可直接运行的便携目录。面板附带运行库。Core 在面板文件外独立分发，两个包使用同一份 Core。
- `artifacts/packages/` 含完整包、独立 Core 包和 `SHA256SUMS.txt`。未发布构建没有版本后缀。正式版本由仓库根目录的 `VERSION` 文件统一提供。
- `artifacts/publish/` 是中间输出。打包脚本只选定分发所需的文件，不收录 PDB、开发缓存或测试程序。

下载时可对照同一发布页的校验清单。在包含压缩包和清单的目录运行以下命令，比较文件名对应的 SHA-256 值。

```powershell
Get-FileHash -Algorithm SHA256 -Path ./PinyinPatch*.zip
Get-Content -LiteralPath ./SHA256SUMS.txt
```

## 可选的实机验证

以下命令假定已运行 Release 打包。只读检查会把一行 JSON 重定向到管道。检查环境未就绪时也能返回有效结果，具体见[退出码](core.md#退出码)。

```powershell
$core = (Resolve-Path ./artifacts/PinyinPatch-win-x64/PinyinPatch.Core.exe).Path
$managed = './tests/PinyinPatch.Tests/bin/x64/Release/net10.0-windows/PinyinPatch.Tests.exe'
$native = './tests/PinyinPatch.Core.Tests/bin/x64/Release/PinyinPatch.Core.Tests.exe'
& $core --check | ConvertFrom-Json
$LASTEXITCODE
```

**真实操作会影响当前桌面**。使用空白测试窗口，松开按键和鼠标按钮，确保没有正在编辑的虚拟桌面名称。每次只运行一个命令。

```powershell
& $managed --scheduler $core
& $managed --scheduler-run $core
& $native --window-switch
```

1. `--scheduler` 创建带随机后缀的本用户任务，检查读取、路径变更、修复和删除。`--scheduler-run` 还会要求调度程序立即执行一次 Core，核对调度结果和新的 `logon` 记录。两者均在 `finally` 中清理测试任务。按需触发不能覆盖真实登录时的 Shell 冷启动。
2. `--window-switch` 仅在测试程序自身的两个进程中创建输入框，设定 A 为英文、B 为中文，再往返切换十轮。每次记录聚焦时和约 34 毫秒后的读数。结果 0 表示稳定值符合预期，1 表示存在持续差异，2 表示环境或前台权限不足。即时差异单独计数。Core 本身没有这个采样等待。
3. 使用同一应用组合做运行前后对照。执行成功应满足模式回读正确、名称不变、任务视图关闭、键鼠立即恢复。记录系统版本、输入法选项、是否可见任务视图按钮和最近结果。不要提交含个人窗口的截图。

### 需要单独安排的检查

| 场景 | 验收重点 |
| --- | --- |
| 冷启动、登录、锁屏与解锁 | 在可注销的测试账户启用任务，核对登录时仅启动 Core。锁屏期间不操作，不消耗就绪预算。解锁后尽快执行一次 |
| 持键和安全桌面 | 在测试机上按住 Shift 或鼠标键再启动 Core，确认等待时仍能正常操作，松开后继续。切到安全桌面时不发送消息 |
| Explorer 不可用或焦点改变 | 使用隔离测试环境，确认未向无关应用发键，输入保护会自行解除。记录失败阶段和清理结果 |
| 面板 | 检查系统深浅色、缩放比例、窄窗口、键盘导航和长路径。Debug 面板可用 `--dark --compact` 或 `--light` 预览，不改系统主题 |
| 文件移动、更新与卸载 | 在有空格、中文及 `&` 的路径解压，验证修复后指向当前程序，关闭自启动后任务已移除 |

## 提交改动

修改任务视图兼容性时先检查 [compatibility.h](../src/PinyinPatch.Core/compatibility.h)，不要放宽未知目标的保护条件来使测试通过。涉及 JSON 或退出码时同步更新两端、测试和[协议说明](core.md)。提交前运行适用的自动测试，在[实施记录](plans/pinyinpatch.md)中区分本机结果、模拟场景和未验证项目。版本及推送按[发布约定](releases.md)处理。
