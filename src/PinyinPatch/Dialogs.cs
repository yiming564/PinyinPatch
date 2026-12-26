using System.Net;
using System.Text.Json;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Automation;
using Microsoft.UI.Xaml.Automation.Peers;
using Microsoft.UI.Xaml.Controls;
using PinyinPatch.Services;
using Windows.ApplicationModel.DataTransfer;

namespace PinyinPatch;

public sealed partial class MainWindow
{
    private ContentDialog Dialog(string title, StackPanel body) => new()
    {
        XamlRoot = Root.XamlRoot,
        RequestedTheme = Root.ActualTheme,
        Title = title,
        Content = body,
        CloseButtonText = "关闭",
        DefaultButton = ContentDialogButton.Close
    };

    private static void Section(StackPanel body, string heading, string text)
    {
        var section = new StackPanel { Spacing = 4 };
        section.Children.Add(new TextBlock
        {
            Text = heading,
            Style = (Style)Application.Current.Resources["BodyStrongTextBlockStyle"],
            TextWrapping = TextWrapping.Wrap
        });
        section.Children.Add(new TextBlock
        {
            Text = text,
            Style = (Style)Application.Current.Resources["SecondaryText"],
            IsTextSelectionEnabled = true
        });
        body.Children.Add(section);
    }

    private async void Details_Click(object sender, RoutedEventArgs args)
    {
        if (last is not { } run || busy) return;
        SetBusy(true);
        try
        {
            var body = new StackPanel { Spacing = 16 };
            Section(body, RunText.Source(run), $"{run.FinishedUtc.LocalDateTime:yyyy-MM-dd HH:mm:ss}  ·  " +
                $"共 {RunText.Duration(run.DurationMs)}，操作耗时 {RunText.Duration(run.ActiveMs)}");
            Section(body, "输入模式", $"{RunText.Mode(run.ModeBefore)}  →  {RunText.Mode(run.ModeAfter)}");
            Section(body, "任务视图", $"{(run.NameVerified ? "桌面名称未变" : "未确认桌面名称")}，" +
                (run.ViewClosed ? "已退出任务视图。" : "未确认任务视图是否关闭。"));
            Section(body, $"退出码 {run.Code}  ·  {run.Stage}", run.Code == 0
                ? "已验证输入模式切换。可在两个应用中分别切到中、英文，再快速切换窗口检查效果。"
                : RunText.Reason(run.Code));
            await Dialog("最近运行详情", body).ShowAsync();
        }
        catch (Exception ex) { if (!closed) Warn(RunText.Error(ex)); }
        finally { SetBusy(false); }
    }

    private async void Diagnostics_Click(object sender, RoutedEventArgs args)
    {
        if (busy) return;
        SetBusy(true);
        try
        {
            var scheduler = GetStartupAsync();
            string probe;
            try
            {
                var result = await CoreClient.ExecuteAsync(check: true);
                probe = result.Code == 0 ? "Core 可用，交互桌面、资源管理器和微软拼音已就绪。"
                    : $"检查码 {result.Code}。{RunText.Reason(result.Code)}";
            }
            catch (Exception ex) { probe = RunText.Error(ex); }
            var state = await scheduler;
            if (closed) return;
            ShowStartup(state);
            var body = new StackPanel { Spacing = 16 };
            var build = Environment.OSVersion.Version.Build;
            var system = build >= 22000 ? $"Windows 11 (Build {build})" : $"Windows (Build {build})";
            system += $"  ·  x64  ·  {VersionText}";
            Section(body, "运行环境", $"{system}\n{probe}");
            string label = state.Health switch
            {
                TaskHealth.Ready => "配置正确",
                TaskHealth.OtherCopy => "其他位置",
                TaskHealth.Absent => "未启用",
                TaskHealth.Repairable => "需要修复",
                TaskHealth.Conflict => "名称冲突",
                _ => "无法检查"
            };
            Section(body, $"登录任务  ·  {label}", state.Detail);
            if (state.Health is TaskHealth.Ready or TaskHealth.Repairable or TaskHealth.OtherCopy)
                Section(body, "上次调度", RunText.TaskRun(state));
            if (state.RegisteredCore is { } oldPath) Section(body, "登录任务中的 Core", oldPath);
            Section(body, "本程序的 Core", CoreClient.Executable);
            var dialog = Dialog("运行诊断", body);
            if (state.Health == TaskHealth.Repairable && File.Exists(CoreClient.Executable))
                dialog.PrimaryButtonText = "修复并启用";
            if (state.Health == TaskHealth.OtherCopy && File.Exists(CoreClient.Executable))
                dialog.PrimaryButtonText = "切换并启用";
            dialog.SecondaryButtonText = "复制诊断";
            dialog.SecondaryButtonClick += (_, click) =>
            {
                click.Cancel = true;
                var data = new DataPackage();
                // Never copy account names or absolute file paths into a bug report.
                var recent = last is null ? "无" : $"{last.Source}, {last.Stage}, {last.Code}, {last.DurationMs} ms";
                data.SetText($"PinyinPatch  ·  {system}\n{probe}\n登录任务：{label}\n{state.Detail}\n" +
                             $"上次调度：{RunText.TaskRun(state)}\n最近运行：{recent}");
                try
                {
                    Clipboard.SetContent(data);
                    Clipboard.Flush();
                    dialog.SecondaryButtonText = "已复制";
                }
                catch (Exception) { dialog.SecondaryButtonText = "复制失败，重试"; }
            };
            if (await dialog.ShowAsync() == ContentDialogResult.Primary && !closed)
                await ChangeStartupAsync(true, state.RegisteredCore);
        }
        catch (Exception ex) { if (!closed) Warn(RunText.Error(ex)); }
        finally { SetBusy(false); }
    }

    private async void About_Click(object sender, RoutedEventArgs args)
    {
        if (busy) return;
        SetBusy(true);
        try
        {
            var body = new StackPanel { Spacing = 16 };
            Section(body, $"{VersionText}  ·  Windows 11 x64", "在任务视图的桌面重命名框中切换一次微软拼音，" +
                "随后取消重命名。效果取决于系统版本，通常持续到下次重启。");
            Section(body, "本地运行", "仅在初始化期间短暂过滤输入，不记录按键和桌面名称。" +
                "只在本机保存最近一次结果，关闭面板后无需常驻。");
            Section(body, "MIT 许可证", "© 2026 yiming564 和 PinyinPatch 贡献者");
            body.Children.Add(new HyperlinkButton
            {
                Content = "在 GitHub 查看项目和使用说明",
                NavigateUri = new Uri("https://github.com/yiming564/PinyinPatch"),
                Padding = new Thickness(0, 4, 0, 4)
            });
            var dialog = Dialog("关于 PinyinPatch", body);
            dialog.PrimaryButtonText = "检查更新";
            var status = new TextBlock
            {
                Text = "仅在检查更新时连接 GitHub，不会自动下载或安装。",
                Style = (Style)Application.Current.Resources["SecondaryText"]
            };
            AutomationProperties.SetLiveSetting(status, AutomationLiveSetting.Polite);
            var progress = new ProgressBar { IsIndeterminate = true, Visibility = Visibility.Collapsed };
            var release = new HyperlinkButton
            {
                Content = "查看发布页",
                Padding = new Thickness(0, 2, 0, 2),
                Visibility = Visibility.Collapsed
            };
            var updates = new StackPanel { Spacing = 6 };
            updates.Children.Add(progress);
            updates.Children.Add(status);
            updates.Children.Add(release);
            body.Children.Add(updates);

            using var lifetime = new CancellationTokenSource();
            void CancelCheck(object sender, WindowEventArgs args) => lifetime.Cancel();
            Closed += CancelCheck;
            dialog.PrimaryButtonClick += async (_, click) =>
            {
                click.Cancel = true;
                if (!dialog.IsPrimaryButtonEnabled) return;
                dialog.IsPrimaryButtonEnabled = false;
                release.Visibility = Visibility.Collapsed;
                progress.Visibility = Visibility.Visible;
                status.Text = "正在检查 GitHub 最新稳定版…";
                var token = lifetime.Token;
                try
                {
                    var result = await UpdateChecker.CheckAsync(ProductVersion, token);
                    if (token.IsCancellationRequested) return;
                    status.Text = result.Current switch
                    {
                        null => $"GitHub 最新稳定版为 {result.Latest}，当前为开发版。",
                        _ when result.UpdateAvailable => $"发现新版本 {result.Latest}，当前为 {result.Current}。",
                        _ when result.Current == result.Latest => $"已是最新稳定版 {result.Latest}。",
                        _ => $"当前版本高于 GitHub 最新稳定版 {result.Latest}。"
                    };
                    release.NavigateUri = result.ReleasePage;
                    release.Content = result.UpdateAvailable ? "查看更新与下载" : "查看发布说明";
                    release.Visibility = Visibility.Visible;
                }
                catch (Exception ex)
                {
                    if (token.IsCancellationRequested) return;
                    status.Text = ex switch
                    {
                        OperationCanceledException => "检查更新超时，请稍后重试。",
                        HttpRequestException { StatusCode: HttpStatusCode.Forbidden or HttpStatusCode.TooManyRequests }
                            => "GitHub 暂时限制了访问，请稍后重试。",
                        JsonException or InvalidDataException => "无法核实发布信息，请稍后重试。",
                        _ => "无法检查更新，请检查网络连接后重试。"
                    };
                }
                finally
                {
                    if (!token.IsCancellationRequested)
                    {
                        progress.Visibility = Visibility.Collapsed;
                        dialog.IsPrimaryButtonEnabled = true;
                    }
                }
            };
            try { await dialog.ShowAsync(); }
            finally
            {
                Closed -= CancelCheck;
                lifetime.Cancel();
            }
        }
        catch (Exception ex) { if (!closed) Warn(RunText.Error(ex)); }
        finally { SetBusy(false); }
    }
}
