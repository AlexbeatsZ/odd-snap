namespace LongSnapLite;

internal sealed class SelectionOverlayForm : Form
{
    private Point _startScreenPoint;
    private Point _currentScreenPoint;
    private bool _dragging;
    private Rectangle _lastSelectionRectangle;
    private readonly Bitmap _desktop;

    public Rectangle? SelectedRectangle { get; private set; }

    public SelectionOverlayForm()
    {
        AutoScaleMode = AutoScaleMode.None;
        Bounds = SystemInformation.VirtualScreen;
        FormBorderStyle = FormBorderStyle.None;
        ShowInTaskbar = false;
        StartPosition = FormStartPosition.Manual;
        TopMost = true;
        BackColor = Color.Black;
        // Freeze the desktop once, then paint the dimming only outside the selection.
        _desktop = new Bitmap(Bounds.Width, Bounds.Height);
        using (var graphics = Graphics.FromImage(_desktop))
            graphics.CopyFromScreen(Bounds.Location, Point.Empty, Bounds.Size);
        Opacity = 1;
        DoubleBuffered = true;
        Cursor = Cursors.Cross;
        KeyPreview = true;
    }

    protected override void OnShown(EventArgs e)
    {
        base.OnShown(e);
        Activate();
    }

    protected override void OnKeyDown(KeyEventArgs e)
    {
        if (e.KeyCode == Keys.Escape)
        {
            SelectedRectangle = null;
            DialogResult = DialogResult.Cancel;
            Close();
        }

        base.OnKeyDown(e);
    }

    protected override void OnMouseDown(MouseEventArgs e)
    {
        if (e.Button != MouseButtons.Left)
        {
            return;
        }

        _dragging = true;
        _startScreenPoint = Cursor.Position;
        _currentScreenPoint = _startScreenPoint;
        _lastSelectionRectangle = Rectangle.Empty;
        Capture = true;
        Invalidate();
    }

    protected override void OnMouseMove(MouseEventArgs e)
    {
        if (!_dragging)
        {
            return;
        }

        _currentScreenPoint = Cursor.Position;
        _lastSelectionRectangle = Normalize(_startScreenPoint, _currentScreenPoint);

        Invalidate();
    }

    protected override void OnMouseUp(MouseEventArgs e)
    {
        if (!_dragging || e.Button != MouseButtons.Left)
        {
            return;
        }

        _dragging = false;
        Capture = false;
        _currentScreenPoint = Cursor.Position;
        var rect = Normalize(_startScreenPoint, _currentScreenPoint);
        if (rect.Width < 8 || rect.Height < 8)
        {
            SelectedRectangle = null;
            DialogResult = DialogResult.Cancel;
        }
        else
        {
            SelectedRectangle = rect;
            DialogResult = DialogResult.OK;
        }

        Close();
    }

    protected override void OnPaint(PaintEventArgs e)
    {
        base.OnPaint(e);

        e.Graphics.DrawImageUnscaled(_desktop, 0, 0);
        var rect = _dragging ? Normalize(_startScreenPoint, _currentScreenPoint) : Rectangle.Empty;
        rect.Offset(-Bounds.X, -Bounds.Y);
        using var mask = new Region(ClientRectangle);
        if (_dragging) mask.Exclude(rect);
        using var shade = new SolidBrush(Color.FromArgb(90, 0, 0, 0));
        e.Graphics.FillRegion(shade, mask);
        if (!_dragging) return;
        GuidePainter.DrawOutsideGuide(e.Graphics, rect);
        var label = $"{rect.Width} × {rect.Height}";
        var size = TextRenderer.MeasureText(label, SystemFonts.MessageBoxFont);
        var badge = new Rectangle(Math.Clamp(rect.Left, 0, Math.Max(0, Width - size.Width - 16)),
            Math.Clamp(rect.Bottom + 12, 0, Math.Max(0, Height - size.Height - 12)), size.Width + 12, size.Height + 8);
        e.Graphics.FillRectangle(Brushes.White, badge);
        TextRenderer.DrawText(e.Graphics, label, SystemFonts.MessageBoxFont, badge, Color.FromArgb(30,30,30),
            TextFormatFlags.HorizontalCenter | TextFormatFlags.VerticalCenter);
    }

    protected override void Dispose(bool disposing)
    {
        if (disposing) _desktop.Dispose();
        base.Dispose(disposing);
    }

    private static Rectangle Normalize(Point a, Point b)
    {
        var x = Math.Min(a.X, b.X);
        var y = Math.Min(a.Y, b.Y);
        return new Rectangle(x, y, Math.Abs(a.X - b.X), Math.Abs(a.Y - b.Y));
    }

    private Rectangle ToLocalInflated(Rectangle rectangle)
    {
        if (rectangle.IsEmpty)
        {
            return Rectangle.Empty;
        }

        rectangle.Offset(-Bounds.X, -Bounds.Y);
        rectangle.Inflate(GuidePainter.GuideThickness + 1, GuidePainter.GuideThickness + 1);
        return rectangle;
    }
}
