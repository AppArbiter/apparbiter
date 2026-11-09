#Requires -Version 5.0
$ErrorActionPreference = 'Stop'

$AppName    = 'AppArbiter'
$trayScript = Join-Path $PSScriptRoot 'TrayIcon.ps1'
if (-not (Test-Path $trayScript)) {
    throw "Не найден $trayScript. Положите Install-Tray.ps1 рядом с TrayIcon.ps1."
}

$startupDir = [Environment]::GetFolderPath('Startup')
$lnkPath    = Join-Path $startupDir "$AppName Tray.lnk"

$ws  = New-Object -ComObject WScript.Shell
$lnk = $ws.CreateShortcut($lnkPath)
$lnk.TargetPath       = "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe"
$lnk.Arguments        = "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$trayScript`""
$lnk.WorkingDirectory = $PSScriptRoot
$lnk.WindowStyle      = 7
$lnk.Description      = "$AppName — tray icon"
$lnk.Save()

Write-Host "Ярлык создан: $lnkPath" -ForegroundColor Green
Write-Host "Трей запустится автоматически при следующем входе в систему." -ForegroundColor Green
Write-Host ""
Write-Host "Запустить прямо сейчас:" -ForegroundColor Cyan
Write-Host "  powershell -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$trayScript`""