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

foreach ($t in (Get-FunctionText 'AppArbiter.ps1' @('Convert-ServiceStartValue','Test-ServiceAttemptAllowed','Get-ServiceList','Resolve-AppConfig','Get-ServicePolicyTarget'))) {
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

Write-Host '--- находка 31: службы с clientOverrides и customClients ---'
foreach ($t in (Get-FunctionText 'AppArbiterSetup.ps1' @('Get-ClientServices'))) { . ([ScriptBlock]::Create($t)) }
$script:SvcStart = @{ HappService = 'Automatic'; OtherSvc = 'Manual'; MySvc = 'Automatic'; ngatetunservice = 'Automatic' }
function Show-Info { param($m) }
function Get-Service { param([string]$Name, $ErrorAction) if ($script:SvcStart.ContainsKey($Name)) { return [pscustomobject]@{ Name = $Name; Status = 'Running' } } return $null }
function Get-ServiceStartType { param([string]$Name) return $script:SvcStart[$Name] }
$catReal = @((Get-Content $CatalogPath -Raw -Encoding UTF8 | ConvertFrom-Json).clients)

$svcList = @(Get-ClientServices $catReal @('happ') $null)
Check 'без override: служба из каталога' ((@($svcList | ForEach-Object { $_.service }) -join ',') -eq 'HappService')
Check 'без override: installed = true' (@($svcList)[0].installed -eq $true)

$cfgOvr = [pscustomobject]@{ activeClients = @('happ'); clientOverrides = [pscustomobject]@{ happ = [pscustomobject]@{ services = @('OtherSvc') } } }
$svcList = @(Get-ClientServices $catReal @('happ') $cfgOvr)
Check 'находка 31: override.services заменяет службу каталога' ((@($svcList | ForEach-Object { $_.service }) -join ',') -eq 'OtherSvc')
Check 'находка 31: HappService из override не попадает' (-not (@($svcList | ForEach-Object { $_.service }) -contains 'HappService'))

$cfgSvc = [pscustomobject]@{ activeClients = @('happ'); clientOverrides = [pscustomobject]@{ happ = [pscustomobject]@{ service = 'OtherSvc' } } }
Check 'override.service (строка) заменяет службу' ((@(@(Get-ClientServices $catReal @('happ') $cfgSvc) | ForEach-Object { $_.service }) -join ',') -eq 'OtherSvc')
$cfgEmpty = [pscustomobject]@{ activeClients = @('happ'); clientOverrides = [pscustomobject]@{ happ = [pscustomobject]@{ service = '' } } }
$emptyList = Get-ClientServices $catReal @('happ') $cfgEmpty
Check 'override.service = "" — служб нет' (@($emptyList).Count -eq 0)

$cfgCust = [pscustomobject]@{
    activeClients = @('myvpn')
    customClients = @([pscustomobject]@{ id = 'myvpn'; label = 'MyVPN'; service = 'MySvc'; match = @([pscustomobject]@{ name = 'myvpn' }) })
}
$svcList = @(Get-ClientServices $catReal @('myvpn') $cfgCust)
Check 'customClients: служба своей программы видна' ((@($svcList | ForEach-Object { $_.service }) -join ',') -eq 'MySvc')
Check 'customClients: подпись и имя процесса' ($svcList[0].label -eq 'MyVPN' -and $svcList[0].gui -eq 'myvpn')

$cfgCustClash = [pscustomobject]@{ activeClients = @('happ'); customClients = @([pscustomobject]@{ id = 'happ'; label = 'X'; service = 'OtherSvc'; match = @([pscustomobject]@{ name = 'x' }) }) }
Check 'customClients с id каталога игнорируется' ((@(@(Get-ClientServices $catReal @('happ') $cfgCustClash) | ForEach-Object { $_.service }) -join ',') -eq 'HappService')

# главное: установщик и монитор видят один и тот же список служб
$pairs = @(
    @{ name = 'override.services'; cfg = $cfgOvr; act = @('happ') },
    @{ name = 'override.service'; cfg = $cfgSvc; act = @('happ') },
    @{ name = 'override пустой'; cfg = $cfgEmpty; act = @('happ') },
    @{ name = 'customClients'; cfg = $cfgCust; act = @('myvpn') }
)
foreach ($pr in $pairs) {
    $m = WithConfig $pr.cfg
    $mon = (@($m.ServiceNames) | Sort-Object) -join ','
    $ins = (@(@(Get-ClientServices $catReal $pr.act $pr.cfg) | ForEach-Object { $_.service }) | Sort-Object) -join ','
    Check ("монитор и установщик совпадают: " + $pr.name + " (" + $mon + ")") ($mon -eq $ins)
}
$statusRepFn = (Get-FunctionText 'AppArbiterSetup.ps1' @('Get-StatusReport'))[0]
Check 'находка 31: Install передаёт эффективный список в согласие' ($setupSrc2 -match '\$svcs = Get-ClientServices \$cat \$selection\.active')
Check 'находка 31: Update передаёт конфиг в Get-ClientServices' ($updFn -match 'Get-ClientServices \(Get-Catalog\) \$active0 \$cfg0')
Check 'находка 31: Get-StatusReport — службы через Get-ClientServices' ($statusRepFn -match 'Get-ClientServices \$cat \$active \$cfg -IncludeMissing')
Check 'находка 31: Invoke-Status — службы через Get-ClientServices' ($statusFn -match 'Get-ClientServices \$cat \$active \$cfg -IncludeMissing')
Check 'находка 31: Status сохраняет формат «служба X: статус, запуск: тип»' ($statusFn -match 'служба \{0\}: \{1\}, запуск: \{2\}')
Check 'находка 31: Status не фильтрует службы только по каталогу' (-not ($statusFn -match "Where-Object \{ \\\$active -contains \\\$_.id -and \\\$_.service \}"))

Write-Host '--- находка 32: уже «Вручную» — без Set/Stop-Service и без original ---'
foreach ($t in (Get-FunctionText 'AppArbiterSetup.ps1' @('Apply-ServiceStartup'))) { . ([ScriptBlock]::Create($t)) }
$script:SetSvcCalls = @(); $script:StopSvcCalls = @(); $script:GuiProcs = @()
function Set-Service { param([string]$Name, [string]$StartupType, $ErrorAction) $script:SetSvcCalls += "$Name=$StartupType" }
function Stop-Service { param([string]$Name, [switch]$Force, $ErrorAction) $script:StopSvcCalls += $Name }
function Get-Process { param([string]$Name, $ErrorAction) if ($script:GuiProcs -contains $Name) { return [pscustomobject]@{ Name = $Name } } }

$svcSet = @(
    [pscustomobject]@{ id = 'happ'; label = 'Happ'; service = 'HappService'; gui = 'happ'; start = 'Automatic' },
    [pscustomobject]@{ id = 'ngate'; label = 'NGate'; service = 'ngatetunservice'; gui = 'ngateclient'; start = 'Manual' }
)
$script:SetSvcCalls = @(); $script:StopSvcCalls = @(); $script:GuiProcs = @()
$r = Apply-ServiceStartup $svcSet
Check 'Manual: Set-Service не вызывается' (-not (@($script:SetSvcCalls) -match '^ngatetunservice'))
Check 'Manual: Stop-Service не вызывается' (-not (@($script:StopSvcCalls) -contains 'ngatetunservice'))
Check 'Manual: в serviceStartupOriginal не пишется' (-not ($r.original.ContainsKey('ngatetunservice')))
Check 'Manual: id попадает в manual (политика запишется)' (@($r.manual) -contains 'ngate')
Check 'Automatic: Set-Service -> Manual' (@($script:SetSvcCalls) -contains 'HappService=Manual')
Check 'Automatic: original = Automatic' ($r.original['HappService'] -eq 'Automatic')
Check 'Automatic без GUI: служба остановлена' (@($script:StopSvcCalls) -contains 'HappService')
Check 'Automatic: id в manual' (@($r.manual) -contains 'happ')

$script:SetSvcCalls = @(); $script:StopSvcCalls = @(); $script:GuiProcs = @('happ')
$r2 = Apply-ServiceStartup @($svcSet[0])
Check 'Automatic с запущенным GUI: Stop-Service не вызывается' (@($script:StopSvcCalls).Count -eq 0)
Check 'Automatic с GUI: original всё равно записан' ($r2.original['HappService'] -eq 'Automatic')

# Install (передаёт весь список) и Update (фильтр start -ne Manual) — original одинаковый
$need = @($svcSet | Where-Object { $_.start -ne 'Manual' })
$script:GuiProcs = @()
$ri = Apply-ServiceStartup $svcSet
$ru = Apply-ServiceStartup $need
Check 'Install и Update: original одинаков (только переведённые)' (((@($ri.original.Keys) | Sort-Object) -join ',') -eq ((@($ru.original.Keys) | Sort-Object) -join ','))
Check 'Install: manual включает уже-Manual (политика)' (@($ri.manual) -contains 'ngate')
Check 'Update: фильтр need оставляет только переводимые' (-not (@($ru.manual) -contains 'ngate'))

$updFn32 = [regex]::Match($setupSrc2, '(?s)function Invoke-Update \{.*?\r?\n\}').Value
Check 'Update: уже-Manual без политики не пишет original=Manual' (-not ($updFn32 -match "recOrig\[\\`$s\.service\] = 'Manual'"))
Check 'Update: уже-Manual без политики получает политику без original' (($updFn32 -match '\$recIds \+= \$s\.id') -and ($updFn32 -match 'Merge-ServicePolicy @\{ manual = \$recIds; original = \$recOrig \}'))
$applyFn32 = (Get-FunctionText 'AppArbiterSetup.ps1' @('Apply-ServiceStartup'))[0]
Check 'Apply-ServiceStartup: Manual пропускается до Set-Service' ($applyFn32.IndexOf("if (`$s.start -eq 'Manual')") -ge 0 -and $applyFn32.IndexOf("if (`$s.start -eq 'Manual')") -lt $applyFn32.IndexOf('Set-Service -Name'))
Check 'Apply-ServiceStartup: Manual — continue (без Stop-Service)' ($applyFn32 -match "уже «Вручную»: тип не меняется[\s\S]{0,200}continue")
$consentFn32 = (Get-FunctionText 'AppArbiterSetup.ps1' @('Show-ServiceStartupConsent'))[0]
Check 'окно согласия: легенда про серые (уже Вручную) с пояснением' ($consentFn32.Contains('Серые — уже «Вручную»: тип не меняется'))
Check 'консоль согласия: строка про уже «Вручную»' ($consentFn32.Contains('Службы, уже стоящие «Вручную», тип не меняют'))

Write-Host '--- находка 33: общая служба не гасится, пока жив GUI любого владельца ---'
$script:SvcStart['OpenVpnService'] = 'Automatic'
$catShare = @(
    [pscustomobject]@{ id = 'ovpn-a'; label = 'OpenVPN A'; service = 'OpenVpnService'; match = @([pscustomobject]@{ name = 'openvpn-gui' }) },
    [pscustomobject]@{ id = 'ovpn-b'; label = 'OpenVPN B'; service = 'OpenVpnService'; match = @([pscustomobject]@{ name = 'openvpn-connect' }) }
)
$sh = @(Get-ClientServices $catShare @('ovpn-a') $null)
Check 'Get-ClientServices: служба общая для двух владельцев (guis)' (($sh[0].service -eq 'OpenVpnService') -and (@($sh[0].guis) -contains 'openvpn-gui') -and (@($sh[0].guis) -contains 'openvpn-connect'))
Check 'Get-ClientServices: gui — владелец строки' ($sh[0].gui -eq 'openvpn-gui')

$e33 = [pscustomobject]@{ id = 'ovpn-a'; label = 'OpenVPN A'; service = 'OpenVpnService'; gui = 'openvpn-gui'; guis = @('openvpn-gui', 'openvpn-connect'); start = 'Automatic' }
$script:SetSvcCalls = @(); $script:StopSvcCalls = @(); $script:GuiProcs = @('openvpn-connect')
$r = Apply-ServiceStartup @($e33)
Check 'общая служба: GUI другого владельца запущен — Stop-Service не вызывается' (-not (@($script:StopSvcCalls) -contains 'OpenVpnService'))
Check 'общая служба: тип всё равно переведён (Set-Service Manual)' (@($script:SetSvcCalls) -contains 'OpenVpnService=Manual')

$script:SetSvcCalls = @(); $script:StopSvcCalls = @(); $script:GuiProcs = @()
$r = Apply-ServiceStartup @($e33)
Check 'общая служба: ни один GUI не запущен — Stop-Service вызывается' (@($script:StopSvcCalls) -contains 'OpenVpnService')
Check 'общая служба: original записан один раз' (@($r.manual) -contains 'ovpn-a')

$script:StopSvcCalls = @(); $script:GuiProcs = @()
$r = Apply-ServiceStartup @([pscustomobject]@{ id = 'ovpn-a'; label = 'OpenVPN A'; service = 'OpenVpnService'; gui = 'openvpn-gui'; start = 'Automatic' })
Check 'регрессия: одна программа, GUI не запущен — Stop-Service вызывается' (@($script:StopSvcCalls) -contains 'OpenVpnService')
$script:StopSvcCalls = @(); $script:GuiProcs = @('openvpn-gui')
$r = Apply-ServiceStartup @([pscustomobject]@{ id = 'ovpn-a'; label = 'OpenVPN A'; service = 'OpenVpnService'; gui = 'openvpn-gui'; start = 'Automatic' })
Check 'регрессия: одна программа, GUI запущен — Stop-Service не вызывается' (-not (@($script:StopSvcCalls) -contains 'OpenVpnService'))

$applyFn33 = (Get-FunctionText 'AppArbiterSetup.ps1' @('Apply-ServiceStartup'))[0]
$gcsFn33 = (Get-FunctionText 'AppArbiterSetup.ps1' @('Get-ClientServices'))[0]
Check 'Apply-ServiceStartup: проверяет guis (владельцев), fallback на gui' (($applyFn33 -match "Properties\.Name -contains 'guis'") -and ($applyFn33 -match '\$ownerNames = @\(\$s\.guis\)'))
Check 'Apply-ServiceStartup: не останавливает, если занят любой владелец' ($applyFn33 -match 'клиент запущен — служба не останавливается')
Check 'Get-ClientServices: собирает владельцев службы (owners)' (($gcsFn33 -match '\$owners = @\{\}') -and ($gcsFn33 -match '\$guis = @\(\$owners\['))
Check 'Get-ClientServices: владельцы из каталога, custom и override' (($gcsFn33 -match "Properties\.Name -contains 'clientOverrides'") -and ($gcsFn33 -match "Properties\.Name -contains 'customClients'") -and ($gcsFn33 -match "Properties\.Name -contains 'services'"))


Write-Host '--- находка 25: пустой activeClients — режим ожидания ---'
$c = WithConfig ([pscustomobject]@{ activeClients = @() })
Check 'activeClients: [] -> нет наблюдаемых' ((@($c.WorkNames).Count -eq 0) -and (@($c.PersonalNames).Count -eq 0) -and (@($c.ServiceNames).Count -eq 0))
Check 'activeClients: [] -> строка про режим ожидания' (HasLog $c 'режиме ожидания')
$c = WithConfig ([pscustomobject]@{ activeClients = @($null, '', '   ') })
Check 'activeClients: пустые значения -> как пустой список' ((@($c.WorkNames).Count -eq 0) -and (HasLog $c 'режиме ожидания'))
$c = WithConfig ([pscustomobject]@{ serviceCheckSec = 30 })
Check 'без ключа activeClients -> состав по умолчанию' ((@($c.WorkNames) -contains 'ngateclient') -and (@($c.PersonalNames) -contains 'Happ'))
$c = WithConfig ([pscustomobject]@{ activeClients = @('ngate') })
Check 'activeClients [ngate] -> только ngate' ((@($c.WorkNames) -contains 'ngateclient') -and (@($c.PersonalNames).Count -eq 0))
$c = WithConfig $null
Check 'нет файла конфига -> состав по умолчанию' ((@($c.WorkNames) -contains 'ngateclient') -and (@($c.PersonalNames) -contains 'Happ'))

Write-Host '--- находка 55: learned ignore без pathContains пропускается ---'
$c = WithConfig ([pscustomobject]@{
    activeClients = @('happ')
    learnedRules = @(
        [pscustomobject]@{ action = 'ignore'; name = 'xray'; pathContains = '' },
        [pscustomobject]@{ action = 'ignore'; name = 'xray'; pathContains = 'C:\Evil' },
        [pscustomobject]@{ action = 'monitor'; name = 'singbox'; pathContains = '' }
    )
})
Check 'ignore без пути не передан в LearnedSpecs' (@($c.LearnedSpecs | Where-Object { $_ -like "ignore`t`tpersonal`txray`t`t*" }).Count -eq 0)
Check 'ignore с путём передан' (@($c.LearnedSpecs | Where-Object { $_ -like "ignore`t`tpersonal`txray`tC:\Evil`t*" }).Count -eq 1)
Check 'monitor без пути передан (по имени можно)' (@($c.LearnedSpecs | Where-Object { $_ -like "monitor`t`tpersonal`tsingbox`t`t*" }).Count -eq 1)
Check 'в логе строка про пропущенный ignore' (HasLog $c 'learned ignore без pathContains')

Write-Host '--- находка 30: встроенный fallback-каталог; work-матчеры с уточнениями ---'
$realCatalog30 = $CatalogPath
$CatalogPath = Join-Path $tmpDir 'missing-catalog.json'
$c = WithConfig ([pscustomobject]@{ activeClients = @('v2rayn', 'incy') })
Check 'fallback: v2rayn наблюдается (без «неизвестный клиент»)' (-not (HasLog $c "неизвестный клиент 'v2rayn'") -and (@($c.PersonalNames) -contains 'xray'))
Check 'fallback: incy наблюдается' (@($c.PersonalNames) -contains 'incy')
Check 'fallback: лог про встроенный набор' (HasLog $c 'встроенный дефолтный набор')
$c = WithConfig ([pscustomobject]@{ activeClients = @('happ') })
Check 'fallback: уточнение Happ xray parentName сохранено' (@($c.MatcherSpecs | Where-Object { $_ -like "*`tpersonal`txray`t`tHapp`t*" }).Count -eq 1)
$CatalogPath = $realCatalog30
$c = WithConfig ([pscustomobject]@{
    activeClients = @('mycorp')
    customClients = @([pscustomobject]@{ id='mycorp'; label='MyCorp'; group='work'; match=@([pscustomobject]@{ name='generic'; pathContains='CorpApp' }); services=@() })
})
Check 'work-матчер передан в MatcherSpecs с группой work' (@($c.MatcherSpecs | Where-Object { $_ -like "mycorp`twork`tgeneric`tCorpApp`t`t" }).Count -eq 1)
Check 'work-имя осталось в WorkNames' (@($c.WorkNames) -contains 'generic')
$c = WithConfig ([pscustomobject]@{ activeClients = @('ngate') })
Check 'каталожный work-матчер тоже в MatcherSpecs (work)' (@($c.MatcherSpecs | Where-Object { $_ -like "ngate`twork`tngateclient`t*" }).Count -eq 1)

Write-Host '--- находка 07: customClients[].services[] — службы своих программ ---'
$c = WithConfig ([pscustomobject]@{
    activeClients = @('myvpn')
    customClients = @([pscustomobject]@{ id = 'myvpn'; label = 'MyVPN'; group = 'personal'; match = @([pscustomobject]@{ name = 'myvpn' }); services = @('MyVpnSvc', 'MyVpnHelper') })
})
Check 'services[]: обе службы в ServiceNames' ((@($c.ServiceNames) -contains 'MyVpnSvc') -and (@($c.ServiceNames) -contains 'MyVpnHelper'))
$idx07 = @(); for ($i = 0; $i -lt @($c.ServiceNames).Count; $i++) { if (@($c.ServiceNames)[$i] -in @('MyVpnSvc','MyVpnHelper')) { $idx07 += $i } }
Check 'services[]: GUI myvpn у каждой пары' (@($idx07).Count -eq 2 -and (@($idx07 | Where-Object { @($c.ServiceApps)[$_] -ne 'myvpn' })).Count -eq 0)
Check 'services[]: клиент наблюдается (PersonalNames)' (@($c.PersonalNames) -contains 'myvpn')

$c = WithConfig ([pscustomobject]@{
    activeClients = @('myvpn')
    customClients = @([pscustomobject]@{ id = 'myvpn'; label = 'MyVPN'; group = 'personal'; match = @([pscustomobject]@{ name = 'myvpn' }); service = 'LegacySvc' })
})
Check 'legacy service: работает' (@($c.ServiceNames) -contains 'LegacySvc')

$c = WithConfig ([pscustomobject]@{
    activeClients = @('myvpn')
    customClients = @([pscustomobject]@{ id = 'myvpn'; label = 'MyVPN'; group = 'personal'; match = @([pscustomobject]@{ name = 'myvpn' }); services = @('A', 'B') })
    clientOverrides = [pscustomobject]@{ myvpn = [pscustomobject]@{ services = @('C') } }
})
Check 'override.services заменяет список своей программы' ((@($c.ServiceNames) -contains 'C') -and -not (@($c.ServiceNames) -contains 'A') -and -not (@($c.ServiceNames) -contains 'B'))

$c = WithConfig ([pscustomobject]@{
    activeClients = @('myvpn')
    customClients = @([pscustomobject]@{ id = 'myvpn'; label = 'MyVPN'; group = 'personal'; match = @([pscustomobject]@{ name = 'myvpn' }); services = @() })
})
Check 'services: [] → служб нет, клиент наблюдается' ((@($c.ServiceNames) -notcontains 'MyVpnSvc') -and (@($c.PersonalNames) -contains 'myvpn'))

$c = WithConfig ([pscustomobject]@{
    activeClients = @('myvpn')
    customClients = @([pscustomobject]@{ id = 'myvpn'; label = 'MyVPN'; group = 'personal'; match = @([pscustomobject]@{ name = 'myvpn' }); services = @('A', $null, '', '  ') })
})
Check 'services: пустые значения отброшены' (((@($c.ServiceNames) | Where-Object { $_ -in @('A', '', '  ') -or $null -eq $_ }) -join ',') -eq 'A')

$c = WithConfig ([pscustomobject]@{
    activeClients = @('myvpn')
    customClients = @([pscustomobject]@{ id = 'myvpn'; label = 'MyVPN'; group = 'personal'; match = @([pscustomobject]@{ name = 'myvpn' }); services = @('MyVpnSvc') })
    clientOverrides = [pscustomobject]@{ myvpn = [pscustomobject]@{ serviceStartup = 'manual' } }
})
Check 'services[] + политика manual: MyVpnSvc manual' ((PolicyOf $c 'MyVpnSvc') -ceq 'manual')

$c = WithConfig ([pscustomobject]@{
    activeClients = @('happ')
    clientOverrides = [pscustomobject]@{ happ = [pscustomobject]@{ services = @() } }
})
Check 'override.services=[]: служба каталожного клиента убрана' ((@($c.ServiceNames) -notcontains 'HappService') -and (@($c.PersonalNames) -contains 'happ'))

Write-Host '--- находка 28: политика auto применяется монитором ---'
Check 'manual + Manual -> ничего' ((Get-ServicePolicyTarget 'manual' 'Manual') -eq '')
Check 'manual + Automatic -> Manual' ((Get-ServicePolicyTarget 'manual' 'Automatic') -eq 'Manual')
Check 'manual + AutomaticDelayed -> Manual' ((Get-ServicePolicyTarget 'manual' 'AutomaticDelayed') -eq 'Manual')
Check 'manual + Disabled -> Manual' ((Get-ServicePolicyTarget 'manual' 'Disabled') -eq 'Manual')
Check 'auto + Manual -> Automatic' ((Get-ServicePolicyTarget 'auto' 'Manual') -eq 'Automatic')
Check 'auto + Automatic -> ничего' ((Get-ServicePolicyTarget 'auto' 'Automatic') -eq '')
Check 'auto + AutomaticDelayed -> ничего' ((Get-ServicePolicyTarget 'auto' 'AutomaticDelayed') -eq '')
Check 'auto + Disabled -> Automatic' ((Get-ServicePolicyTarget 'auto' 'Disabled') -eq 'Automatic')
Check 'none + Manual -> ничего' ((Get-ServicePolicyTarget 'none' 'Manual') -eq '')
Check 'Missing -> ничего (любая политика)' (((Get-ServicePolicyTarget 'manual' 'Missing') -eq '') -and ((Get-ServicePolicyTarget 'auto' 'Missing') -eq ''))
$monSrc28 = [IO.File]::ReadAllText((Join-Path $repo 'AppArbiter.ps1'))
Check 'sweep: обрабатывает manual и auto' ($monSrc28.Contains("if (`$policy -ne 'manual' -and `$policy -ne 'auto') { continue }"))
Check 'sweep: целевой тип из Get-ServicePolicyTarget' ($monSrc28.Contains('$target = Get-ServicePolicyTarget $policy $type'))
Check 'sweep: Set-Service по $target' ($monSrc28.Contains('Set-Service -Name $name -StartupType $target -ErrorAction Stop'))
Check 'idle-политика (SetIdlePolicy) — только manual' ($monSrc28.Contains("if (@(`$cfg.ServicePolicies)[`$i] -eq 'manual') { `$manualServices += @(`$cfg.ServiceNames)[`$i] }"))


Write-Host '--- находка 68: serviceOnly-демоны не попадают в PersonalNames ---'
$c = WithConfig ([pscustomobject]@{ activeClients = @('tailscale','mullvad','zerotier') })
$pn68 = @($c.PersonalNames)
Check 'serviceOnly: tailscaled не в PersonalNames' ($pn68 -notcontains 'tailscaled')
Check 'serviceOnly: mullvad-gui не в PersonalNames' ($pn68 -notcontains 'mullvad-gui')
Check 'serviceOnly: mullvad-daemon не в PersonalNames' ($pn68 -notcontains 'mullvad-daemon')
Check 'serviceOnly: zerotier-one_x64 не в PersonalNames' ($pn68 -notcontains 'zerotier-one_x64')
Check 'serviceOnly: GUI tailscale-ipn остаётся в PersonalNames' ($pn68 -contains 'tailscale-ipn')
Check 'serviceOnly: службы клиентов сохраняются' ((@($c.ServiceNames) -contains 'Tailscale') -and (@($c.ServiceNames) -contains 'MullvadVPN') -and (@($c.ServiceNames) -contains 'ZeroTierOneService'))
Check 'serviceOnly: в MatcherSpecs нет tailscaled' (@($c.MatcherSpecs | Where-Object { $_ -like "*`ttailscaled`t*" }).Count -eq 0)

Write-Host '--- 1.20.86: ivpn-service serviceOnly ---'
$cIv86 = WithConfig ([pscustomobject]@{ activeClients = @('ivpn') })
Check 'serviceOnly: ivpn-service не в PersonalNames' (@($cIv86.PersonalNames) -notcontains 'ivpn-service')
Check 'serviceOnly: GUI ivpn остаётся в PersonalNames' (@($cIv86.PersonalNames) -contains 'ivpn')
Check 'serviceOnly: служба IVPN сохраняется в ServiceNames' (@($cIv86.ServiceNames) -contains 'IVPN')

Remove-Item $tmpDir -Recurse -Force -ErrorAction SilentlyContinue
Write-Host ''
Write-Host ("Итого: {0} ok, {1} FAIL" -f $script:pass, $script:fail)
if ($script:fail -gt 0) { exit 1 }
