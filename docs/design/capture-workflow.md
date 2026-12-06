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

Windows retains a lightweight WinForms host. Selection uses one frozen desktop image, dimming
outside the selected rectangle, a solid light border and native system-font dimensions. The
capture guide is nonactivating and click-through, and all its pixels stay outside the source.
There is no dashed marching-ant border or confirm/cancel toolbar.

macOS uses AppKit panels, the system crosshair cursor, a translucent outside mask, light hairline
selection edges and small corner grips, system-font dimensions, and Space-drag selection movement.
A selection is constrained to one display to keep Retina scaling correct. All displays can initiate
a capture, including those at negative desktop coordinates. ScreenCaptureKit excludes this app.
A guide never takes focus from the app the user is scrolling.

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
