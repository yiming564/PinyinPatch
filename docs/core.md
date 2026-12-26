# Core 调用约定

`PinyinPatch.Core.exe` 是 Windows GUI 子系统的独立程序。只接受以下三种调用，未带参数等同于 `--run`。参数区分大小写，多余或未知参数会被拒绝。

| 参数 | 行为 | 写入最近结果 |
| --- | --- | --- |
| `--check` | 立即检查 Windows、交互桌面、Explorer、输入法与按键状态。不开任务视图，不安装钩子，不写文件 | 否 |
| `--run` | 手动初始化一次。Explorer 和输入法等就绪检查最多重试约 3 秒 | 是 |
| `--logon` | 登录任务入口。上述启动就绪重试预算为 60 秒 | 是 |

首次检查立即进行。两个执行入口都在锁屏、安全桌面、会话非活动时等待，收到会话通知就重查，轮询作为后备。按住修饰键或鼠标按钮时等释放。上述等待不消耗启动预算。没有固定启动延时或空闲要求。登录任务应将执行时限设为 `PT0S`。同一会话只允许一个执行实例，重复运行不覆盖结果。

## 读取结果

用重定向的标准输出读取一行 UTF-8 JSON，并核对进程退出码与 `code` 一致。独立运行时可读 `%LOCALAPPDATA%\PinyinPatch\last-run.json`。结果不会追加历史记录。写入失败时标准输出仍可用，`saved` 为 `false`。示例取自本机实测。

```json
{
  "schemaVersion": 1, "source": "manual", "code": 0, "stage": "complete",
  "finishedUtc": "2026-12-26T09:36:23.046Z", "durationMs": 472, "activeMs": 465,
  "modeBefore": 1025, "modeAfter": 0, "nameVerified": true,
  "viewClosed": true, "saved": true
}
```

- `source` 取 `check`、`manual` 或 `logon`。`finishedUtc` 为 UTC 时间。`durationMs` 从 Core 入口开始计算，包含就绪等待，不含进程加载和结果落盘。`activeMs` 统计实际启用输入过滤的毫秒数，上限 2000，准备阶段的会话检查与退出时的等待不计入其中。
- `modeBefore`、`modeAfter` 使用十进制，`-1` 表示未取得有效读数，`1025` 即 `0x401`。只有 `0` 和 `1025` 之间的切换受支持。`stage` 标记最后一步，清理失败时优先报告清理状态。
- 运行成功需要回读匹配、重命名已取消且名称未变、任务视图已退出。`--check` 成功只表示前置条件满足。两者都不能证明每个应用今后一定保留输入状态。
- 没有原始输入、桌面名称、前台应用标题、用户名或路径。没有网络请求。

## 退出码

| 码 | 含义 |
| --- | --- |
| 0 | 检查或初始化成功 |
| 2 / 3 / 4 | 参数错误 / 已有执行实例或无法取得互斥 / Windows 版本不支持 |
| 5 / 6 / 7 | 无交互桌面 / Explorer 未就绪 / 无法确认微软拼音 |
| 8 / 9 | 修饰键或鼠标按钮按下 / 任务视图或同类 Shell 窗口在前台 |
| 10 / 11 / 12 | COM 或 UIA 初始化失败 / 输入保护失败 / 操作超时 |
| 13 / 14 | 上下文已变 / 无法确认新打开的任务视图 |
| 15 / 16 / 17 | 找不到唯一选中桌面 / 聚焦失败 / 无法确认重命名框 |
| 18 / 19 | 目标 IME 不可用 / 未识别的转换模式 |
| 20 / 21 | 设置模式失败 / 回读不匹配 |
| 22 / 23 / 24 | 无法确认已取消重命名 / 名称不一致 / 无法确认任务视图已关闭 |
| 25 / 26 | 意外错误 / 输入法未打开 |

## 任务视图如何打开

优先在已校验的 Explorer 主任务栏内定位 `TaskViewButton`，确认开关处于关闭状态后调用 UI Automation 的 Toggle 模式。禁用 UIA 的隐式聚焦，仅在目标桌面项已确认时显式聚焦。任务栏无此控件时回退到 ShellExecuteEx 打开同一个 Shell CLSID。一次运行最多请求打开一次，避免延迟到达的第二次切换关掉第一个操作刚打开的视图。

本机直接运行时 Shell CLSID 有效，但任务计划程序在后台调用时曾返回成功却没有出现任务视图。遇到退出码 14，可先在 Windows 设置的“个性化 → 任务栏”中显示任务视图按钮。Core 不会修改用户的任务栏设置。

## 兼容性依据

[兼容性常量](../src/PinyinPatch.Core/compatibility.h)包括 Shell CLSID、窗口类、UIA 标识、微软拼音配置和 IME 子命令。微软列出了[输入配置标识](https://learn.microsoft.com/windows-hardware/manufacture/desktop/default-input-locales-for-windows-language-packs)。[GetActiveProfile](https://learn.microsoft.com/windows/win32/api/msctf/nf-msctf-itfinputprocessorprofilemgr-getactiveprofile) 提供调用方的配置，因此写入前还要比较目标线程键盘布局，排除无法区分的同布局中文输入服务，并确认 [IME 窗口](https://learn.microsoft.com/windows/win32/api/imm/nf-imm-immgetdefaultimewnd)与焦点属于同一 Explorer 进程、线程。

仅在操作时过滤输入，超过两秒回调直接放行并撤钩。若 UIA 提供方仍未返回，另留一秒后由看门线程记录超时并结束本进程。系统仍可能提前移除超时钩子，参见微软的[低级钩子说明](https://learn.microsoft.com/windows/win32/winmsg/lowlevelkeyboardproc)。中途丢失焦点时可能需要用户自行按 Esc。
