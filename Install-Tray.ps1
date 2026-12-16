#Requires -Version 5.0
<#
    Install-Tray.ps1 — обёртка над единым установщиком (обратная совместимость).
    Только трей: ярлык в Startup на исходный TrayIcon.ps1, без админа.
    Эквивалент: AppArbiterSetup.ps1 -Action Install -Clients default -TrayOnly
#>
$ErrorActionPreference = 'Stop'
$setup = Join-Path $PSScriptRoot 'AppArbiterSetup.ps1'
if (-not (Test-Path $setup)) { throw "Не найден $setup. Положите обёртку рядом с AppArbiterSetup.ps1." }
& $setup -Action Install -Clients default -TrayOnly
exit $LASTEXITCODE
