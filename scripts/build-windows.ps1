param([string]$Configuration = 'Release')
$ErrorActionPreference = 'Stop'
Set-Location (Split-Path $PSScriptRoot -Parent)
$vswhere = "${env:ProgramFiles(x86)}/Microsoft Visual Studio/Installer/vswhere.exe"
$installation = & $vswhere -latest -products '*' -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
if (!$installation) { throw 'MSVC C++ tools are required.' }
$developer = Join-Path $installation 'Common7/Tools/Launch-VsDevShell.ps1'
& $developer -Arch amd64 -HostArch amd64 -SkipAutomaticLocation
New-Item -ItemType Directory -Force native/bin | Out-Null
& cl /nologo /O2 /W4 /WX /std:c11 /LD native/longsnap-core.c /Fonative/bin/longsnap-core.obj /Fenative/bin/longsnap-core.dll /link /IMPLIB:native/bin/longsnap-core.lib
if ($LASTEXITCODE) { throw 'Native core build failed.' }
& cl /nologo /O2 /W4 /std:c11 native/longsnap-core.c tests/core-checks.c /Fonative/bin/ /Fenative/bin/core-checks.exe
if ($LASTEXITCODE) { throw 'Core checks build failed.' }
& native/bin/core-checks.exe
if ($LASTEXITCODE) { throw 'Core checks failed.' }
& dotnet publish LongSnapLite.csproj -c $Configuration -r win-x64 -p:Platform=x64 -p:PublishSingleFile=true -p:SelfContained=false -p:PublishTrimmed=false -o artifacts/windows
if ($LASTEXITCODE) { throw 'Windows publish failed.' }
