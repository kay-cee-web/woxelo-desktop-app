# Builds build/installer/Woxelo-Setup-<version>.exe.
#   powershell -ExecutionPolicy Bypass -File tool/installer/build.ps1
# Needs Inno Setup 6 (winget install JRSoftware.InnoSetup) and Visual Studio's
# C++ tools, which Flutter needs for Windows anyway. The version comes from
# pubspec.yaml: raise it for every release.
$ErrorActionPreference = 'Stop'
$root = Resolve-Path "$PSScriptRoot\..\.."
Set-Location $root

$version = ((Get-Content pubspec.yaml | Select-String '^version:\s*([0-9.]+)').Matches[0].Groups[1].Value)

$iscc = @("$env:LOCALAPPDATA\Programs\Inno Setup 6\ISCC.exe", "${env:ProgramFiles(x86)}\Inno Setup 6\ISCC.exe") |
  Where-Object { Test-Path $_ } | Select-Object -First 1
if (-not $iscc) { throw 'Inno Setup 6 is not installed: winget install JRSoftware.InnoSetup' }

# Microsoft's redistributable copies of the C++ runtime, from Visual Studio.
$vswhere = "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe"
$vs = & $vswhere -latest -products * -property installationPath
$crt = Get-ChildItem "$vs\VC\Redist\MSVC\*\x64\Microsoft.VC*.CRT" -Directory | Sort-Object FullName | Select-Object -Last 1
if (-not $crt) { throw 'The Visual C++ redistributable files were not found in Visual Studio.' }

flutter build windows --release
# The first build after the packages change can miss Flutter's generated files.
if ($LASTEXITCODE -ne 0) { flutter build windows --release }
if ($LASTEXITCODE -ne 0) { throw 'The release build failed.' }
& $iscc /Q "/DAppVersion=$version" "/DCrtDir=$($crt.FullName)" "$PSScriptRoot\woxelo.iss"
if ($LASTEXITCODE -ne 0) { throw 'The installer build failed.' }
Get-Item "build\installer\Woxelo-Setup-$version.exe" | ForEach-Object { "$($_.FullName) $([Math]::Round($_.Length / 1MB, 1)) MB" }
