using System.Runtime.InteropServices;

namespace LongSnapLite;

internal static class Program
{
    [STAThread]
    private static void Main()
    {
        using var instance = new Mutex(true, "Local\\LongSnapLite", out var firstInstance);
        if (!firstInstance) return;
        NativeMethods.SetProcessDpiAwarenessContext(NativeMethods.DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2);

        Application.EnableVisualStyles();
        Application.SetCompatibleTextRenderingDefault(false);
        Application.SetHighDpiMode(HighDpiMode.PerMonitorV2);
        Application.Run(new LongSnapApplicationContext());
    }
}

internal sealed class LongSnapApplicationContext : ApplicationContext
{
    private readonly HotkeyMessageWindow _hotkeyWindow;
    private readonly LongCaptureService _captureService;
    private readonly NotifyIcon _trayIcon;
    private readonly Icon _applicationIcon;

    public LongSnapApplicationContext()
    {
        var menu = new ContextMenuStrip();
        menu.Items.Add("Exit", null, OnExitRequested);

        _applicationIcon = Icon.ExtractAssociatedIcon(Environment.ProcessPath!)
            ?? (Icon)SystemIcons.Application.Clone();
        _trayIcon = new NotifyIcon
        {
            Icon = _applicationIcon,
            Text = "LongSnapLite",
            ContextMenuStrip = menu,
            Visible = true
        };

        _captureService = new LongCaptureService(_trayIcon);
        _hotkeyWindow = new HotkeyMessageWindow();
        _hotkeyWindow.HotkeyPressed += OnHotkeyPressed;
        _hotkeyWindow.Register();
    }

    private async void OnExitRequested(object? sender, EventArgs e)
    {
        await _captureService.FinishBeforeExitAsync();
        ExitThread();
    }

    private async void OnHotkeyPressed(object? sender, EventArgs e)
    {
        await _captureService.ToggleCaptureAsync();
    }

    protected override void ExitThreadCore()
    {
        _captureService.Dispose();
        _trayIcon.Visible = false;
        _trayIcon.Dispose();
        _applicationIcon.Dispose();
        _hotkeyWindow.HotkeyPressed -= OnHotkeyPressed;
        _hotkeyWindow.Dispose();
        base.ExitThreadCore();
    }
}

internal static partial class NativeMethods
{
    internal static readonly IntPtr DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2 = new(-4);

    [DllImport("user32.dll")]
    [return: MarshalAs(UnmanagedType.Bool)]
    internal static extern bool SetProcessDpiAwarenessContext(IntPtr dpiContext);
}
