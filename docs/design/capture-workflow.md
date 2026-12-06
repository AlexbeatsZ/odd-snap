# Capture workflow and platform presentation

## Scope and user decisions (2026-12-06)

LongSnapLite remains a small background long-screenshot tool. Select an area, manually scroll,
and press Esc to finish. A start shortcut during capture is ignored. There is no capture cancel
action. Esc before confirming a selection dismisses the selection without creating an image.
No OCR, editor, automatic scrolling, history, settings dashboard, upload, or account is added.

- Windows: Win+Shift+L, retain PNG in the current user's Pictures/Screenshots plus clipboard.
- macOS: Command+Shift+6 copies PNG only. Command+Shift+Option+6 writes PNG to Desktop.
- macOS Desktop output shows a bottom-right native AppKit thumbnail. It supports file dragging,
  hover retention, click to open the system image viewer, Show in Finder, Copy and dismissal.
  Saving does not overwrite the clipboard. Clipboard output creates no Desktop file.
- Apple documents the native floating-thumbnail workflow at
  https://support.apple.com/guide/mac-help/mh26782/mac and
  https://support.apple.com/en-us/102646 . LongSnapLite uses public AppKit APIs and opens the
  system image viewer; it does not reproduce Apple's private Markup controller.
- macOS's historical Command+Shift+6 Touch Bar binding can conflict. Registration errors must
  be shown. Do not change the user's system shortcut settings.

## Native capture surfaces

User requirement (2026-12-06): selection must look like the system tool, not a custom design.
Values below were measured from real system captures (Mac Retina 2x, OMEN 200%), not guessed.

macOS reproduces Command-Shift-4 area selection:
- Nothing is dimmed before or during selection (a 0.4% black wash only keeps the panel hit-testable).
- Cursor is the system's own screenshot crosshair, loaded at runtime from
  `HIServices.framework/.../cursors/screenshotselection/cursor.pdf` with the hotspot from its
  `info.plist` (15,15); fallback `NSCursor.crosshair`. Do not copy the system file into the repo.
  MediaCrush/Coco-Storage (open source) loads the same file the same way.
- Before dragging, a two-line label shows global point coordinates (top-left origin); while
  dragging it shows width/height in points. Label: 8pt system digits, black fill over a light
  (0.72 white) outline, top-left at hotspot +8pt right / +3.5pt down, 9.5pt line pitch; flips at
  screen edges.
- Drag fills the area with sRGB gray 0.65 at 27% alpha (measured 0xE0 over white, 0x2D over
  black) and a 1pt solid white edge just outside the area. No grips, dark outline or badge.
- Space moves the selection, Option resizes around the start point, Esc dismisses; release
  starts the capture immediately. Selection is constrained to one display for Retina scaling.
  The app activates during selection so the cursor applies, then reactivates the previous app.
- While scrolling, the guide keeps the 1pt white edge plus a faint outer dark hairline so it
  remains visible on white pages. ScreenCaptureKit excludes this app; the guide never takes focus.

Windows follows the Windows 11 Snipping Tool rectangle mode, except the user asked not to dim:
- One frozen desktop image is shown undimmed; cursor is the system cross (`Cursors.Cross`).
- The area is marked only by a white dashed edge: 1 DIP thick, dash 4 DIP / gap 3 DIP
  (8/6 px at 200%), on the pixels adjacent to the selection; gaps show the content beneath.
- No size label, toolbar or confirm buttons. The capture guide is nonactivating, click-through
  and stays outside the source pixels.
- Snipping Tool itself dims in linear light (about x0.18); not reproduced by user decision.

## Streaming core and ownership

`native/longsnap-core.c` is the same C ABI library on both platforms. It stores the first image and
new strips. Matching uses only the most recently accepted viewport; accumulated output is never
hashed or recopied during capture. Row fingerprints locate candidates with the Z algorithm, then
full RGB comparisons validate the strongest unambiguous match. Alpha is not a matching input.
Fixed side regions are ignored for overlap comparison; a stationary footer is removed from the
old output only after a match succeeds. No-overlap and reverse-scroll frames leave state intact.
Flat or ambiguous content is rejected rather than inventing a displacement.

The core has one serial owner. WinForms runs a reusable BitBlt surface and native core on a worker;
AppKit receives ScreenCaptureKit buffers on a serial queue with queueDepth=3. Both clients encode
PNG once at completion. Maximum output is 50,000 rows or 256 MiB of raw pixel strips, whichever
comes first; reaching the limit finishes and outputs the image.

The C header contract requires an unchanged frame width, height and pixel layout for a session.
Input/output is top-down four-byte pixels. BGRA Windows input is treated as opaque RGB; macOS
uses ScreenCaptureKit's SDR BGRA buffers. Clipboard and file output preserve lossless PNG pixels.

## Verification and boundaries

`tests/core-checks.c` checks exact output pixels, stationary header/footer, one-row shifts,
minimum selection sizes, duplicate frames, rejected jumps, reverse recovery, and both limits.
Its 100-frame 1080p benchmark measures append CPU time, excluding generation, capture and PNG.
Run memory/undefined-behavior sanitizers on the C core as well as the optimized checks.
Real UI capture, hotkeys, final PNG, clipboard destination and file drag require native tests;
a passing core benchmark alone does not establish any of those behaviors.

Animated content, virtualized lists, very large jumps, scaling changes or periodic identical
content may not provide a reliable overlap. Keep the previous accepted viewport and let the user
scroll back into overlap. Never append a best guess or overwrite accumulated pixels on failure.

## Building and signing

macOS must always use `Local Development Code Signing`, bundle id
`com.alexbeats.longsnaplite`, and verify `certificate leaf` in `codesign -d -r-`.
Screen Recording permission must be granted to that bundle by the user. Do not edit TCC records.
Windows retains its existing .NET 8 runtime and ships the native core DLL beside the executable.
