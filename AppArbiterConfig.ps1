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
$AppVersion = '1.12.6'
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
            Matchers = @(); Source = 'catalog'
        }
        $dg = Get-Prop $c 'defaultGroup'
        if ($dg -eq 'work') { $byId[$id].Group = 'work' }
        $svc = Get-Prop $c 'service'; if ($svc) { $byId[$id].Service = [string]$svc }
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
        $byId[$cid] = @{
            Id = $cid; Label = [string]$lbl; Group = $grp; Service = [string]$svc
            Matchers = $cm; Source = 'custom'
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
                if ($o.PSObject.Properties.Match('service').Count -gt 0) {
                    $os = Get-Prop $o 'service'
                    if ($os) { $e.Service = [string]$os } else { $e.Service = '' }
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
        foreach ($m in Get-List $cc 'match') { if ($m -and (Get-Prop $m 'name')) { $names += [string](Get-Prop $m 'name') } }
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
    foreach ($id in $Catalog.Keys) { $s = Get-Prop $Catalog[$id] 'service'; if ($s) { [void]$serviceNames.Add([string]$s) } }
    foreach ($cc in Get-List $Raw 'customClients') { $s = Get-Prop $cc 'service'; if ($s) { [void]$serviceNames.Add([string]$s) } }

    # groups
    $seen = @{}
    foreach ($g in Get-List $Raw 'groups') {
        if (-not $g) { $issues += @{ Level = 'error'; Text = 'groups: пустая запись.' }; continue }
        $gid = [string](Get-Prop $g 'id')
        if (-not $gid) { $issues += @{ Level = 'error'; Text = 'groups: запись без id.' }; continue }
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
                foreach ($m in Get-List $o 'match') { if ($m -and (Get-Prop $m 'name')) { $names += 1 } }
                if (-not $names) {
                    $issues += @{ Level = 'warn'; Text = "clientOverrides '$($p.Name)': пустой match — монитор оставит имена из каталога." }
                }
            }
            if ($o.PSObject.Properties.Match('service').Count -gt 0 -and -not (Get-Prop $o 'service')) {
                $issues += @{ Level = 'warn'; Text = "clientOverrides '$($p.Name)': пустая служба — служба клиента будет снята." }
            }
        }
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

$script:Read = Read-ConfigRaw $ConfigPath
$script:CleanedIds = $false
if ($script:Read.Ok) { $script:CleanedIds = Remove-EmptyIds }
Write-EditorLog ("конфиг прочитан: Ok={0}; пустые id вычищены={1}" -f $script:Read.Ok, $script:CleanedIds)
if (-not $script:Read.Ok) {
    [System.Windows.Forms.MessageBox]::Show(
        "config.json не разбирается как JSON:`r`n$($script:Read.Error)`r`n`r`nИсправьте файл вручную или восстановите config.json.bak.",
        $AppTitle, 'OK', 'Error') | Out-Null
    exit 1
}
$script:Raw = $script:Read.Data
if ($null -eq $script:Raw) { $script:Raw = [pscustomobject]@{} }
$script:OriginalJson = ($script:Raw | ConvertTo-Json -Depth 12)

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
    $ov | Add-Member -NotePropertyName $Id -NotePropertyValue $cur -Force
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

function Reset-Override([string]$Id) {
    $ov = Get-Prop $script:Raw 'clientOverrides'
    if ($ov -and $ov.PSObject.Properties.Match($Id).Count -gt 0) {
        $ov.PSObject.Properties.Remove($Id)
        Set-RawProp 'clientOverrides' $ov
    }
}

# ---------- главное окно ----------

$form = New-Object System.Windows.Forms.Form
$form.Text = "$AppTitle $AppVersion"
$form.StartPosition = 'CenterScreen'
$form.ClientSize = New-Object System.Drawing.Size 900, 620
$form.MinimumSize = New-Object System.Drawing.Size 820, 560

$tabs = New-Object System.Windows.Forms.TabControl
$tabs.Location = New-Object System.Drawing.Point 10, 10
$tabs.Size = New-Object System.Drawing.Size 880, 520
$tabs.Anchor = 'Top,Left,Right,Bottom'
$form.Controls.Add($tabs)

$tabApps = New-Object System.Windows.Forms.TabPage 'Программы'
$tabGroups = New-Object System.Windows.Forms.TabPage 'Группы'
$tabServices = New-Object System.Windows.Forms.TabPage 'Службы'
[void]$tabs.TabPages.Add($tabApps)
[void]$tabs.TabPages.Add($tabGroups)
[void]$tabs.TabPages.Add($tabServices)

# --- вкладка «Программы» ---
$lvApps = New-Object System.Windows.Forms.ListView
$lvApps.View = 'Details'
$lvApps.CheckBoxes = $true
$lvApps.FullRowSelect = $true
$lvApps.HideSelection = $false
$lvApps.Location = New-Object System.Drawing.Point 10, 34
$lvApps.Size = New-Object System.Drawing.Size 852, 400
$lvApps.Anchor = 'Top,Left,Right,Bottom'
foreach ($h in @('Программа', 'Код', 'Группа', 'Процессы', 'Служба', 'Источник')) {
    [void]$lvApps.Columns.Add($h, 140)
}
$lvApps.Columns[0].Width = 190
$lvApps.Columns[3].Width = 220
$tabApps.Controls.Add($lvApps)

$lblApps = New-Object System.Windows.Forms.Label
$lblApps.Text = 'Галочка — наблюдать за программой. Каталог только для чтения: правки каталожных программ сохраняются отдельно.'
$lblApps.Location = New-Object System.Drawing.Point 10, 8
$lblApps.Size = New-Object System.Drawing.Size 852, 22
$tabApps.Controls.Add($lblApps)

$btnAdd = New-Object System.Windows.Forms.Button
$btnAdd.Text = 'Добавить свою…'
$btnAdd.Location = New-Object System.Drawing.Point 10, 444
$btnAdd.Size = New-Object System.Drawing.Size 130, 30
$btnAdd.Anchor = 'Left,Bottom'
$tabApps.Controls.Add($btnAdd)

$btnEdit = New-Object System.Windows.Forms.Button
$btnEdit.Text = 'Изменить…'
$btnEdit.Location = New-Object System.Drawing.Point 148, 444
$btnEdit.Size = New-Object System.Drawing.Size 110, 30
$btnEdit.Anchor = 'Left,Bottom'
$tabApps.Controls.Add($btnEdit)

$btnDelete = New-Object System.Windows.Forms.Button
$btnDelete.Text = 'Удалить свою'
$btnDelete.Location = New-Object System.Drawing.Point 266, 444
$btnDelete.Size = New-Object System.Drawing.Size 120, 30
$btnDelete.Anchor = 'Left,Bottom'
$tabApps.Controls.Add($btnDelete)

$btnReset = New-Object System.Windows.Forms.Button
$btnReset.Text = 'Вернуть каталожные'
$btnReset.Location = New-Object System.Drawing.Point 394, 444
$btnReset.Size = New-Object System.Drawing.Size 160, 30
$btnReset.Anchor = 'Left,Bottom'
$tabApps.Controls.Add($btnReset)

# --- вкладка «Группы» ---
$lblGroups = New-Object System.Windows.Forms.Label
$lblGroups.Text = 'Рабочая и личная группы конфликтуют между собой. Программа может быть только в одной группе и только среди наблюдаемых.'
$lblGroups.Location = New-Object System.Drawing.Point 10, 8
$lblGroups.Size = New-Object System.Drawing.Size 852, 34
$tabGroups.Controls.Add($lblGroups)

$lblWork = New-Object System.Windows.Forms.Label
$lblWork.Text = 'Рабочая группа'
$lblWork.Location = New-Object System.Drawing.Point 10, 46
$lblWork.AutoSize = $true
$tabGroups.Controls.Add($lblWork)

$clbWork = New-Object System.Windows.Forms.CheckedListBox
$clbWork.Location = New-Object System.Drawing.Point 10, 66
$clbWork.Size = New-Object System.Drawing.Size 410, 380
$clbWork.CheckOnClick = $true
$clbWork.Anchor = 'Top,Left,Bottom'
$tabGroups.Controls.Add($clbWork)

$lblPersonal = New-Object System.Windows.Forms.Label
$lblPersonal.Text = 'Личная группа'
$lblPersonal.Location = New-Object System.Drawing.Point 452, 46
$lblPersonal.AutoSize = $true
$tabGroups.Controls.Add($lblPersonal)

$clbPersonal = New-Object System.Windows.Forms.CheckedListBox
$clbPersonal.Location = New-Object System.Drawing.Point 452, 66
$clbPersonal.Size = New-Object System.Drawing.Size 410, 380
$clbPersonal.CheckOnClick = $true
$clbPersonal.Anchor = 'Top,Right,Bottom'
$tabGroups.Controls.Add($clbPersonal)

# --- вкладка «Службы» ---
$lblServices = New-Object System.Windows.Forms.Label
$lblServices.Text = 'Службы останавливает и запускает ServiceManager. Здесь задаётся, какая служба относится к программе. В группы службы не входят.'
$lblServices.Location = New-Object System.Drawing.Point 10, 8
$lblServices.Size = New-Object System.Drawing.Size 852, 34
$tabServices.Controls.Add($lblServices)

$lvServices = New-Object System.Windows.Forms.ListView
$lvServices.View = 'Details'
$lvServices.FullRowSelect = $true
$lvServices.HideSelection = $false
$lvServices.Location = New-Object System.Drawing.Point 10, 46
$lvServices.Size = New-Object System.Drawing.Size 852, 330
$lvServices.Anchor = 'Top,Left,Right,Bottom'
[void]$lvServices.Columns.Add('Программа', 220)
[void]$lvServices.Columns.Add('Код', 140)
[void]$lvServices.Columns.Add('Служба', 240)
[void]$lvServices.Columns.Add('Наблюдается', 120)
$tabServices.Controls.Add($lvServices)

$lblGrace = New-Object System.Windows.Forms.Label
$lblGrace.Text = 'Пауза после старта монитора, сек (0..600):'
$lblGrace.Location = New-Object System.Drawing.Point 10, 392
$lblGrace.AutoSize = $true
$lblGrace.Anchor = 'Left,Bottom'
$tabServices.Controls.Add($lblGrace)

$numGrace = New-Object System.Windows.Forms.NumericUpDown
$numGrace.Minimum = 0; $numGrace.Maximum = 600
$numGrace.Location = New-Object System.Drawing.Point 280, 389
$numGrace.Size = New-Object System.Drawing.Size 80, 24
$numGrace.Anchor = 'Left,Bottom'
$tabServices.Controls.Add($numGrace)

$lblSvcCheck = New-Object System.Windows.Forms.Label
$lblSvcCheck.Text = 'Сверка служб, сек (0 — только при старте):'
$lblSvcCheck.Location = New-Object System.Drawing.Point 400, 392
$lblSvcCheck.AutoSize = $true
$lblSvcCheck.Anchor = 'Left,Bottom'
$tabServices.Controls.Add($lblSvcCheck)

$numSvcCheck = New-Object System.Windows.Forms.NumericUpDown
$numSvcCheck.Minimum = 0; $numSvcCheck.Maximum = 600
$numSvcCheck.Location = New-Object System.Drawing.Point 680, 389
$numSvcCheck.Size = New-Object System.Drawing.Size 80, 24
$numSvcCheck.Anchor = 'Left,Bottom'
$tabServices.Controls.Add($numSvcCheck)

$btnSvcEdit = New-Object System.Windows.Forms.Button
$btnSvcEdit.Text = 'Изменить службу…'
$btnSvcEdit.Location = New-Object System.Drawing.Point 10, 430
$btnSvcEdit.Size = New-Object System.Drawing.Size 160, 30
$btnSvcEdit.Anchor = 'Left,Bottom'
$tabServices.Controls.Add($btnSvcEdit)

# --- нижняя панель ---
$btnCheck = New-Object System.Windows.Forms.Button
$btnCheck.Text = 'Проверить'
$btnCheck.Location = New-Object System.Drawing.Point 10, 545
$btnCheck.Size = New-Object System.Drawing.Size 110, 32
$btnCheck.Anchor = 'Left,Bottom'
$form.Controls.Add($btnCheck)

$btnSave = New-Object System.Windows.Forms.Button
$btnSave.Text = 'Сохранить и применить'
$btnSave.Location = New-Object System.Drawing.Point 594, 545
$btnSave.Size = New-Object System.Drawing.Size 190, 32
$btnSave.Anchor = 'Right,Bottom'
$form.Controls.Add($btnSave)

$btnClose = New-Object System.Windows.Forms.Button
$btnClose.Text = 'Закрыть'
$btnClose.Location = New-Object System.Drawing.Point 792, 545
$btnClose.Size = New-Object System.Drawing.Size 98, 32
$btnClose.Anchor = 'Right,Bottom'
$form.Controls.Add($btnClose)

$lblStatus = New-Object System.Windows.Forms.Label
$lblStatus.Location = New-Object System.Drawing.Point 130, 552
$lblStatus.Size = New-Object System.Drawing.Size 450, 22
$lblStatus.Anchor = 'Left,Right,Bottom'
$form.Controls.Add($lblStatus)

$script:Refreshing = $false

function Refresh-Ui {
    $script:Refreshing = $true
    try {
    $eff = Get-Effective
    $lvApps.BeginUpdate()
    $lvApps.Items.Clear()
    foreach ($c in $eff) {
        $src = 'каталог'
        if ($c.Source -eq 'custom') { $src = 'своя' }
        if ($c.Source -eq 'override') { $src = 'каталог + правки' }
        $grp = 'личная'
        if ($c.Group -eq 'work') { $grp = 'рабочая' }
        $item = New-Object System.Windows.Forms.ListViewItem $c.Label
        [void]$item.SubItems.Add($c.Id)
        [void]$item.SubItems.Add($grp)
        [void]$item.SubItems.Add(($c.Names -join ', '))
        [void]$item.SubItems.Add($c.Service)
        [void]$item.SubItems.Add($src)
        $item.Tag = $c.Id
        $item.Checked = $c.Active
        [void]$lvApps.Items.Add($item)
    }
    $lvApps.EndUpdate()

    $clbWork.Items.Clear(); $clbPersonal.Items.Clear()
    foreach ($c in $eff) {
        if (-not $c.Active) { continue }
        $text = "$($c.Label)  [$($c.Id)]"
        $iw = $clbWork.Items.Add($text, ($c.Group -eq 'work'))
        $ip = $clbPersonal.Items.Add($text, ($c.Group -ne 'work'))
        $clbWork.Tag = $null
    }
    # соответствие индексов и id хранится отдельно
    $script:GroupIds = @()
    foreach ($c in $eff) { if ($c.Active) { $script:GroupIds += $c.Id } }

    $lvServices.BeginUpdate()
    $lvServices.Items.Clear()
    foreach ($c in $eff) {
        $item = New-Object System.Windows.Forms.ListViewItem $c.Label
        [void]$item.SubItems.Add($c.Id)
        [void]$item.SubItems.Add($c.Service)
        $obs = 'нет'; if ($c.Active) { $obs = 'да' }
        [void]$item.SubItems.Add($obs)
        $item.Tag = $c.Id
        [void]$lvServices.Items.Add($item)
    }
    $lvServices.EndUpdate()

    $g = Get-Prop $script:Raw 'startupGraceSec'
    if ($null -eq $g) { $g = Get-Prop $script:Raw 'StartupGraceSec' }
    if ($null -eq $g) { $g = 10 }
    $gi = 10
    if ([int]::TryParse([string]$g, [ref]$gi)) {
        if ($gi -ge 0 -and $gi -le 600) { $numGrace.Value = $gi }
    }

    $sc = Get-Prop $script:Raw 'serviceCheckSec'
    if ($null -eq $sc) { $sc = 60 }
    $sci = 60
    if ([int]::TryParse([string]$sc, [ref]$sci)) {
        if ($sci -eq 0 -or ($sci -ge 10 -and $sci -le 600)) { $numSvcCheck.Value = $sci }
    }

    $issues = Test-ConfigIssues $script:Raw $script:Catalog $null
    $err = 0; $warn = 0
    foreach ($i in $issues) { if ($i.Level -eq 'error') { $err++ } else { $warn++ } }
    $lblStatus.Text = "Ошибок: $err, предупреждений: $warn"
    } finally {
        # сброс в finally: исключение не должно оставить флаг поднятым навсегда
        $script:Refreshing = $false
    }
}

# Отложенная перерисовка. Перестраивать списки внутри ItemCheck нельзя: Clear()
# пересоздаёт элементы и повторно поднимает событие — редактор падал (WER).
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
        # форма ещё не создана — обновляем сразу
        $script:RefreshQueued = $false
        Refresh-Ui
    }
}

function Get-SelectedId {
    if ($lvApps.SelectedItems.Count -gt 0) { return [string]$lvApps.SelectedItems[0].Tag }
    return $null
}

function Get-ClientById([string]$Id) {
    foreach ($c in (Get-Effective)) { if ($c.Id -eq $Id) { return $c } }
    return $null
}

$lvApps.add_ItemCheck({
    if ($script:Refreshing) { return }
    try {
        $id = [string]$_.Item.Tag
        # событие приходит до смены состояния: NewValue — то, что будет
        Set-ClientActive $id ($_.NewValue -eq [System.Windows.Forms.CheckState]::Checked)
        Queue-Refresh
    } catch { Write-EditorLog ("ОШИБКА ItemCheck: {0}" -f $_.Exception.Message) }
})

$btnAdd.add_Click({
    $edit = Show-ClientDialog $null $true
    if ($edit -and (Set-ClientEdit $edit $true)) { Refresh-Ui }
})

$btnEdit.add_Click({
    $id = Get-SelectedId
    if (-not $id) { [System.Windows.Forms.MessageBox]::Show('Выберите программу в списке.', $AppTitle) | Out-Null; return }
    $c = Get-ClientById $id
    $edit = Show-ClientDialog $c $false
    if ($edit -and (Set-ClientEdit $edit $false)) { Refresh-Ui }
})

$btnDelete.add_Click({
    $id = Get-SelectedId
    if (-not $id) { return }
    $c = Get-ClientById $id
    if ($c.Source -ne 'custom') {
        [System.Windows.Forms.MessageBox]::Show('Удалить можно только свою программу. Каталожную можно снять с наблюдения галочкой.', $AppTitle) | Out-Null
        return
    }
    $r = [System.Windows.Forms.MessageBox]::Show("Удалить свою программу '$($c.Label)'?", $AppTitle, 'YesNo', 'Question')
    if ($r -eq 'Yes') { Remove-CustomClient $id; Refresh-Ui }
})

$btnReset.add_Click({
    $id = Get-SelectedId
    if (-not $id) { return }
    Reset-Override $id
    Refresh-Ui
})

$clbWork.add_ItemCheck({
    if ($script:Refreshing) { return }
    try {
        $id = $script:GroupIds[$_.Index]
        if ($_.NewValue -eq [System.Windows.Forms.CheckState]::Checked) { Set-ClientGroup $id 'work' }
        else { Set-ClientGroup $id 'personal' }
        Queue-Refresh
    } catch { Write-EditorLog ("ОШИБКА ItemCheck work: {0}" -f $_.Exception.Message) }
})

$clbPersonal.add_ItemCheck({
    if ($script:Refreshing) { return }
    try {
        $id = $script:GroupIds[$_.Index]
        if ($_.NewValue -eq [System.Windows.Forms.CheckState]::Checked) { Set-ClientGroup $id 'personal' }
        else { Set-ClientGroup $id 'work' }
        Queue-Refresh
    } catch { Write-EditorLog ("ОШИБКА ItemCheck personal: {0}" -f $_.Exception.Message) }
})

$btnSvcEdit.add_Click({
    if ($lvServices.SelectedItems.Count -eq 0) {
        [System.Windows.Forms.MessageBox]::Show('Выберите программу в списке.', $AppTitle) | Out-Null
        return
    }
    $id = [string]$lvServices.SelectedItems[0].Tag
    $c = Get-ClientById $id
    $edit = Show-ClientDialog $c $false
    if ($edit -and (Set-ClientEdit $edit $false)) { Refresh-Ui }
})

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
            $cmd = "Stop-ScheduledTask -TaskName '$MonitorTaskName' -ErrorAction SilentlyContinue; " +
                   "Start-Sleep 2; Start-ScheduledTask -TaskName '$MonitorTaskName'"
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
$form.add_FormClosing({ Write-EditorLog ("окно закрывается (причина: {0})" -f $_.CloseReason) })
Refresh-Ui
Write-EditorLog 'показ окна начат'
[void]$form.ShowDialog()
$form.Dispose()
Write-EditorLog 'окно редактора закрыто'