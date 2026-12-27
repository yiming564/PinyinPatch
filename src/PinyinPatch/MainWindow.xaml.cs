using System.Reflection;
using System.Runtime.InteropServices;
using Microsoft.UI.Windowing;
using Microsoft.UI.Xaml;
using PinyinPatch.Services;
using Windows.Graphics;

namespace PinyinPatch;

public sealed partial class MainWindow : Window
{
    private static readonly string? ProductVersion = Assembly.GetExecutingAssembly()
        .GetCustomAttribute<AssemblyInformationalVersionAttribute>()?.InformationalVersion;
    private static readonly string VersionText = ProductVersion switch
    {
        null or "Unreleased" => "开发版",
        var version => $"版本 {version}"
    };

    private StartupState? startup;
    private RunResult? last;
    private bool syncing;
    private bool busy;
    private bool loaded;
    private bool closed;

    public MainWindow()
    {
        InitializeComponent();
        ExtendsContentIntoTitleBar = true;
        SetTitleBar(DragRegion);
        Root.ActualThemeChanged += (_, _) => ApplyCaptionTheme();
        ApplyCaptionTheme();
        AppWindow.SetIcon(Path.Combine(AppContext.BaseDirectory, "Assets", "PinyinPatch.ico"));
        AboutDescription.Text = $"{VersionText}  ·  检查更新  ·  GitHub";
        PositionWindow();
        Activated += async (_, args) =>
        {
            if (loaded && !closed && !busy && args.WindowActivationState != WindowActivationState.Deactivated)
                await RefreshAsync();
        };
        Closed += (_, _) => closed = true;
    }

    private void ApplyCaptionTheme()
    {
        AppWindow.TitleBar.PreferredTheme = Root.ActualTheme == ElementTheme.Dark
            ? TitleBarTheme.Dark : TitleBarTheme.Light;
    }

    [DllImport("user32.dll")]
    private static extern uint GetDpiForWindow(nint window);

    private void PositionWindow()
    {
        var dpi = GetDpiForWindow(WinRT.Interop.WindowNative.GetWindowHandle(this));
        var area = DisplayArea.GetFromWindowId(AppWindow.Id, DisplayAreaFallback.Primary).WorkArea;
        int Pixels(int dip) => (int)Math.Round(dip * (dpi > 0 ? dpi : 96) / 96d);
        int width = Math.Min(Pixels(680), area.Width);
        int height = Math.Min(Pixels(648), area.Height);
#if DEBUG
        if (Environment.GetCommandLineArgs().Contains("--compact")) width = Math.Min(width, Pixels(410));
#endif
        if (AppWindow.Presenter is OverlappedPresenter presenter)
        {
            presenter.PreferredMinimumWidth = Math.Min(Pixels(380), area.Width);
            presenter.PreferredMinimumHeight = Math.Min(Pixels(360), area.Height);
        }
        AppWindow.MoveAndResize(new RectInt32(area.X + (area.Width - width) / 2,
            area.Y + (area.Height - height) / 2, width, height));
    }

    private async void Root_Loaded(object sender, RoutedEventArgs args)
    {
        if (loaded) return;
        loaded = true;
        await RefreshAsync();
    }

    private static Task<StartupState> GetStartupAsync() => Task.Run(() =>
    {
        try { return new StartupTask().Read(); }
        catch (Exception ex) { return new StartupState(TaskHealth.Unavailable, RunText.Error(ex)); }
    });

    private async Task RefreshAsync()
    {
        SetBusy(true);
        try
        {
            var scheduler = GetStartupAsync();
            try
            {
                var result = await CoreClient.ReadLastAsync();
                if (!closed) ShowRun(result);
            }
            catch (Exception ex)
            {
                if (!closed) ShowRun(null, RunText.Error(ex));
            }
            var state = await scheduler;
            if (!closed) ShowStartup(state);
        }
        finally { SetBusy(false); }
    }

    private void ShowStartup(StartupState state)
    {
        startup = state;
        syncing = true;
        StartupToggle.IsOn = state.Enabled;
        syncing = false;
        StartupDescription.Text = state.Health switch
        {
            TaskHealth.Ready => "登录后运行一次，不打开面板。",
            TaskHealth.OtherCopy => "登录任务指向另一份拼好英。可在“运行诊断”中切换。",
            TaskHealth.Absent when !File.Exists(CoreClient.Executable) => "找不到 Core。请重新安装或完整解压便携包。",
            TaskHealth.Absent => "仅当前账户生效，运行后自动退出。",
            TaskHealth.Repairable => "请在“运行诊断”中修复登录任务。",
            TaskHealth.Conflict => state.Detail,
            _ => "无法读取登录任务，请打开“运行诊断”。"
        };
    }

    private void ShowRun(RunResult? result, string? error = null)
    {
        last = result;
        RunProgress.IsActive = false;
        RunLabel.Text = "运行一次";
        RunIcon.Visibility = result == null && error == null ? Visibility.Visible : Visibility.Collapsed;
        SuccessIcon.Visibility = result?.Code == 0 ? Visibility.Visible : Visibility.Collapsed;
        WarningIcon.Visibility = result?.Code > 0 || error != null ? Visibility.Visible : Visibility.Collapsed;
        DetailsButton.Visibility = result == null ? Visibility.Collapsed : Visibility.Visible;
        RunTitle.Text = result?.Code switch
        {
            0 => "上次运行成功",
            null when error != null => "无法读取上次运行结果",
            null => "尚未运行",
            _ => $"上次运行未完成（{result.Code}）"
        };
        RunSubtitle.Text = result != null ? RunText.Summary(result) : error ?? "选中新版微软拼音，点击“运行一次”试试。";
    }

    private void SetBusy(bool value)
    {
        busy = value;
        if (closed) return;
        RunButton.IsEnabled = DiagnosticsButton.IsEnabled = AboutButton.IsEnabled = DetailsButton.IsEnabled = !busy;
        StartupToggle.IsEnabled = !busy && startup?.CanChange == true &&
                                 (startup.Enabled || File.Exists(CoreClient.Executable));
    }

    private void Warn(string message)
    {
        Notice.Message = message;
        Notice.IsOpen = true;
    }

    private async void Run_Click(object sender, RoutedEventArgs args)
    {
        if (busy) return;
        SetBusy(true);
        Notice.IsOpen = false;
        RunIcon.Visibility = SuccessIcon.Visibility = WarningIcon.Visibility = DetailsButton.Visibility = Visibility.Collapsed;
        RunTitle.Text = "正在初始化微软拼音";
        RunSubtitle.Text = "请松开修饰键和鼠标按钮，稍后会自动恢复输入。";
        RunLabel.Text = "运行中";
        RunProgress.IsActive = true;
        try
        {
            var result = await CoreClient.ExecuteAsync(check: false);
            if (closed) return;
            if (result.Code == 3) ShowRun(last);
            else ShowRun(result);
            if (result.Code != 0) Warn(RunText.Reason(result.Code));
            else if (!result.Saved) Warn("运行成功，但未能保存结果。请检查本地数据目录的写入权限。");
        }
        catch (Exception ex)
        {
            if (!closed)
            {
                ShowRun(last);
                Warn(RunText.Error(ex));
            }
        }
        finally { SetBusy(false); }
    }

    private async void Startup_Toggled(object sender, RoutedEventArgs args)
    {
        if (syncing || busy || !loaded) return;
        await ChangeStartupAsync(StartupToggle.IsOn);
    }

    private async Task ChangeStartupAsync(bool enable, string? switchFrom = null)
    {
        SetBusy(true);
        Notice.IsOpen = false;
        try
        {
            var state = await Task.Run(() => new StartupTask().SetEnabled(enable, switchFrom));
            if (closed) return;
            ShowStartup(state);
            if (state.Health != (enable ? TaskHealth.Ready : TaskHealth.Absent)) Warn(state.Detail);
        }
        catch (Exception ex)
        {
            var state = await GetStartupAsync();
            if (closed) return;
            ShowStartup(state);
            Warn(RunText.Error(ex));
        }
        finally { SetBusy(false); }
    }
}
