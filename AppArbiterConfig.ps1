#Requires -Version 5.1
<#
.SYNOPSIS
    Редактор конфигурации AppArbiter (Windows). Отдельный процесс, не часть трея.
.DESCRIPTION
    Показывает три вкладки: «Программы», «Группы», «Службы». Каталог клиентов
    остаётся read-only: правки каталожных клиентов уходят в clientOverrides,
    свои программы — в customClients. Перед записью конфиг проверяется тем же
    валидатором, что доступен из консоли по ключу -Validate.
.PARAMETER Validate
    Проверить конфигурацию без графического интерфейса. Код возврата: 0 — ошибок
    нет, 1 — есть ошибки.
.PARAMETER ConfigPath
    Путь к config.json. По умолчанию %ProgramData%\AppArbiter\config.json.
.PARAMETER CatalogPath
    Путь к clients.catalog.json. По умолчанию рядом со скриптом или в %ProgramData%\AppArbiter.
.EXAMPLE
    powershell -NoProfile -ExecutionPolicy Bypass -File AppArbiterConfig.ps1
.EXAMPLE
    powershell -NoProfile -ExecutionPolicy Bypass -File AppArbiterConfig.ps1 -Validate
#>
[CmdletBinding()]
param(
    [switch]$Validate,
    [string]$ConfigPath,
    [string]$CatalogPath
)

$ErrorActionPreference = 'Stop'
$AppTitle = 'AppArbiter — редактор конфигурации'
$AppVersion = '1.20.37'
$MonitorTaskName = 'AppArbiterMonitor'

# %ProgramData% есть только на Windows; вне Windows (проверки в ВМ) — папка скрипта.
$DataDir = if ($env:ProgramData) { Join-Path $env:ProgramData 'AppArbiter' } else { $PSScriptRoot }
if (-not $ConfigPath) { $ConfigPath = Join-Path $DataDir 'config.json' }
if (-not $CatalogPath) {
    $local = Join-Path $PSScriptRoot 'clients.catalog.json'
    $installed = Join-Path $DataDir 'clients.catalog.json'
    if (Test-Path $installed) { $CatalogPath = $installed } else { $CatalogPath = $local }
}

# Известные ключи верхнего уровня: всё остальное — предупреждение, а не ошибка.
$KnownKeys = @('schemaVersion', 'activeClients', 'groups', 'customClients', 'clientOverrides',
               'startupGraceSec', 'StartupGraceSec', 'learnedRules', 'serviceCheckSec', 'serviceStartupOriginal')

# ---------- чтение ----------

# Возвращает @{ Ok; Data; Error }. Отдельно от данных, чтобы валидатор мог
# сообщить текст ошибки разбора, а не молча подставить дефолты.
function Read-ConfigRaw([string]$Path) {
    if (-not (Test-Path $Path)) {
        return @{ Ok = $true; Data = $null; Error = $null }
    }
    try {
        $text = Get-Content $Path -Raw -Encoding UTF8
        if (-not $text -or -not $text.Trim()) { return @{ Ok = $true; Data = $null; Error = $null } }
        return @{ Ok = $true; Data = ($text | ConvertFrom-Json); Error = $null }
    } catch {
        return @{ Ok = $false; Data = $null; Error = $_.Exception.Message }
    }
}

function Get-CatalogMap([string]$Path) {
    $map = @{}
    if (-not (Test-Path $Path)) { return $map }
    try {
        $cat = Get-Content $Path -Raw -Encoding UTF8 | ConvertFrom-Json
        foreach ($c in @($cat.clients)) { if ($c -and $c.id) { $map[[string]$c.id] = $c } }
    } catch {
        Write-Verbose "каталог не прочитан: $($_.Exception.Message)"
    }
    return $map
}

function Get-Prop($Object, [string]$Name) {
    if ($null -eq $Object) { return $null }
    if ($Object.PSObject.Properties.Match($Name).Count -eq 0) { return $null }
    return $Object.$Name
}

# Отсутствующий ключ — пустой список, а не список из одного $null:
# иначе валидатор сообщает о несуществующей «пустой записи».
function Get-List($Object, [string]$Name) {
    $v = Get-Prop $Object $Name
    if ($null -eq $v) { return @() }
    return @($v)
}

# ---------- слияние: каталог -> customClients -> clientOverrides ----------

# Порядок и правила ровно как в Resolve-AppConfig монитора, чтобы редактор
# показывал то, что монитор реально применит.
function Get-EffectiveClients($Raw, $Catalog) {
    $byId = @{}
    foreach ($id in $Catalog.Keys) {
        $c = $Catalog[$id]
        $lbl = Get-Prop $c 'label'; if (-not $lbl) { $lbl = $id }
        $byId[$id] = @{
            Id = $id; Label = [string]$lbl; Group = 'personal'; Service = ''
            Services = @(); Matchers = @(); Source = 'catalog'
        }
        $dg = Get-Prop $c 'defaultGroup'
        if ($dg -eq 'work') { $byId[$id].Group = 'work' }
        $svc = Get-Prop $c 'service'
        $svcs = @(Get-List $c 'services')
        if (-not $svcs -and $svc) { $svcs = @([string]$svc) }
        if ($svcs) { $byId[$id].Services = @($svcs | ForEach-Object { [string]$_ } | Where-Object { $_.Trim() } | Select-Object -Unique) }
        if ($svc) { $byId[$id].Service = [string]$svc }
        $m = Get-Prop $c 'match'; if ($m) { $byId[$id].Matchers = @($m) }
    }

    foreach ($cc in Get-List $Raw 'customClients') {
        if (-not $cc) { continue }
        $cid = [string](Get-Prop $cc 'id')
        if (-not $cid -or $cid -notmatch '^[a-z0-9][a-z0-9-]{0,31}$') { continue }
        if ($byId.ContainsKey($cid)) { continue }
        $cm = @()
        foreach ($m in Get-List $cc 'match') { if ($m -and (Get-Prop $m 'name')) { $cm += $m } }
        if (-not $cm) { continue }
        $grp = 'personal'
        if ((Get-Prop $cc 'group') -eq 'work') { $grp = 'work' }
        $lbl = Get-Prop $cc 'label'; if (-not $lbl) { $lbl = $cid }
        $svc = Get-Prop $cc 'service'; if (-not $svc) { $svc = '' }
        $csvcs = @(Get-List $cc 'services' | ForEach-Object { [string]$_ } | Where-Object { $_.Trim() } | Select-Object -Unique)
        if (-not $csvcs -and $svc) { $csvcs = @([string]$svc) }
        $byId[$cid] = @{
            Id = $cid; Label = [string]$lbl; Group = $grp; Service = [string]$svc
            Services = @($csvcs); Matchers = $cm; Source = 'custom'
        }
    }

    # карта групп из config.groups
    $groupMap = @{}
    foreach ($g in Get-List $Raw 'groups') {
        if (-not $g) { continue }
        $gid = [string](Get-Prop $g 'id')
        foreach ($m in Get-List $g 'members') { if ($m) { $groupMap[[string]$m] = $gid } }
    }

    $overrides = Get-Prop $Raw 'clientOverrides'
    $activeSet = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($a in Get-List $Raw 'activeClients') { if ($a) { [void]$activeSet.Add([string]$a) } }

    $list = @()
    foreach ($id in ($byId.Keys | Sort-Object)) {
        $e = $byId[$id]
        if ($overrides) {
            $o = Get-Prop $overrides $id
            if ($o) {
                $om = Get-Prop $o 'match'
                if ($om) { $e.Matchers = @($om); $e.Source = 'override' }
                if ($o.PSObject.Properties.Match('services').Count -gt 0) {
                    $e.Services = @(Get-List $o 'services' | ForEach-Object { [string]$_ } | Where-Object { $_.Trim() } | Select-Object -Unique)
                    $e.Source = 'override'
                } elseif ($o.PSObject.Properties.Match('service').Count -gt 0) {
                    $os = Get-Prop $o 'service'
                    if ($os) { $e.Service = [string]$os; $e.Services = @([string]$os) } else { $e.Service = ''; $e.Services = @() }
                    $e.Source = 'override'
                }
                $ol = Get-Prop $o 'label'
                if ($ol) { $e.Label = [string]$ol; $e.Source = 'override' }
            }
        }
        if ($groupMap.ContainsKey($id)) {
            $g = $groupMap[$id]
            if ($g -eq 'work' -or $g -eq 'personal') { $e.Group = $g }
        }
        $names = @()
        foreach ($m in $e.Matchers) { $n = Get-Prop $m 'name'; if ($n) { $names += [string]$n } }
        $list += [pscustomobject]@{
            Id       = $id
            Label    = $e.Label
            Group    = $e.Group
            Service  = $e.Service
            Services = @($e.Services)
            Names    = $names
            Matchers = $e.Matchers
            Source   = $e.Source
            Active   = $activeSet.Contains($id)
        }
    }
    return $list
}

# ---------- валидатор ----------

# Возвращает массив @{ Level = 'error'|'warn'; Text = '...' }.
# Правила повторяют поведение монитора: то, что монитор молча пропустит,
# здесь объясняется словами.
function Test-ConfigIssues($Raw, $Catalog, [string]$ParseError) {
    $issues = @()
    if ($ParseError) {
        $issues += @{ Level = 'error'; Text = "config.json не разбирается как JSON: $ParseError" }
        return $issues
    }
    $sv = Get-Prop $Raw 'schemaVersion'
    if ($null -ne $sv -and [string]$sv -ne '2') {
        $issues += @{ Level = 'warn'; Text = "config.json: schemaVersion $sv — формат будет перезаписан как 2 при сохранении." }
    }
    if ($null -eq $Raw) {
        $issues += @{ Level = 'warn'; Text = 'config.json пуст или отсутствует — монитор использует состав по умолчанию.' }
        return $issues
    }

    foreach ($p in $Raw.PSObject.Properties) {
        if ($KnownKeys -notcontains $p.Name) {
            $issues += @{ Level = 'warn'; Text = "Неизвестный ключ '$($p.Name)' — монитор его не читает." }
        }
    }

    # каталог + корректные customClients = множество допустимых id
    $valid = @{}
    foreach ($id in $Catalog.Keys) { $valid[$id] = 'catalog' }
    $customIds = @{}
    foreach ($cc in Get-List $Raw 'customClients') {
        if (-not $cc) { $issues += @{ Level = 'error'; Text = 'customClients: пустая запись.' }; continue }
        $cid = [string](Get-Prop $cc 'id')
        if (-not $cid) { $issues += @{ Level = 'error'; Text = 'customClients: запись без id.' }; continue }
        if ($cid -notmatch '^[a-z0-9][a-z0-9-]{0,31}$') {
            $issues += @{ Level = 'error'; Text = "customClients '$cid': id должен состоять из a-z, 0-9 и дефиса, начинаться с буквы или цифры, до 32 символов." }
            continue
        }
        if ($Catalog.ContainsKey($cid)) {
            $issues += @{ Level = 'error'; Text = "customClients '$cid': id совпадает с каталожным. Правьте каталожного клиента через clientOverrides." }
            continue
        }
        if ($customIds.ContainsKey($cid)) {
            $issues += @{ Level = 'error'; Text = "customClients '$cid': повтор id." }
            continue
        }
        $names = @()
        foreach ($m in Get-List $cc 'match') {
            if ($m -and (Get-Prop $m 'name')) {
                $names += [string](Get-Prop $m 'name')
                $mnExe = [string](Get-Prop $m 'name')
                if ($mnExe.Trim().ToLowerInvariant().EndsWith('.exe')) {
                    $issues += @{ Level = 'warn'; Text = "customClients '$cid': имя процесса '$mnExe' с расширением .exe — монитор сравнивает имена без .exe, правило не сработает." }
                }
            }
        }
        if (-not $names) {
            $issues += @{ Level = 'error'; Text = "customClients '$cid': в match нет ни одного имени процесса — запись будет пропущена." }
            continue
        }
        $g = Get-Prop $cc 'group'
        if ($g -and $g -ne 'work' -and $g -ne 'personal') {
            $issues += @{ Level = 'warn'; Text = "customClients '$cid': группа '$g' неизвестна, будет считаться личной." }
        }
        $customIds[$cid] = $true
        $valid[$cid] = 'custom'
    }

    # activeClients
    $active = Get-List $Raw 'activeClients'
    $activeSet = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
    if ((Get-Prop $Raw 'activeClients') -and -not $active) {
        $issues += @{ Level = 'error'; Text = 'activeClients должен быть списком id.' }
    }
    foreach ($a in $active) {
        $aid = [string]$a
        if (-not $aid.Trim()) { $issues += @{ Level = 'error'; Text = 'activeClients: пустой id.' }; continue }
        if (-not $valid.ContainsKey($aid)) {
            $issues += @{ Level = 'error'; Text = "activeClients: неизвестная программа '$aid' — монитор её пропустит." }
            continue
        }
        if (-not $activeSet.Add($aid)) {
            $issues += @{ Level = 'error'; Text = "activeClients: '$aid' указан дважды." }
        }
    }
    if (-not $activeSet.Count) {
        $issues += @{ Level = 'warn'; Text = 'activeClients пуст — монитор возьмёт состав по умолчанию.' }
    }

    # имена служб: они не могут быть членами групп
    $serviceNames = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($id in $Catalog.Keys) {
        $s = Get-Prop $Catalog[$id] 'service'; if ($s) { [void]$serviceNames.Add([string]$s) }
        foreach ($s2 in Get-List $Catalog[$id] 'services') { if ($s2) { [void]$serviceNames.Add([string]$s2) } }
    }
    foreach ($cc in Get-List $Raw 'customClients') {
        $s = Get-Prop $cc 'service'; if ($s) { [void]$serviceNames.Add([string]$s) }
        foreach ($s2 in Get-List $cc 'services') { if ($s2) { [void]$serviceNames.Add([string]$s2) } }
    }
    $ovAll = Get-Prop $Raw 'clientOverrides'
    if ($ovAll) {
        foreach ($n in $ovAll.PSObject.Properties.Name) {
            foreach ($s2 in Get-List $ovAll.$n 'services') { if ($s2) { [void]$serviceNames.Add([string]$s2) } }
        }
    }

    # groups
    $seen = @{}
    $seenGroups = @{}
    foreach ($g in Get-List $Raw 'groups') {
        if (-not $g) { $issues += @{ Level = 'error'; Text = 'groups: пустая запись.' }; continue }
        $gid = [string](Get-Prop $g 'id')
        if (-not $gid) { $issues += @{ Level = 'error'; Text = 'groups: запись без id.' }; continue }
        if ($seenGroups.ContainsKey($gid)) {
            $issues += @{ Level = 'error'; Text = "groups: группа '$gid' указана дважды — редактор объединит её членов." }
        } else { $seenGroups[$gid] = $true }
        if ($gid -ne 'work' -and $gid -ne 'personal') {
            $issues += @{ Level = 'warn'; Text = "groups '$gid': допустимы только work и personal, остальные считаются личной группой." }
        }
        foreach ($m in Get-List $g 'members') {
            $mid = [string]$m
            if (-not $mid.Trim()) { $issues += @{ Level = 'error'; Text = "groups '$gid': пустой член группы." }; continue }
            if ($serviceNames.Contains($mid)) {
                $issues += @{ Level = 'error'; Text = "groups '$gid': '$mid' — имя службы. Службами управляет только ServiceManager, в группы их включать нельзя." }
                continue
            }
            if (-not $valid.ContainsKey($mid)) {
                $issues += @{ Level = 'error'; Text = "groups '$gid': неизвестная программа '$mid'." }
                continue
            }
            if (-not $activeSet.Contains($mid)) {
                $issues += @{ Level = 'error'; Text = "groups '$gid': '$mid' не отмечена как наблюдаемая (activeClients) — группа для неё не применится." }
            }
            if ($seen.ContainsKey($mid)) {
                $issues += @{ Level = 'error'; Text = "Программа '$mid' указана в группах '$($seen[$mid])' и '$gid' — она может быть только в одной." }
            } else { $seen[$mid] = $gid }
        }
    }

    # наблюдаемые вне групп: миграция редактора добавит их при загрузке, но в файле
    # это сигнал, что группы и состав разошлись (находка 18)
    foreach ($aid in @($activeSet)) {
        if (-not $seen.ContainsKey($aid)) {
            $issues += @{ Level = 'warn'; Text = "activeClients: '$aid' не входит ни в одну группу — монитор отнесёт её по группе по умолчанию." }
        }
    }

    # clientOverrides
    $ov = Get-Prop $Raw 'clientOverrides'
    if ($ov) {
        foreach ($p in $ov.PSObject.Properties) {
            if (-not $valid.ContainsKey($p.Name)) {
                $issues += @{ Level = 'error'; Text = "clientOverrides: правка для неизвестной программы '$($p.Name)'." }
                continue
            }
            $o = $p.Value
            if ($null -eq $o) { $issues += @{ Level = 'error'; Text = "clientOverrides '$($p.Name)': пустая правка." }; continue }
            if ($o.PSObject.Properties.Match('match').Count -gt 0) {
                $names = @()
                foreach ($m in Get-List $o 'match') {
                    if ($m -and (Get-Prop $m 'name')) {
                        $names += 1
                        $mnExe = [string](Get-Prop $m 'name')
                        if ($mnExe.Trim().ToLowerInvariant().EndsWith('.exe')) {
                            $issues += @{ Level = 'warn'; Text = "clientOverrides '$($p.Name)': имя процесса '$mnExe' с расширением .exe — монитор сравнивает имена без .exe, правило не сработает." }
                        }
                    }
                }
                if (-not $names) {
                    $issues += @{ Level = 'warn'; Text = "clientOverrides '$($p.Name)': пустой match — монитор оставит имена из каталога." }
                }
            }
            if ($o.PSObject.Properties.Match('service').Count -gt 0 -and -not (Get-Prop $o 'service')) {
                $issues += @{ Level = 'warn'; Text = "clientOverrides '$($p.Name)': пустая служба — служба клиента будет снята." }
            }
        }
    }

    # пересечение имён процессов между группами среди наблюдаемых (находка 45, как
    # карточка Test-ProgramConflict): монитор для рабочей группы учитывает только имя и
    # проверяет workNames ПЕРВЫМ, поэтому имя из обеих групп — ошибка (личная проверка для
    # него не сработает). Уточнения матчеров на это не влияют: у рабочей группы их нет.
    $workOwners = @{}; $persOwners = @{}
    foreach ($aid in @($activeSet)) {
        if (-not $valid.ContainsKey($aid)) { continue }
        $grp = ''
        if ($seen.ContainsKey($aid)) { $grp = [string]$seen[$aid] }
        elseif ($Catalog.ContainsKey($aid)) { $grp = [string](Get-Prop $Catalog[$aid] 'defaultGroup') }
        if ($grp -ne 'work') { $grp = 'personal' }
        $ovOne = $null
        if ($ov) { $ovOne = Get-Prop $ov $aid }
        $mats = @(); $lbl = $aid
        if ($valid[$aid] -eq 'catalog') {
            $cc = $Catalog[$aid]
            $mats = @(Get-List $cc 'match')
            $l = Get-Prop $cc 'label'; if ($l) { $lbl = [string]$l }
            if ($ovOne) {
                $om = Get-Prop $ovOne 'match'; if ($om) { $mats = @(Get-List $ovOne 'match') }
                $ol = Get-Prop $ovOne 'label'; if ($ol) { $lbl = [string]$ol }
            }
        } else {
            foreach ($cc in Get-List $Raw 'customClients') {
                if ([string](Get-Prop $cc 'id') -ne $aid) { continue }
                $mats = @(Get-List $cc 'match')
                $l = Get-Prop $cc 'label'; if ($l) { $lbl = [string]$l }
                break
            }
            if ($grp -ne 'work' -and -not $seen.ContainsKey($aid)) {
                foreach ($cc in Get-List $Raw 'customClients') {
                    if ([string](Get-Prop $cc 'id') -ne $aid) { continue }
                    if ((Get-Prop $cc 'group') -eq 'work') { $grp = 'work' }
                    break
                }
            }
            if ($ovOne) {
                $om = Get-Prop $ovOne 'match'; if ($om) { $mats = @(Get-List $ovOne 'match') }
                $ol = Get-Prop $ovOne 'label'; if ($ol) { $lbl = [string]$ol }
            }
        }
        foreach ($m in $mats) {
            if (-not $m) { continue }
            $mn = [string](Get-Prop $m 'name')
            if (-not $mn) { continue }
            $k = $mn.ToLowerInvariant()
            if ($grp -eq 'work') { if (-not $workOwners.ContainsKey($k)) { $workOwners[$k] = @{ name = $mn; label = $lbl } } }
            elseif (-not $persOwners.ContainsKey($k)) { $persOwners[$k] = @{ name = $mn; label = $lbl } }
        }
    }
    foreach ($k in @($workOwners.Keys)) {
        if (-not $persOwners.ContainsKey($k)) { continue }
        $w = $workOwners[$k]; $p = $persOwners[$k]
        $issues += @{ Level = 'error'; Text = "Процесс '$($w.name)' указан и в рабочей («$($w.label)»), и в личной («$($p.label)») группе: монитор проверит рабочую группу первой — личная проверка для него не сработает." }
    }

    # grace period. Оба ключа сразу после ConvertFrom-Json невозможны (ключи,
    # различающиеся регистром, он не принимает), но сверяем значения на всякий случай.
    $gracePrimary = Get-Prop $Raw 'startupGraceSec'
    foreach ($k in @('startupGraceSec', 'StartupGraceSec')) {
        $v = Get-Prop $Raw $k
        # -ceq: сравнение с учётом регистра, иначе ветка срабатывает и на новом ключе
        if ($k -ceq 'StartupGraceSec' -and $null -ne $gracePrimary -and [string]$v -eq [string]$gracePrimary) { continue }
        if ($null -ne $v) {
            $n = 0
            if (-not [int]::TryParse([string]$v, [ref]$n)) {
                $issues += @{ Level = 'error'; Text = "$k должен быть числом секунд (0..600)." }
            } elseif ($n -lt 0 -or $n -gt 600) {
                $issues += @{ Level = 'error'; Text = "$k=$n вне диапазона 0..600 — монитор возьмёт 10." }
            }
        }
    }

    # политика типа запуска службы: manual / auto / none
    $ovAll = Get-Prop $Raw 'clientOverrides'
    if ($ovAll) {
        foreach ($p in $ovAll.PSObject.Properties) {
            $sp = Get-Prop $p.Value 'serviceStartup'
            if ($null -ne $sp -and $sp -ne 'manual' -and $sp -ne 'auto' -and $sp -ne 'none') {
                $issues += @{ Level = 'error'; Text = "clientOverrides '$($p.Name)': serviceStartup '$sp' неизвестен (manual, auto, none) — монитор применит none." }
            }
        }
    }

    # период сверки служб: 0 — только при старте, иначе 10..600
    $svc = Get-Prop $Raw 'serviceCheckSec'
    if ($null -ne $svc) {
        $sn = 0
        if (-not [int]::TryParse([string]$svc, [ref]$sn)) {
            $issues += @{ Level = 'error'; Text = 'serviceCheckSec должен быть числом секунд (0 или 10..600).' }
        } elseif ($sn -ne 0 -and ($sn -lt 10 -or $sn -gt 600)) {
            $issues += @{ Level = 'error'; Text = "serviceCheckSec=$sn вне диапазона (0 или 10..600) — монитор возьмёт 60." }
        }
    }

    # исходные типы запуска служб — пишет установщик, читает удаление
    $orig = Get-Prop $Raw 'serviceStartupOriginal'
    if ($orig) {
        foreach ($p in $orig.PSObject.Properties) {
            $t = [string]$p.Value
            if ($t -ne 'Automatic' -and $t -ne 'AutomaticDelayed' -and $t -ne 'Manual' -and $t -ne 'Disabled') {
                $issues += @{ Level = 'warn'; Text = "serviceStartupOriginal '$($p.Name)': тип '$t' не распознан — при удалении возврат будет пропущен." }
            }
        }
    }

    # обученные правила
    foreach ($r in Get-List $Raw 'learnedRules') {
        if (-not $r) { continue }
        $a = [string](Get-Prop $r 'action'); $n = [string](Get-Prop $r 'name')
        if (-not $n) { $issues += @{ Level = 'error'; Text = 'learnedRules: правило без имени процесса.' }; continue }
        if ($a -ne 'monitor' -and $a -ne 'ignore') {
            $issues += @{ Level = 'error'; Text = "learnedRules '$n': действие '$a' неизвестно (допустимы monitor и ignore)." }
        }
    }

    return $issues
}

function Format-IssueReport($Issues) {
    if (-not $Issues -or $Issues.Count -eq 0) { return 'Ошибок и предупреждений нет.' }
    $lines = @()
    foreach ($i in $Issues) {
        $tag = 'ОШИБКА'
        if ($i.Level -eq 'warn') { $tag = 'предупреждение' }
        $lines += ($tag + ': ' + $i.Text)
    }
    return ($lines -join "`r`n")
}

function Test-HasErrors($Issues) {
    foreach ($i in $Issues) { if ($i.Level -eq 'error') { return $true } }
    return $false
}

# ---------- запись ----------

# Атомарно: копия .bak, затем временный файл и перенос на место.
function Save-ConfigAtomic($Raw, [string]$Path) {
    try {
        $dir = Split-Path $Path -Parent
        if ($dir -and -not (Test-Path $dir)) { New-Item -Path $dir -ItemType Directory -Force | Out-Null }
        if (Test-Path $Path) { Copy-Item -Path $Path -Destination ($Path + '.bak') -Force }
        $json = $Raw | ConvertTo-Json -Depth 12
        $tmp = $Path + '.tmp'
        $json | Set-Content -Path $tmp -Encoding UTF8
        Move-Item -Path $tmp -Destination $Path -Force
        return @{ Ok = $true; Error = $null }
    } catch {
        return @{ Ok = $false; Error = $_.Exception.Message }
    }
}

# Находка 47: есть ли несохранённые изменения — сравнение текущего JSON конфига со снимком,
# снятым после загрузки или последнего успешного сохранения ($script:OriginalJson).
function Test-Dirty($Raw, [string]$OriginalJson) {
    return (($Raw | ConvertTo-Json -Depth 12) -ne $OriginalJson)
}

# ---------- режим проверки без GUI ----------

if ($Validate) {
    $read = Read-ConfigRaw $ConfigPath
    $catalog = Get-CatalogMap $CatalogPath
    $issues = Test-ConfigIssues $read.Data $catalog $read.Error
    Write-Output ("AppArbiter {0}: проверка {1}" -f $AppVersion, $ConfigPath)
    Write-Output (Format-IssueReport $issues)
    if (Test-HasErrors $issues) { exit 1 }
    exit 0
}

# ---------- графический интерфейс ----------

if (-not $Validate) {
    Add-Type -AssemblyName System.Windows.Forms
    Add-Type -AssemblyName System.Drawing
    [System.Windows.Forms.Application]::EnableVisualStyles()
}

# Трей запускает редактор со скрытой консолью (-WindowStyle Hidden), поэтому
# сбой запуска GUI иначе не виден никому: ни окна, ни текста ошибки.
# Пишем editor.log и показываем окно с текстом ошибки.
$EditorLogFile = Join-Path $env:ProgramData 'AppArbiter\editor.log'
function Write-EditorLog([string]$Message) {
    try {
        $line = '{0} | {1}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $Message
        [System.IO.File]::AppendAllText($EditorLogFile, $line + "`r`n", [System.Text.Encoding]::UTF8)
    } catch { Write-Verbose "editor.log недоступен: $_" }
}
trap {
    $err = $_.Exception.Message
    Write-EditorLog ("ОШИБКА запуска: {0} | {1}" -f $err, $_.InvocationInfo.PositionMessage)
    try {
        [System.Windows.Forms.MessageBox]::Show(
            "Редактор конфигурации не запустился:`r`n$err`r`n`r`nЛог: $EditorLogFile",
            "AppArbiter $AppVersion — редактор", 'OK', 'Error') | Out-Null
    } catch { Write-Verbose "окно ошибки недоступно: $_" }
    exit 1
}
# Консоль скрываем сами: трей больше не запускает нас с -WindowStyle Hidden,
# потому что SW_HIDE из STARTUPINFO система применяет к первому окну процесса —
# форма редактора так и оставалась невидимой («показ окна начат» и дальше тишина).
try {
    $arbWin32 = Add-Type -PassThru -Name ArbConsole -Namespace Arb -MemberDefinition @'
[DllImport("kernel32.dll")] public static extern IntPtr GetConsoleWindow();
[DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr hWnd, int nCmdShow);
'@
    $hCon = $arbWin32::GetConsoleWindow()
    if ($hCon -ne [IntPtr]::Zero) { [void]$arbWin32::ShowWindow($hCon, 0) }
} catch { Write-EditorLog "консоль не скрыта: $($_.Exception.Message)" }

# Исключения в обработчиках событий не проходят через trap — пишем их в editor.log,
# иначе отказ снова будет невидимым.
[System.Windows.Forms.Application]::add_ThreadException({
    param($s, $e)
    Write-EditorLog ("НЕОБРАБОТАНО в UI: {0}: {1}" -f $e.Exception.GetType().Name, $e.Exception.Message)
})
[System.AppDomain]::CurrentDomain.add_UnhandledException({
    param($s, $e)
    Write-EditorLog ("НЕОБРАБОТАНО: {0}" -f $e.ExceptionObject)
})

Write-EditorLog "запуск GUI, версия $AppVersion, каталог $PSScriptRoot"

$script:Catalog = Get-CatalogMap $CatalogPath
Write-EditorLog ("каталог загружен: {0} записей" -f @($script:Catalog.Keys).Count)
# Лечим конфиг, испорченный сборкой: пустые и вложенные пустые id в activeClients
# и members раньше блокировали сохранение ошибкой «пустой id».
function Remove-EmptyIds {
    $changed = $false
    $before = @(Get-List $script:Raw 'activeClients')
    $after = @($before | ForEach-Object { [string]$_ } | Where-Object { $_.Trim() } | Select-Object -Unique)
    if ($before.Count -ne $after.Count) { Set-RawProp 'activeClients' $after; $changed = $true }
    foreach ($g in @(Get-List $script:Raw 'groups')) {
        if (-not $g) { continue }
        $mid = [string](Get-Prop $g 'id')
        $mb = @(Get-List $g 'members')
        $ma = @($mb | ForEach-Object { [string]$_ } | Where-Object { $_.Trim() } | Select-Object -Unique)
        if ($mb.Count -ne $ma.Count) { $g | Add-Member -NotePropertyName 'members' -NotePropertyValue $ma -Force; $changed = $true }
    }
    return $changed
}


function Set-RawProp([string]$Name, $Value) {
    $script:Raw | Add-Member -NotePropertyName $Name -NotePropertyValue $Value -Force
}

function Get-Effective { return Get-EffectiveClients $script:Raw $script:Catalog }

# Диалог программы. Для каталожной программы id менять нельзя.
function Show-ClientDialog($Client, [bool]$IsNew) {
    $dlg = New-Object System.Windows.Forms.Form
    $dlg.Text = 'Программа'
    $dlg.FormBorderStyle = 'FixedDialog'
    $dlg.MaximizeBox = $false; $dlg.MinimizeBox = $false
    $dlg.StartPosition = 'CenterParent'
    $dlg.ClientSize = New-Object System.Drawing.Size 640, 420

    $mkLabel = {
        param($text, $x, $y)
        $l = New-Object System.Windows.Forms.Label
        $l.Text = $text; $l.Location = New-Object System.Drawing.Point $x, $y
        $l.AutoSize = $true
        $dlg.Controls.Add($l)
    }
    & $mkLabel 'Код (id):' 12 15
    & $mkLabel 'Название:' 240 15
    & $mkLabel 'Группа:' 470 15

    $txtId = New-Object System.Windows.Forms.TextBox
    $txtId.Location = New-Object System.Drawing.Point 12, 34
    $txtId.Size = New-Object System.Drawing.Size 210, 24
    $txtId.Enabled = $IsNew
    $dlg.Controls.Add($txtId)

    $txtLabel = New-Object System.Windows.Forms.TextBox
    $txtLabel.Location = New-Object System.Drawing.Point 240, 34
    $txtLabel.Size = New-Object System.Drawing.Size 210, 24
    $dlg.Controls.Add($txtLabel)

    $cmbGroup = New-Object System.Windows.Forms.ComboBox
    $cmbGroup.DropDownStyle = 'DropDownList'
    $cmbGroup.Location = New-Object System.Drawing.Point 470, 34
    $cmbGroup.Size = New-Object System.Drawing.Size 150, 24
    [void]$cmbGroup.Items.Add('личная')
    [void]$cmbGroup.Items.Add('рабочая')
    $cmbGroup.SelectedIndex = 0
    $dlg.Controls.Add($cmbGroup)

    & $mkLabel 'Служба Windows (необязательно):' 12 70
    $txtService = New-Object System.Windows.Forms.TextBox
    $txtService.Location = New-Object System.Drawing.Point 12, 89
    $txtService.Size = New-Object System.Drawing.Size 300, 24
    $dlg.Controls.Add($txtService)

    $lblSvc = New-Object System.Windows.Forms.Label
    $lblSvc.Text = 'Службой управляет ServiceManager. В группы её включать нельзя.'
    $lblSvc.Location = New-Object System.Drawing.Point 324, 92
    $lblSvc.Size = New-Object System.Drawing.Size 165, 40
    $dlg.Controls.Add($lblSvc)

    & $mkLabel 'Тип запуска службы:' 500 70
    $cmbPolicy = New-Object System.Windows.Forms.ComboBox
    $cmbPolicy.DropDownStyle = 'DropDownList'
    $cmbPolicy.Location = New-Object System.Drawing.Point 500, 89
    $cmbPolicy.Size = New-Object System.Drawing.Size 120, 24
    [void]$cmbPolicy.Items.Add('не трогать')
    [void]$cmbPolicy.Items.Add('вручную')
    [void]$cmbPolicy.Items.Add('авто')
    $curPolicy = 'none'
    $ovDlg = Get-Prop $script:Raw 'clientOverrides'
    if ($ovDlg -and $Client -and $Client.Id) {
        $oDlg = Get-Prop $ovDlg $Client.Id
        if ($oDlg) { $spDlg = Get-Prop $oDlg 'serviceStartup'; if ($spDlg) { $curPolicy = [string]$spDlg } }
    }
    $cmbPolicy.SelectedIndex = 0
    if ($curPolicy -eq 'manual') { $cmbPolicy.SelectedIndex = 1 }
    elseif ($curPolicy -eq 'auto') { $cmbPolicy.SelectedIndex = 2 }
    $dlg.Controls.Add($cmbPolicy)

    & $mkLabel 'Имена процессов и уточнения (имя обязательно, остальное — по необходимости):' 12 125

    $grid = New-Object System.Windows.Forms.DataGridView
    $grid.Location = New-Object System.Drawing.Point 12, 145
    $grid.Size = New-Object System.Drawing.Size 608, 210
    $grid.AllowUserToResizeRows = $false
    $grid.RowHeadersVisible = $false
    $grid.AutoSizeColumnsMode = 'Fill'
    $grid.SelectionMode = 'FullRowSelect'
    foreach ($col in @('name', 'pathContains', 'parentName', 'cmdlineContains')) {
        $c = New-Object System.Windows.Forms.DataGridViewTextBoxColumn
        $c.Name = $col; $c.HeaderText = $col
        [void]$grid.Columns.Add($c)
    }
    $dlg.Controls.Add($grid)

    if ($Client) {
        $txtId.Text = $Client.Id
        $txtLabel.Text = $Client.Label
        $txtService.Text = $Client.Service
        if ($Client.Group -eq 'work') { $cmbGroup.SelectedIndex = 1 }
        foreach ($m in $Client.Matchers) {
            [void]$grid.Rows.Add(
                [string](Get-Prop $m 'name'),
                [string](Get-Prop $m 'pathContains'),
                [string](Get-Prop $m 'parentName'),
                [string](Get-Prop $m 'cmdlineContains'))
        }
    }
    if ($IsNew) { [void]$grid.Rows.Add('', '', '', '') }

    $btnOk = New-Object System.Windows.Forms.Button
    $btnOk.Text = 'ОК'; $btnOk.DialogResult = 'OK'
    $btnOk.Location = New-Object System.Drawing.Point 444, 372
    $btnOk.Size = New-Object System.Drawing.Size 85, 30
    $dlg.Controls.Add($btnOk)
    $btnCancel = New-Object System.Windows.Forms.Button
    $btnCancel.Text = 'Отмена'; $btnCancel.DialogResult = 'Cancel'
    $btnCancel.Location = New-Object System.Drawing.Point 535, 372
    $btnCancel.Size = New-Object System.Drawing.Size 85, 30
    $dlg.Controls.Add($btnCancel)
    $dlg.AcceptButton = $btnOk; $dlg.CancelButton = $btnCancel

    if ($dlg.ShowDialog() -ne 'OK') { $dlg.Dispose(); return $null }

    $match = @()
    foreach ($row in $grid.Rows) {
        if ($row.IsNewRow) { continue }
        $nm = [string]$row.Cells['name'].Value
        if (-not $nm -or -not $nm.Trim()) { continue }
        $m = [ordered]@{ name = $nm.Trim() }
        foreach ($k in @('pathContains', 'parentName', 'cmdlineContains')) {
            $v = [string]$row.Cells[$k].Value
            if ($v -and $v.Trim()) { $m[$k] = $v.Trim() }
        }
        $match += [pscustomobject]$m
    }
    $grp = 'personal'
    if ($cmbGroup.SelectedIndex -eq 1) { $grp = 'work' }
    $res = [pscustomobject]@{
        Id      = $txtId.Text.Trim()
        Label   = $txtLabel.Text.Trim()
        Group   = $grp
        Service = $txtService.Text.Trim()
        Match   = $match
        ServiceStartup = @('none', 'manual', 'auto')[$cmbPolicy.SelectedIndex]
    }
    $dlg.Dispose()
    return $res
}

# Применяет правку программы к конфигу: свои — в customClients, каталожные — в clientOverrides.
# Политика типа запуска службы хранится в clientOverrides и для каталожных, и для своих программ.
# Это единственное место (кроме установщика), где появляется serviceStartup (находка 04).
function Set-ClientServicePolicy([string]$Id, [string]$Policy) {
    if (-not $Id -or -not $Policy) { return }
    $ov = Get-Prop $script:Raw 'clientOverrides'
    if (-not $ov) { $ov = [pscustomobject]@{} }
    $cur = Get-Prop $ov $Id
    if (-not $cur) { $cur = [pscustomobject]@{} }
    if ($Policy -eq 'none') {
        if ($cur.PSObject.Properties.Name -contains 'serviceStartup') { $cur.PSObject.Properties.Remove('serviceStartup') }
    } else {
        $cur | Add-Member -NotePropertyName serviceStartup -NotePropertyValue $Policy -Force
    }
    # «Не трогать» без прочих правок не оставляет пустой объект override (находка 67):
    # если свойств не осталось — ключ программы убирается из clientOverrides.
    if (@($cur.PSObject.Properties).Count -eq 0) {
        if ($ov.PSObject.Properties.Match($Id).Count -gt 0) { $ov.PSObject.Properties.Remove($Id) }
    } else {
        $ov | Add-Member -NotePropertyName $Id -NotePropertyValue $cur -Force
    }
    Set-RawProp 'clientOverrides' $ov
}

function Set-ClientEdit($Edit, [bool]$IsNew) {
    if (-not $Edit.Match -or $Edit.Match.Count -eq 0) {
        [System.Windows.Forms.MessageBox]::Show('Нужно хотя бы одно имя процесса.', $AppTitle) | Out-Null
        return $false
    }
    $custom = Get-List $script:Raw 'customClients'
    if ($IsNew) {
        if (-not $Edit.Id -or $Edit.Id -notmatch '^[a-z0-9][a-z0-9-]{0,31}$') {
            [System.Windows.Forms.MessageBox]::Show('Код программы: a-z, 0-9 и дефис, до 32 символов, начинается с буквы или цифры.', $AppTitle) | Out-Null
            return $false
        }
        if ($script:Catalog.ContainsKey($Edit.Id)) {
            [System.Windows.Forms.MessageBox]::Show('Такой код уже есть в каталоге. Откройте эту программу в списке и нажмите «Изменить».', $AppTitle) | Out-Null
            return $false
        }
        foreach ($c in $custom) { if ((Get-Prop $c 'id') -eq $Edit.Id) {
            [System.Windows.Forms.MessageBox]::Show('Своя программа с таким кодом уже есть.', $AppTitle) | Out-Null
            return $false } }
        $lbl = $Edit.Label; if (-not $lbl) { $lbl = $Edit.Id }
        $entry = [pscustomobject]@{ id = $Edit.Id; label = $lbl; group = $Edit.Group; match = $Edit.Match }
        if ($Edit.Service) { $entry | Add-Member -NotePropertyName service -NotePropertyValue $Edit.Service -Force }
        Set-RawProp 'customClients' @($custom + $entry)
        # новая программа сразу становится наблюдаемой и попадает в выбранную группу
        Set-ClientActive $Edit.Id $true
        Set-ClientGroup $Edit.Id $Edit.Group
        Set-ClientServicePolicy $Edit.Id $Edit.ServiceStartup
        return $true
    }

    $isCustom = $false
    foreach ($c in $custom) { if ((Get-Prop $c 'id') -eq $Edit.Id) { $isCustom = $true } }
    if ($isCustom) {
        $updated = @()
        foreach ($c in $custom) {
            if ((Get-Prop $c 'id') -eq $Edit.Id) {
                $lbl = $Edit.Label; if (-not $lbl) { $lbl = $Edit.Id }
                $entry = [pscustomobject]@{ id = $Edit.Id; label = $lbl; group = $Edit.Group; match = $Edit.Match }
                if ($Edit.Service) { $entry | Add-Member -NotePropertyName service -NotePropertyValue $Edit.Service -Force }
                $updated += $entry
            } else { $updated += $c }
        }
        Set-RawProp 'customClients' $updated
        Set-ClientGroup $Edit.Id $Edit.Group
        Set-ClientServicePolicy $Edit.Id $Edit.ServiceStartup
        return $true
    }

    # каталожная программа: правки только через clientOverrides
    $ov = Get-Prop $script:Raw 'clientOverrides'
    if (-not $ov) { $ov = [pscustomobject]@{} }
    $patch = [pscustomobject]@{ match = $Edit.Match }
    # прочие ключи override (например serviceStartup от установщика) не теряем при правке
    $oldOv = Get-Prop $ov $Edit.Id
    if ($oldOv) {
        foreach ($k in $oldOv.PSObject.Properties.Name) {
            if ($k -eq 'match' -or $k -eq 'service' -or $k -eq 'label') { continue }
            $patch | Add-Member -NotePropertyName $k -NotePropertyValue $oldOv.$k -Force
        }
    }
    if ($Edit.Service) { $patch | Add-Member -NotePropertyName service -NotePropertyValue $Edit.Service -Force }
    else { $patch | Add-Member -NotePropertyName service -NotePropertyValue '' -Force }
    if ($Edit.Label) { $patch | Add-Member -NotePropertyName label -NotePropertyValue $Edit.Label -Force }
    $ov | Add-Member -NotePropertyName $Edit.Id -NotePropertyValue $patch -Force
    Set-RawProp 'clientOverrides' $ov
    Set-ClientGroup $Edit.Id $Edit.Group
    Set-ClientServicePolicy $Edit.Id $Edit.ServiceStartup
    return $true
}

function Set-ClientActive([string]$Id, [bool]$On) {
    $list = @()
    foreach ($a in Get-List $script:Raw 'activeClients') { if ($a -and $a -ne $Id) { $list += [string]$a } }
    if ($On) { $list += $Id }
    Set-RawProp 'activeClients' $list
    if (-not $On) { Remove-FromGroups $Id }
}

function Remove-FromGroups([string]$Id) {
    $groups = @()
    foreach ($g in Get-List $script:Raw 'groups') {
        if (-not $g) { continue }
        $members = @()
        foreach ($m in Get-List $g 'members') { if ($m -and $m -ne $Id) { $members += [string]$m } }
        $groups += [pscustomobject]@{ id = [string](Get-Prop $g 'id'); members = $members }
    }
    Set-RawProp 'groups' $groups
}

function Set-ClientGroup([string]$Id, [string]$Group) {
    $work = @(); $personal = @()
    foreach ($g in Get-List $script:Raw 'groups') {
        if (-not $g) { continue }
        $gid = [string](Get-Prop $g 'id')
        foreach ($m in Get-List $g 'members') {
            if (-not $m -or $m -eq $Id) { continue }
            if ($gid -eq 'work') { $work += [string]$m } else { $personal += [string]$m }
        }
    }
    if ($Group -eq 'work') { $work += $Id } else { $personal += $Id }
    Set-RawProp 'groups' @(
        [pscustomobject]@{ id = 'work'; members = $work },
        [pscustomobject]@{ id = 'personal'; members = $personal }
    )
}

function Remove-CustomClient([string]$Id) {
    $custom = @()
    foreach ($c in Get-List $script:Raw 'customClients') { if ((Get-Prop $c 'id') -ne $Id) { $custom += $c } }
    Set-RawProp 'customClients' $custom
    $ov = Get-Prop $script:Raw 'clientOverrides'
    if ($ov -and $ov.PSObject.Properties.Match($Id).Count -gt 0) { $ov.PSObject.Properties.Remove($Id) }
    Set-ClientActive $Id $false
}

# ---------- программы: проверка конфликтов и запись ----------

# Находка 46: имя процесса — без расширения .exe. Монитор сравнивает имя процесса уже
# без него (GetBaseName), поэтому сохранённое «happ.exe» не совпало бы никогда.
# Срезаем завершающий .exe (регистр не важен) и пробелы; регистр букв не меняем.
function Normalize-ProcessName([string]$Name) {
    $s = ([string]$Name).Trim()
    if ($s.Length -ge 4 -and $s.ToLowerInvariant().EndsWith('.exe')) { $s = $s.Substring(0, $s.Length - 4).Trim() }
    return $s
}

# Нормализованный список имён без пустых и дублей (регистр не важен, первый вариант остаётся).
function Get-NormalizedProcesses($Processes) {
    $seen = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
    $out = @()
    foreach ($p in @($Processes)) {
        $n = Normalize-ProcessName ([string]$p)
        if (-not $n) { continue }
        if ($seen.Add($n)) { $out += $n }
    }
    return $out
}

# Чистая проверка перед добавлением/изменением программы (покрыта харнессом).
# Возвращает @{ Errors = @(); Warnings = @() }.
function Test-ProgramConflict([string]$Label, [string[]]$Processes, [string]$Group, [string]$ExcludeId, $Effective) {
    # Находка 19: сравниваем только наблюдаемые записи (Active) — каталог полон общих ядер
    # (xray/sing-box/mihomo/openvpn/wireguard), и неактивные записи не должны блокировать
    # свою программу. Для неактивной записи с тем же названием — только подсказка.
    # Введённые имена — всегда без уточнений, поэтому совпадение с уточнённым матчером
    # (parentName/pathContains/cmdlineContains) активного клиента: в своей группе —
    # предупреждение, в чужой — ошибка (своя запись шире и заденет чужие процессы).
    $errors = @(); $warnings = @()
    $lbl = ([string]$Label).Trim()
    if (-not $lbl) { $errors += 'Название не заполнено.' }
    $procs = @(Get-NormalizedProcesses $Processes)
    if (@($procs).Count -eq 0) { $errors += 'Не указан ни один процесс.' }
    $lblKey = $lbl.ToLowerInvariant()
    $grpRu = 'личном'
    if ($Group -eq 'work') { $grpRu = 'рабочем' }
    foreach ($c in @($Effective)) {
        if (-not $c) { continue }
        if ($ExcludeId -and [string]$c.Id -eq $ExcludeId) { continue }
        $mats = @()
        if ($c.PSObject.Properties.Name -contains 'Matchers') { $mats = @($c.Matchers | Where-Object { $_ }) }
        elseif ($c.PSObject.Properties.Name -contains 'Names') {
            foreach ($nn in @($c.Names)) { $mats += [pscustomobject]@{ name = [string]$nn } }
        }
        $active = $true
        if ($c.PSObject.Properties.Name -contains 'Active') { $active = [bool]$c.Active }
        $sameLabel = ($lblKey -and ([string]$c.Label).ToLowerInvariant() -eq $lblKey)
        if (-not $active) {
            if ($sameLabel) {
                $warnings += "Программа «$($c.Label)» есть в каталоге, но не наблюдается — если нужна она, отметьте её на вкладке каталога."
            }
            continue
        }
        if ($sameLabel) {
            if ($c.Group -eq $Group) {
                $errors += "Программа «$($c.Label)» уже есть в $grpRu списке."
            } else {
                $errors += "Программа «$($c.Label)» уже есть в другом списке. Перенесите её кнопкой «Перенести в другую группу», а не создавайте вторую."
            }
        }
        $common = @(); $bareCommon = @(); $onlyRefined = @()
        foreach ($pn in $procs) {
            $hit = $false; $hasBare = $false
            foreach ($m in $mats) {
                $mn = [string](Get-Prop $m 'name')
                if (-not $mn -or $mn.ToLowerInvariant() -ne $pn.ToLowerInvariant()) { continue }
                $hit = $true
                if (-not (Test-MatcherRefined $m)) { $hasBare = $true }
            }
            if (-not $hit) { continue }
            $common += $pn
            if ($hasBare) { $bareCommon += $pn } else { $onlyRefined += $pn }
        }
        if (@($onlyRefined).Count -gt 0) {
            if ($c.Group -ne $Group) {
                $errors += "Процессы $($onlyRefined -join ', ') — у «$($c.Label)» это ядро с уточнением (родитель/путь) из другой группы: без уточнений ваша программа перехватит их процессы."
            } else {
                $warnings += "Процесс $($onlyRefined -join ', ') — у «$($c.Label)» это ядро с уточнением (родитель/путь): ваша запись без уточнений заденет и его процессы."
            }
        }
        if (@($bareCommon).Count -gt 0) {
            $namedTotal = @($c.Names).Count
            $allSame = (@($bareCommon).Count -eq @($procs).Count) -and ($namedTotal -eq @($bareCommon).Count) -and (@($onlyRefined).Count -eq 0)
            if ($allSame) {
                $errors += "Те же процессы уже наблюдает «$($c.Label)»."
            } elseif ($c.Group -ne $Group) {
                $errors += "Процессы $($bareCommon -join ', ') уже указаны в другой группе («$($c.Label)»): при работающей рабочей программе монитор погасит их."
            } else {
                $warnings += "Процессы $($bareCommon -join ', ') уже есть у «$($c.Label)» в этой же группе — закрываться будут вместе."
            }
        }
    }
    return @{ Errors = @($errors); Warnings = @($warnings) }
}

# activeClients больше не редактируется руками: это объединение групп.
# Находка 18: миграция состава при загрузке (до первого Sync). Каждый id из activeClients,
# которого нет ни в одной группе, получает группу: customClients[].group → defaultGroup
# каталога → personal; неизвестный id остаётся в activeClients (Sync его не выбросит, а
# валидатор покажет ошибку). Возвращает число добавленных в группы.
function Repair-ActiveClientsGroups($Raw, $Catalog) {
    $active = @(Get-List $Raw 'activeClients' | ForEach-Object { [string]$_ } | Where-Object { $_.Trim() } | Select-Object -Unique)
    if (@($active).Count -eq 0) { return 0 }
    $work = @(); $personal = @()
    foreach ($g in Get-List $Raw 'groups') {
        if (-not $g) { continue }
        $gid = [string](Get-Prop $g 'id')
        foreach ($m in @(Get-List $g 'members' | ForEach-Object { [string]$_ } | Where-Object { $_.Trim() })) {
            if ($gid -eq 'work') { $work += $m } else { $personal += $m }
        }
    }
    $work = @($work | Select-Object -Unique)
    $personal = @($personal | Select-Object -Unique)
    $custom = @{}
    foreach ($cc in Get-List $Raw 'customClients') {
        $cid = [string](Get-Prop $cc 'id')
        if ($cid) { $custom[$cid] = [string](Get-Prop $cc 'group') }
    }
    $added = 0
    foreach ($id in $active) {
        if (($work -contains $id) -or ($personal -contains $id)) { continue }
        $grp = ''
        if ($custom.ContainsKey($id) -and $custom[$id]) { $grp = $custom[$id] }
        elseif ($Catalog.ContainsKey($id)) { $grp = [string](Get-Prop $Catalog[$id] 'defaultGroup') }
        else {
            Write-EditorLog ("состав: неизвестный id '{0}' вне групп — оставлен в activeClients" -f $id)
            continue
        }
        if ($grp -eq 'work') { $work += $id } else { $grp = 'personal'; $personal += $id }
        $added++
        Write-EditorLog ("состав: '{0}' из activeClients добавлен в группу {1}" -f $id, $grp)
    }
    if ($added -gt 0) {
        Set-RawProp 'groups' @(
            [pscustomobject]@{ id = 'work'; members = @($work) },
            [pscustomobject]@{ id = 'personal'; members = @($personal) }
        )
    }
    return $added
}

function Sync-ActiveClients {
    # Находка 18: группы накапливаются, а не перезаписываются (две personal-группы или
    # повтор id не теряют членов). id из activeClients, которых нет в группах (неизвестные
    # или не попавшие в миграцию), остаются в activeClients — состав не обнуляется.
    $work = @(); $personal = @()
    foreach ($g in Get-List $script:Raw 'groups') {
        if (-not $g) { continue }
        $gid = [string](Get-Prop $g 'id')
        $mem = @(Get-List $g 'members' | ForEach-Object { [string]$_ } | Where-Object { $_.Trim() })
        if ($gid -eq 'work') { $work += $mem } else { $personal += $mem }
    }
    $work = @($work | Select-Object -Unique)
    $personal = @($personal | Select-Object -Unique)
    $known = @($work) + @($personal)
    $extra = @(Get-List $script:Raw 'activeClients' | ForEach-Object { [string]$_ } | Where-Object { $_.Trim() -and ($known -notcontains $_) } | Select-Object -Unique)
    Set-RawProp 'groups' @(
        [pscustomobject]@{ id = 'work'; members = @($work) },
        [pscustomobject]@{ id = 'personal'; members = @($personal) }
    )
    Set-RawProp 'activeClients' @(@($work) + @($personal) + @($extra) | Where-Object { $_ } | Select-Object -Unique)
}

# Запись программы: каталожной — в clientOverrides, своей — в customClients.
# ---------- находка 05: уточнения матчеров при правке карточки ----------
# Уточнённый матчер — кроме имени есть parentName / pathContains / cmdlineContains.
function Test-MatcherRefined($m) {
    if (-not $m) { return $false }
    foreach ($k in @('parentName', 'pathContains', 'cmdlineContains')) {
        $v = Get-Prop $m $k
        if ($v -and ([string]$v).Trim()) { return $true }
    }
    return $false
}

# Канонический ключ матчера для сравнения наборов (порядок матчеров не важен).
function Get-MatcherKey($m) {
    $h = [ordered]@{}
    foreach ($k in @('name', 'parentName', 'pathContains', 'cmdlineContains')) {
        $v = Get-Prop $m $k
        if ($v -and ([string]$v).Trim()) { $h[$k] = ([string]$v).Trim() }
    }
    return ([pscustomobject]$h | ConvertTo-Json -Compress)
}
function Test-MatchersSame($a, $b) {
    $ka = @(@($a) | Where-Object { $_ } | ForEach-Object { Get-MatcherKey $_ } | Sort-Object) -join ';'
    $kb = @(@($b) | Where-Object { $_ } | ForEach-Object { Get-MatcherKey $_ } | Sort-Object) -join ';'
    return ($ka -eq $kb)
}

# Матчеры по введённым именам: прежние имена сохраняют уточнения (копия объекта),
# новые — только name. Так карточка не превращает «xray (parentName Happ)» в «любой
# xray» (тогда монитор гасил бы чужие ядра v2rayN/Xray при работе рабочей программы).
function Merge-ProgramMatchers($current, $names) {
    $out = @()
    $seen = @{}
    foreach ($nm in @($names)) {
        $n = ([string]$nm).Trim()
        if (-not $n) { continue }
        $lk = $n.ToLowerInvariant()
        if ($seen.ContainsKey($lk)) { continue }
        $seen[$lk] = $true
        $found = $null
        foreach ($m in @($current)) {
            if ($m -and ([string](Get-Prop $m 'name')).ToLowerInvariant() -eq $lk) { $found = $m; break }
        }
        if ($found) { $out += (($found | ConvertTo-Json -Depth 5) | ConvertFrom-Json) }
        else { $out += [pscustomobject]@{ name = $n } }
    }
    return $out
}

# Уточнённые правила, которые удаляются выбранным списком имён (карточка предупреждает).
function Get-DroppedRefinedMatchers($current, $names) {
    $have = @{}
    foreach ($nm in @($names)) { $n = ([string]$nm).Trim(); if ($n) { $have[$n.ToLowerInvariant()] = $true } }
    $out = @()
    foreach ($m in @($current)) {
        if (-not $m) { continue }
        $n = [string](Get-Prop $m 'name')
        if (-not $n) { continue }
        if ($have.ContainsKey($n.ToLowerInvariant())) { continue }
        if (Test-MatcherRefined $m) { $out += $n }
    }
    return $out
}

# Текущие эффективные матчеры программы: override.match, иначе каталог / customClients.
function Get-EffectiveMatchers([string]$Id) {
    $ov = Get-Prop $script:Raw 'clientOverrides'
    if ($ov) {
        $o = Get-Prop $ov $Id
        if ($o) {
            $om = Get-Prop $o 'match'
            if ($om) { return @($om) }
        }
    }
    if ($script:Catalog.ContainsKey($Id)) {
        $cm = Get-Prop $script:Catalog[$Id] 'match'
        if ($cm) { return @($cm) }
        return @()
    }
    foreach ($cc in Get-List $script:Raw 'customClients') {
        if ($cc -and [string](Get-Prop $cc 'id') -eq $Id) {
            return @(Get-List $cc 'match' | Where-Object { $_ -and (Get-Prop $_ 'name') })
        }
    }
    return @()
}

function Set-Program([string]$Id, [string]$Label, [string[]]$Processes, [string[]]$Services, [string]$Group) {
    if (-not $Id) { $Id = 'custom-' + ([guid]::NewGuid().ToString('N').Substring(0, 8)) }
    # Находка 46: имена нормализуются (без .exe, без пробелов, дубли по регистру) — иначе
    # «happ.exe» не совпало бы с именем процесса без расширения.
    $wanted = @(Get-NormalizedProcesses $Processes)
    # Уточнения (parentName/pathContains/cmdlineContains) прежних матчеров сохраняются,
    # новые имена получают простой матчер по имени (находка 05).
    $match = @(Merge-ProgramMatchers @(Get-EffectiveMatchers $Id) $wanted)
    $svcs = @($Services | ForEach-Object { ([string]$_).Trim() } | Where-Object { $_ } | Select-Object -Unique)
    if ($script:Catalog.ContainsKey($Id)) {
        $ov = Get-Prop $script:Raw 'clientOverrides'
        if (-not $ov) { $ov = [pscustomobject]@{}; Set-RawProp 'clientOverrides' $ov }
        $cur = Get-Prop $ov $Id
        if (-not $cur) { $cur = [pscustomobject]@{}; $ov | Add-Member -NotePropertyName $Id -NotePropertyValue $cur -Force }
        $cur | Add-Member -NotePropertyName label -NotePropertyValue $Label -Force
        $cur | Add-Member -NotePropertyName services -NotePropertyValue $svcs -Force
        # match в override — только если он отличается от каталожного: иначе мусор в
        # clientOverrides и лишняя копия правила (находка 05).
        $baseMatch = @(Get-Prop $script:Catalog[$Id] 'match')
        if (Test-MatchersSame $match $baseMatch) {
            if ($cur.PSObject.Properties.Name -contains 'match') { $cur.PSObject.Properties.Remove('match') }
        } else {
            $cur | Add-Member -NotePropertyName match -NotePropertyValue $match -Force
        }
        # Политику типа запуска служб карточка НЕ задаёт (находка 04): serviceStartup
        # пишут только вкладка «Службы» (Set-ClientServicePolicy) и установщик (шаг
        # согласия, с записью serviceStartupOriginal). Иначе смена названия программы
        # молча переводила её службы в «Вручную» и гасила их без GUI.
        Set-RawProp 'clientOverrides' $ov
    } else {
        $list = @()
        foreach ($cc in Get-List $script:Raw 'customClients') {
            if ($cc -and [string](Get-Prop $cc 'id') -ne $Id) { $list += $cc }
        }
        $list += [pscustomobject]@{ id = $Id; label = $Label; group = $Group; match = $match; services = $svcs }
        Set-RawProp 'customClients' @($list)
    }
    Set-ClientGroup $Id $Group
    Sync-ActiveClients
    return $Id
}

# Убрать программу из списка: из групп, activeClients и customClients.
function Remove-Program([string]$Id) {
    $work = @(); $personal = @()
    foreach ($g in Get-List $script:Raw 'groups') {
        if (-not $g) { continue }
        $gid = [string](Get-Prop $g 'id')
        foreach ($m in Get-List $g 'members') {
            $ms = [string]$m
            if (-not $ms -or $ms -eq $Id) { continue }
            if ($gid -eq 'work') { $work += $ms } else { $personal += $ms }
        }
    }
    Set-RawProp 'groups' @(
        [pscustomobject]@{ id = 'work'; members = @($work) },
        [pscustomobject]@{ id = 'personal'; members = @($personal) }
    )
    Set-RawProp 'customClients' @(Get-List $script:Raw 'customClients' | Where-Object { $_ -and [string](Get-Prop $_ 'id') -ne $Id })
    $ov = Get-Prop $script:Raw 'clientOverrides'
    if ($ov -and $ov.PSObject.Properties.Match($Id).Count -gt 0) {
        $ov.PSObject.Properties.Remove($Id)
        Set-RawProp 'clientOverrides' $ov
    }
    Sync-ActiveClients
}

function Get-ClientPolicy([string]$Id) {
    $ov = Get-Prop $script:Raw 'clientOverrides'
    if (-not $ov) { return '' }
    $o = Get-Prop $ov $Id
    if (-not $o) { return '' }
    $v = Get-Prop $o 'serviceStartup'
    if (-not $v) { return '' }
    return ([string]$v).ToLowerInvariant()
}

function Get-ServicePolicyRu([string]$Policy) {
    switch ($Policy) {
        'manual' { return 'Вручную' }
        'auto'   { return 'Автоматически' }
        default  { return 'не трогать' }
    }
}

function Reset-Override([string]$Id) {
    $ov = Get-Prop $script:Raw 'clientOverrides'
    if ($ov -and $ov.PSObject.Properties.Match($Id).Count -gt 0) {
        $ov.PSObject.Properties.Remove($Id)
        Set-RawProp 'clientOverrides' $ov
    }
}

# Загрузка конфига — после всех определений: Remove-EmptyIds вызывает Set-RawProp,
# а в PowerShell функции доступны только после выполнения их объявления.
$script:Read = Read-ConfigRaw $ConfigPath
if (-not $script:Read.Ok) {
    [System.Windows.Forms.MessageBox]::Show(
        "config.json не разбирается как JSON:`r`n$($script:Read.Error)`r`n`r`nИсправьте файл вручную или восстановите config.json.bak.",
        $AppTitle, 'OK', 'Error') | Out-Null
    exit 1
}
$script:Raw = $script:Read.Data
if ($null -eq $script:Raw) { $script:Raw = [pscustomobject]@{} }
$script:CleanedIds = Remove-EmptyIds
Set-RawProp 'schemaVersion' 2
# Находка 18: v1-конфиг (без groups) или activeClients вне групп — состав не теряем:
# до первого Sync дописываем такие id в группы (customClients.group → defaultGroup → personal).
$script:Repaired = Repair-ActiveClientsGroups $script:Raw $script:Catalog
# Канонизируем группы/состав до снимка: Refresh-Ui вызывает Sync-ActiveClients, и без этого
# конфиг с нестандартным порядком групп выглядел бы «изменённым» сразу после открытия
# (находка 47 — ложный вопрос о несохранённых изменениях).
Sync-ActiveClients
$script:OriginalJson = ($script:Raw | ConvertTo-Json -Depth 12)
Write-EditorLog ("конфиг прочитан: Ok={0}; пустые id вычищены={1}; в группы добавлено={2}" -f $script:Read.Ok, $script:CleanedIds, $script:Repaired)

# ---------- главное окно ----------

$form = New-Object System.Windows.Forms.Form
$form.Text = "$AppTitle $AppVersion"
$form.StartPosition = 'CenterScreen'
$form.ClientSize = New-Object System.Drawing.Size 900, 620
$form.MinimumSize = New-Object System.Drawing.Size 820, 600

$tabs = New-Object System.Windows.Forms.TabControl
$tabs.Location = New-Object System.Drawing.Point 10, 10
$tabs.Size = New-Object System.Drawing.Size 880, 470
$tabs.Anchor = 'Top,Left,Right,Bottom'
$form.Controls.Add($tabs)

$tabPersonal = New-Object System.Windows.Forms.TabPage 'Личное ПО'
$tabWork     = New-Object System.Windows.Forms.TabPage 'Рабочее ПО'
$tabServices = New-Object System.Windows.Forms.TabPage 'Службы'
[void]$tabs.TabPages.Add($tabPersonal)
[void]$tabs.TabPages.Add($tabWork)
[void]$tabs.TabPages.Add($tabServices)

function New-ProgramList {
    $lv = New-Object System.Windows.Forms.ListView
    $lv.Location = New-Object System.Drawing.Point 8, 8
    $lv.Size = New-Object System.Drawing.Size 852, 384
    $lv.View = 'Details'
    $lv.FullRowSelect = $true
    $lv.MultiSelect = $false
    $lv.HideSelection = $false
    [void]$lv.Columns.Add('Программа', 230)
    [void]$lv.Columns.Add('Процессы', 340)
    [void]$lv.Columns.Add('Службы', 250)
    return $lv
}

$lvPersonal = New-ProgramList
$lvWork     = New-ProgramList
$tabPersonal.Controls.Add($lvPersonal)
$tabWork.Controls.Add($lvWork)

function New-ProgramButton([string]$Text, [int]$X, $Page, [int]$W = 158) {
    $b = New-Object System.Windows.Forms.Button
    $b.Text = $Text
    $b.Location = New-Object System.Drawing.Point $X, 400
    $b.Size = New-Object System.Drawing.Size $W, 30
    $Page.Controls.Add($b)
    return $b
}

$btnAddPersonal  = New-ProgramButton 'Добавить программу' 8   $tabPersonal
$btnCatPersonal  = New-ProgramButton 'Из каталога…'       174 $tabPersonal
$btnEditPersonal = New-ProgramButton 'Изменить…'          340 $tabPersonal
$btnDelPersonal  = New-ProgramButton 'Убрать'             506 $tabPersonal
$btnMovePersonal = New-ProgramButton '→ В рабочее'        672 $tabPersonal

$btnAddWork  = New-ProgramButton 'Добавить программу' 8   $tabWork
$btnCatWork  = New-ProgramButton 'Из каталога…'       174 $tabWork
$btnEditWork = New-ProgramButton 'Изменить…'          340 $tabWork
$btnDelWork  = New-ProgramButton 'Убрать'             506 $tabWork
$btnMoveWork = New-ProgramButton '→ В личное'         672 $tabWork

# --- вкладка «Службы» ---
$lblServices = New-Object System.Windows.Forms.Label
$lblServices.Text = 'Службы программ. Режим «Вручную» применяется ко всем службам выбранной программы.'
$lblServices.Location = New-Object System.Drawing.Point 8, 8
$lblServices.Size = New-Object System.Drawing.Size 852, 20
$tabServices.Controls.Add($lblServices)

$lvServices = New-Object System.Windows.Forms.ListView
$lvServices.Location = New-Object System.Drawing.Point 8, 32
$lvServices.Size = New-Object System.Drawing.Size 852, 330
$lvServices.View = 'Details'
$lvServices.FullRowSelect = $true
$lvServices.MultiSelect = $false
[void]$lvServices.Columns.Add('Программа', 250)
[void]$lvServices.Columns.Add('Служба', 300)
[void]$lvServices.Columns.Add('Режим', 140)
[void]$lvServices.Columns.Add('Наблюдается', 110)
$tabServices.Controls.Add($lvServices)

$btnSvcManual = New-Object System.Windows.Forms.Button
$btnSvcManual.Text = 'Вручную'
$btnSvcManual.Location = New-Object System.Drawing.Point 8, 372
$btnSvcManual.Size = New-Object System.Drawing.Size 150, 30
$tabServices.Controls.Add($btnSvcManual)

$btnSvcNone = New-Object System.Windows.Forms.Button
$btnSvcNone.Text = 'Не менять'
$btnSvcNone.Location = New-Object System.Drawing.Point 166, 372
$btnSvcNone.Size = New-Object System.Drawing.Size 150, 30
$tabServices.Controls.Add($btnSvcNone)

$lblGrace = New-Object System.Windows.Forms.Label
$lblGrace.Text = 'Задержка перед остановкой службы, с:'
$lblGrace.Location = New-Object System.Drawing.Point 8, 410
$lblGrace.Size = New-Object System.Drawing.Size 240, 20
$tabServices.Controls.Add($lblGrace)

$numGrace = New-Object System.Windows.Forms.NumericUpDown
$numGrace.Location = New-Object System.Drawing.Point 250, 408
$numGrace.Size = New-Object System.Drawing.Size 70, 24
$numGrace.Minimum = 0; $numGrace.Maximum = 600
$tabServices.Controls.Add($numGrace)

$lblSvcCheck = New-Object System.Windows.Forms.Label
$lblSvcCheck.Text = 'Проверка режима служб, с (0 — только при старте):'
$lblSvcCheck.Location = New-Object System.Drawing.Point 340, 410
$lblSvcCheck.Size = New-Object System.Drawing.Size 300, 20
$tabServices.Controls.Add($lblSvcCheck)

$numSvcCheck = New-Object System.Windows.Forms.NumericUpDown
$numSvcCheck.Location = New-Object System.Drawing.Point 640, 408
$numSvcCheck.Size = New-Object System.Drawing.Size 70, 24
$numSvcCheck.Minimum = 0; $numSvcCheck.Maximum = 600
$tabServices.Controls.Add($numSvcCheck)

# --- нижняя панель ---
$btnCheck = New-Object System.Windows.Forms.Button
$btnCheck.Text = 'Проверить'
$btnCheck.Location = New-Object System.Drawing.Point 10, 545
$btnCheck.Size = New-Object System.Drawing.Size 120, 30
$form.Controls.Add($btnCheck)

$lblStatus = New-Object System.Windows.Forms.Label
$lblStatus.Location = New-Object System.Drawing.Point 140, 552
$lblStatus.Size = New-Object System.Drawing.Size 380, 20
$form.Controls.Add($lblStatus)

$btnSave = New-Object System.Windows.Forms.Button
$btnSave.Text = 'Сохранить и применить'
$btnSave.Location = New-Object System.Drawing.Point 560, 545
$btnSave.Size = New-Object System.Drawing.Size 180, 30
$form.Controls.Add($btnSave)

$btnClose = New-Object System.Windows.Forms.Button
$btnClose.Text = 'Закрыть'
$btnClose.Location = New-Object System.Drawing.Point 750, 545
$btnClose.Size = New-Object System.Drawing.Size 120, 30
$form.Controls.Add($btnClose)

# нижняя панель держится за низ окна: при уменьшении её не срезает
$btnCheck.Anchor = 'Bottom,Left'
$lblStatus.Anchor = 'Bottom,Left,Right'
$btnSave.Anchor = 'Bottom,Right'
$btnClose.Anchor = 'Bottom,Right'

# ---------- диалоги и обработчики ----------

# Поиск служб по пути исполняемого файла (Win32_Service.PathName).
# Ищет службы, чей исполняемый файл совпадает по имени с одним из процессов.
# Сравниваем имя файла (svchost.exe), а не подстроку пути: иначе «happ» находился
# в чужих службах вроде BluetoothUserService.
function Find-ServicesForProcesses([string[]]$Processes) {
    $exeNames = @()
    foreach ($pr in @($Processes)) {
        $q = ([string]$pr).Trim().ToLowerInvariant()
        if (-not $q) { continue }
        if ($q.EndsWith('.exe')) { $q = $q.Substring(0, $q.Length - 4) }
        $exeNames += $q
    }
    if (@($exeNames).Count -eq 0) { return @() }
    $found = @()
    try {
        foreach ($s in @(Get-CimInstance -ClassName Win32_Service -ErrorAction Stop)) {
            $path = [string]$s.PathName
            if (-not $path) { continue }
            $m = [regex]::Match($path, '"([^"]+)"|(\S+\.exe)')
            if (-not $m.Success) { continue }
            $exe = $m.Groups[1].Value
            if (-not $exe) { $exe = $m.Groups[2].Value }
            if (-not $exe) { continue }
            $base = [System.IO.Path]::GetFileNameWithoutExtension($exe).ToLowerInvariant()
            if ($exeNames -contains $base) { $found += [string]$s.Name }
        }
    } catch { Write-EditorLog ("поиск служб не удался: {0}" -f $_.Exception.Message) }
    return @($found | Where-Object { $_ } | Select-Object -Unique)
}

function Show-ProgramCard($Client, [bool]$IsNew, [string]$Group) {
    $script:CardResult = $null
    $script:CardWarned = $false
    $dlg = New-Object System.Windows.Forms.Form
    $dlg.Text = 'Новая программа'
    if (-not $IsNew -and $Client) { $dlg.Text = 'Программа — ' + $Client.Label }
    $dlg.StartPosition = 'CenterParent'
    $dlg.FormBorderStyle = 'FixedDialog'
    $dlg.MaximizeBox = $false
    $dlg.MinimizeBox = $false
    $dlg.ClientSize = New-Object System.Drawing.Size 640, 500

    $l1 = New-Object System.Windows.Forms.Label
    $l1.Text = 'Название'
    $l1.Location = New-Object System.Drawing.Point 12, 10
    $l1.Size = New-Object System.Drawing.Size 600, 18
    $dlg.Controls.Add($l1)

    $tName = New-Object System.Windows.Forms.TextBox
    $tName.Location = New-Object System.Drawing.Point 12, 30
    $tName.Size = New-Object System.Drawing.Size 600, 24
    $dlg.Controls.Add($tName)

    $l2 = New-Object System.Windows.Forms.Label
    $l2.Text = 'Процессы — по одному в строке, без .exe (уточнения прежних правил сохраняются)'
    $l2.Location = New-Object System.Drawing.Point 12, 62
    $l2.Size = New-Object System.Drawing.Size 600, 18
    $dlg.Controls.Add($l2)

    $tProc = New-Object System.Windows.Forms.TextBox
    $tProc.Multiline = $true
    $tProc.ScrollBars = 'Vertical'
    $tProc.Location = New-Object System.Drawing.Point 12, 82
    $tProc.Size = New-Object System.Drawing.Size 600, 120
    # Находка 46: при уходе фокуса убираем .exe и пробелы, чтобы «happ.exe» из диспетчера
    # задач превращался в «happ» (иначе правило не совпадёт с именем процесса).
    $tProc.add_Leave({
        $norm = @(Get-NormalizedProcesses ($tProc.Text -split "\r?\n"))
        $txt = ($norm -join "`r`n")
        if ($txt -ne $tProc.Text) { $tProc.Text = $txt }
    })
    $dlg.Controls.Add($tProc)

    $l3 = New-Object System.Windows.Forms.Label
    $l3.Text = 'Службы — по одной в строке, можно оставить пустым'
    $l3.Location = New-Object System.Drawing.Point 12, 210
    $l3.Size = New-Object System.Drawing.Size 440, 18
    $dlg.Controls.Add($l3)

    $tSvc = New-Object System.Windows.Forms.TextBox
    $tSvc.Multiline = $true
    $tSvc.ScrollBars = 'Vertical'
    $tSvc.Location = New-Object System.Drawing.Point 12, 230
    $tSvc.Size = New-Object System.Drawing.Size 440, 120
    $dlg.Controls.Add($tSvc)

    $btnFind = New-Object System.Windows.Forms.Button
    $btnFind.Text = 'Найти службы'
    $btnFind.Location = New-Object System.Drawing.Point 462, 230
    $btnFind.Size = New-Object System.Drawing.Size 150, 30
    $dlg.Controls.Add($btnFind)

    $lblFind = New-Object System.Windows.Forms.Label
    $lblFind.Text = '«Найти службы» ищет службы Windows, чей exe совпадает с указанными процессами,' + "`r`n" +
                    'и дописывает их имена в поле служб. Это подсказка: проверьте список и уберите лишнее.'
    $lblFind.ForeColor = [System.Drawing.Color]::DimGray
    $lblFind.Location = New-Object System.Drawing.Point 462, 266
    $lblFind.Size = New-Object System.Drawing.Size 164, 84
    $dlg.Controls.Add($lblFind)

    $lblMsg = New-Object System.Windows.Forms.Label
    $lblMsg.Location = New-Object System.Drawing.Point 12, 356
    $lblMsg.Size = New-Object System.Drawing.Size 600, 90
    $dlg.Controls.Add($lblMsg)

    $ok = New-Object System.Windows.Forms.Button
    $ok.Text = 'OK'
    $ok.Location = New-Object System.Drawing.Point 420, 456
    $ok.Size = New-Object System.Drawing.Size 90, 30
    $dlg.Controls.Add($ok)

    $cancel = New-Object System.Windows.Forms.Button
    $cancel.Text = 'Отмена'
    $cancel.Location = New-Object System.Drawing.Point 520, 456
    $cancel.Size = New-Object System.Drawing.Size 90, 30
    $cancel.DialogResult = [System.Windows.Forms.DialogResult]::Cancel
    $dlg.Controls.Add($cancel)
    $dlg.CancelButton = $cancel
    $dlg.AcceptButton = $ok

    if ($Client) {
        $tName.Text = [string]$Client.Label
        $tProc.Text = (@($Client.Names) -join "`r`n")
        $tSvc.Text = (@($Client.Services) -join "`r`n")
    }

    $btnFind.add_Click({
        $procs = @(Get-NormalizedProcesses ($tProc.Text -split "\r?\n"))
        if (@($procs).Count -eq 0) { $lblMsg.ForeColor = [System.Drawing.Color]::Firebrick; $lblMsg.Text = 'Сначала укажите процессы.'; return }
        $found = @(Find-ServicesForProcesses $procs)
        if (@($found).Count -eq 0) {
            $lblMsg.ForeColor = [System.Drawing.Color]::DimGray
            $lblMsg.Text = 'Службы по этим процессам не найдены — впишите вручную.'
            return
        }
        $have = @($tSvc.Text -split "\r?\n" | ForEach-Object { $_.Trim() } | Where-Object { $_ })
        $tSvc.Text = (@(@($have) + @($found) | Select-Object -Unique) -join "`r`n")
        $lblMsg.ForeColor = [System.Drawing.Color]::DarkGreen
        $lblMsg.Text = 'Добавлено служб: ' + (@($found).Count)
    })

    $ok.add_Click({
        $procs = @(Get-NormalizedProcesses ($tProc.Text -split "\r?\n"))
        $svcs = @($tSvc.Text -split "\r?\n" | ForEach-Object { $_.Trim() } | Where-Object { $_ } | Select-Object -Unique)
        $exId = ''
        if ($Client) { $exId = [string]$Client.Id }
        $chk = Test-ProgramConflict ([string]$tName.Text) $procs $Group $exId (Get-Effective)
        $errs = @($chk.Errors); $warns = @($chk.Warnings)
        if ($errs.Count -gt 0) {
            $lblMsg.ForeColor = [System.Drawing.Color]::Firebrick
            $lblMsg.Text = ($errs -join "`r`n")
            $script:CardWarned = $false
            return
        }
        if ($Client) {
            # Удаление уточнённого правила (parentName/pathContains) — предупреждаем: без
            # уточнений правило по имени может задеть чужие процессы (находка 05).
            $dropped = @(Get-DroppedRefinedMatchers @($Client.Matchers) $procs)
            if ($dropped.Count -gt 0) {
                $warns = @($warns) + ('Удаляются уточнённые правила: ' + (@($dropped) -join ', ') + ' — без уточнений правило по имени может задеть чужие процессы.')
            }
        }
        if ($warns.Count -gt 0 -and -not $script:CardWarned) {
            $lblMsg.ForeColor = [System.Drawing.Color]::DarkOrange
            $lblMsg.Text = (($warns -join "`r`n") + "`r`nНажмите «OK» ещё раз, чтобы сохранить.")
            $script:CardWarned = $true
            return
        }
        $script:CardResult = @{ Label = ([string]$tName.Text).Trim(); Processes = $procs; Services = $svcs }
        $dlg.DialogResult = [System.Windows.Forms.DialogResult]::OK
        $dlg.Close()
    })

    [void]$dlg.ShowDialog()
    $dlg.Dispose()
    return $script:CardResult
}

function Show-CatalogPicker([string]$Group) {
    $script:PickerResult = $null
    $activeIds = @{}
    foreach ($c in (Get-Effective)) { if ($c.Active) { $activeIds[$c.Id] = $true } }
    $all = @()
    foreach ($id in ($script:Catalog.Keys | Sort-Object)) {
        if ($activeIds.ContainsKey($id)) { continue }
        $c = $script:Catalog[$id]
        $g = 'personal'
        if ((Get-Prop $c 'defaultGroup') -eq 'work') { $g = 'work' }
        $lb = [string](Get-Prop $c 'label')
        if (-not $lb) { $lb = $id }
        $all += [pscustomobject]@{ Id = $id; Label = $lb; Group = $g }
    }
    $dlg = New-Object System.Windows.Forms.Form
    $dlg.Text = 'Добавить из каталога'
    $dlg.StartPosition = 'CenterParent'
    $dlg.FormBorderStyle = 'FixedDialog'
    $dlg.MaximizeBox = $false
    $dlg.MinimizeBox = $false
    $dlg.ClientSize = New-Object System.Drawing.Size 520, 430

    $tFind = New-Object System.Windows.Forms.TextBox
    $tFind.Location = New-Object System.Drawing.Point 12, 12
    $tFind.Size = New-Object System.Drawing.Size 496, 24
    $dlg.Controls.Add($tFind)

    $chkAll = New-Object System.Windows.Forms.CheckBox
    $chkAll.Text = 'Показать все (не только эту группу)'
    $chkAll.Location = New-Object System.Drawing.Point 12, 42
    $chkAll.Size = New-Object System.Drawing.Size 320, 24
    $dlg.Controls.Add($chkAll)

    $lb = New-Object System.Windows.Forms.ListBox
    $lb.DisplayMember = 'Text'

    $lb.Location = New-Object System.Drawing.Point 12, 70
    $lb.Size = New-Object System.Drawing.Size 496, 300
    $dlg.Controls.Add($lb)

    $ok = New-Object System.Windows.Forms.Button
    $ok.Text = 'OK'
    $ok.Location = New-Object System.Drawing.Point 330, 386
    $ok.Size = New-Object System.Drawing.Size 84, 30
    $dlg.Controls.Add($ok)

    $cancel = New-Object System.Windows.Forms.Button
    $cancel.Text = 'Отмена'
    $cancel.Location = New-Object System.Drawing.Point 424, 386
    $cancel.Size = New-Object System.Drawing.Size 84, 30
    $cancel.DialogResult = [System.Windows.Forms.DialogResult]::Cancel
    $dlg.Controls.Add($cancel)
    $dlg.CancelButton = $cancel
    $dlg.AcceptButton = $ok

    $fill = {
        $q = ([string]$tFind.Text).Trim().ToLowerInvariant()
        $lb.Items.Clear()
        foreach ($a in $all) {
            if (-not $chkAll.Checked -and $a.Group -ne $Group) { continue }
            $txt = '{0}  ({1})' -f $a.Label, $a.Id
            if ($q -and -not $txt.ToLowerInvariant().Contains($q)) { continue }
            [void]$lb.Items.Add([pscustomobject]@{ Text = $txt; Id = $a.Id })
        }
        if ($lb.Items.Count -gt 0) { $lb.SelectedIndex = 0 }
    }
    & $fill
    $tFind.add_TextChanged({ & $fill })
    $chkAll.add_CheckedChanged({ & $fill })

    $ok.add_Click({
        if ($null -eq $lb.SelectedItem) { return }
        $script:PickerResult = [string]$lb.SelectedItem.Id
        $dlg.DialogResult = [System.Windows.Forms.DialogResult]::OK
        $dlg.Close()
    })

    [void]$dlg.ShowDialog()
    $dlg.Dispose()
    return $script:PickerResult
}

function Get-SelectedId($lv) {
    if ($lv.SelectedItems.Count -gt 0) { return [string]$lv.SelectedItems[0].Tag }
    return $null
}

function Get-ClientById([string]$Id) {
    foreach ($c in (Get-Effective)) { if ($c.Id -eq $Id) { return $c } }
    return $null
}

function Add-ProgramInteractive([string]$Group) {
    $res = Show-ProgramCard $null $true $Group
    if (-not $res) { return }
    $id = Set-Program '' $res.Label $res.Processes $res.Services $Group
    Write-EditorLog ("добавлена программа {0} ({1}, {2})" -f $res.Label, $id, $Group)
    Queue-Refresh
}

function Edit-ProgramInteractive($lv, [string]$Group) {
    $id = Get-SelectedId $lv
    if (-not $id) { [System.Windows.Forms.MessageBox]::Show('Выберите программу в списке.', $AppTitle) | Out-Null; return }
    $c = Get-ClientById $id
    $res = Show-ProgramCard $c $false $Group
    if (-not $res) { return }
    [void](Set-Program $id $res.Label $res.Processes $res.Services $Group)
    Write-EditorLog ("изменена программа {0} ({1})" -f $res.Label, $id)
    Queue-Refresh
}

function Remove-ProgramInteractive($lv) {
    $id = Get-SelectedId $lv
    if (-not $id) { return }
    $c = Get-ClientById $id
    $extra = ''
    if ($c.Source -ne 'catalog') { $extra = "`r`nЗапись своей программы будет удалена из конфигурации." }
    $q = "Убрать «$($c.Label)» из списка?$extra"
    if ([System.Windows.Forms.MessageBox]::Show($q, $AppTitle, 'YesNo', 'Question') -ne 'Yes') { return }
    Remove-Program $id
    Write-EditorLog ("убрана программа {0} ({1})" -f $c.Label, $id)
    Queue-Refresh
}

function Move-ProgramInteractive($lv, [string]$To) {
    $id = Get-SelectedId $lv
    if (-not $id) { return }
    $c = Get-ClientById $id
    Set-ClientGroup $id $To
    Sync-ActiveClients
    Write-EditorLog ("перенесена программа {0} -> {1}" -f $c.Label, $To)
    Queue-Refresh
}

function Apply-ServicePolicyInteractive($lv, [string]$Policy) {
    $id = Get-SelectedId $lv
    if (-not $id) { [System.Windows.Forms.MessageBox]::Show('Выберите программу в списке.', $AppTitle) | Out-Null; return }
    Set-ClientServicePolicy $id $Policy
    Queue-Refresh
}

function Refresh-Ui {
    $script:Refreshing = $true
    try {
        Sync-ActiveClients
        $eff = Get-Effective
        foreach ($pair in @(@{ lv = $lvPersonal; grp = 'personal' }, @{ lv = $lvWork; grp = 'work' })) {
            $lv = $pair.lv
            $lv.BeginUpdate()
            $lv.Items.Clear()
            foreach ($c in $eff) {
                if (-not $c.Active) { continue }
                if ($c.Group -ne $pair.grp) { continue }
                $it = New-Object System.Windows.Forms.ListViewItem $c.Label
                [void]$it.SubItems.Add((@($c.Names) -join ', '))
                $sv = '—'
                if (@($c.Services).Count -gt 0) { $sv = (@($c.Services) -join ', ') }
                [void]$it.SubItems.Add($sv)
                $it.Tag = $c.Id
                if ($c.Source -ne 'catalog') { $it.ForeColor = [System.Drawing.Color]::FromArgb(0, 90, 160) }
                [void]$lv.Items.Add($it)
            }
            $lv.EndUpdate()
        }

        $lvServices.BeginUpdate()
        $lvServices.Items.Clear()
        foreach ($c in $eff) {
            if (-not $c.Active) { continue }
            foreach ($s in @($c.Services)) {
                if (-not $s) { continue }
                $it = New-Object System.Windows.Forms.ListViewItem $c.Label
                [void]$it.SubItems.Add([string]$s)
                [void]$it.SubItems.Add((Get-ServicePolicyRu (Get-ClientPolicy $c.Id)))
                [void]$it.SubItems.Add('да')
                $it.Tag = $c.Id
                [void]$lvServices.Items.Add($it)
            }
        }
        $lvServices.EndUpdate()

        $g = Get-Prop $script:Raw 'startupGraceSec'
        if ($null -eq $g) { $g = 10 }
        $gi = 10
        if ([int]::TryParse([string]$g, [ref]$gi)) { if ($gi -ge 0 -and $gi -le 600) { $numGrace.Value = $gi } }
        $sc = Get-Prop $script:Raw 'serviceCheckSec'
        if ($null -eq $sc) { $sc = 60 }
        $sci = 60
        if ([int]::TryParse([string]$sc, [ref]$sci)) { if ($sci -eq 0 -or ($sci -ge 10 -and $sci -le 600)) { $numSvcCheck.Value = $sci } }

        $issues = Test-ConfigIssues $script:Raw $script:Catalog $null
        $err = 0; $warn = 0
        foreach ($i in $issues) { if ($i.Level -eq 'error') { $err++ } else { $warn++ } }
        $lblStatus.Text = "Ошибок: $err, предупреждений: $warn"
    } finally {
        $script:Refreshing = $false
    }
}

$script:RefreshQueued = $false
function Queue-Refresh {
    if ($script:RefreshQueued) { return }
    $script:RefreshQueued = $true
    $cb = [Action]{
        $script:RefreshQueued = $false
        try { Refresh-Ui } catch { Write-EditorLog ("ОШИБКА Refresh-Ui: {0}" -f $_.Exception.Message) }
    }
    try { [void]$form.BeginInvoke($cb) }
    catch {
        $script:RefreshQueued = $false
        Refresh-Ui
    }
}

# ---------- привязка обработчиков ----------
$btnAddPersonal.add_Click({ Add-ProgramInteractive 'personal' })
$btnAddWork.add_Click({ Add-ProgramInteractive 'work' })
$btnCatPersonal.add_Click({
    $id = Show-CatalogPicker 'personal'
    if (-not $id) { return }
    Set-ClientGroup $id 'personal'
    Sync-ActiveClients
    Queue-Refresh
})
$btnCatWork.add_Click({
    $id = Show-CatalogPicker 'work'
    if (-not $id) { return }
    Set-ClientGroup $id 'work'
    Sync-ActiveClients
    Queue-Refresh
})
$btnEditPersonal.add_Click({ Edit-ProgramInteractive $lvPersonal 'personal' })
$btnEditWork.add_Click({ Edit-ProgramInteractive $lvWork 'work' })
$btnDelPersonal.add_Click({ Remove-ProgramInteractive $lvPersonal })
$btnDelWork.add_Click({ Remove-ProgramInteractive $lvWork })
$btnMovePersonal.add_Click({ Move-ProgramInteractive $lvPersonal 'work' })
$btnMoveWork.add_Click({ Move-ProgramInteractive $lvWork 'personal' })
$lvPersonal.add_DoubleClick({ Edit-ProgramInteractive $lvPersonal 'personal' })
$lvWork.add_DoubleClick({ Edit-ProgramInteractive $lvWork 'work' })
$btnSvcManual.add_Click({ Apply-ServicePolicyInteractive $lvServices 'manual' })
$btnSvcNone.add_Click({ Apply-ServicePolicyInteractive $lvServices 'none' })

$numGrace.add_ValueChanged({
    if ($script:Refreshing) { return }
    Set-RawProp 'startupGraceSec' ([int]$numGrace.Value)
})
$numSvcCheck.add_ValueChanged({
    if ($script:Refreshing) { return }
    Set-RawProp 'serviceCheckSec' ([int]$numSvcCheck.Value)
})

$btnCheck.add_Click({
    $issues = Test-ConfigIssues $script:Raw $script:Catalog $null
    [System.Windows.Forms.MessageBox]::Show((Format-IssueReport $issues), "$AppTitle — проверка", 'OK', 'Information') | Out-Null
})

$btnSave.add_Click({
    Sync-ActiveClients
    Set-RawProp 'schemaVersion' 2
    $issues = Test-ConfigIssues $script:Raw $script:Catalog $null
    if (Test-HasErrors $issues) {
        [System.Windows.Forms.MessageBox]::Show(
            "Конфигурация не сохранена:`r`n`r`n" + (Format-IssueReport $issues),
            $AppTitle, 'OK', 'Warning') | Out-Null
        return
    }
    $newJson = ($script:Raw | ConvertTo-Json -Depth 12)
    if ($newJson -eq $script:OriginalJson) {
        [System.Windows.Forms.MessageBox]::Show('Изменений нет.', $AppTitle) | Out-Null
        return
    }
    $warnText = ''
    foreach ($i in $issues) { if ($i.Level -ne 'error') { $warnText += "`r`n" + $i.Text } }
    $msg = "Сохранить изменения в config.json?`r`nПредыдущая версия останется в config.json.bak."
    if ($warnText) { $msg += "`r`n`r`nПредупреждения:$warnText" }
    if ([System.Windows.Forms.MessageBox]::Show($msg, $AppTitle, 'YesNo', 'Question') -ne 'Yes') { return }

    $res = Save-ConfigAtomic $script:Raw $ConfigPath
    if (-not $res.Ok) {
        [System.Windows.Forms.MessageBox]::Show("Не удалось сохранить: $($res.Error)", $AppTitle, 'OK', 'Error') | Out-Null
        return
    }
    $script:OriginalJson = $newJson
    $r = [System.Windows.Forms.MessageBox]::Show(
        "Сохранено.`r`n`r`nПерезапустить монитор, чтобы он подхватил изменения? Потребуется подтверждение администратора.",
        $AppTitle, 'YesNo', 'Question')
    if ($r -eq 'Yes') {
        try {
            $cmd = "Stop-ScheduledTask -TaskName '$MonitorTaskName' -ErrorAction SilentlyContinue; Start-Sleep 2; Start-ScheduledTask -TaskName '$MonitorTaskName'"
            Start-Process powershell -Verb RunAs -WindowStyle Hidden `
                -ArgumentList "-NoProfile -ExecutionPolicy Bypass -Command `"$cmd`""
        } catch {
            [System.Windows.Forms.MessageBox]::Show(
                "Монитор не перезапущен: $($_.Exception.Message)`r`nПерезапустите его из меню трея.",
                $AppTitle, 'OK', 'Warning') | Out-Null
        }
    }
    Refresh-Ui
})

$btnClose.add_Click({ $form.Close() })

Write-EditorLog 'окно построено'

$form.ShowInTaskbar = $true
$form.WindowState = 'Normal'
$form.add_Shown({ Write-EditorLog 'окно показано (видимо пользователю)' })
$form.add_FormClosing({
    Write-EditorLog ("окно закрывается (причина: {0})" -f $_.CloseReason)
    # Находка 47: крестик и «Закрыть» раньше закрывали окно без проверки — правки терялись.
    # Если конфиг отличается от снимка — спрашиваем: Да — сохранить (через кнопку
    # «Сохранить», она же спросит подтверждение и покажет предупреждения), Нет — закрыть
    # без сохранения, Отмена — остаться в окне.
    if (-not (Test-Dirty $script:Raw $script:OriginalJson)) { return }
    $ans = [System.Windows.Forms.MessageBox]::Show(
        'Есть несохранённые изменения. Сохранить их в config.json перед закрытием?',
        $AppTitle, 'YesNoCancel', 'Question')
    if ($ans -eq 'Cancel') { $_.Cancel = $true; return }
    if ($ans -eq 'Yes') {
        $btnSave.PerformClick()
        # сохранение не прошло (ошибки валидатора или отказ) — окно остаётся открытым,
        # чтобы пользователь видел сообщение и мог исправить
        if (Test-Dirty $script:Raw $script:OriginalJson) { $_.Cancel = $true }
    }
})
Refresh-Ui
Write-EditorLog 'показ окна начат'
[void]$form.ShowDialog()
$form.Dispose()
Write-EditorLog 'окно редактора закрыто'