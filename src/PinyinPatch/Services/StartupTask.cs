using System.Security.Principal;

namespace PinyinPatch.Services;

// Keep all Scheduler COM objects on the calling worker. Never cache them on the UI thread.
internal sealed class StartupTask
{
    private const int Create = 2;
    private const int Update = 4;
    private const int InteractiveToken = 3;
    private const int Running = 4;
    private const int NotRun = 0x41303;

    private readonly LogonDefinition definition;
    private readonly string command;
    private readonly string name;

    public StartupTask(string? executable = null, string? testSuffix = null)
    {
        using var user = WindowsIdentity.GetCurrent();
        command = executable ?? CoreClient.Executable;
        definition = new(user.User!.Value, user.Name, command);
        name = definition.Name + testSuffix;
    }

    private static dynamic OpenFolder()
    {
        var type = Type.GetTypeFromProgID("Schedule.Service", throwOnError: true)!;
        dynamic scheduler = Activator.CreateInstance(type)!;
        scheduler.Connect();
        return scheduler.GetFolder(@"\");
    }

    private StartupState ReadFrom(dynamic folder)
    {
        dynamic task;
        try { task = folder.GetTask(name); }
        catch (Exception e) when (e.HResult == unchecked((int)0x80070002))
        {
            return new(TaskHealth.Absent, "未开启“登录时自动运行”。你仍可在面板中手动运行。");
        }
        StartupState state = definition.Inspect((string)task.Xml, (bool)task.Enabled, File.Exists(command));
        if (state.Health == TaskHealth.Conflict) return state;
        int exit = task.LastTaskResult;
        DateTime last = task.LastRunTime;
        bool ran = exit != NotRun && last.Year >= 2000;
        return state with
        {
            Running = (int)task.State == Running,
            LastRun = ran ? last : null,
            LastExit = ran ? exit : null
        };
    }

    public StartupState Read() => ReadFrom(OpenFolder());

    public StartupState SetEnabled(bool enabled, string? switchFrom = null)
    {
        dynamic folder = OpenFolder();
        StartupState state = ReadFrom(folder);
        // An install and a portable copy share the same task. Require the exact path the user saw.
        if (switchFrom is not null)
        {
            if (!enabled || state.Health != TaskHealth.OtherCopy ||
                !switchFrom.Equals(state.RegisteredCore, StringComparison.OrdinalIgnoreCase)) return state;
        }
        else if (!state.CanChange) return state;
        if (enabled)
        {
            if (!File.Exists(command)) throw new FileNotFoundException("Core not found.", command);
            int mode = state.Health == TaskHealth.Absent ? Create : Update;
            folder.RegisterTask(name, definition.Build(), mode, definition.Sid, null, InteractiveToken, null);
        }
        else if (state.Health != TaskHealth.Absent)
        {
            folder.DeleteTask(name, 0);
        }
        return ReadFrom(folder);
    }
}
