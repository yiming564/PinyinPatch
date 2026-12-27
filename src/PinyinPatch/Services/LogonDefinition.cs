using System.Xml;
using System.Xml.Linq;

namespace PinyinPatch.Services;

internal enum TaskHealth { Absent, Ready, OtherCopy, Repairable, Conflict, Unavailable }

internal sealed record StartupState(TaskHealth Health, string Detail, bool Enabled = false,
    DateTime? LastRun = null, int? LastExit = null, bool Running = false, string? RegisteredCore = null)
{
    public bool CanChange => Health is TaskHealth.Absent or TaskHealth.Ready or TaskHealth.Repairable;
}

internal sealed class LogonDefinition(string sid, string account, string executable)
{
    private static readonly XNamespace Ns = "http://schemas.microsoft.com/windows/2004/02/mit/task";
    private const string Source = "https://github.com/yiming564/PinyinPatch";

    public string Sid => sid;
    public string Name => $"PinyinPatch-{sid}";

    public string Build()
    {
        // XElement escapes paths containing '&' or other XML metacharacters.
        var task = new XElement(Ns + "Task", new XAttribute("version", "1.3"),
            new XElement(Ns + "RegistrationInfo",
                new XElement(Ns + "Author", "PinyinPatch"),
                new XElement(Ns + "Source", Source),
                new XElement(Ns + "Description", "登录 Windows 时初始化微软拼音，完成后立即退出。")),
            new XElement(Ns + "Triggers", new XElement(Ns + "LogonTrigger",
                new XElement(Ns + "Enabled", true),
                new XElement(Ns + "UserId", sid),
                new XElement(Ns + "Delay", "PT0S"))),
            new XElement(Ns + "Principals", new XElement(Ns + "Principal", new XAttribute("id", "User"),
                new XElement(Ns + "UserId", sid),
                new XElement(Ns + "LogonType", "InteractiveToken"),
                new XElement(Ns + "RunLevel", "LeastPrivilege"))),
            new XElement(Ns + "Settings",
                new XElement(Ns + "MultipleInstancesPolicy", "IgnoreNew"),
                new XElement(Ns + "DisallowStartIfOnBatteries", false),
                new XElement(Ns + "StopIfGoingOnBatteries", false),
                new XElement(Ns + "AllowStartOnDemand", true),
                new XElement(Ns + "Enabled", true),
                new XElement(Ns + "RunOnlyIfIdle", false),
                new XElement(Ns + "ExecutionTimeLimit", "PT0S"),
                new XElement(Ns + "Priority", 4)),
            new XElement(Ns + "Actions", new XAttribute("Context", "User"),
                new XElement(Ns + "Exec",
                    new XElement(Ns + "Command", executable),
                    new XElement(Ns + "Arguments", "--logon"))));
        return task.ToString(SaveOptions.DisableFormatting);
    }

    private bool CurrentUser(string? value) =>
        sid.Equals(value, StringComparison.OrdinalIgnoreCase) || account.Equals(value, StringComparison.OrdinalIgnoreCase);

    private static bool Zero(string? duration)
    {
        if (duration is null) return false;
        try { return XmlConvert.ToTimeSpan(duration) == TimeSpan.Zero; }
        catch (FormatException) { return false; }
        catch (OverflowException) { return false; }
    }

    public StartupState Inspect(string xml, bool enabled, bool coreExists)
    {
        var task = XElement.Parse(xml);
        var principals = task.Element(Ns + "Principals");
        var principal = principals?.Element(Ns + "Principal");
        if (task.Name != Ns + "Task" ||
            task.Element(Ns + "RegistrationInfo")?.Element(Ns + "Source")?.Value != Source ||
            principals?.Elements().Count() != 1 || principal is null ||
            !CurrentUser(principal.Element(Ns + "UserId")?.Value))
            return new(TaskHealth.Conflict, "同名任务的来源或账户不匹配。为保护已有配置，未对它做任何更改。");

        StartupState Repair(string reason) => new(TaskHealth.Repairable, reason, enabled);
        var actions = task.Element(Ns + "Actions");
        var command = actions?.Element(Ns + "Exec");
        var registered = command?.Element(Ns + "Command")?.Value;
        // Do not probe the old path. It may refer to removable or network storage.
        if (actions?.Elements().Count() == 1 && registered is not null &&
            !executable.Equals(registered, StringComparison.OrdinalIgnoreCase) &&
            string.Equals(Path.GetFileName(registered), "PinyinPatch.Core.exe", StringComparison.OrdinalIgnoreCase))
            return new(TaskHealth.OtherCopy, "登录任务指向另一份拼好英。请核对下方路径，切换后将使用当前面板所在目录的 Core。",
                enabled, RegisteredCore: registered);
        if (!coreExists) return Repair("当前目录缺少 Core，请重新安装或解压完整的程序包。");
        if (!enabled) return Repair("登录任务已在任务计划程序中被禁用。");
        if (principal.Element(Ns + "LogonType")?.Value != "InteractiveToken" ||
            principal.Element(Ns + "RunLevel")?.Value is not (null or "LeastPrivilege"))
            return Repair("登录任务应使用当前用户的交互权限。");

        var triggers = task.Element(Ns + "Triggers");
        var trigger = triggers?.Element(Ns + "LogonTrigger");
        if (triggers?.Elements().Count() != 1 || trigger is null ||
            !CurrentUser(trigger.Element(Ns + "UserId")?.Value) ||
            trigger.Element(Ns + "Enabled")?.Value == "false" ||
            !Zero(trigger.Element(Ns + "Delay")?.Value ?? "PT0S") ||
            trigger.Element(Ns + "Repetition") != null || trigger.Element(Ns + "EndBoundary") != null ||
            trigger.Element(Ns + "StartBoundary") != null)
            return Repair("触发条件已改变，应在当前用户登录时立即运行一次。");

        if (actions?.Elements().Count() != 1 || command is null ||
            !executable.Equals(registered, StringComparison.OrdinalIgnoreCase) ||
            command.Element(Ns + "Arguments")?.Value != "--logon" || command.Element(Ns + "WorkingDirectory") != null)
            return Repair("任务的程序路径或参数不匹配，修复后将使用当前目录的 Core。");

        var settings = task.Element(Ns + "Settings");
        string? Get(string key) => settings?.Element(Ns + key)?.Value;
        if (Get("Enabled") == "false" || Get("DisallowStartIfOnBatteries") != "false" ||
            Get("StopIfGoingOnBatteries") != "false" || Get("RunOnlyIfIdle") == "true" ||
            Get("RunOnlyIfNetworkAvailable") == "true" || Get("AllowStartOnDemand") == "false" ||
            Get("MultipleInstancesPolicy") is not (null or "IgnoreNew") || Get("Priority") != "4" ||
            !Zero(Get("ExecutionTimeLimit")))
            return Repair("电源、空闲、执行时限或其他调度条件与预期不符。");
        return new(TaskHealth.Ready, "登录时直接启动 Core，未设置延迟。使用电池时也会运行。", true);
    }
}
