# LongSnapLite 0.2.0 verification — December 6, 2026

## Shared-core correctness

`tests/core-checks.c` passed with Clang `-O2 -Wall -Wextra -Werror`, and with AddressSanitizer
and UndefinedBehaviorSanitizer. Exact output pixels checked for ordinary overlap, stationary
header/footer, one-row increments, minimum rectangles, duplicate/rejected frames, reverse-scroll
recovery and output limits. Flat content does not produce guessed append offsets.

A 100-frame 1920×1080 synthetic capture at 240 new rows/frame produced 24,840 output rows and
190,771,200 raw output bytes. On this Mac, optimized append CPU time was 179 ms total, with
1.812 ms/frame early and 1.799 ms/frame late. An OMEN MSVC optimized run was 182 ms total;
early/late measurements varied around 1.7–1.9 ms/frame.

These figures exclude input generation, OS capture, PNG encoding and clipboard operations.

## Windows comparison

Both the previous `Stitcher.cs` at `33b70b66` and the new C/PInvoke wrapper received the same
40 1280×720 synthetic frames with 160 new rows/frame. Each produced 6,960 rows; dimensions
and sampled pixels matched the generated source and each other.

| Run | Previous total append | New total append | Ratio |
| --- | ---: | ---: | ---: |
| First | 1,294.845 ms | 73.804 ms | 17.54× |
| After worker/exit fixes | 1,272.817 ms | 75.170 ms | 16.93× |

The second run's early/new mean was 1.996 ms, late mean 1.817 ms. This verifies the intended
lack of growth with accumulated output; it is not a general end-to-end screenshot speed claim.

## Windows native desktop fixture

The actual interactive OMEN desktop ran `WindowsChecks --ui` against a temporary generated
window. Six BitBlt captures were checked against expected RGB pixels, passed through the real
stitcher and saved as a 500×750 PNG. The click-through guide was excluded from all captured pixels.
The installed old app still owns Win+Shift+L; the new hotkey wrapper correctly reported the
registration conflict. The installed old app was not stopped or updated for these tests.
No clipboard data was changed by this fixture.

## macOS native output and visual fixtures

The app builds as a universal arm64/x86_64 binary for macOS 14+. The app and binary use
`com.alexbeats.longsnaplite` and `Local Development Code Signing`; designated requirement
contains the fixed certificate leaf. No ad-hoc distributable is retained.

A Swift integration check passed shared-core append, final PNG encoding, PNG decode and every
pixel of the 128×215 output. A real PNG pasteboard write/read and `NSImage(pasteboard:)` check
passed; every prior clipboard item/type was restored. No Desktop file was created by this test.

Actual AppKit view rendering of the selection mask/dimensions, capture guide and floating
thumbnail was exported and inspected. The signed app started via LaunchServices and both global
start shortcuts registered without an error in the visual fixture. This does not verify physical
shortcut input, ScreenCaptureKit capture permission, Space-drag, actual Finder/document drag,
or click-through capture while scrolling another real application. Computer Use UI inspection
timed out; those macOS native acceptance steps remain pending.

## Delivery boundary

The user explicitly approved both installations on December 6. OMEN was upgraded in place to
0.2.0 and verified running from its existing install directory in interactive session 1; the
Startup shortcut remains unchanged. Mac was installed at `~/Applications/LongSnapLite.app`, its
fixed certificate requirement was checked and the installed process is running. Screen Recording
authorization and actual Mac native acceptance remain pending. No proxy, global runtime or
permission database has been changed.
