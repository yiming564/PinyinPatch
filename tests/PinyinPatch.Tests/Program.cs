using System.Diagnostics;
using System.Security.Principal;
using System.Text.Json;
using System.Xml.Linq;
using PinyinPatch;
using PinyinPatch.Services;

internal static partial class Program
{
    private static int checks;

    private static void Expect(bool condition, string detail)
    {
        if (!condition) throw new InvalidOperationException(detail);
        checks++;
    }

    private static void Invalid(Action test)
    {
        try { test(); }
        catch (Exception e) when (e is JsonException or InvalidDataException)
        {
            checks++;
            return;
        }
        throw new InvalidOperationException("Accepted an invalid run.");
    }

    private static void TestDefinition()
    {
        const string sid = "S-1-5-21-1234-1234-1234-1000";
        const string account = @"MY-PC\my-user";
        const string path = @"C:\Apps & 工具\PinyinPatch.Core.exe";
        var plan = new LogonDefinition(sid, account, path);
        var xml = plan.Build();
        var root = XElement.Parse(xml);
        XNamespace ns = root.Name.Namespace;
        Expect(root.Descendants(ns + "Command").Single().Value == path, "Task path escaping");
        Expect(root.Descendants(ns + "UserId").Count() == 2, "User-scoped task");
        Expect(plan.Inspect(xml, true, true).Health == TaskHealth.Ready, "Baseline");
        Expect(plan.Inspect(xml.Replace(sid, account), true, true).Health == TaskHealth.Ready, "Resolved account");
        Expect(plan.Inspect(xml, false, true).Health == TaskHealth.Repairable, "Disabled task");
        Expect(plan.Inspect(xml, true, false).Health == TaskHealth.Repairable, "Missing executable");
        Expect(!plan.Inspect(xml.Replace(sid, "S-1-5-18"), true, true).CanChange, "Foreign account");
        Expect(!plan.Inspect(xml.Replace("github.com", "example.org"), true, true).CanChange, "Foreign task");
        Expect(new StartupState(TaskHealth.Absent, "").CanChange, "Allow first registration");
        var other = new LogonDefinition(sid, account, @"C:\Installed\PinyinPatch.Core.exe");
        var shared = other.Inspect(xml, true, true);
        Expect(shared is { Health: TaskHealth.OtherCopy, CanChange: false, RegisteredCore: path },
            "Do not take over another installation's logon task");
        Expect(!shared.Detail.Contains(path), "Exclude both paths from copied diagnostics");
        Expect(other.Inspect(xml, false, false).Health == TaskHealth.OtherCopy, "Protect disabled portable tasks");
        Expect(other.Inspect(xml.Replace("github.com", "example.org"), true, true).Health == TaskHealth.Conflict,
            "Ownership check precedes migration");

        void Damaged(Action<XElement> change, string label)
        {
            var altered = new XElement(root);
            change(altered);
            var state = plan.Inspect(altered.ToString(), true, true);
            Expect(state.Health == TaskHealth.Repairable && state.CanChange, label);
        }
        foreach (var (key, value) in new[] {
            ("Delay", "PT1S"), ("UserId", "Other"), ("Enabled", "false"), ("Arguments", "--run"),
            ("Command", "X:\\moved.exe"), ("RunLevel", "HighestAvailable"), ("LogonType", "S4U"),
            ("RunOnlyIfIdle", "true"), ("DisallowStartIfOnBatteries", "true"), ("StopIfGoingOnBatteries", "true"),
            ("ExecutionTimeLimit", "PT1H"), ("ExecutionTimeLimit", "invalid"), ("Priority", "8"),
            ("MultipleInstancesPolicy", "Parallel")
        })
        {
            Damaged(r => r.Descendants(ns + key).First().Value = value, key);
        }
        Damaged(r => r.Element(ns + "Actions")!.Add(new XElement(ns + "Exec")), "Additional action");
        Damaged(r => r.Element(ns + "Triggers")!.Add(new XElement(ns + "BootTrigger")), "Additional trigger");
        Damaged(r => r.Descendants(ns + "Delay").Single().AddAfterSelf(new XElement(ns + "Repetition")),
                "Repetition");
    }

    private static async Task TestResults()
    {
        const string json = """
            {"schemaVersion":1,"source":"manual","code":0,"stage":"complete",
             "finishedUtc":"2026-12-26T09:36:23.046Z","durationMs":472,"activeMs":465,
             "modeBefore":1025,"modeAfter":0,"nameVerified":true,"viewClosed":true,"saved":true}
            """;
        Expect(RunResult.Parse(json, 0).ModeAfter == 0, "English");
        Expect(RunResult.Parse(json.Replace("manual", "logon")).Source == "logon", "Logon");
        var afterUnlock = RunResult.Parse(json) with { Source = "logon", DurationMs = 195000 };
        Expect(RunText.Summary(afterUnlock).EndsWith("实际操作 465 毫秒", StringComparison.Ordinal),
            "A successful logon summary excludes the wait for unlock");
        Expect(RunText.Summary(afterUnlock with { Code = 5, ActiveMs = 0 }).EndsWith("总耗时 3 分 15 秒", StringComparison.Ordinal),
            "An unsuccessful run still shows elapsed time");
        Invalid(() => RunResult.Parse(json, 2));
        Invalid(() => RunResult.Parse(json.Replace("1025", "0")));
        Invalid(() => RunResult.Parse(json.Replace("472", "100")));
        Invalid(() => RunResult.Parse(json.Replace("manual", "unknown")));
        Invalid(() => RunResult.Parse(json.Replace("\"nameVerified\":true", "\"nameVerified\":false")));
        Invalid(() => RunResult.Parse(json.Replace("\"viewClosed\":true", "\"viewClosed\":false")));
        Invalid(() => RunResult.Parse(json.Replace("complete", "cancel")));
        Invalid(() => RunResult.Parse(json.Replace("\"activeMs\":465", "\"activeMs\":-1")));
        Invalid(() => RunResult.Parse(json.Replace("\"modeAfter\":0", "\"modeAfter\":1")));
        Invalid(() => RunResult.Parse(json.Replace("\"schemaVersion\":1", "\"schemaVersion\":2")));
        Invalid(() => RunResult.Parse(json.Replace("\"code\":0,", "")));
        Invalid(() => RunResult.Parse("{"));
        Invalid(() => RunResult.Parse(json, check: true));

        var path = Path.Combine(Path.GetTempPath(), Path.GetRandomFileName());
        try
        {
            Expect(await CoreClient.ReadLastAsync(path) == null, "Missing result");
            await File.WriteAllTextAsync(path, json);
            Expect((await CoreClient.ReadLastAsync(path))?.ActiveMs == 465, "Read result");
            await File.WriteAllTextAsync(path, json.Replace("\"saved\":true", "\"saved\":false"));
            Invalid(() => CoreClient.ReadLastAsync(path).GetAwaiter().GetResult());
            await File.WriteAllTextAsync(path, new string('x', 8193));
            Invalid(() => CoreClient.ReadLastAsync(path).GetAwaiter().GetResult());
        }
        finally { File.Delete(path); }

        var check = await CoreClient.ExecuteAsync(check: true);
        Expect(check.Code is 0 or (>= 4 and <= 10) && !check.Saved, "Read-only Core probe");
        Expect(check.ActiveMs == 0 && check.ModeBefore == -1 && check.ModeAfter == -1 &&
               !check.NameVerified && !check.ViewClosed, "Probe must not report any patch operations");
        var info = new ProcessStartInfo(CoreClient.Executable, "--logon --run")
        {
            UseShellExecute = false,
            RedirectStandardOutput = true
        };
        using var process = Process.Start(info)!;
        var error = await process.StandardOutput.ReadToEndAsync();
        await process.WaitForExitAsync();
        Expect(process.ExitCode == 2 && !RunResult.Parse(error, 2).Saved, "Reject extra arguments");
        using var mutex = new Mutex(false, @"Local\PinyinPatch.Core");
        var busy = await CoreClient.ExecuteAsync(check: false);
        Expect(busy.Code == 3 && !busy.Saved, "Single instance");
        GC.KeepAlive(mutex);
    }

    private static async Task TestScheduler(string command, bool run)
    {
        if (!File.Exists(command) || Path.GetFileName(command) != "PinyinPatch.Core.exe")
            throw new ArgumentException("Specify a built Core executable.");
        var suffix = $"-Test-{Guid.NewGuid():N}";
        var scheduler = new StartupTask(Path.GetFullPath(command), suffix);
        var different = new StartupTask(Path.Combine(Path.GetTempPath(), "Missing.Core.exe"), suffix);
        Expect(scheduler.Read().Health == TaskHealth.Absent, "Fresh task name required");
        try
        {
            var registered = scheduler.SetEnabled(true);
            Console.WriteLine($"Task verification: {registered.Health} {registered.Detail}");
            Expect(registered.Health == TaskHealth.Ready && registered.Enabled, "Register task");
            Expect(different.Read().Health == TaskHealth.OtherCopy, "Do not assume a different copy is broken");
            if (!string.Equals(Path.GetFullPath(command), CoreClient.Executable, StringComparison.OrdinalIgnoreCase))
            {
                var moved = new StartupTask(CoreClient.Executable, suffix);
                var other = moved.Read();
                Expect(other.Health == TaskHealth.OtherCopy, "Detect another copy");
                Expect(moved.SetEnabled(false).Health == TaskHealth.OtherCopy, "Protect another task from deletion");
                Expect(moved.SetEnabled(true).Health == TaskHealth.OtherCopy, "Require an explicit switch");
                Expect(moved.SetEnabled(true, "stale").Health == TaskHealth.OtherCopy, "Reject a stale selection");
                Expect(moved.SetEnabled(true, other.RegisteredCore).Health == TaskHealth.Ready, "Switch to new path");
                var changed = scheduler.Read();
                Expect(changed.Health == TaskHealth.OtherCopy, "Previous path now stale");
                Expect(scheduler.SetEnabled(true, changed.RegisteredCore).Health == TaskHealth.Ready, "Switch back");
            }
            Expect(scheduler.SetEnabled(true).Health == TaskHealth.Ready, "Update task");
            if (run)
            {
                var service = Type.GetTypeFromProgID("Schedule.Service", throwOnError: true)!;
                dynamic connection = Activator.CreateInstance(service)!;
                connection.Connect();
                using var user = WindowsIdentity.GetCurrent();
                string name = $"PinyinPatch-{user.User!.Value}{suffix}";
                dynamic task = connection.GetFolder(@"\").GetTask(name);
                var started = DateTimeOffset.UtcNow;
                task.Run(null);
                var timer = Stopwatch.StartNew();
                StartupState state;
                do
                {
                    await Task.Delay(100);
                    state = scheduler.Read();
                } while ((state.Running || state.LastRun is null) && timer.Elapsed < TimeSpan.FromSeconds(20));
                Console.WriteLine($"Scheduler: running={state.Running} last exit={state.LastExit}");
                Expect(state is { Running: false, LastExit: 0 }, "Task exit code");
                var last = await CoreClient.ReadLastAsync();
                Expect(last is { Code: 0, Source: "logon" } && last.FinishedUtc >= started, "Fresh logon result");
                Console.WriteLine($"Verified --logon in {last!.DurationMs} ms.");
            }
        }
        finally
        {
            if (scheduler.Read().Health == TaskHealth.OtherCopy)
                new StartupTask(CoreClient.Executable, suffix).SetEnabled(false);
            Expect(scheduler.SetEnabled(false).Health == TaskHealth.Absent, "Remove temporary task");
            Console.WriteLine("Removed isolated test task.");
        }
    }

    public static async Task<int> Main(string[] args)
    {
        if (args is ["--scheduler" or "--scheduler-run", var command])
            await TestScheduler(command, args[0] == "--scheduler-run");
        else if (args is ["--check-installer-task", var exe, var suffix] &&
            System.Text.RegularExpressions.Regex.IsMatch(suffix, @"\A-Test-[0-9a-f]{12}\z"))
        {
            // Read exactly what the installer registered through the panel's production code.
            var state = new StartupTask(Path.GetFullPath(exe), suffix).Read();
            Console.WriteLine($"Installer task: {state.Health} {state.Detail}");
            Expect(state is { Health: TaskHealth.Ready, Enabled: true, Running: false }, "Installer task");
        }
        else if (args is ["--check-github"])
        {
            var result = await UpdateChecker.CheckAsync(null, CancellationToken.None);
            Console.WriteLine($"Latest stable release: {result.ReleasePage}");
            return 0;
        }
        else if (args.Length != 0) return 2;
        else
        {
            TestDefinition();
            await TestResults();
            await TestUpdates();
        }
        Console.WriteLine($"PASS: {checks} checks.");
        return 0;
    }
}
