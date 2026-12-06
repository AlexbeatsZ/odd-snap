using System.Drawing.Imaging;
using System.Runtime.InteropServices;

namespace LongSnapLite;

// Owned by the capture worker. The bitmap and desktop DC are reused for the entire session.
internal sealed class ScreenCapture : IDisposable
{
    private readonly Rectangle _rectangle;
    private readonly Bitmap _bitmap;
    private readonly Graphics _graphics;
    private readonly IntPtr _desktop;
    public ScreenCapture(Rectangle rectangle)
    {
        _rectangle = rectangle;
        _bitmap = new Bitmap(rectangle.Width, rectangle.Height, PixelFormat.Format32bppRgb);
        _graphics = Graphics.FromImage(_bitmap);
        _desktop = NativeMethods.GetDC(IntPtr.Zero);
        if (_desktop == IntPtr.Zero) { _graphics.Dispose(); _bitmap.Dispose(); throw new InvalidOperationException("The desktop is unavailable."); }
    }
    public Bitmap Capture()
    {
        var destination = _graphics.GetHdc();
        try
        {
            if (!NativeMethods.BitBlt(destination, 0, 0, _rectangle.Width, _rectangle.Height,
                _desktop, _rectangle.X, _rectangle.Y, 0x00CC0020 | 0x40000000))
                throw new System.ComponentModel.Win32Exception(Marshal.GetLastWin32Error(), "Screen capture failed.");
        }
        finally { _graphics.ReleaseHdc(destination); }
        return _bitmap;
    }
    public void Dispose() { NativeMethods.ReleaseDC(IntPtr.Zero, _desktop); _graphics.Dispose(); _bitmap.Dispose(); }
}
internal static partial class NativeMethods
{
    [DllImport("user32.dll")] internal static extern IntPtr GetDC(IntPtr window);
    [DllImport("user32.dll")] internal static extern int ReleaseDC(IntPtr window, IntPtr dc);
    [DllImport("gdi32.dll", SetLastError = true)]
    [return: MarshalAs(UnmanagedType.Bool)]
    internal static extern bool BitBlt(IntPtr destination, int x, int y, int width, int height, IntPtr source, int sourceX, int sourceY, int operation);
}
