using System.Text.Json;

namespace PinyinPatch.Services;

internal sealed record ReleaseCheck(Version? Current, Version Latest)
{
    public bool UpdateAvailable => Current is not null && Latest > Current;

    // Never follow a URL from the response. Latest is a validated numeric version.
    public Uri ReleasePage => new($"https://github.com/yiming564/PinyinPatch/releases/tag/v{Latest}");
}

internal static class UpdateChecker
{
    private const string Endpoint = "https://api.github.com/repos/yiming564/PinyinPatch/releases/latest";
    private static readonly HttpClient Client = CreateClient(new HttpClientHandler
    {
        AllowAutoRedirect = false,
        UseCookies = false
    });

    internal static HttpClient CreateClient(HttpMessageHandler handler) => new(handler)
    {
        Timeout = TimeSpan.FromSeconds(10),
        MaxResponseContentBufferSize = 512 * 1024
    };

    private static Version? ParseVersion(string? text) =>
        Version.TryParse(text, out var version) && version.Build >= 0 && version.Revision == -1 &&
        version.ToString() == text ? version : null;

    public static async Task<ReleaseCheck> CheckAsync(string? local, CancellationToken token, HttpClient? client = null)
    {
        using var request = new HttpRequestMessage(HttpMethod.Get, Endpoint);
        request.Headers.UserAgent.ParseAdd("PinyinPatch");
        request.Headers.Accept.ParseAdd("application/vnd.github+json");
        using var response = await (client ?? Client).SendAsync(request, token).ConfigureAwait(false);
        response.EnsureSuccessStatusCode();

        var bytes = await response.Content.ReadAsByteArrayAsync(token).ConfigureAwait(false);
        using var document = JsonDocument.Parse(bytes);
        var root = document.RootElement;
        if (root.ValueKind != JsonValueKind.Object ||
            !root.TryGetProperty("draft", out var draft) || draft.ValueKind != JsonValueKind.False ||
            !root.TryGetProperty("prerelease", out var preview) || preview.ValueKind != JsonValueKind.False ||
            !root.TryGetProperty("tag_name", out var tag) || tag.ValueKind != JsonValueKind.String ||
            tag.GetString() is not ['v', .. var number] || ParseVersion(number) is not { } latest)
            throw new InvalidDataException("The response is not a stable PinyinPatch release.");

        return new ReleaseCheck(ParseVersion(local), latest);
    }
}
