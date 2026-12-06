// The display-affinity exclusion is retained from the original OddSnap-derived host.
// Original project: https://github.com/jasperdevs/odd-snap (GNU GPL v3).
using System.Runtime.InteropServices;

namespace LongSnapLite;

internal static class CaptureWindowExclusion
{
    public static void Apply(Form form)
    {
        if (!form.IsDisposed && form.IsHandleCreated)
            NativeMethods.SetWindowDisplayAffinity(form.Handle, 0x11); // WDA_EXCLUDEFROMCAPTURE
    }
}
internal static partial class NativeMethods
{
    internal const uint SWP_NOACTIVATE = 0x0010;
    internal static readonly IntPtr HWND_TOPMOST = new(-1);
    [DllImport("user32.dll")]
    [return: MarshalAs(UnmanagedType.Bool)]
    internal static extern bool SetWindowDisplayAffinity(IntPtr window, uint affinity);
    [DllImport("user32.dll")]
    [return: MarshalAs(UnmanagedType.Bool)]
    internal static extern bool SetWindowPos(IntPtr window, IntPtr after, int x, int y, int width, int height, uint flags);
}
