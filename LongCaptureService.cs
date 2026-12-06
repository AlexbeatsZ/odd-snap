using System.Drawing.Imaging;
using System.Runtime.InteropServices;

namespace LongSnapLite;

internal sealed class LongCaptureService : IDisposable
{
    private readonly NotifyIcon _notification;
    private readonly System.Windows.Forms.Timer _escapeTimer = new() { Interval = 25 };
    private TaskCompletionSource<bool>? _finish;
    private GuideOverlayForm? _guide;
    private bool _busy, _disposed;
    private Task _activeTask = Task.CompletedTask;

    public LongCaptureService(NotifyIcon notification)
    {
        _notification = notification;
        _escapeTimer.Tick += (_, _) =>
        {
            if ((NativeMethods.GetAsyncKeyState((int)Keys.Escape) & 0x8000) != 0) _finish?.TrySetResult(true);
        };
    }
    public Task ToggleCaptureAsync()
    {
        // The shortcut only starts a capture. Esc is the sole completion action.
        if (_busy || _disposed) return Task.CompletedTask;
        _busy = true;
        _activeTask = RunAsync();
        return _activeTask;
    }
    public async Task FinishBeforeExitAsync() { _finish?.TrySetResult(true); await _activeTask; }
    private async Task RunAsync()
    {
        try
        {
            using var overlay = new SelectionOverlayForm();
            if (overlay.ShowDialog() != DialogResult.OK || overlay.SelectedRectangle is not { } rectangle) return;
            await Task.Delay(100);
            _finish = new TaskCompletionSource<bool>(TaskCreationOptions.RunContinuationsAsynchronously);
            _guide = new GuideOverlayForm(rectangle);
            _guide.Show();
            _escapeTimer.Start();
            // All capture, matching, composition and PNG encoding happen on a worker.
            var finished = _finish;
            var png = await Task.Run(() =>
            {
                using var capture = new ScreenCapture(rectangle);
                using var stitcher = new Stitcher();
                int rejected = 0;
                while (true)
                {
                    var result = stitcher.AppendFrame(capture.Capture());
                    if (result.Status == AppendFrameStatus.MaxHeightReached) break;
                    if (result.Status == AppendFrameStatus.NoReliableOverlap)
                    {
                        if (++rejected == 12) NotifyOnUi("Scroll back slightly", "No reliable overlap. Scroll back until the captured area overlaps, then continue. Esc finishes the screenshot.");
                    }
                    else rejected = 0;
                    if (finished.Task.IsCompleted) break;
                    finished.Task.Wait(120);
                    // Capture once more after Esc so the final visible scroll position is included.
                }
                using var image = stitcher.BuildResult();
                using var stream = new MemoryStream();
                image.Save(stream, ImageFormat.Png);
                return stream.ToArray();
            });
            _escapeTimer.Stop();
            CloseGuide();
            if (_disposed) return;
            var directory = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.MyPictures), "Screenshots");
            Directory.CreateDirectory(directory);
            var path = Path.Combine(directory, $"LongSnap_{DateTime.Now:yyyyMMdd_HHmmss_fff}.png");
            await File.WriteAllBytesAsync(path, png);
            var copied = await CopyAsync(png);
            Notify("Long screenshot saved", copied ? $"{path}\nCopied to clipboard." : $"{path}\nClipboard unavailable; the PNG was saved.");
        }
        catch (Exception error)
        {
            if (!_disposed) MessageBox.Show(error.Message, "LongSnapLite", MessageBoxButtons.OK, MessageBoxIcon.Error);
        }
        finally { _escapeTimer.Stop(); CloseGuide(); _finish = null; _busy = false; }
    }
    private static async Task<bool> CopyAsync(byte[] png)
    {
        for (var attempt = 0; attempt < 5; ++attempt)
        {
            try
            {
                using var stream = new MemoryStream(png);
                using var decoded = Image.FromStream(stream);
                using var bitmap = new Bitmap(decoded);
                using var pngStream = new MemoryStream(png);
                var data = new DataObject();
                data.SetData("PNG", false, pngStream);
                data.SetImage(bitmap);
                Clipboard.SetDataObject(data, true);
                return true;
            }
            catch (ExternalException) { await Task.Delay(80); }
        }
        return false;
    }
    private void NotifyOnUi(string title, string message)
    {
        if (_guide is { IsDisposed: false } guide) guide.BeginInvoke(() => Notify(title, message));
    }
    private void Notify(string title, string message)
    {
        if (!_disposed && _notification.Visible) _notification.ShowBalloonTip(3000, title, message, ToolTipIcon.Info);
    }
    private void CloseGuide() { _guide?.Close(); _guide?.Dispose(); _guide = null; }
    public void Dispose() { _disposed = true; _finish?.TrySetResult(true); _escapeTimer.Stop(); CloseGuide(); }
}
internal static partial class NativeMethods
{
    [DllImport("user32.dll")] internal static extern short GetAsyncKeyState(int key);
}
