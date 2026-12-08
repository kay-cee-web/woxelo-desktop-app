# Installs the built installer into a throwaway folder, opens the app, takes a
# picture of its window, closes it and uninstalls.
param([string]$Out = "$env:TEMP\woxelo-install.png")
$ErrorActionPreference = 'Stop'
$root = Resolve-Path "$PSScriptRoot\..\.."
$setup = Get-ChildItem "$root\build\installer\Woxelo-Setup-*.exe" | Sort-Object LastWriteTime | Select-Object -Last 1
$dir = Join-Path $env:TEMP 'woxelo-install-check'
$p = Start-Process $setup.FullName -ArgumentList '/VERYSILENT', '/SUPPRESSMSGBOXES', '/NORESTART', '/NOICONS', '/TASKS=""', "/DIR=`"$dir`"", "/LOG=`"$dir.log`"" -Wait -PassThru
"install exit $($p.ExitCode), files $((Get-ChildItem $dir -Recurse -File).Count)"
$app = Start-Process "$dir\woxelo_desktop.exe" -WorkingDirectory $env:TEMP -PassThru
Start-Sleep -Seconds 15
"running: $(-not $app.HasExited), title: $((Get-Process -Id $app.Id -ErrorAction SilentlyContinue).MainWindowTitle)"
powershell -NoProfile -ExecutionPolicy Bypass -File "$root\tool\window_shot.ps1" -Action shot -Out $Out
if (-not $app.HasExited) { $null = $app.CloseMainWindow(); Start-Sleep 3; if (-not $app.HasExited) { $app.Kill() } }
$u = Start-Process "$dir\unins000.exe" -ArgumentList '/VERYSILENT', '/SUPPRESSMSGBOXES', '/NORESTART' -Wait -PassThru
Start-Sleep 3
"uninstall exit $($u.ExitCode), folder left: $(Test-Path $dir)"
