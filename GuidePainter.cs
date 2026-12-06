namespace LongSnapLite;

internal static class GuidePainter
{
    public const int GuideThickness = 3;
    // Snipping Tool style: a crisp solid light edge over the dimmed desktop.
    // Both strokes are strictly outside the captured pixels.
    public static void DrawOutsideGuide(Graphics graphics, Rectangle selection)
    {
        using var shadow = new Pen(Color.FromArgb(150, 0, 0, 0));
        using var edge = new Pen(Color.White);
        graphics.DrawRectangle(shadow, selection.Left - 2, selection.Top - 2, selection.Width + 3, selection.Height + 3);
        graphics.DrawRectangle(edge, selection.Left - 1, selection.Top - 1, selection.Width + 1, selection.Height + 1);
    }
    public static Region BuildOutsideGuideRegion(Rectangle bounds, Rectangle selection)
    {
        selection.Offset(-bounds.X, -bounds.Y);
        var outer = selection; outer.Inflate(GuideThickness, GuideThickness);
        var region = new Region(outer); region.Exclude(selection);
        return region;
    }
}
