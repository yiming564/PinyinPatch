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
                $"实际操作 {RunText.Duration(run.ActiveMs)}，含等待共 {RunText.Duration(run.DurationMs)}");
            Section(body, "输入模式", $"{RunText.Mode(run.ModeBefore)}  →  {RunText.Mode(run.ModeAfter)}");
            Section(body, "任务视图", $"{(run.NameVerified ? "桌面名称未变" : "未能核对桌面名称")}，" +
                (run.ViewClosed ? "已退出任务视图。" : "未能确认任务视图是否关闭。"));
            Section(body, $"退出码 {run.Code}  ·  {run.Stage}", run.Code == 0
                ? "已确认输入模式切换成功。试着在两个窗口分别选中文和英文，来回切换，看看各自的状态是否保留。"
                : RunText.Reason(run.Code));
            await Dialog("上次运行详情", body).ShowAsync();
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
                probe = result.Code == 0 ? "Core 运行正常。桌面、资源管理器和微软拼音已就绪。"
                    : $"检查未通过（{result.Code}）。{RunText.Reason(result.Code)}";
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
                TaskHealth.OtherCopy => "使用其他副本",
                TaskHealth.Absent => "未启用",
                TaskHealth.Repairable => "需要修复",
                TaskHealth.Conflict => "名称冲突",
                _ => "无法检查"
            };
            Section(body, $"登录任务  ·  {label}", state.Detail);
            if (state.Health is TaskHealth.Ready or TaskHealth.Repairable or TaskHealth.OtherCopy)
                Section(body, "上次调度", RunText.TaskRun(state));
            if (state.RegisteredCore is { } oldPath) Section(body, "登录时使用的 Core", oldPath);
            Section(body, "当前面板使用的 Core", CoreClient.Executable);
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
                data.SetText($"{Title}  ·  {system}\n{probe}\n登录任务：{label}\n{state.Detail}\n" +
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
            var body = new StackPanel { Spacing = 14 };
            Section(body, $"{VersionText}  ·  Windows 11 x64  ·  MIT 许可证",
                "拼好英通过任务视图切换一次微软拼音的中英文模式，让各个窗口保留自己的输入状态。通常一次就能用到下次重启。");
            Section(body, "贡献者", "yiming564");
            var star = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 8 };
            star.Children.Add(new FontIcon { Glyph = "\uE734", FontSize = 16 });
            star.Children.Add(new TextBlock { Text = "去 GitHub 给拼好英点个 Star" });
            var project = new HyperlinkButton
            {
                Content = star,
                NavigateUri = new Uri("https://github.com/yiming564/PinyinPatch"),
                Padding = new Thickness(0, 6, 0, 6)
            };
            AutomationProperties.SetName(project, "打开拼好英的 GitHub 项目页，给项目点个 Star");
            AutomationProperties.SetAutomationId(project, "GitHubStar");
            body.Children.Add(project);
            var dialog = Dialog(Title, body);
            dialog.PrimaryButtonText = "检查更新";
            var status = new TextBlock
            {
                Text = "只在点击“检查更新”时查询 GitHub，不会自动下载安装包。",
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
                status.Text = "正在查询 GitHub 上的最新稳定版…";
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
