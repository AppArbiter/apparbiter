#Requires -Version 5.0
$ErrorActionPreference = 'SilentlyContinue'

$AppVersion = '1.20.25'

# Один экземпляр монитора (имя совпадает с проверкой в TrayIcon.ps1)
$mutex = New-Object System.Threading.Mutex($false, 'Global\AppArbiterMonitor_v1')
if (-not $mutex.WaitOne(0)) { exit }

$LogDir    = Join-Path $env:ProgramData 'AppArbiter'
if (-not (Test-Path $LogDir)) { New-Item -Path $LogDir -ItemType Directory -Force | Out-Null }
$LogPath   = Join-Path $LogDir 'monitor.log'
$StatsPath = Join-Path $LogDir 'stats.log'
$ConfigPath  = Join-Path $LogDir 'config.json'
$LearnedPath = Join-Path $LogDir 'learned-rules.txt'
$PendingPath = Join-Path $LogDir 'pending-decision.json'
$CatalogPath = Join-Path $PSScriptRoot 'clients.catalog.json'
$MaxLogBytes = 1MB

# ---------- разрешение конфигурации (каталог + config.json) ----------
# Дефолтный набор отслеживаемых клиентов задан ДВУМЯ списками по группам.
# Это список «кого мониторить» (activeClients), а не принадлежность к группе:
# группа каждого клиента берётся из его defaultGroup в clients.catalog.json.
$DefaultWorkActive     = @('ngate', 'iva', 'onyx', 'citrix')  # рабочая группа
$DefaultPersonalActive = @('happ', 'flclash', 'v2rayn')       # личный VPN (Happ, FlClash, v2rayN)
$DefaultActive = @($DefaultWorkActive + $DefaultPersonalActive)

function Resolve-AppConfig {
    $result = @{
        GraceSec = 10; Logs = @(); WorkNames = @(); PersonalNames = @()
        MatcherSpecs = @(); LearnedSpecs = @()
        ServiceApps = @(); ServiceNames = @(); ActiveLabels = @()
    }

    # каталог клиентов (read-only, поставляется с программой)
    $catalog = $null
    if (Test-Path $CatalogPath) {
        try { $catalog = (Get-Content $CatalogPath -Raw -Encoding UTF8 | ConvertFrom-Json).clients }
        catch { $result.Logs += "config: не удалось прочитать каталог $CatalogPath ($($_.Exception.Message))" }
    }
    if (-not $catalog) {
        $result.Logs += 'config: каталог недоступен, использую встроенный дефолтный набор'
        $catalog = @(
            [pscustomobject]@{ id='ngate'; label='NGate'; defaultGroup='work'; service='ngatetunservice'; match=@([pscustomobject]@{name='ngateclient'}) },
            [pscustomobject]@{ id='iva'; label='IVA Connect'; defaultGroup='work'; service=$null; match=@([pscustomobject]@{name='IVA Connect'}) },
            [pscustomobject]@{ id='onyx'; label='Onyx'; defaultGroup='work'; service=$null; match=@([pscustomobject]@{name='Onyx'}) },
            [pscustomobject]@{ id='citrix'; label='Citrix Workspace'; defaultGroup='work'; service=$null; match=@([pscustomobject]@{name='Citrix.DesktopViewer.App'},[pscustomobject]@{name='Citrix.EngineUI.App'}) },
            [pscustomobject]@{ id='happ'; label='Happ'; defaultGroup='personal'; service='HappService'; match=@([pscustomobject]@{name='Happ'},[pscustomobject]@{name='happd'},[pscustomobject]@{name='xray';parentName='Happ'}) },
            [pscustomobject]@{ id='flclash'; label='FlClash'; defaultGroup='personal'; service='FlClashHelperService'; match=@([pscustomobject]@{name='FlClashX'},[pscustomobject]@{name='FlClash'},[pscustomobject]@{name='FlClashCore'}) }
        )
    }
    $byId = @{}
    foreach ($c in $catalog) { $byId[$c.id] = $c }

    # пользовательский конфиг
    $user = $null
    if (Test-Path $ConfigPath) {
        try { $user = Get-Content $ConfigPath -Raw -Encoding UTF8 | ConvertFrom-Json }
        catch { $result.Logs += "config: не удалось прочитать $ConfigPath, использую дефолты ($($_.Exception.Message))" }
    }

    # пользовательские клиенты (customClients): слой поверх каталога, под clientOverrides
    if ($user -and $user.PSObject.Properties.Match('customClients').Count -gt 0 -and $user.customClients) {
        foreach ($cc in @($user.customClients)) {
            if (-not $cc -or -not $cc.id) { $result.Logs += 'config: запись customClients без id пропущена'; continue }
            $cid = [string]$cc.id
            if ($cid -notmatch '^[a-z0-9][a-z0-9-]{0,31}$') {
                $result.Logs += "config: customClients id '$cid' недопустим (нужны a-z, 0-9, дефис; до 32 символов), пропущен"
                continue
            }
            if ($byId.ContainsKey($cid)) {
                $result.Logs += "config: customClients id '$cid' совпадает с каталожным, пропущен (для правки каталожного клиента используйте clientOverrides)"
                continue
            }
            $cm = @()
            if ($cc.PSObject.Properties.Match('match').Count -gt 0) {
                foreach ($m in @($cc.match)) { if ($m -and $m.name) { $cm += $m } }
            }
            if (-not $cm) { $result.Logs += "config: customClients '$cid' без имён процессов в match, пропущен"; continue }
            $cgrp = 'personal'
            if ($cc.PSObject.Properties.Match('group').Count -gt 0 -and $cc.group -eq 'work') { $cgrp = 'work' }
            $clbl = $cid
            if ($cc.PSObject.Properties.Match('label').Count -gt 0 -and $cc.label) { $clbl = $cc.label }
            $csvc = $null
            if ($cc.PSObject.Properties.Match('service').Count -gt 0 -and $cc.service) { $csvc = $cc.service }
            $byId[$cid] = [pscustomobject]@{ id=$cid; label=$clbl; defaultGroup=$cgrp; service=$csvc; match=$cm }
            $result.Logs += "config: пользовательский клиент '$cid' ($cgrp)"
        }
    }

    # период сверки служб: 0 — только при старте, иначе 10..600
    $svcCheck = 60
    if ($user -and $user.PSObject.Properties.Match('serviceCheckSec').Count -gt 0 -and $null -ne $user.serviceCheckSec) {
        try {
            $sc = [int]$user.serviceCheckSec
            if ($sc -eq 0 -or ($sc -ge 10 -and $sc -le 600)) { $svcCheck = $sc }
            else { $result.Logs += "config: serviceCheckSec=$sc вне диапазона (0 или 10..600), применено 60" }
        } catch { $result.Logs += "config: serviceCheckSec не число, применено 60" }
    }
    $result.ServiceCheckSec = $svcCheck

    # grace period (новый ключ startupGraceSec, legacy StartupGraceSec)
    $grace = 10
    if ($user) {
        $g = $null
        if ($user.PSObject.Properties.Match('startupGraceSec').Count -gt 0) { $g = $user.startupGraceSec }
        elseif ($user.PSObject.Properties.Match('StartupGraceSec').Count -gt 0) { $g = $user.StartupGraceSec }
        if ($null -ne $g) {
            $gi = [int]$g
            if ($gi -ge 0 -and $gi -le 600) { $grace = $gi }
            else { $result.Logs += "config: startupGraceSec=$g вне диапазона 0..600, использую 10" }
        }
    }
    $result.GraceSec = $grace

    # активные клиенты
    $active = $null
    if ($user -and $user.PSObject.Properties.Match('activeClients').Count -gt 0 -and $user.activeClients) {
        $active = @($user.activeClients)
    }
    if (-not $active) { $active = $DefaultActive }

    # карта групп из config.groups
    $groupMap = @{}
    if ($user -and $user.PSObject.Properties.Match('groups').Count -gt 0 -and $user.groups) {
        foreach ($grp in $user.groups) {
            if ($grp.members) { foreach ($m in $grp.members) { $groupMap[$m] = $grp.id } }
        }
    }
    $overrides = $null
    if ($user -and $user.PSObject.Properties.Match('clientOverrides').Count -gt 0) { $overrides = $user.clientOverrides }

    $workNames     = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
    $personalNames = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
    $matcherSpecs = @(); $serviceApps = @(); $serviceNames = @(); $activeLabels = @(); $servicePolicies = @()

    foreach ($id in $active) {
        if (-not $byId.ContainsKey($id)) { $result.Logs += "config: неизвестный клиент '$id' пропущен"; continue }
        $c = $byId[$id]
        $match = $c.match; $service = $c.service; $label = $c.label
        # служб у программы может быть несколько: catalogue service + services, override заменяет список
        $services = @()
        if ($c.PSObject.Properties.Match('services').Count -gt 0 -and $c.services) { $services = @($c.services) }
        elseif ($service) { $services = @([string]$service) }
        if ($overrides -and $overrides.PSObject.Properties.Match($id).Count -gt 0) {
            $o = $overrides.$id
            if ($o.PSObject.Properties.Match('match').Count -gt 0 -and $o.match) { $match = $o.match }
            if ($o.PSObject.Properties.Match('services').Count -gt 0) { $services = @($o.services) }
            elseif ($o.PSObject.Properties.Match('service').Count -gt 0) {
                if ($o.service) { $services = @([string]$o.service) } else { $services = @() }
            }
            if ($o.PSObject.Properties.Match('label').Count -gt 0 -and $o.label) { $label = $o.label }
        }
        # политика типа запуска службы: none — не трогать без явного согласия установщика
        $svcPolicy = 'none'
        if ($overrides -and $overrides.PSObject.Properties.Match($id).Count -gt 0) {
            $op = $overrides.$id
            if ($op.PSObject.Properties.Match('serviceStartup').Count -gt 0 -and $op.serviceStartup) { $svcPolicy = ([string]$op.serviceStartup).ToLowerInvariant() }
        }
        if ($svcPolicy -ne 'manual' -and $svcPolicy -ne 'auto' -and $svcPolicy -ne 'none') {
            $result.Logs += "config: недопустимая политика службы '$svcPolicy' у '$id', применена none"
            $svcPolicy = 'none'
        }
        $group = $null
        if ($groupMap.ContainsKey($id)) { $group = $groupMap[$id] }
        elseif ($c.defaultGroup) { $group = $c.defaultGroup }
        else { $group = 'personal' }
        if ($group -ne 'work' -and $group -ne 'personal') { $group = 'personal' }
        $activeLabels += $label

        $guiName = $null
        foreach ($m in $match) {
            $nm = $m.name
            if (-not $nm) { continue }
            if (-not $guiName) { $guiName = $nm }
            $pc = ''; $pn = ''; $cc = ''
            if ($m.PSObject.Properties.Match('pathContains').Count -gt 0 -and $m.pathContains) { $pc = $m.pathContains }
            if ($m.PSObject.Properties.Match('parentName').Count -gt 0 -and $m.parentName) { $pn = $m.parentName }
            if ($m.PSObject.Properties.Match('cmdlineContains').Count -gt 0 -and $m.cmdlineContains) { $cc = $m.cmdlineContains }
            if ($group -eq 'work') { [void]$workNames.Add($nm) }
            else {
                [void]$personalNames.Add($nm)
                $matcherSpecs += ($id + "`t" + 'personal' + "`t" + $nm + "`t" + $pc + "`t" + $pn + "`t" + $cc)
            }
        }
        foreach ($svc in @($services)) {
            if (-not $svc) { continue }
            if (-not $guiName) { continue }
            $serviceApps += $guiName; $serviceNames += [string]$svc; $servicePolicies += $svcPolicy
        }
    }

    # обученные правила
    $learnedSpecs = @()
    if ($user -and $user.PSObject.Properties.Match('learnedRules').Count -gt 0 -and $user.learnedRules) {
        foreach ($r in $user.learnedRules) {
            if (-not $r.action -or -not $r.name) { continue }
            $cid = ''; $grp = 'personal'; $pc = ''; $pn = ''
            if ($r.PSObject.Properties.Match('clientId').Count -gt 0 -and $r.clientId) { $cid = $r.clientId }
            if ($r.PSObject.Properties.Match('group').Count -gt 0 -and $r.group) { $grp = $r.group }
            if ($r.PSObject.Properties.Match('pathContains').Count -gt 0 -and $r.pathContains) { $pc = $r.pathContains }
            if ($r.PSObject.Properties.Match('parentName').Count -gt 0 -and $r.parentName) { $pn = $r.parentName }
            $learnedSpecs += ($r.action + "`t" + $cid + "`t" + $grp + "`t" + $r.name + "`t" + $pc + "`t" + $pn)
        }
    }

    $result.WorkNames     = @($workNames)
    $result.PersonalNames = @($personalNames)
    $result.MatcherSpecs  = $matcherSpecs
    $result.LearnedSpecs  = $learnedSpecs
    $result.ServiceApps   = $serviceApps
    $result.ServiceNames  = $serviceNames
    $result.ServicePolicies = $servicePolicies
    $result.ActiveLabels  = $activeLabels
    return $result
}

# --- Политика служб: чистая логика (проверяется харнессом tools/service-policy-test.ps1) ---

# Значение реестра Start -> имя типа запуска: 2=авто, 3=вручную, 4=отключена.
function Convert-ServiceStartValue {
    param([int]$Start, [int]$Delayed = 0)
    switch ($Start) {
        2 { if ($Delayed -eq 1) { 'AutomaticDelayed' } else { 'Automatic' } }
        3 { 'Manual' }
        4 { 'Disabled' }
        default { 'Unknown' }
    }
}

# Антифлап: не более Limit попыток за WindowSec; после исчерпания — пауза до последней попытки + WindowSec.
function Test-ServiceAttemptAllowed {
    param([double[]]$Attempts, [double]$Now, [int]$Limit = 3, [int]$WindowSec = 600)
    $recent = @($Attempts | Where-Object { ($Now - $_) -lt $WindowSec })
    if ($recent.Count -lt $Limit) { return @{ Allowed = $true; RetryAfterSec = 0; Recent = $recent.Count } }
    $last = [double](($recent | Measure-Object -Maximum).Maximum)
    $wait = [int][Math]::Ceiling($WindowSec - ($Now - $last))
    if ($wait -lt 0) { $wait = 0 }
    return @{ Allowed = $false; RetryAfterSec = $wait; Recent = $recent.Count }
}

# Тип запуска из реестра службы; 'Missing' — службы нет.
function Get-ServiceStartupType {
    param([string]$Name)
    try {
        $p = Get-ItemProperty -Path "HKLM:\SYSTEM\CurrentControlSet\Services\$Name" -ErrorAction Stop
        $delayed = 0
        if ($p.PSObject.Properties.Match('DelayedAutostart').Count -gt 0 -and $p.DelayedAutostart) { $delayed = [int]$p.DelayedAutostart }
        return Convert-ServiceStartValue -Start ([int]$p.Start) -Delayed $delayed
    } catch { return 'Missing' }
}

$DataFileNames = @('config.json', 'config.json.bak', 'config.json.tmp', 'launchers.json',
                  'learned-rules.txt', 'pending-decision.json', 'monitor.log', 'stats.log', 'tray.log', 'editor.log')
$RuntimeScriptNames = @('AppArbiter.ps1', 'TrayIcon.ps1', 'AppArbiterConfig.ps1', 'clients.catalog.json')

function Test-UsersRule {
    param($Rule)
    try { return $Rule.IdentityReference.Translate([System.Security.Principal.SecurityIdentifier]).Value -eq 'S-1-5-32-545' }
    catch { return $false }
}

# Запрет записи скриптов для Users; смену ACL не запрещаем, иначе установщик
# не смог бы снять запрет при обновлении файлов.
function Get-ScriptWriteDenyRights {
    return ([System.Security.AccessControl.FileSystemRights]::WriteData -bor
            [System.Security.AccessControl.FileSystemRights]::AppendData -bor
            [System.Security.AccessControl.FileSystemRights]::WriteAttributes -bor
            [System.Security.AccessControl.FileSystemRights]::WriteExtendedAttributes -bor
            [System.Security.AccessControl.FileSystemRights]::Delete)
}

# Папка — чтение/выполнение и создание файлов; файлы данных наследуют Modify;
# скрипты защищены явным запретом записи. Вызывается на каждом watchdog-тике,
# чтобы новые файлы данных не оставались недоступными трею.
# Папка данных в мониторе называется $LogDir (не $DataDir): необъявленная
# переменная давала Get-Acl с пустым путём и ERROR на каждом тике.
# Сравнение правил доступа: бит Synchronize (0x100000) не входит в наши маски
# и может появляться при чтении ACL, поэтому перед сравнением его отбрасываем.
function Test-AclRuleSame($a, $b) {
    $mask = 0xEFFFFF
    if (([int]$a.FileSystemRights -band $mask) -ne ([int]$b.FileSystemRights -band $mask)) { return $false }
    if ([string]$a.InheritanceFlags -ne [string]$b.InheritanceFlags) { return $false }
    if ([string]$a.PropagationFlags -ne [string]$b.PropagationFlags) { return $false }
    return $true
}
function Update-DataFileAcl {
    $changes = @()
    $users = $null
    try { $users = New-Object System.Security.Principal.SecurityIdentifier 'S-1-5-32-545' } catch { return }
    try {
        $acl = Get-Acl -Path $LogDir
        $dirty = $false
        # Эталонный набор прав Users на папку данных. Сверяемся с ним, а не «ищем
        # право записи по битам»: CreateFiles входит в маску Write, поэтому прежняя
        # проверка снимала собственное правило «чтение + создание файлов» и добавляла
        # его заново каждый тик (в monitor.log — бесконечные строки acl:).
        $desired = @(
            (New-Object System.Security.AccessControl.FileSystemAccessRule($users,
                ([System.Security.AccessControl.FileSystemRights]::ReadAndExecute -bor [System.Security.AccessControl.FileSystemRights]::CreateFiles),
                [System.Security.AccessControl.InheritanceFlags]::None,
                [System.Security.AccessControl.PropagationFlags]::None,
                [System.Security.AccessControl.AccessControlType]::Allow)),
            (New-Object System.Security.AccessControl.FileSystemAccessRule($users,
                [System.Security.AccessControl.FileSystemRights]::Modify,
                [System.Security.AccessControl.InheritanceFlags]::ObjectInherit,
                [System.Security.AccessControl.PropagationFlags]::InheritOnly,
                [System.Security.AccessControl.AccessControlType]::Allow)),
            # Подпапки (launchers) И файлы в них: ObjectInherit обязателен, иначе файлы в
            # launchers\ не получают RX, и ярлыки Gate молча не запускаются после первого
            # тика (находка 03). Без InheritOnly — папка launchers тоже доступна Users.
            (New-Object System.Security.AccessControl.FileSystemAccessRule($users,
                [System.Security.AccessControl.FileSystemRights]::ReadAndExecute,
                ([System.Security.AccessControl.InheritanceFlags]::ContainerInherit -bor [System.Security.AccessControl.InheritanceFlags]::ObjectInherit),
                [System.Security.AccessControl.PropagationFlags]::None,
                [System.Security.AccessControl.AccessControlType]::Allow))
        )
        $current = @()
        foreach ($r in @($acl.Access)) {
            if ($r.AccessControlType -eq 'Allow' -and -not $r.IsInherited -and (Test-UsersRule $r)) { $current += $r }
        }
        $inOrder = $acl.AreAccessRulesProtected -and (@($current).Count -eq @($desired).Count)
        if ($inOrder) {
            foreach ($d in $desired) {
                $found = $false
                foreach ($c in $current) { if (Test-AclRuleSame $c $d) { $found = $true; break } }
                if (-not $found) { $inOrder = $false; break }
            }
        }
        if (-not $inOrder) {
            # наследуемые ACE снимаются только после отключения наследования с копированием
            if (-not $acl.AreAccessRulesProtected) { $acl.SetAccessRuleProtection($true, $true) }
            foreach ($r in @($acl.Access)) {
                if ($r.AccessControlType -eq 'Allow' -and (Test-UsersRule $r)) { [void]$acl.RemoveAccessRuleSpecific($r) }
            }
            foreach ($d in $desired) { $acl.AddAccessRule($d) }
            $dirty = $true
            $changes += 'папка: права Users приведены к эталону (чтение+создание, записи в скрипты нет)'
        }
        if ($dirty) { Set-Acl -Path $LogDir -AclObject $acl }
    } catch { [ProcessGuard]::Log("ERROR: acl папки данных: $($_.Exception.Message)"); return }

    foreach ($n in $RuntimeScriptNames) {
        $p = Join-Path $LogDir $n
        if (-not (Test-Path -LiteralPath $p)) { continue }
        try {
            $sacl = Get-Acl -Path $p
            $has = $false
            foreach ($r in @($sacl.Access)) {
                if ($r.AccessControlType -eq 'Deny' -and -not $r.IsInherited -and (Test-UsersRule $r)) { $has = $true }
            }
            if (-not $has) {
                $rule = New-Object System.Security.AccessControl.FileSystemAccessRule($users, (Get-ScriptWriteDenyRights),
                    [System.Security.AccessControl.InheritanceFlags]::None,
                    [System.Security.AccessControl.PropagationFlags]::None,
                    [System.Security.AccessControl.AccessControlType]::Deny)
                $sacl.AddAccessRule($rule)
                Set-Acl -Path $p -AclObject $sacl
                $changes += "$n : запрет записи для Users"
            }
        } catch { [ProcessGuard]::Log("ERROR: acl $p : $($_.Exception.Message)") }
    }

    # Лаунчер лежит в подпапке launchers\ — на него ссылаются все ярлыки «(проверка VPN)».
    # До 1.20.23 правило подпапок не включало ObjectInherit: после первого тика файл
    # оставался без единого ACE для Users, и запуск ярлыка от обычного пользователя падал
    # с Access denied при скрытом окне — «клик и ничего» (находка 03). Здесь каждый тик
    # проверяем: Users — чтение/выполнение (RX) и запрет записи/удаления (Deny).
    $lps = Join-Path (Join-Path $LogDir 'launchers') 'Start-WorkApp.ps1'
    if (Test-Path -LiteralPath $lps) {
        try {
            $lacl = Get-Acl -Path $lps
            $ldirty = $false
            $hasRx = $false
            $hasDeny = $false
            foreach ($r in @($lacl.Access)) {
                if (-not (Test-UsersRule $r)) { continue }
                if ($r.AccessControlType -eq 'Allow' -and
                    (($r.FileSystemRights -band [System.Security.AccessControl.FileSystemRights]::ReadAndExecute) -eq [System.Security.AccessControl.FileSystemRights]::ReadAndExecute)) { $hasRx = $true }
                if ($r.AccessControlType -eq 'Deny' -and -not $r.IsInherited) { $hasDeny = $true }
            }
            if (-not $hasRx) {
                $lacl.AddAccessRule((New-Object System.Security.AccessControl.FileSystemAccessRule($users,
                    [System.Security.AccessControl.FileSystemRights]::ReadAndExecute,
                    [System.Security.AccessControl.InheritanceFlags]::None,
                    [System.Security.AccessControl.PropagationFlags]::None,
                    [System.Security.AccessControl.AccessControlType]::Allow)))
                $ldirty = $true
                $changes += 'launchers\Start-WorkApp.ps1: Users чтение/выполнение'
            }
            if (-not $hasDeny) {
                $lacl.AddAccessRule((New-Object System.Security.AccessControl.FileSystemAccessRule($users, (Get-ScriptWriteDenyRights),
                    [System.Security.AccessControl.InheritanceFlags]::None,
                    [System.Security.AccessControl.PropagationFlags]::None,
                    [System.Security.AccessControl.AccessControlType]::Deny)))
                $ldirty = $true
                $changes += 'launchers\Start-WorkApp.ps1: запрет записи для Users'
            }
            if ($ldirty) { Set-Acl -Path $lps -AclObject $lacl }
        } catch { [ProcessGuard]::Log("ERROR: acl $lps : $($_.Exception.Message)") }
    }

    $files = @()
    foreach ($n in $DataFileNames) { $files += (Join-Path $LogDir $n) }
    $files += @(Get-ChildItem -Path $LogDir -Filter '*.log' -File -ErrorAction SilentlyContinue | ForEach-Object { $_.FullName })
    foreach ($f in $files) {
        if (-not (Test-Path -LiteralPath $f)) { continue }
        try {
            $facl = Get-Acl -Path $f
            $hasMod = $false
            foreach ($r in @($facl.Access)) {
                if ($r.AccessControlType -eq 'Allow' -and (Test-UsersRule $r) -and
                    (($r.FileSystemRights -band [System.Security.AccessControl.FileSystemRights]::Modify) -eq [System.Security.AccessControl.FileSystemRights]::Modify)) { $hasMod = $true }
            }
            if (-not $hasMod) {
                $rule = New-Object System.Security.AccessControl.FileSystemAccessRule($users,
                    [System.Security.AccessControl.FileSystemRights]::Modify,
                    [System.Security.AccessControl.InheritanceFlags]::None,
                    [System.Security.AccessControl.PropagationFlags]::None,
                    [System.Security.AccessControl.AccessControlType]::Allow)
                $facl.AddAccessRule($rule)
                Set-Acl -Path $f -AclObject $facl
                $changes += "$(Split-Path $f -Leaf): Users Modify"
            }
        } catch { [ProcessGuard]::Log("ERROR: acl $f : $($_.Exception.Message)") }
    }
    foreach ($c in $changes) { [ProcessGuard]::Log("acl: $c") }
}

$script:SvcAttempts = @{}
$script:SvcWarned = @{}

# Сверка типа запуска и состояния служб с политикой manual.
function Invoke-ServicePolicySweep {
    $names = @($cfg.ServiceNames)
    $policies = @($cfg.ServicePolicies)
    for ($i = 0; $i -lt $names.Count; $i++) {
        $name = $names[$i]
        $policy = 'none'
        if ($i -lt $policies.Count) { $policy = $policies[$i] }
        if ($policy -ne 'manual') { continue }
        $type = Get-ServiceStartupType -Name $name
        if ($type -eq 'Missing' -or $type -eq 'Manual') { continue }
        if (-not $script:SvcAttempts.ContainsKey($name)) { $script:SvcAttempts[$name] = New-Object 'System.Collections.Generic.List[double]' }
        $now = [double](Get-Date -UFormat %s)
        $chk = Test-ServiceAttemptAllowed -Attempts @($script:SvcAttempts[$name]) -Now $now
        if (-not $chk.Allowed) {
            if (-not $script:SvcWarned.ContainsKey($name)) {
                $script:SvcWarned[$name] = $true
                [ProcessGuard]::Log("service-policy: не удалось удержать тип «Вручную» для $name (клиент сбрасывает его), пауза $($chk.RetryAfterSec) с")
            }
            continue
        }
        $script:SvcAttempts[$name].Add($now)
        [void]$script:SvcWarned.Remove($name)
        try {
            Set-Service -Name $name -StartupType Manual -ErrorAction Stop
            [ProcessGuard]::Log("service-policy: $name тип запуска $type -> Manual")
        } catch {
            [ProcessGuard]::Log("ERROR: service-policy $name не удалось задать Manual: $($_.Exception.Message)")
        }
    }
    [void][ServiceManager]::ReconcileIdle()
}

$cfg = Resolve-AppConfig
$ConfigGraceSec = $cfg.GraceSec
# кэш обученных правил для живого перечитывания монитором (трей обновляет его при ответе)
try { $cfg.LearnedSpecs | Set-Content -Path $LearnedPath -Encoding UTF8 }
catch { $cfg.Logs += "config: не удалось записать $LearnedPath ($($_.Exception.Message))" }

Add-Type -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Management;
using System.Text;
using System.Threading;
using System.Windows.Forms;
using System.ServiceProcess;

public static class ProcessGuard
{
    private class Matcher { public string ClientId, Name, PathContains, ParentName, CmdlineContains; }
    private class Learned { public string Action, ClientId, Group, Name, PathContains, ParentName; }

    private static HashSet<string> _workNames;
    private static HashSet<string> _personalNames;
    private static List<Matcher> _matchers = new List<Matcher>();
    private static List<Learned> _learned = new List<Learned>();
    private static string _pendingPath;
    private static string _learnedPath;
    private static ManagementEventWatcher _watcher;
    private static readonly object _watcherLock = new object();
    private static bool _powerHooked;
    private static readonly object _logLock = new object();
    private static readonly object _fileLock = new object();
    private static HashSet<int> _reportInProgress = new HashSet<int>();

    public static void Log(string message)
    {
        string logDir = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.CommonApplicationData), "AppArbiter");
        string logPath = Path.Combine(logDir, "monitor.log");
        string line = DateTime.Now.ToString("yyyy-MM-dd HH:mm:ss.fff") + "  [arb]  " + message + Environment.NewLine;
        lock (_logLock)
        {
            try
            {
                if (!Directory.Exists(logDir)) Directory.CreateDirectory(logDir);
                var fi = new FileInfo(logPath);
                if (fi.Exists && fi.Length > 1048576)
                {
                    string stamp = DateTime.Now.ToString("yyyyMMdd-HHmmss");
                    File.Move(logPath, Path.Combine(logDir, "monitor-" + stamp + ".log"));
                }
                File.AppendAllText(logPath, line, new UTF8Encoding(true));
            }
            catch { }
        }
    }

    public static void LogStat(string victim)
    {
        string logDir = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.CommonApplicationData), "AppArbiter");
        string statsPath = Path.Combine(logDir, "stats.log");
        string line = DateTime.Now.ToString("yyyy-MM-dd HH:mm:ss") + "  " + victim + Environment.NewLine;
        lock (_logLock)
        {
            try
            {
                if (!Directory.Exists(logDir)) Directory.CreateDirectory(logDir);
                File.AppendAllText(statsPath, line, new UTF8Encoding(true));
            }
            catch { }
        }
    }

    private static string GetBaseName(string fileName)
    {
        return fileName.EndsWith(".exe", StringComparison.OrdinalIgnoreCase)
            ? fileName.Substring(0, fileName.Length - 4) : fileName;
    }

    // Живое перечитывание обученных правил (трей обновляет файл при ответе пользователя).
    private static void LoadLearned()
    {
        var list = new List<Learned>();
        try
        {
            if (File.Exists(_learnedPath))
            {
                foreach (var line in File.ReadAllLines(_learnedPath))
                {
                    if (string.IsNullOrWhiteSpace(line)) continue;
                    var p = line.Split('\t');
                    if (p.Length < 6) continue;
                    list.Add(new Learned { Action = p[0], ClientId = p[1], Group = p[2], Name = p[3], PathContains = p[4], ParentName = p[5] });
                }
            }
        }
        catch { }
        _learned = list;
    }

    public static void Start(string[] workNames, string[] personalNames, string[] matcherSpecs, string[] learnedSpecs, string pendingPath, string learnedPath)
    {
        _pendingPath = pendingPath;
        _learnedPath = learnedPath;
        _workNames = new HashSet<string>(workNames ?? new string[0], StringComparer.OrdinalIgnoreCase);
        _personalNames = new HashSet<string>(personalNames ?? new string[0], StringComparer.OrdinalIgnoreCase);

        _matchers = new List<Matcher>();
        if (matcherSpecs != null)
        {
            foreach (var s in matcherSpecs)
            {
                var p = s.Split('\t');
                if (p.Length < 6) continue;
                _matchers.Add(new Matcher { ClientId = p[0], Name = p[2], PathContains = p[3], ParentName = p[4], CmdlineContains = p[5] });
            }
        }

        LoadLearned();
        if (_learned.Count == 0 && learnedSpecs != null)
        {
            foreach (var s in learnedSpecs)
            {
                var p = s.Split('\t');
                if (p.Length < 6) continue;
                _learned.Add(new Learned { Action = p[0], ClientId = p[1], Group = p[2], Name = p[3], PathContains = p[4], ParentName = p[5] });
            }
        }

        HookPowerEvents();
        RestartWatcher("start");
        CheckInitialState();
    }

    // Пересоздание WMI-подписки из текущих активных имён.
    // Нужно после сна/гибернации и при неожиданной остановке подписки:
    // ManagementEventWatcher переживает suspend, но события больше не доставляются.
    public static void RestartWatcher(string reason)
    {
        lock (_watcherLock)
        {
            var all = new HashSet<string>(_workNames ?? new HashSet<string>(), StringComparer.OrdinalIgnoreCase);
            if (_personalNames != null) foreach (var n in _personalNames) all.Add(n);

            bool hadWatcher = (_watcher != null);
            if (_watcher != null)
            {
                // Обработчики снимаем ДО Stop(): иначе штатная остановка приходит
                // в OnWatcherStopped как авария (CallCanceled) и запускает второе
                // восстановление, оставляя в памяти лишний вотчер.
                try { _watcher.Stopped -= OnWatcherStopped; } catch { }
                try { _watcher.EventArrived -= OnProcessStart; } catch { }
                try { _watcher.Stop(); } catch { }
                try { _watcher.Dispose(); } catch { }
                _watcher = null;
            }

            if (all.Count == 0) { Log("guard: нет активных клиентов, WMI-подписка не создана"); return; }

            var parts = new List<string>();
            foreach (var n in all) parts.Add("ProcessName='" + n.Replace("'", "''") + ".exe'");
            string wql = "SELECT * FROM Win32_ProcessStartTrace WHERE " + string.Join(" OR ", parts);
            try
            {
                var w = new ManagementEventWatcher(new WqlEventQuery(wql));
                w.EventArrived += OnProcessStart;
                w.Stopped += OnWatcherStopped;
                w.Start();
                _watcher = w;
                // Штатный цикл watchdog не логируем: иначе строка раз в минуту
                // вытесняет конфликты из 100-строчного окна, которое читает трей.
                if (reason != "watchdog" || !hadWatcher)
                    Log("WMI subscription active (" + all.Count + " process names; reason=" + reason + ")");
            }
            catch (Exception ex) { Log("ERROR: WMI subscription failed (" + reason + "): " + ex.Message); }
        }
    }

    // Подписка умерла (например, перезапущен WMI-сервис) — пересоздаём.
    private static void OnWatcherStopped(object sender, StoppedEventArgs e)
    {
        Log("WMI subscription stopped unexpectedly: " + (e != null ? Convert.ToString(e.Status) : "unknown"));
        try { RestartWatcher("stopped-event"); }
        catch (Exception ex) { Log("ERROR: watcher restart failed: " + ex.Message); }
    }

    // Выход из сна: подписка не переживает suspend, восстанавливаем её и закрываем окно конфликта.
    private static void HookPowerEvents()
    {
        if (_powerHooked) return;
        try
        {
            Microsoft.Win32.SystemEvents.PowerModeChanged += OnPowerModeChanged;
            _powerHooked = true;
            Log("power-mode hook installed (resume recovery)");
        }
        catch (Exception ex) { Log("ERROR: power-mode hook failed: " + ex.Message); }
    }

    private static void OnPowerModeChanged(object sender, Microsoft.Win32.PowerModeChangedEventArgs e)
    {
        try
        {
            if (e.Mode != Microsoft.Win32.PowerModes.Resume) return;
            Log("power: resume detected, rebuilding WMI subscription");
            RestartWatcher("resume");
            CheckInitialState();
        }
        catch (Exception ex) { Log("ERROR in resume handler: " + ex.Message); }
    }

    // Признаки процесса из Win32_Process (только при совпадении имени).
    private static void ResolveProcess(int pid, out string path, out string parentName, out string cmdline)
    {
        path = ""; parentName = ""; cmdline = "";
        try
        {
            using (var s = new ManagementObjectSearcher("SELECT ExecutablePath,ParentProcessId,CommandLine FROM Win32_Process WHERE ProcessId=" + pid))
            using (var col = s.Get())
            {
                foreach (ManagementObject mo in col)
                {
                    path = Convert.ToString(mo["ExecutablePath"] ?? "");
                    cmdline = Convert.ToString(mo["CommandLine"] ?? "");
                    int ppid = 0;
                    int.TryParse(Convert.ToString(mo["ParentProcessId"] ?? "0"), out ppid);
                    if (ppid > 0) parentName = GetProcessNameById(ppid);
                    break;
                }
            }
        }
        catch { }
    }

    private static string GetProcessNameById(int pid)
    {
        try
        {
            using (var s = new ManagementObjectSearcher("SELECT Name FROM Win32_Process WHERE ProcessId=" + pid))
            using (var col = s.Get())
            {
                foreach (ManagementObject mo in col) return GetBaseName(Convert.ToString(mo["Name"] ?? ""));
            }
        }
        catch { }
        return "";
    }

    private static bool FieldMatch(string constraint, string value, bool isContains)
    {
        if (string.IsNullOrEmpty(constraint)) return true;
        if (value == null) value = "";
        if (isContains) return value.IndexOf(constraint, StringComparison.OrdinalIgnoreCase) >= 0;
        return string.Equals(value, constraint, StringComparison.OrdinalIgnoreCase);
    }

    private static bool MatcherMatches(Matcher m, string name, string path, string parentName, string cmdline)
    {
        if (!string.Equals(m.Name, name, StringComparison.OrdinalIgnoreCase)) return false;
        return FieldMatch(m.PathContains, path, true)
            && FieldMatch(m.ParentName, parentName, false)
            && FieldMatch(m.CmdlineContains, cmdline, true);
    }

    private static bool LearnedMatches(Learned r, string name, string path, string parentName)
    {
        if (!string.Equals(r.Name, name, StringComparison.OrdinalIgnoreCase)) return false;
        return FieldMatch(r.PathContains, path, true) && FieldMatch(r.ParentName, parentName, false);
    }

    // Атрибуция личного процесса: "ignore" | "personal" | "ambiguous".
    private static string Attribute(int pid, string name)
    {
        string path, parentName, cmdline;
        ResolveProcess(pid, out path, out parentName, out cmdline);
        foreach (var r in _learned) if (r.Action == "ignore" && LearnedMatches(r, name, path, parentName)) return "ignore";
        foreach (var r in _learned) if (r.Action == "monitor" && LearnedMatches(r, name, path, parentName)) return "personal";
        foreach (var m in _matchers) if (MatcherMatches(m, name, path, parentName, cmdline)) return "personal";
        return "ambiguous";
    }

    private static bool IsRunning(string processName)
    {
        try { return Process.GetProcessesByName(processName).Length > 0; }
        catch { return false; }
    }

    private static bool WorkRunning()
    {
        foreach (var n in _workNames) if (IsRunning(n)) return true;
        return false;
    }

    private static void OnProcessStart(object sender, EventArrivedEventArgs e)
    {
        try
        {
            string name = GetBaseName(Convert.ToString(e.NewEvent.Properties["ProcessName"].Value));
            int pid = Convert.ToInt32(e.NewEvent.Properties["ProcessID"].Value);

            if (_workNames.Contains(name))
            {
                Log("start: " + name + " (pid=" + pid + ")");
                // Новичок — жертва: если личная группа уже работает, закрываем рабочий
                // запуск, а не гасим уже работающий личный VPN (приоритет у запущенной группы).
                if (PersonalRunning()) { KillNewcomer(pid, name); return; }
                CheckInitialState();
                return;
            }
            if (_personalNames.Contains(name))
            {
                Log("start: " + name + " (pid=" + pid + ")");
                if (WorkRunning()) HandlePersonal(pid, name);
                CheckInitialState();
            }
        }
        catch (Exception ex) { Log("ERROR in event handler: " + ex.Message); }
    }

    // Личный процесс при активной рабочей группе: убить (конфликт) либо kill-first для неоднозначного.
    private static void HandlePersonal(int pid, string name)
    {
        string attr = Attribute(pid, name);
        if (attr == "ignore") { Log("learned-ignore: '" + name + "' (pid=" + pid + ")"); return; }
        if (attr == "ambiguous") { KillFirstAmbiguous(pid, name); return; }
        KillAndWarn(pid, name);
    }

    private static void KillFirstAmbiguous(int pid, string name)
    {
        lock (_reportInProgress)
        {
            if (_reportInProgress.Contains(pid)) return;
            _reportInProgress.Add(pid);
        }
        try
        {
            string path, parentName, cmdline;
            ResolveProcess(pid, out path, out parentName, out cmdline);
            bool killed = KillTree(pid);
            if (!killed) { Log("kill-first: could not kill ambiguous '" + name + "' pid=" + pid); return; }
            Log("conflict: victim='" + name + "' (pid=" + pid + ") [ambiguous, kill-first]");
            LogStat(name);
            WritePending(pid, name, path, parentName);
            ReportConflict(name);
        }
        finally { lock (_reportInProgress) { _reportInProgress.Remove(pid); } }
    }

    private static string JsonEsc(string s)
    {
        if (s == null) return "";
        var sb = new StringBuilder();
        foreach (char c in s)
        {
            switch (c)
            {
                case '"': sb.Append("\\\""); break;
                case '\\': sb.Append("\\\\"); break;
                case '\b': sb.Append("\\b"); break;
                case '\f': sb.Append("\\f"); break;
                case '\n': sb.Append("\\n"); break;
                case '\r': sb.Append("\\r"); break;
                case '\t': sb.Append("\\t"); break;
                default:
                    if (c < 32) sb.Append("\\u").Append(((int)c).ToString("x4"));
                    else sb.Append(c);
                    break;
            }
        }
        return sb.ToString();
    }

    private static void WritePending(int pid, string name, string path, string parentName)
    {
        try
        {
            lock (_fileLock)
            {
                if (File.Exists(_pendingPath)) return; // одно решение за раз
                string folder = "";
                try { if (!string.IsNullOrEmpty(path)) folder = Path.GetDirectoryName(path); } catch { }
                string json = "{\n"
                    + "  \"name\": \"" + JsonEsc(name) + "\",\n"
                    + "  \"pid\": " + pid + ",\n"
                    + "  \"path\": \"" + JsonEsc(path) + "\",\n"
                    + "  \"folder\": \"" + JsonEsc(folder) + "\",\n"
                    + "  \"parentName\": \"" + JsonEsc(parentName) + "\",\n"
                    + "  \"time\": \"" + DateTime.Now.ToString("yyyy-MM-dd HH:mm:ss") + "\"\n"
                    + "}\n";
                File.WriteAllText(_pendingPath, json, new UTF8Encoding(true));
                Log("pending-decision записан для '" + name + "' (pid=" + pid + ")");
            }
        }
        catch (Exception ex) { Log("ERROR: не удалось записать pending-decision: " + ex.Message); }
    }

    private static void CheckInitialState()
    {
        try
        {
            if (!WorkRunning()) return;
            foreach (var name in _personalNames)
            {
                Process[] procs;
                try { procs = Process.GetProcessesByName(name); } catch { continue; }
                foreach (var proc in procs)
                {
                    int pid = proc.Id;
                    proc.Dispose();
                    HandlePersonal(pid, name);
                }
            }
        }
        catch (Exception ex) { Log("ERROR in initial check: " + ex.Message); }
    }

    // Личная группа уже работает? (learned-ignore не считается — это не наш клиент.)
    private static bool PersonalRunning()
    {
        foreach (var name in _personalNames)
        {
            Process[] procs;
            try { procs = Process.GetProcessesByName(name); } catch { continue; }
            foreach (var proc in procs)
            {
                int p = proc.Id;
                proc.Dispose();
                if (Attribute(p, name) == "ignore") continue;
                return true;
            }
        }
        return false;
    }

    // Программа рабочей группы стартует при работающем личном VPN: новичок — жертва.
    private static void KillNewcomer(int pid, string name)
    {
        lock (_reportInProgress)
        {
            if (_reportInProgress.Contains(pid)) return;
            _reportInProgress.Add(pid);
        }
        try
        {
            bool killed = KillTree(pid);
            if (!killed) { Log("ERROR: could not kill newcomer '" + name + "' pid=" + pid); return; }
            Log("conflict: victim='" + name + "' (pid=" + pid + ") [newcomer]");
            LogStat(name);
            ReportConflict(name);
        }
        finally { lock (_reportInProgress) { _reportInProgress.Remove(pid); } }
    }

    private static void KillAndWarn(int pid, string name)
    {
        lock (_reportInProgress)
        {
            if (_reportInProgress.Contains(pid)) return;
            _reportInProgress.Add(pid);
        }
        try
        {
            bool killed = KillTree(pid);
            if (!killed) { Log("ERROR: could not kill '" + name + "' pid=" + pid); return; }
            Log("conflict: victim='" + name + "' (pid=" + pid + ")");
            LogStat(name);
            ReportConflict(name);
        }
        finally { lock (_reportInProgress) { _reportInProgress.Remove(pid); } }
    }

    private static bool KillTree(int pid)
    {
        try
        {
            var psi = new ProcessStartInfo("taskkill.exe", "/F /T /PID " + pid)
            {
                CreateNoWindow = true, UseShellExecute = false,
                RedirectStandardOutput = true, RedirectStandardError = true
            };
            using (var p = Process.Start(psi))
            {
                p.WaitForExit(5000);
                return p.HasExited && p.ExitCode == 0;
            }
        }
        catch { return false; }
    }

    // Одно окно на серию убийств одного конфликта: жертвы копятся ~0,7 с и
    // перечисляются в одном MessageBox; пока окно на экране, новых окон нет.
    private static readonly object _warnLock = new object();
    private static readonly List<string> _warnVictims = new List<string>();
    private static bool _warnLoopActive;

    private static void ReportConflict(string victim)
    {
        lock (_warnLock)
        {
            if (!_warnVictims.Contains(victim)) _warnVictims.Add(victim);
            if (_warnLoopActive) return;
            _warnLoopActive = true;
        }
        var t = new Thread(WarnLoop);
        t.SetApartmentState(ApartmentState.STA);
        t.IsBackground = true;
        t.Start();
    }

    private static void WarnLoop()
    {
        try
        {
            Thread.Sleep(700);
            while (true)
            {
                List<string> victims;
                lock (_warnLock)
                {
                    if (_warnVictims.Count == 0) { _warnLoopActive = false; return; }
                    victims = new List<string>(_warnVictims);
                    _warnVictims.Clear();
                }
                try
                {
                    string msg = "Обнаружен конфликт рабочей и личной сети." + Environment.NewLine + Environment.NewLine
                        + "Закрыто: " + string.Join(", ", victims.ToArray()) + Environment.NewLine + Environment.NewLine
                        + "Одновременно могут работать программы только одной группы. "
                        + "Приоритет у уже запущенной группы — новая программа закрывается.";
                    MessageBox.Show(msg, "AppArbiter", MessageBoxButtons.OK, MessageBoxIcon.Warning,
                        MessageBoxDefaultButton.Button1, (MessageBoxOptions)0x40000);
                }
                catch { }
            }
        }
        catch
        {
            lock (_warnLock) { _warnLoopActive = false; }
        }
    }
}

public static class ServiceManager
{
    private class Rule
    {
        public string AppName;
        public string ServiceName;
        public bool WasRunning;
        public DateTime LastChangeTime;
        public bool PendingStop;
        public bool PendingStart;
        public bool EnforceIdle;
        public bool ServiceMissing;
        public DateTime NextMissingCheck;
    }

    private static List<Rule> _rules = new List<Rule>();
    private static int _graceSec;
    private static DateTime _startedAt;
    private static int _stopDelaySec;
    private static int _appStartSettleSec;
    private static volatile bool _running;
    private static readonly object _lock = new object();

    public static void Start(string[] appNames, string[] serviceNames, int graceSec, int stopDelaySec, int appStartSettleSec)
    {
        _graceSec = graceSec;
        _stopDelaySec = stopDelaySec;
        _appStartSettleSec = appStartSettleSec;
        _rules = new List<Rule>();
        for (int i = 0; i < appNames.Length && i < serviceNames.Length; i++)
        {
            bool running = IsProcessRunning(appNames[i]);
            _rules.Add(new Rule
            {
                AppName = appNames[i],
                ServiceName = serviceNames[i],
                WasRunning = running,
                LastChangeTime = DateTime.MinValue,
                PendingStop = false,
                PendingStart = running
            });
            ProcessGuard.Log("service rule: " + appNames[i] + " -> " + serviceNames[i]
                + " (initially " + (running ? "running" : "stopped") + ")");
        }
        _startedAt = DateTime.UtcNow;
        _running = true;
        var t = new Thread(PollLoop);
        t.IsBackground = true;
        t.Start();
        ProcessGuard.Log("ServiceManager started (grace=" + graceSec + "s, stopDelay=" + stopDelaySec + "s, appStartSettle=" + appStartSettleSec + "s)");
    }

    public static void Stop() { _running = false; }

    private static volatile bool _idleCheckRequested;

    // Политика manual: этим службам нельзя работать без запущенного клиента.
    public static void SetIdlePolicy(string[] manualServices)
    {
        var set = new HashSet<string>(manualServices ?? new string[0], StringComparer.OrdinalIgnoreCase);
        lock (_lock) { foreach (var r in _rules) r.EnforceIdle = set.Contains(r.ServiceName); }
    }

    // Запрос сверки, выставленный после остановки службы по событию закрытия клиента.
    public static bool TakeIdleCheckRequest()
    {
        bool v = _idleCheckRequested;
        _idleCheckRequested = false;
        return v;
    }

    // Останавливает службы с политикой manual, работающие без клиента (загрузочный автозапуск).
    public static List<string> ReconcileIdle()
    {
        var stopped = new List<string>();
        lock (_lock)
        {
            foreach (var rule in _rules)
            {
                if (!rule.EnforceIdle || rule.PendingStart || rule.PendingStop) continue;
                if (rule.ServiceMissing)
                {
                    if (DateTime.Now < rule.NextMissingCheck) continue;
                    rule.ServiceMissing = false;
                }
                if ((DateTime.Now - rule.LastChangeTime).TotalSeconds < _graceSec) continue;
                if (IsProcessRunning(rule.AppName)) continue;
                if (AnyOwnerRunning(rule.ServiceName, rule.AppName)) continue;
                try
                {
                    using (var sc = new ServiceController(rule.ServiceName))
                    {
                        if (sc.Status == ServiceControllerStatus.Running || sc.Status == ServiceControllerStatus.StartPending)
                        {
                            sc.Stop();
                            sc.WaitForStatus(ServiceControllerStatus.Stopped, TimeSpan.FromSeconds(15));
                            stopped.Add(rule.ServiceName);
                            ProcessGuard.Log("service-policy: " + rule.ServiceName + " остановлена (клиент " + rule.AppName + " не запущен)");
                        }
                    }
                }
                catch (InvalidOperationException)
                {
                    rule.ServiceMissing = true;
                    rule.NextMissingCheck = DateTime.Now.AddMinutes(5);
                    ProcessGuard.Log("service-policy: rule disabled: " + rule.ServiceName + " not found");
                }
                catch (Exception ex) { ProcessGuard.Log("ERROR: service-policy reconcile " + rule.ServiceName + ": " + ex.Message); }
            }
        }
        return stopped;
    }

    private static bool IsProcessRunning(string name)
    {
        try { return Process.GetProcessesByName(name).Length > 0; }
        catch { return false; }
    }

    // Служба может принадлежать нескольким программам: пока жива хоть одна другая,
    // гасить службу нельзя (общий OpenVPNService у двух клиентов).
    private static bool AnyOwnerRunning(string serviceName, string exceptApp)
    {
        foreach (var r in _rules)
        {
            if (!string.Equals(r.ServiceName, serviceName, StringComparison.OrdinalIgnoreCase)) continue;
            if (string.Equals(r.AppName, exceptApp, StringComparison.OrdinalIgnoreCase)) continue;
            if (IsProcessRunning(r.AppName)) return true;
        }
        return false;
    }

    private static void PollLoop()
    {
        while (_running)
        {
            try
            {
                lock (_lock)
                {
                    // Startup grace: первые _graceSec секунд после старта монитора только
                    // наблюдаем за службами и не запускаем/не останавливаем их (спека service-sync).
                    bool inStartupGrace = _graceSec > 0 && (DateTime.UtcNow - _startedAt).TotalSeconds < _graceSec;
                    foreach (var rule in _rules)
                    {
                        bool isRunning = IsProcessRunning(rule.AppName);
                        if (isRunning != rule.WasRunning)
                        {
                            rule.WasRunning = isRunning;
                            rule.LastChangeTime = DateTime.Now;
                            if (isRunning)
                            {
                                rule.PendingStart = true;
                                rule.PendingStop = false;
                                ProcessGuard.Log("service: " + rule.AppName + " started, will start " + rule.ServiceName + " in " + _appStartSettleSec + "s");
                            }
                            else
                            {
                                rule.PendingStop = true;
                                rule.PendingStart = false;
                                ProcessGuard.Log("service: " + rule.AppName + " exited, will stop " + rule.ServiceName + " in " + _stopDelaySec + "s");
                            }
                        }
                        if (!inStartupGrace && rule.PendingStart && (DateTime.Now - rule.LastChangeTime).TotalSeconds >= _appStartSettleSec)
                        {
                            rule.PendingStart = false;
                            ControlService(rule.ServiceName, true);
                        }
                        if (!inStartupGrace && rule.PendingStop && (DateTime.Now - rule.LastChangeTime).TotalSeconds >= _stopDelaySec)
                        {
                            rule.PendingStop = false;
                            if (AnyOwnerRunning(rule.ServiceName, rule.AppName))
                            {
                                ProcessGuard.Log("service: " + rule.ServiceName + " kept by another owner, not stopping");
                            }
                            else
                            {
                                ControlService(rule.ServiceName, false);
                                _idleCheckRequested = true;
                            }
                        }
                    }
                }
            }
            catch (Exception ex) { ProcessGuard.Log("ERROR in ServiceManager: " + ex.Message); }
            Thread.Sleep(1000);
        }
    }

    private static void ControlService(string serviceName, bool start)
    {
        try
        {
            using (var sc = new ServiceController(serviceName))
            {
                if (start)
                {
                    if (sc.Status == ServiceControllerStatus.Running || sc.Status == ServiceControllerStatus.StartPending)
                    {
                        ProcessGuard.Log("service: " + serviceName + " already running");
                        return;
                    }
                    sc.Start();
                    sc.WaitForStatus(ServiceControllerStatus.Running, TimeSpan.FromSeconds(15));
                    ProcessGuard.Log("service: " + serviceName + " started");
                }
                else
                {
                    if (sc.Status == ServiceControllerStatus.Stopped || sc.Status == ServiceControllerStatus.StopPending)
                    {
                        ProcessGuard.Log("service: " + serviceName + " already stopped");
                        return;
                    }
                    sc.Stop();
                    sc.WaitForStatus(ServiceControllerStatus.Stopped, TimeSpan.FromSeconds(15));
                    ProcessGuard.Log("service: " + serviceName + " stopped");
                }
            }
        }
        catch (Exception ex)
        {
            ProcessGuard.Log("ERROR: service " + serviceName + " " + (start ? "start" : "stop") + " failed: " + ex.Message);
        }
    }
}
'@ -ReferencedAssemblies @('System.Management', 'System.Windows.Forms', 'System.ServiceProcess')

foreach ($m in $cfg.Logs) { [ProcessGuard]::Log($m) }

[ProcessGuard]::Start([string[]]$cfg.WorkNames, [string[]]$cfg.PersonalNames, [string[]]$cfg.MatcherSpecs, [string[]]$cfg.LearnedSpecs, $PendingPath, $LearnedPath)
[ServiceManager]::Start([string[]]$cfg.ServiceApps, [string[]]$cfg.ServiceNames, $ConfigGraceSec, 2, 1)
$manualServices = @()
for ($i = 0; $i -lt @($cfg.ServiceNames).Count; $i++) {
    if (@($cfg.ServicePolicies)[$i] -eq 'manual') { $manualServices += @($cfg.ServiceNames)[$i] }
}
[ServiceManager]::SetIdlePolicy([string[]]$manualServices)

[ProcessGuard]::Log("AppArbiter $AppVersion started (event-driven; active: $($cfg.ActiveLabels -join ', '); services: $($cfg.ServiceNames -join ', '))")

# Стартовая сверка служб — после grace, чтобы не мешать запуску клиента.
if ($ConfigGraceSec -gt 0) { Start-Sleep -Seconds $ConfigGraceSec }
Update-DataFileAcl
Invoke-ServicePolicySweep
[ProcessGuard]::Log("service-policy: стартовая сверка выполнена (период $($cfg.ServiceCheckSec) с)")

try {
    # Watchdog — основная страховка от «отваливания» WMI-подписки после сна/гибернации:
    # подписка может умереть молча, без события Stopped, а SystemEvents.PowerModeChanged
    # требует message pump, которого в консольном хосте нет. Переподписка раз в 60 с
    # ограничивает окно неработающего мониторинга одной минутой.
    # Тик укорочен до периода сверки служб; сон 5-секундными шагами, чтобы сразу
    # отреагировать на запрос сверки после остановки службы.
    $tickSec = 60
    if ($cfg.ServiceCheckSec -gt 0) { $tickSec = [Math]::Min(60, [int]$cfg.ServiceCheckSec) }
    $lastWatcher = Get-Date
    $nextSvcCheck = (Get-Date).AddSeconds([int]$cfg.ServiceCheckSec)
    while ($true) {
        $slept = 0
        $requested = $false
        while ($slept -lt $tickSec) {
            Start-Sleep -Seconds ([Math]::Min(5, $tickSec - $slept))
            $slept += 5
            if ([ServiceManager]::TakeIdleCheckRequest()) { $requested = $true; break }
        }
        if (((Get-Date) - $lastWatcher).TotalSeconds -ge 60) {
            [ProcessGuard]::RestartWatcher('watchdog')
            $lastWatcher = Get-Date
        }
        Update-DataFileAcl
        if ($requested -or ($cfg.ServiceCheckSec -gt 0 -and (Get-Date) -ge $nextSvcCheck)) {
            Invoke-ServicePolicySweep
            $nextSvcCheck = (Get-Date).AddSeconds([int]$cfg.ServiceCheckSec)
        }
    }
} finally {
    [ServiceManager]::Stop()
    $mutex.ReleaseMutex()
    $mutex.Dispose()
}