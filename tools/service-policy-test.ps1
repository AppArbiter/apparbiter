# Харнесс политики служб: чистая логика монитора и установщика (без WMI, реестра и WinForms).
# Запуск: pwsh -NoProfile -File tools/service-policy-test.ps1
$ErrorActionPreference = 'Stop'
$repo = Split-Path $PSScriptRoot -Parent

function Get-FunctionText([string]$File, [string[]]$Names) {
    $src = Get-Content (Join-Path $repo $File) -Raw
    $tokens = $null; $perr = $null
    $ast = [System.Management.Automation.Language.Parser]::ParseInput($src, [ref]$tokens, [ref]$perr)
    if ($perr.Count) { throw "синтаксис ${File}: $($perr[0].Message)" }
    $defs = $ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)
    $out = @()
    foreach ($name in $Names) {
        $f = $defs | Where-Object { $_.Name -eq $name }
        if (-not $f) { throw "функция не найдена: $name ($File)" }
        $out += $f.Extent.Text
    }
    return ,$out
}

foreach ($t in (Get-FunctionText 'AppArbiter.ps1' @('Convert-ServiceStartValue','Test-ServiceAttemptAllowed','Resolve-AppConfig'))) {
    . ([ScriptBlock]::Create($t))
}
foreach ($t in (Get-FunctionText 'AppArbiterSetup.ps1' @('Build-Config','Get-SelectionValue','Get-StartTypeRu'))) {
    . ([ScriptBlock]::Create($t))
}

# globals, которые Resolve-AppConfig читает из тела монитора
$DefaultWorkActive     = @('ngate', 'iva', 'onyx', 'citrix')
$DefaultPersonalActive = @('happ', 'flclash', 'v2rayn')
$DefaultActive = @($DefaultWorkActive + $DefaultPersonalActive)
$CatalogPath = Join-Path $repo 'clients.catalog.json'
$tmpDir = Join-Path ([System.IO.Path]::GetTempPath()) ("apparbiter-policy-" + [guid]::NewGuid().ToString('N'))
New-Item -Path $tmpDir -ItemType Directory -Force | Out-Null
$ConfigPath = Join-Path $tmpDir 'config.json'

$script:pass = 0; $script:fail = 0
function Check([string]$Name, [bool]$Cond) {
    if ($Cond) { $script:pass++; Write-Host "  ok   $Name" }
    else { $script:fail++; Write-Host "  FAIL $Name" }
}
function HasLog($Cfg, [string]$Part) {
    foreach ($l in $Cfg.Logs) { if ($l -like "*$Part*") { return $true } }
    return $false
}
function WithConfig($Obj) {
    if ($null -eq $Obj) { if (Test-Path $ConfigPath) { Remove-Item $ConfigPath -Force } }
    else { $Obj | ConvertTo-Json -Depth 12 | Set-Content -Path $ConfigPath -Encoding UTF8 }
    return Resolve-AppConfig
}
function PolicyOf($Cfg, [string]$Service) {
    for ($i = 0; $i -lt @($Cfg.ServiceNames).Count; $i++) {
        if (@($Cfg.ServiceNames)[$i] -eq $Service) { return @($Cfg.ServicePolicies)[$i] }
    }
    return $null
}

Write-Host '--- тип запуска из реестра ---'
Check 'Start=2 -> Automatic' ((Convert-ServiceStartValue -Start 2) -ceq 'Automatic')
Check 'Start=2 + DelayedAutostart -> AutomaticDelayed' ((Convert-ServiceStartValue -Start 2 -Delayed 1) -ceq 'AutomaticDelayed')
Check 'Start=3 -> Manual' ((Convert-ServiceStartValue -Start 3) -ceq 'Manual')
Check 'Start=4 -> Disabled' ((Convert-ServiceStartValue -Start 4) -ceq 'Disabled')
Check 'Start=0 -> Unknown' ((Convert-ServiceStartValue -Start 0) -ceq 'Unknown')
Check 'Start=7 -> Unknown' ((Convert-ServiceStartValue -Start 7) -ceq 'Unknown')

Write-Host '--- антифлап: не более 3 попыток за 10 минут ---'
$now = 1000000.0
$r = Test-ServiceAttemptAllowed -Attempts @() -Now $now
Check 'без попыток разрешено' ($r.Allowed -and $r.RetryAfterSec -eq 0)
$r = Test-ServiceAttemptAllowed -Attempts @(($now - 10), ($now - 20)) -Now $now
Check 'две попытки разрешены' ($r.Allowed -and $r.Recent -eq 2)
$r = Test-ServiceAttemptAllowed -Attempts @(($now - 10), ($now - 20), ($now - 30)) -Now $now
Check 'три попытки блокируют' (-not $r.Allowed)
Check 'пауза до конца окна' ($r.RetryAfterSec -gt 500 -and $r.RetryAfterSec -le 600)
$r = Test-ServiceAttemptAllowed -Attempts @(($now - 700), ($now - 800), ($now - 900)) -Now $now
Check 'старые попытки не считаются' ($r.Allowed -and $r.Recent -eq 0)
$r = Test-ServiceAttemptAllowed -Attempts @(($now - 600), ($now - 601), ($now - 602)) -Now $now
Check 'граница окна исключает попытку' ($r.Allowed)
$r = Test-ServiceAttemptAllowed -Attempts @(($now - 1), ($now - 2), ($now - 3), ($now - 4)) -Now $now
Check 'четыре попытки тоже блокируют' (-not $r.Allowed)

Write-Host '--- serviceCheckSec ---'
$c = WithConfig $null
Check 'по умолчанию 60' ($c.ServiceCheckSec -eq 60)
$c = WithConfig ([pscustomobject]@{ serviceCheckSec = 0 })
Check '0 — только при старте' ($c.ServiceCheckSec -eq 0)
$c = WithConfig ([pscustomobject]@{ serviceCheckSec = 30 })
Check '30 принято' ($c.ServiceCheckSec -eq 30)
$c = WithConfig ([pscustomobject]@{ serviceCheckSec = 600 })
Check '600 принято' ($c.ServiceCheckSec -eq 600)
$c = WithConfig ([pscustomobject]@{ serviceCheckSec = 5 })
Check '5 -> 60' ($c.ServiceCheckSec -eq 60)
Check '5: строка в логе' (HasLog $c 'serviceCheckSec=5')
$c = WithConfig ([pscustomobject]@{ serviceCheckSec = 700 })
Check '700 -> 60' ($c.ServiceCheckSec -eq 60)
$c = WithConfig ([pscustomobject]@{ serviceCheckSec = 'abc' })
Check 'не число -> 60' ($c.ServiceCheckSec -eq 60)
Check 'не число: строка в логе' (HasLog $c 'не число')

Write-Host '--- политика службы на клиента ---'
$c = WithConfig ([pscustomobject]@{ activeClients = @('happ', 'flclash') })
Check 'без политики — none' ((PolicyOf $c 'HappService') -ceq 'none')
Check 'политики выровнены со службами' (@($c.ServicePolicies).Count -eq @($c.ServiceNames).Count)
$c = WithConfig ([pscustomobject]@{
    activeClients = @('happ', 'flclash')
    clientOverrides = [pscustomobject]@{
        happ = [pscustomobject]@{ serviceStartup = 'manual' }
        flclash = [pscustomobject]@{ serviceStartup = 'auto' }
    }
})
Check 'manual принят' ((PolicyOf $c 'HappService') -ceq 'manual')
Check 'auto принят' ((PolicyOf $c 'FlClashHelperService') -ceq 'auto')
$c = WithConfig ([pscustomobject]@{
    activeClients = @('happ')
    clientOverrides = [pscustomobject]@{ happ = [pscustomobject]@{ serviceStartup = 'Manual' } }
})
Check 'регистр значения нормализуется' ((PolicyOf $c 'HappService') -ceq 'manual')
$c = WithConfig ([pscustomobject]@{
    activeClients = @('happ')
    clientOverrides = [pscustomobject]@{ happ = [pscustomobject]@{ serviceStartup = 'always' } }
})
Check 'недопустимая политика -> none' ((PolicyOf $c 'HappService') -ceq 'none')
Check 'недопустимая политика: строка в логе' (HasLog $c 'недопустимая политика')
$c = WithConfig ([pscustomobject]@{
    activeClients = @('myapp')
    customClients = @([pscustomobject]@{ id = 'myapp'; label = 'Моя'; group = 'personal'; service = 'MySvc'; match = @([pscustomobject]@{ name = 'myapp' }) })
    clientOverrides = [pscustomobject]@{ myapp = [pscustomobject]@{ serviceStartup = 'manual' } }
})
Check 'своя программа со службой получила manual' ((PolicyOf $c 'MySvc') -ceq 'manual')

Write-Host '--- установщик: Build-Config ---'
$sel = @{ active = @('happ'); work = @(); personal = @('happ') }
$cfg = Build-Config $sel $null
Check 'serviceCheckSec по умолчанию 60' ($cfg.serviceCheckSec -eq 60)
Check 'без согласия политики manual нет' (-not $cfg.clientOverrides.ContainsKey('happ'))
$sel = @{ active = @('happ'); work = @(); personal = @('happ');
          serviceManual = @('happ'); serviceOriginal = @{ HappService = 'Automatic' } }
$cfg = Build-Config $sel $null
Check 'согласие даёт manual' ($cfg.clientOverrides['happ']['serviceStartup'] -ceq 'manual')
Check 'исходный тип запомнен' ($cfg.serviceStartupOriginal['HappService'] -ceq 'Automatic')
$existing = [pscustomobject]@{
    startupGraceSec = 25
    serviceCheckSec = 30
    clientOverrides = [pscustomobject]@{ happ = [pscustomobject]@{ label = 'Happ свой'; serviceStartup = 'auto' } }
    serviceStartupOriginal = [pscustomobject]@{ FlClashHelperService = 'Manual' }
}
$cfg = Build-Config $sel $existing
Check 'grace сохранён' ($cfg.startupGraceSec -eq 25)
Check 'serviceCheckSec сохранён' ($cfg.serviceCheckSec -eq 30)
Check 'прочие ключи override сохранены' ($cfg.clientOverrides['happ']['label'] -ceq 'Happ свой')
Check 'политика перезаписана на manual' ($cfg.clientOverrides['happ']['serviceStartup'] -ceq 'manual')
Check 'прежняя карта типов сохранена' ($cfg.serviceStartupOriginal['FlClashHelperService'] -ceq 'Manual')
Check 'новый тип добавлен в карту' ($cfg.serviceStartupOriginal['HappService'] -ceq 'Automatic')
$sel2 = @{ active = @('happ'); work = @(); personal = @('happ');
           serviceManual = @('happ'); serviceOriginal = @{ HappService = 'AutomaticDelayed' } }
$cfg2 = Build-Config $sel2 $null
Check 'отложенный автозапуск запомнен как есть' ($cfg2.serviceStartupOriginal['HappService'] -ceq 'AutomaticDelayed')
$selObj = [pscustomobject]@{ active = @('happ'); work = @(); personal = @('happ'); serviceManual = @('happ') }
$cfg = Build-Config $selObj $null
Check 'selection как объект тоже работает' ($cfg.clientOverrides['happ']['serviceStartup'] -ceq 'manual')

Write-Host '--- русские названия типов ---'
Check 'Automatic -> Автоматически' ((Get-StartTypeRu 'Automatic') -ceq 'Автоматически')
Check 'AutomaticDelayed -> отложенный запуск' ((Get-StartTypeRu 'AutomaticDelayed') -ceq 'Автоматически (отложенный запуск)')
Check 'Manual -> Вручную' ((Get-StartTypeRu 'Manual') -ceq 'Вручную')
Check 'Disabled -> Отключена' ((Get-StartTypeRu 'Disabled') -ceq 'Отключена')
Check 'неизвестный тип как есть' ((Get-StartTypeRu 'Unknown') -ceq 'Unknown')
Check 'Get-SelectionValue: отсутствующий ключ' ($null -eq (Get-SelectionValue @{ active = @() } 'serviceManual'))

Write-Host '--- регресс 1.12.1: ACL по фактическому пути, штатная остановка вотчера ---'
$monSrc = Get-Content (Join-Path $repo 'AppArbiter.ps1') -Raw
$aclFn = (Get-FunctionText 'AppArbiter.ps1' @('Update-DataFileAcl'))[0]
Check 'ACL: путь папки данных — $LogDir' ($aclFn -match 'Get-Acl -Path \$LogDir')
Check 'ACL: нет обращения к несуществующей $DataDir' ($aclFn -notmatch '\$DataDir')
Check 'ACL: editor.log в списке файлов данных' ($monSrc -match "'tray\.log', 'editor\.log'\)")
# RestartWatcher — метод C# внутри Add-Type, а не функция PowerShell
$iRw = $monSrc.IndexOf('public static void RestartWatcher')
$iNext = $monSrc.IndexOf('public static ', $iRw + 20)
$rwFn = $monSrc.Substring($iRw, $iNext - $iRw)
$iUnhook = $rwFn.IndexOf('_watcher.Stopped -= OnWatcherStopped')
$iStop = $rwFn.IndexOf('_watcher.Stop()')
Check 'вотчер: Stopped отключается до Stop()' (($iUnhook -ge 0) -and ($iStop -ge 0) -and ($iUnhook -lt $iStop))

Write-Host '--- регресс 1.12.2: наследуемый ACL, службы при Update, тип запуска в Status ---'
$setupSrc2 = Get-Content (Join-Path $repo 'AppArbiterSetup.ps1') -Raw
Check 'ACL монитора: наследование отключается с копированием' ($aclFn -match 'SetAccessRuleProtection\(\$true, \$true\)')
Check 'ACL монитора: сверка с эталонным набором' ($aclFn -match 'Test-AclRuleSame')
Check 'ACL монитора: снятие через RemoveAccessRuleSpecific' ($aclFn -match 'RemoveAccessRuleSpecific')
Check 'ACL монитора: не сравнивает права по биту Write' ($aclFn -notmatch 'FileSystemRights\]::Write\)')
Check 'ACL монитора: тик без расхождений не трогает ACL' ($aclFn -match '\$inOrder = \$acl\.AreAccessRulesProtected')
Check 'ACL установщика: наследование отключается' ($setupSrc2 -match 'SetAccessRuleProtection\(\$true, \$true\)')
$updFn = [regex]::Match($setupSrc2, '(?s)function Invoke-Update \{.*?\r?\n\}').Value
Check 'Update: окно согласия по службам' ($updFn -match 'Show-ServiceStartupConsent')
Check 'Update: политика дописывается в конфиг' ($updFn -match 'Merge-ServicePolicy')
Check 'Update: уважает -KeepServiceStartup' ($updFn -match 'KeepServiceStartup')
Check 'Update: тихий режим переводит службы' ($updFn -match 'Тихое обновление')
$statusFn = [regex]::Match($setupSrc2, '(?s)function Invoke-Status \{.*?\r?\n\}').Value
Check 'Status: показывает тип запуска' ($statusFn -match 'запуск: \{2\}')
Check 'Status: тип берётся из Get-ServiceStartType' ($statusFn -match 'Get-ServiceStartType')

Write-Host '--- регресс 1.12.4: удаление при запрете записи Users ---'
$uninstFn = [regex]::Match($setupSrc2, '(?s)function Invoke-Uninstall[^\r\n]*\{.*?\r\n\}').Value
Check 'Uninstall: снимает защиту ACL перед удалением' ($uninstFn -match 'Clear-DataFolderAcl')
Check 'Uninstall: удаление с повтором' ($uninstFn -match 'Remove-PathWithRetry')
Check 'Uninstall: ветка «сохранить конфиг» тоже снимает защиту' (([regex]::Matches($uninstFn, 'Remove-PathWithRetry')).Count -ge 3)
$clearFn = (Get-FunctionText 'AppArbiterSetup.ps1' @('Clear-DataFolderAcl'))[0]
Check 'Clear-DataFolderAcl: снимает Deny через RemoveAccessRuleSpecific' ($clearFn -match 'RemoveAccessRuleSpecific')
Check 'Clear-DataFolderAcl: возвращает наследование' ($clearFn -match 'SetAccessRuleProtection\(\$false, \$true\)')
Check 'Clear-DataFolderAcl: снимает атрибут ReadOnly' ($clearFn -match 'ReadOnly')

Write-Host '--- слияние политики служб в существующий config.json ---'
foreach ($t in (Get-FunctionText 'AppArbiterSetup.ps1' @('Get-ExistingConfig','Merge-ServicePolicy'))) {
    . ([ScriptBlock]::Create($t))
}
function Show-Ok($m) { }
function Show-Warn($m) { }
$DataDir = $tmpDir
$cfg0 = @{
    activeClients = @('ngateclient','happ')
    startupGraceSec = 10
    clientOverrides = @{ iva = @{ startupGraceSec = 30 } }
    serviceStartupOriginal = @{ HappService = 'Automatic' }
} | ConvertTo-Json -Depth 8
Set-Content -Path (Join-Path $tmpDir 'config.json') -Value $cfg0 -Encoding UTF8
Merge-ServicePolicy @{ manual = @('ngateclient'); original = @{ ngatetunservice = 'Automatic' } }
$after = Get-Content (Join-Path $tmpDir 'config.json') -Raw | ConvertFrom-Json
Check 'Merge: политика ngateclient записана' ($after.clientOverrides.ngateclient.serviceStartup -ceq 'manual')
Check 'Merge: чужая правка iva сохранена' ($after.clientOverrides.iva.startupGraceSec -eq 30)
Check 'Merge: поля верхнего уровня сохранены' ($after.startupGraceSec -eq 10)
Check 'Merge: activeClients не потерян' (@($after.activeClients).Count -eq 2)
Check 'Merge: исходный тип HappService сохранён' ($after.serviceStartupOriginal.HappService -ceq 'Automatic')
Check 'Merge: исходный тип ngatetunservice добавлен' ($after.serviceStartupOriginal.ngatetunservice -ceq 'Automatic')
Merge-ServicePolicy @{ manual = @('happ'); original = @{ HappService = 'AutomaticDelayed' } }
$after2 = Get-Content (Join-Path $tmpDir 'config.json') -Raw | ConvertFrom-Json
Check 'Merge: повторное слияние не теряет ngateclient' ($after2.clientOverrides.ngateclient.serviceStartup -ceq 'manual')
Check 'Merge: повторное слияние добавляет happ' ($after2.clientOverrides.happ.serviceStartup -ceq 'manual')

Remove-Item $tmpDir -Recurse -Force -ErrorAction SilentlyContinue
Write-Host ''
Write-Host ("Итого: {0} ok, {1} FAIL" -f $script:pass, $script:fail)
if ($script:fail -gt 0) { exit 1 }
