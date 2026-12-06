param([switch]$Ui)
$ErrorActionPreference='Stop'
Set-Location (Split-Path $PSScriptRoot -Parent)
$legacy=Join-Path $env:LOCALAPPDATA 'Temp/.agents/scroll-capture-rewrite/LegacyStitcher.cs'
$content=(& git show 33b70b66c45f26a651aee21e7beac13d5862ca6c:Stitcher.cs) -join "`n"
$content=$content.Replace('namespace LongSnapLite;', 'namespace Legacy;')
[IO.File]::WriteAllText($legacy,$content,[Text.UTF8Encoding]::new($false))
& dotnet build tests/windows-checks/WindowsChecks.csproj -c Release "-p:LegacySource=$legacy"
if($LASTEXITCODE){throw 'Integration checks build failed.'}
$executable='tests/windows-checks/bin/Release/net8.0-windows/WindowsChecks.exe'
if($Ui){& $executable --ui (Join-Path $env:LOCALAPPDATA 'Temp/.agents/scroll-capture-rewrite/native-checks')}
else{& $executable}
if($LASTEXITCODE){throw 'Integration checks failed.'}
