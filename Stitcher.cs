using System.Drawing.Imaging;
using System.Runtime.InteropServices;

namespace LongSnapLite;

// The same streaming core is linked into the native AppKit client.
internal sealed class Stitcher : IDisposable
{
    private IntPtr _context;
    private int _width, _frameHeight;
    public int MaxOutputHeight { get; init; } = 50_000;
    public int Height => _context == IntPtr.Zero ? 0 : Core.ls_height(_context);

    public AppendFrameResult AppendFrame(Bitmap frame)
    {
        if (_context == IntPtr.Zero)
        {
            _width = frame.Width; _frameHeight = frame.Height;
            _context = Core.ls_create(frame.Width, frame.Height, MaxOutputHeight, 256UL * 1024 * 1024);
            if (_context == IntPtr.Zero) throw new InvalidOperationException("The capture region is too large. Select a smaller area.");
        }
        if (frame.Width != _width || frame.Height != _frameHeight) throw new InvalidOperationException("The capture size changed during the screenshot.");
        var data = frame.LockBits(new Rectangle(Point.Empty, frame.Size), ImageLockMode.ReadOnly, PixelFormat.Format32bppRgb);
        int before = Height, status;
        try { status = Core.ls_append(_context, data.Scan0, data.Stride); }
        finally { frame.UnlockBits(data); }
        if (status < -1) throw new InvalidOperationException("Could not store the captured frame. Finish this screenshot and select a smaller area.");
        return new AppendFrameResult(status switch
        {
            1 => AppendFrameStatus.Appended,
            0 => AppendFrameStatus.Duplicate,
            2 => AppendFrameStatus.MaxHeightReached,
            _ => AppendFrameStatus.NoReliableOverlap
        }, Height - before);
    }

    public Bitmap BuildResult()
    {
        if (Height <= 0) throw new InvalidOperationException("No screenshot was captured.");
        var image = new Bitmap(_width, Height, PixelFormat.Format32bppRgb);
        var data = image.LockBits(new Rectangle(Point.Empty, image.Size), ImageLockMode.WriteOnly, PixelFormat.Format32bppRgb);
        try
        {
            if (Core.ls_copy(_context, data.Scan0, data.Stride) == 0) throw new InvalidOperationException("Could not compose the screenshot.");
        }
        catch { image.UnlockBits(data); image.Dispose(); throw; }
        image.UnlockBits(data);
        return image;
    }

    public void Dispose()
    {
        if (_context != IntPtr.Zero) Core.ls_destroy(_context);
        _context = IntPtr.Zero;
    }
    private static class Core
    {
        private const string Library = "longsnap-core";
        [DllImport(Library, CallingConvention = CallingConvention.Cdecl)] internal static extern IntPtr ls_create(int width, int height, int maxHeight, ulong maxBytes);
        [DllImport(Library, CallingConvention = CallingConvention.Cdecl)] internal static extern int ls_append(IntPtr context, IntPtr pixels, int stride);
        [DllImport(Library, CallingConvention = CallingConvention.Cdecl)] internal static extern int ls_height(IntPtr context);
        [DllImport(Library, CallingConvention = CallingConvention.Cdecl)] internal static extern int ls_copy(IntPtr context, IntPtr pixels, int stride);
        [DllImport(Library, CallingConvention = CallingConvention.Cdecl)] internal static extern void ls_destroy(IntPtr context);
    }
}
internal readonly record struct AppendFrameResult(AppendFrameStatus Status, int RowsAppended);
internal enum AppendFrameStatus { Appended, Duplicate, NoReliableOverlap, MaxHeightReached }
