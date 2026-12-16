#Requires -RunAsAdministrator
<#
    Install-AppArbiter.ps1 — обёртка над единым установщиком (обратная совместимость).
    Эквивалент: AppArbiterSetup.ps1 -Action Install -Clients default
    Полное меню и выбор клиентов: запустите AppArbiterSetup.ps1 без параметров.
#>
$ErrorActionPreference = 'Stop'
$setup = Join-Path $PSScriptRoot 'AppArbiterSetup.ps1'
if (-not (Test-Path $setup)) { throw "Не найден $setup. Положите обёртку рядом с AppArbiterSetup.ps1." }
& $setup -Action Install -Clients default
exit $LASTEXITCODE
