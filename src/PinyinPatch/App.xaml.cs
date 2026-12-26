using Microsoft.UI.Xaml;

namespace PinyinPatch;

public partial class App : Application
{
    private Window? window;

    public App()
    {
        InitializeComponent();
#if DEBUG
        // Preview themes without modifying the workstation's personalization settings.
        if (Environment.GetCommandLineArgs().Contains("--dark")) RequestedTheme = ApplicationTheme.Dark;
        if (Environment.GetCommandLineArgs().Contains("--light")) RequestedTheme = ApplicationTheme.Light;
#endif
    }

    protected override void OnLaunched(LaunchActivatedEventArgs args)
    {
        window = new MainWindow();
        window.Activate();
    }
}
