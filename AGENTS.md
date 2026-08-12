# Goal

Maintain LongSnapLite as a minimal background Windows long-screenshot tool with one executable, one global hotkey, manual scrolling, stitched PNG output, and no editor or settings UI.

# Current State

- Source repository: `AlexbeatsZ/odd-snap`, branch `main`.
- Runtime target: .NET 8 Windows x64 WinForms.
- Current portable installation: `C:\Portable Programs\LongSnapLite\LongSnapLite.exe` with a Startup shortcut.
- Windows EXE and tray use the same teal Fluent Screenshot icon from `assets/app-icon.ico`.
- Deployed framework-dependent single-file EXE: 239,714 bytes, SHA-256 `3BC7F49C1488997A4E9ED4B522EACB24B58D9BF0CE9842E7411E62C50810E65B`, source revision `abc1de8`.

# Active Work

- [completed] Restore the missing local source checkout from the verified GitHub repository.
- [completed] Rebuild and deploy the Fluent-icon release, verify the embedded icon and running tray process, then commit and push.

# Build / Run / Test

```powershell
dotnet build -c Release -p:Platform=x64
dotnet publish -c Release -r win-x64 -p:PublishSingleFile=true -p:SelfContained=false -p:PublishTrimmed=false -o artifacts\framework-dependent
```

The framework-dependent single-file executable is the small portable artifact used on this machine.

# Durable Lessons

- The previously deployed `LongSnapLite-dist-small.exe` release is a framework-dependent single-file .NET 8 app even though its embedded apphost revision can lag the release tag commit.
- Updating only the PE icon is insufficient because the tray previously used `SystemIcons.Application`; keep the embedded application icon and `NotifyIcon` source aligned.
