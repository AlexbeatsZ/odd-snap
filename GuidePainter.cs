namespace LongSnapLite;

internal static class GuidePainter
{
    public const int GuideThickness = 3;
    // Guide shown while scrolling: a solid white edge with a dark hairline so it reads on any page.
    // Both strokes are strictly outside the captured pixels.
    public static void DrawOutsideGuide(Graphics graphics, Rectangle selection)
    {
        using var shadow = new Pen(Color.FromArgb(150, 0, 0, 0));
        using var edge = new Pen(Color.White);
        graphics.DrawRectangle(shadow, selection.Left - 2, selection.Top - 2, selection.Width + 3, selection.Height + 3);
        graphics.DrawRectangle(edge, selection.Left - 1, selection.Top - 1, selection.Width + 1, selection.Height + 1);
    }
    // Measured from the Windows 11 Snipping Tool: a white dash of 4 DIPs and a gap of 3 DIPs,
    // 1 DIP thick, drawn just outside the selected pixels; gaps show the content beneath.
    public static void DrawSnipBorder(Graphics graphics, Rectangle selection, int dpi)
    {
        if (selection.Width <= 0 || selection.Height <= 0) return;
        var thickness = Math.Max(1, (int)Math.Round(dpi / 96.0));
        using var pen = new Pen(Color.White, thickness) { DashPattern = new[] { 4f, 3f } };
        // Pixel centers sit on integer coordinates, so this centerline puts the stroke exactly on
        // the `thickness` pixels adjacent to the selection, never on captured pixels.
        var offset = (thickness + 1) / 2f;
        graphics.DrawRectangle(pen, selection.Left - offset, selection.Top - offset,
            selection.Width - 1 + 2 * offset, selection.Height - 1 + 2 * offset);
    }
    public static Region BuildOutsideGuideRegion(Rectangle bounds, Rectangle selection)
    {
        selection.Offset(-bounds.X, -bounds.Y);
        var outer = selection; outer.Inflate(GuideThickness, GuideThickness);
        var region = new Region(outer); region.Exclude(selection);
        return region;
    }
}
