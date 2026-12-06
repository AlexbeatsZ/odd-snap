using System.Diagnostics;
using System.Drawing;
using System.Drawing.Imaging;
using System.Runtime.InteropServices;
using System.Text.Json;
using System.Windows.Forms;
using LongSnapLite;

static class Checks
{
    [STAThread] static int Main(string[] args)
    {
        try
        {
            if (args.Contains("--ui")) { Ui(args[1]); return 0; }
            var early = new List<double>(); var late = new List<double>();
            using var core = new Stitcher(); using var legacy = new Legacy.Stitcher();
            double oldMs = 0, newMs = 0;
            for (int n = 0; n < 40; ++n)
            {
                using var frame = Frame(1280,720,n*160);
                var watch = Stopwatch.StartNew(); core.AppendFrame(frame); watch.Stop();
                newMs += watch.Elapsed.TotalMilliseconds;
                if(n>=1 && n<11) early.Add(watch.Elapsed.TotalMilliseconds);
                if(n>=30) late.Add(watch.Elapsed.TotalMilliseconds);
                watch.Restart(); legacy.AppendFrame(frame);watch.Stop(); oldMs += watch.Elapsed.TotalMilliseconds;
            }
            using var result = core.BuildResult();
            if(result.Height != 6960 || legacy.Result!.Height != result.Height) throw new Exception("Output height mismatch");
            for(int y=0;y<result.Height;y+=17) for(int x=0;x<result.Width;x+=29)
                if(result.GetPixel(x,y).ToArgb()!=ColorAt(x,y).ToArgb() || result.GetPixel(x,y).ToArgb()!=legacy.Result.GetPixel(x,y).ToArgb()) throw new Exception("Output pixels mismatch");
            Console.WriteLine(JsonSerializer.Serialize(new {checks="passed",frames=40,width=1280,height=720,outputHeight=result.Height,
                oldAppendMs=oldMs,newAppendMs=newMs,speedup=oldMs/newMs,earlyMeanMs=early.Average(),lateMeanMs=late.Average()}));
            return 0;
        } catch(Exception e) {Console.Error.WriteLine(e);return 1;}
    }
    static Color ColorAt(int x,int y)
    {
        uint v=unchecked((uint)x*2654435761u^(uint)y*2246822519u);v^=v>>13;v=unchecked(v*3266489917u);
        return Color.FromArgb(unchecked((int)(v|0xff000000u)));
    }
    static unsafe Bitmap Frame(int width,int height,int offset)
    {
        var image=new Bitmap(width,height,PixelFormat.Format32bppArgb);
        var data=image.LockBits(new Rectangle(0,0,width,height),ImageLockMode.WriteOnly,PixelFormat.Format32bppArgb);
        for(int y=0;y<height;++y){var row=(int*)((byte*)data.Scan0+y*data.Stride);for(int x=0;x<width;++x)row[x]=ColorAt(x,y+offset).ToArgb();}
        image.UnlockBits(data);return image;
    }
    static void Ui(string directory)
    {
        Application.SetHighDpiMode(HighDpiMode.PerMonitorV2); Application.EnableVisualStyles();
        Directory.CreateDirectory(directory);
        var form=new Form{Text="LongSnapLite capture fixture",StartPosition=FormStartPosition.Manual,Bounds=new Rectangle(80,80,700,600),TopMost=true};
        int offset=0,step=0; ScreenCapture? capture=null; GuideOverlayForm? guide=null; Stitcher? stitcher=null;
        form.Paint+=(_,e)=>{using var frame=Frame(form.ClientSize.Width,form.ClientSize.Height,offset);e.Graphics.DrawImageUnscaled(frame,0,0);};
        var timer=new System.Windows.Forms.Timer{Interval=250};
        timer.Tick+=(_,_)=>
        {
            try
            {
                if(step==0)
                {
                    var rectangle=form.RectangleToScreen(new Rectangle(40,40,500,400));
                    capture=new ScreenCapture(rectangle);stitcher=new Stitcher();guide=new GuideOverlayForm(rectangle);guide.Show();
                }
                if(step<=5)
                {
                    using var expected=Frame(500,400,offset+40);
                    var image=capture!.Capture();
                    // BitBlt pixels must match the actual fixture; the click-through guide must be excluded.
                    for(int y=0;y<400;y+=19)for(int x=0;x<500;x+=23)
                        if(image.GetPixel(x,y).ToArgb()!=ColorAt(x+40,y+40+offset).ToArgb())throw new Exception("Native screen pixels or guide exclusion failed");
                    var appended=stitcher!.AppendFrame(image);if(appended.Status!=AppendFrameStatus.Appended)throw new Exception("Actual frame did not append");
                    offset+=70;form.Invalidate();form.Update();step++;return;
                }
                using var result=stitcher!.BuildResult();result.Save(Path.Combine(directory,"native-capture.png"),ImageFormat.Png);
                if(result.Height!=750)throw new Exception("Native capture height mismatch");
                string hotkeyResult;
                try {using var hotkey=new HotkeyMessageWindow();hotkey.Register();hotkeyResult="Win+Shift+L registered";}
                catch(System.ComponentModel.Win32Exception) {hotkeyResult="Win+Shift+L owned by installed app; conflict detected";}
                File.WriteAllText(Path.Combine(directory,"native-result.json"),JsonSerializer.Serialize(new{capture="passed",guide="excluded",outputHeight=result.Height,hotkey=hotkeyResult}));
                guide?.Close();timer.Stop();form.Close();
            }catch(Exception error){File.WriteAllText(Path.Combine(directory,"native-error.txt"),error.ToString());timer.Stop();form.Close();}
        };
        form.Shown+=(_,_)=>timer.Start();Application.Run(form);capture?.Dispose();stitcher?.Dispose();timer.Dispose();
    }
}
