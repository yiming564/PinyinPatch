using System.Diagnostics;
using System.Text;
using System.Text.Json;
using System.Text.Json.Serialization;

namespace PinyinPatch.Services;

internal sealed record RunResult(
    int SchemaVersion, string Source, int Code, string Stage, DateTimeOffset FinishedUtc,
    long DurationMs, long ActiveMs, int ModeBefore, int ModeAfter, bool NameVerified, bool ViewClosed, bool Saved)
{
    private static readonly JsonSerializerOptions Options = new()
    {
        PropertyNamingPolicy = JsonNamingPolicy.CamelCase,
        RespectRequiredConstructorParameters = true,
        RespectNullableAnnotations = true
    };

    public static RunResult Parse(string json, int? exitCode = null, bool check = false)
    {
        var data = JsonSerializer.Deserialize<RunResult>(json, Options);
        if (data is not { SchemaVersion: 1, DurationMs: >= 0, ActiveMs: >= 0 } ||
            data.ActiveMs > data.DurationMs || data.FinishedUtc == default ||
            data.Source is not ("manual" or "logon" or "check") ||
            (check != (data.Source == "check")) || data.Code < 0 ||
            (exitCode.HasValue && data.Code != exitCode.Value) ||
            data.Stage.Length is 0 or > 32 || data.Stage.Any(c => !char.IsAsciiLetter(c)))
            throw new InvalidDataException("Invalid Core result.");
        if (data.Code == 0 && (check ? data.Stage != "readiness" :
            data.Stage != "complete" || !data.NameVerified || !data.ViewClosed ||
            (data.ModeBefore, data.ModeAfter) is not ((0, 0x401) or (0x401, 0))))
            throw new InvalidDataException("Incomplete success result.");
        return data;
    }
}

internal static class CoreClient
{
    // The WinUI bundle extracts managed resources to a cache. The scheduled executable
    // must always live beside the original app host, never in that temporary directory.
    private static readonly string InstallDirectory = Path.GetDirectoryName(Environment.ProcessPath)
        ?? AppContext.BaseDirectory;
    public static string Executable => Path.Combine(InstallDirectory, "PinyinPatch.Core.exe");
    public static string ResultPath => Path.Combine(Environment.GetFolderPath(
        Environment.SpecialFolder.LocalApplicationData), "PinyinPatch", "last-run.json");

    public static async Task<RunResult?> ReadLastAsync(string? path = null)
    {
        try
        {
            await using var stream = new FileStream(path ?? ResultPath, FileMode.Open, FileAccess.Read,
                FileShare.ReadWrite | FileShare.Delete, 4096, FileOptions.Asynchronous);
            if (stream.Length > 8192) throw new InvalidDataException("Oversized result file.");
            using var reader = new StreamReader(stream, Encoding.UTF8);
            var result = RunResult.Parse(await reader.ReadToEndAsync().ConfigureAwait(false));
            return result.Saved ? result : throw new InvalidDataException("Not a stored run.");
        }
        catch (Exception ex) when (ex is FileNotFoundException or DirectoryNotFoundException)
        {
            return null;
        }
    }

    public static async Task<RunResult> ExecuteAsync(bool check)
    {
        var start = new ProcessStartInfo(Executable)
        {
            WorkingDirectory = InstallDirectory,
            UseShellExecute = false,
            CreateNoWindow = true,
            RedirectStandardOutput = true,
            StandardOutputEncoding = Encoding.UTF8,
        };
        start.ArgumentList.Add(check ? "--check" : "--run");
        using var process = Process.Start(start) ?? throw new IOException("Unable to launch Core.");
        using var timeout = new CancellationTokenSource();
        if (check) timeout.CancelAfter(TimeSpan.FromSeconds(8));
        try
        {
            var output = process.StandardOutput.ReadToEndAsync(timeout.Token);
            await process.WaitForExitAsync(timeout.Token).ConfigureAwait(false);
            var result = RunResult.Parse(await output.ConfigureAwait(false), process.ExitCode, check);
            if (!check && result.Source != "manual") throw new InvalidDataException("Unexpected result source.");
            return result;
        }
        catch (OperationCanceledException) when (check)
        {
            // Only the read-only probe has a client-side timeout. A real run may be waiting for unlock.
            if (!process.HasExited) process.Kill();
            throw new TimeoutException("The Core probe did not respond.");
        }
    }
}
