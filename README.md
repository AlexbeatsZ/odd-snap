# LongSnapLite

A small native long-screenshot tool for Windows and macOS. Select a scrolling area,
scroll manually, and press **Esc** to finish. Capture and stitch work stays off the UI thread.
There is no editor, OCR, upload, account, automatic scrolling, or settings window.

| Platform | Start shortcut | Output when Esc is pressed |
| --- | --- | --- |
| Windows | **Win+Shift+L** | PNG in Pictures/Screenshots, plus PNG/bitmap clipboard |
| macOS | **Command+Shift+6** | PNG clipboard only |
| macOS | **Command+Shift+Option+6** | PNG on Desktop, plus a floating thumbnail |

Esc dismisses an unconfirmed selection. During capture Esc always finishes and outputs the
image; pressing a start shortcut again has no effect. Exiting from the tray/menu bar during a
capture finishes it before quitting.

Windows uses a frozen dimmed desktop with a clear selection and solid light edges. macOS uses
AppKit's crosshair, a clear selection in a dim mask, hairline edges, corner grips and pixel
measurements. Hold Space while dragging to move the macOS selection. The capture guide is
click-through so you can scroll the original application normally.

The macOS Desktop thumbnail remains while hovered. Drag it to a document, email or Finder
window; click it to open the system image viewer, where macOS provides Markup and sharing.
Right-click for Open, Show in Finder, Copy or Dismiss. It dismisses automatically after six
seconds. The Desktop file is already saved; dragging copies it and does not remove that original.
Clipboard mode does not create a Desktop file or change into file-output mode.

## Install and run

Windows: extract both `LongSnapLite.exe` and `longsnap-core.dll` into the same folder. Requires
the .NET 8 Windows Desktop runtime already used by the previous version. A tray icon is the
only permanent UI. Existing Win+Shift+L and startup shortcuts can be retained.

macOS 14+: unzip `LongSnapLite.app` and place it in Applications. The universal binary supports
Apple Silicon and Intel. Enable the app in **System Settings → Privacy & Security → Screen &
System Audio Recording**, then reopen it if macOS requests a restart. The build uses a fixed
local signing identity and bundle id `com.alexbeats.longsnaplite`. Other computers need their
own trusted signing/distribution process; this is a local development build, not notarized.

Command+Shift+6 is also the historical Touch Bar screenshot shortcut. If registration fails,
LongSnapLite reports the conflict. It never changes system shortcuts itself.

## Performance design

A shared C core stores new pixel strips and compares only the last accepted viewport.
It composes output once at completion; it never rescans or copies the accumulated long image
on each frame. WinForms reuses its BitBlt surface on a worker. AppKit receives SDR BGRA frames
through ScreenCaptureKit on a serial sample queue. PNG is encoded once for each output.

A cap of 50,000 rows or 256 MiB of raw output pixels finishes the capture automatically. Scroll
in moderate increments. Animated content, virtualized lists, scaling changes, repetitive content
and jumps without enough overlap may be rejected. Scroll back slightly to recover overlap.
Rejected frames leave the accepted screenshot intact rather than guessing a displacement.

## Build and checks

Windows, with the existing .NET SDK and Visual Studio C++ toolchain:

```powershell
powershell -NoProfile -File scripts/build-windows.ps1
powershell -NoProfile -File scripts/check-windows.ps1
```

The second command compares against the previous implementation at revision `33b70b66`, retained in Git history. `-Ui` runs a short native desktop fixture; run it in the logged-in
interactive Windows session, not SSH's session 0.

macOS, with the Xcode command-line toolchain and the existing `Local Development Code Signing`
certificate:

```bash
bash macos/build.sh
artifacts/LongSnapLite.app/Contents/MacOS/LongSnapLite --self-check /tmp/.agents/longsnap-checks
```

Native core checks (no external dependencies):

```bash
clang -std=c11 -O2 native/longsnap-core.c tests/core-checks.c -o /tmp/.agents/longsnap-core-checks
/tmp/.agents/longsnap-core-checks
```

See `docs/design/capture-workflow.md` for capture ownership and platform behavior, and
`docs/log/2026-12.md` for measured results and outstanding native acceptance.

## License and third-party code

GNU GPL v3; see `ODD-SNAP-GPL-3.0.txt`. This project started with the scrolling stitcher and
capture-window exclusion from [OddSnap](https://github.com/jasperdevs/odd-snap). The streaming
matcher and storage are rewritten; Windows capture exclusion retains its attribution.
The screenshot icon derives from Microsoft's MIT-licensed Fluent UI System Icons; see
`assets/APP_ICON_NOTICE.md`.
