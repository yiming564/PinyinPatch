using System.ComponentModel;
using System.Text.Json;
using PinyinPatch.Services;

namespace PinyinPatch;

internal static class RunText
{
    public static string Reason(int code) => code switch
    {
        0 => "检查通过。",
        2 => "参数无效。请确认管理面板和 Core 来自同一程序包。",
        3 => "拼好英正在运行，请等它完成后再查看结果。",
        4 => "请在 Windows 11 x64 上使用。",
        5 => "当前无法操作桌面。请解锁并返回 Windows 桌面后再试。",
        6 => "资源管理器尚未就绪。请等待任务栏恢复响应。",
        7 => "无法确认当前输入法。请切换到新版微软拼音。其他中文输入法若使用相同的键盘布局，也可能造成冲突。",
        8 => "请松开修饰键和鼠标按钮后重试。",
        9 => "请先退出任务视图或其他正在使用的系统切换界面。",
        10 => "无法启动 Windows UI 自动化。请以普通用户身份重新运行。",
        11 => "无法临时暂停键鼠输入，已停止操作。请检查系统策略。",
        12 => "系统响应超时，键鼠输入已恢复。如果任务视图仍然打开，请按 Esc 退出。",
        13 => "操作期间焦点、桌面或窗口发生变化。为避免影响其他窗口，拼好英已停止操作。",
        14 => "无法确认任务视图。请在 Windows 设置的“个性化 → 任务栏”中显示任务视图按钮后重试。",
        15 => "没有找到唯一选中的虚拟桌面。请确认当前桌面可以重命名。",
        16 => "无法聚焦当前虚拟桌面。请关闭遮挡任务视图的窗口后重试。",
        17 => "无法确认重命名框。当前 Windows 版本的任务视图结构可能已改变。",
        18 => "输入法窗口不可用或未响应。请检查新版微软拼音是否正常工作。",
        19 => "无法识别当前输入模式，已保留原设置。请使用新版微软拼音。",
        20 => "输入法没有确认模式切换。请检查微软拼音能否正常切换中英文。",
        21 => "切换后的模式与预期不符。请确认正在使用新版微软拼音。",
        22 => "无法确认重命名已取消。如果编辑框仍然打开，请按 Esc。",
        23 => "虚拟桌面名称与原名称不一致。请在任务视图中手动核对。",
        24 => "无法确认任务视图已关闭。如果仍然打开，请按 Esc 退出。",
        26 => "重命名框中的输入法未打开。请切换到微软拼音后重试。",
        _ => "发生意外错误。请运行诊断，记录错误码和系统版本。"
    };

    public static string Error(Exception ex) => ex switch
    {
        FileNotFoundException or Win32Exception { NativeErrorCode: 2 or 3 } =>
            "找不到 Core。请重新安装或完整解压到同一目录。",
        UnauthorizedAccessException or Win32Exception { NativeErrorCode: 5 } =>
            "当前用户没有访问权限。请检查目录权限和计划任务策略。",
        InvalidDataException or JsonException =>
            "无法验证运行结果。请确认程序文件完整且面板与 Core 版本一致。",
        TimeoutException => "检查超时。请稍后再试。",
        _ => $"操作未完成，请检查程序文件与系统服务（0x{ex.HResult:X8}）。"
    };

    public static string Duration(long ms) => ms switch
    {
        < 1000 => $"{ms} 毫秒",
        < 60000 => $"{ms / 1000d:0.##} 秒",
        _ => $"{ms / 60000} 分 {ms % 60000 / 1000} 秒",
    };

    public static string Source(RunResult result) => result.Source == "logon" ? "登录时自动运行" : "手动运行";

    public static string Summary(RunResult result)
    {
        var local = result.FinishedUtc.LocalDateTime;
        var date = local.Date == DateTime.Today ? $"今天 {local:HH:mm:ss}" : $"{local:yyyy-MM-dd HH:mm:ss}";
        // Logon may include minutes spent waiting for an unlocked desktop.
        var duration = result.Code == 0 ? $"实际操作 {Duration(result.ActiveMs)}" : $"总耗时 {Duration(result.DurationMs)}";
        return $"{date}  ·  {Source(result)}  ·  {duration}";
    }

    public static string Mode(int value) => value switch
    {
        0 => "英文 (0)",
        0x401 => "中文 (0x401)",
        -1 => "未读取",
        _ => $"未知 (0x{value:X})"
    };

    public static string TaskRun(StartupState state)
    {
        if (state.Running) return "登录任务正在运行。";
        if (state.LastRun is null || state.LastExit is null) return "还没有登录任务的运行记录。";
        var code = state.LastExit.Value;
        var status = code == 0 ? "成功" : $"返回 0x{code:X8}";
        return $"{state.LastRun:yyyy-MM-dd HH:mm:ss}  ·  {status}";
    }
}
