# Goal

Maintain LongSnapLite as a small native Windows/macOS long-screenshot tool: select an area,
manually scroll, press Esc to finish, and output lossless PNG without an editor/settings UI.

# Current State

- Repository `AlexbeatsZ/odd-snap`, branch `main`. Published preview `longsnaplite-v0.2.2` (system-style selection: Mac Command-Shift-4, Win Snipping
  dashed edge without dim; Pixel 2026 pink gradient icon; 0.2.0 rewrote the stitcher
  as a shared C core and added a native AppKit/ScreenCaptureKit macOS host).
- OMEN source: `C:\Users\Meta\source\repos\long-snap-lite`; Mac source:
  `/Users/meta/Developer/long-snap-lite`. These are the sole working checkouts on each host.
- OMEN 0.2.2 is installed and running in interactive session 1 at
  `C:\Users\Meta\AppData\Local\Programs\LongSnapLite\LongSnapLite.exe`, with its existing
  Startup shortcut. Native capture fixture passed; physical hotkey acceptance remains pending.
- Mac build: universal arm64/x86_64, macOS 14+, bundle `com.alexbeats.longsnaplite`, signed with
  `Local Development Code Signing`; `codesign -d -r-` must include `certificate leaf`.
- Shortcuts: Windows Win+Shift+L saves to Pictures/Screenshots and clipboard; Mac Command+Shift+6
  outputs clipboard only, Command+Shift+Option+6 saves Desktop and shows a draggable thumbnail.
- Esc dismisses an unconfirmed selection. During capture it always finishes/outputs; start
  shortcuts do nothing during capture. There is no separate capture cancellation path.
- Core correctness, sanitizers, Windows native BitBlt/guide fixture and Mac PNG/pasteboard checks
  passed. Windows paired synthetic append benchmark is about 17× faster (not end-to-end capture).

# Active Work

- Mac Screen Recording granted on 2026-12-06 (LongSnapLite enabled in System Settings).
  0.2.2 installed at `/Users/meta/Applications/LongSnapLite.app` and running; OMEN 0.2.2 running.
- Remaining: native user acceptance (real capture/physical hotkey/drag), then promote the
  preview release. Both platform ZIP assets are uploaded.
- Mac still needs actual capture/physical-hotkey/drag
  acceptance. Do not claim ScreenCaptureKit or Finder drag passed from visual/unit fixtures.
- Desktop thumbnail uses public AppKit file drag and opens the system viewer; it does not
  reproduce Apple's private in-place Markup controller. The Desktop file remains after a drag.

# Build / Run / Test

- Windows: `powershell -NoProfile -File scripts/build-windows.ps1`, then
  `powershell -NoProfile -File scripts/check-windows.ps1`. Use `-Ui` only in an interactive
  desktop. The comparison baseline is `33b70b66` from Git history.
- Windows publish is framework-dependent .NET 8, with `longsnap-core.dll` beside the EXE.
- macOS: `bash macos/build.sh`; the fixed existing signing certificate is mandatory.
- Mac integration: `artifacts/LongSnapLite.app/Contents/MacOS/LongSnapLite --self-check
  /tmp/.agents/longsnap-checks` checks PNG pixel preservation and restores all clipboard items.
- C checks: compile `native/longsnap-core.c tests/core-checks.c` with Clang/MSVC. Run ASan/UBSan
  after core changes. No global packages/toolchains are needed.
- Native preview flags `--visual-check <temporary-directory>` and `--preview-check` are fixtures,
  not proof of real capture. Close test app instances before rebuilding/signing the app bundle.

# Durable Lessons

- "System style" means measured system values: probe `screencapture -i -s` / Snipping Tool with
  synthetic input and sample pixels (see capture-workflow.md). Use system resources at runtime
  (Mac screenshot cursor PDF, Windows `Cursors.Cross`) instead of drawing look-alikes.

- The old installed assembly reports 1.0.0 even though the historical release is 0.1.2; use
  actual release tags/source rather than assembly metadata to infer the project release.
- The old stitcher hashes and copies the growing result every frame, making cost grow with
  accumulated output. The replacement matches only the previous accepted viewport and stores
  new strips. No-overlap input must not replace that accepted viewport.
- Run Windows desktop capture tests in the user's interactive session. SSH session 0 does not
  establish correct visible desktop capture or global hotkey behavior.
- Preserve fixed macOS bundle id/certificate across builds so Screen Recording permission
  remains bound to the same designated requirement. Do not edit TCC records or proxy settings.

# Docs Index

- `docs/design/capture-workflow.md`: shortcuts, Esc/output behavior, native surfaces, core
  ownership/matching/storage, limits, signing and acceptance boundaries.
- `docs/reports/native-performance-20261206.md`: measured checks and remaining native acceptance.
- `docs/log/2026-12.md`: implementation and release history.
