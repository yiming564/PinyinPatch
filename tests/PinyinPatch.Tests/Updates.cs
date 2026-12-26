using System.Net;
using System.Text.Json;
using PinyinPatch.Services;

internal static partial class Program
{
    private sealed class ReleaseHandler : HttpMessageHandler
    {
        public required Func<CancellationToken, Task<HttpResponseMessage>> Reply { get; set; }

        protected override Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken token)
        {
            Expect(request.Method == HttpMethod.Get &&
                request.RequestUri?.AbsoluteUri == "https://api.github.com/repos/yiming564/PinyinPatch/releases/latest" &&
                request.Headers.Authorization is null && request.Headers.UserAgent.ToString() == "PinyinPatch" &&
                request.Content is null, "Only request the public stable release");
            return Reply(token);
        }
    }

    private static async Task TestUpdates()
    {
        const string json = """
            {"tag_name":"v0.10.1","draft":false,"prerelease":false,"html_url":"https://example.org/"}
            """;
        static Task<HttpResponseMessage> Reply(string body, HttpStatusCode code = HttpStatusCode.OK) =>
            Task.FromResult(new HttpResponseMessage(code) { Content = new StringContent(body) });
        var handler = new ReleaseHandler { Reply = _ => Reply(json) };
        using var client = UpdateChecker.CreateClient(handler);
        Task<ReleaseCheck> Check(string local, CancellationToken token = default) =>
            UpdateChecker.CheckAsync(local, token, client);

        var update = await Check("0.9.12");
        Expect(update.UpdateAvailable && update.Latest == new Version(0, 10, 1), "Numeric comparison");
        Expect(update.ReleasePage.AbsoluteUri == "https://github.com/yiming564/PinyinPatch/releases/tag/v0.10.1",
            "Ignore links from the response");
        Expect(!(await Check("0.10.1")).UpdateAvailable, "Equal release");
        Expect(!(await Check("0.10.2")).UpdateAvailable, "No downgrade");
        Expect((await Check("Unreleased")) is { Current: null, UpdateAvailable: false }, "Development build");

        foreach (var invalid in new[] {
            "null", "{}", "invalid", json.Replace("false", "true"), json.Replace("false", "null"),
            json.Replace("prerelease", "unknown"), json.Replace("draft", "unknown"),
            json.Replace("v0.10.1", "0.10.1"), json.Replace("v0.10.1", "v0.10.1-rc.1"),
            json.Replace("v0.10.1", "v0.10.1.1"), json.Replace("v0.10.1", "v00.10.1"),
            json.Replace("v0.10.1", "v0.10"), json.Replace("v0.10.1", "v1.2.3/other"),
            json.Replace("v0.10.1", "v1.2147483648.3") })
        {
            handler.Reply = _ => Reply(invalid);
            try { await Check("0.1.0"); }
            catch (Exception e) when (e is InvalidDataException or JsonException) { checks++; continue; }
            throw new InvalidOperationException("Accepted an invalid release response.");
        }

        foreach (var code in new[] { HttpStatusCode.Redirect, HttpStatusCode.Forbidden, HttpStatusCode.TooManyRequests })
        {
            handler.Reply = _ => Reply(json, code);
            try { await Check("0.1.0"); }
            catch (HttpRequestException e) when (e.StatusCode == code) { checks++; continue; }
            throw new InvalidOperationException("Accepted a failed release request.");
        }
        handler.Reply = _ => Reply(json + new string(' ', 512 * 1024));
        try { await Check("0.1.0"); throw new InvalidOperationException("Accepted an oversized release."); }
        catch (HttpRequestException) { checks++; }

        handler.Reply = async token =>
        {
            await Task.Delay(Timeout.Infinite, token);
            return await Reply(json);
        };
        using var stop = new CancellationTokenSource();
        var pending = Check("0.1.0", stop.Token);
        stop.Cancel();
        try { await pending; throw new InvalidOperationException("Did not cancel release request."); }
        catch (OperationCanceledException) when (stop.IsCancellationRequested) { checks++; }
    }
}
