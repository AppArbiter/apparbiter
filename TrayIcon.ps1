#Requires -Version 5.0
$ErrorActionPreference = 'SilentlyContinue'

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
# Находка 11: визуальные стили и обработчик необработанных исключений UI в tray.log —
# до создания любых контролов/форм (иначе исключения в обработчиках меню невидимы).
[System.Windows.Forms.Application]::EnableVisualStyles()
[System.Windows.Forms.Application]::SetCompatibleTextRenderingDefault($false)
[System.Windows.Forms.Application]::add_ThreadException({
    param($s, $e)
    Write-TrayLog ("исключение UI: {0}" -f $e.Exception.Message)
})

$AppVersion      = '1.20.94'
$AppName         = 'AppArbiter'
$AppTitle        = "$AppName $AppVersion"
# Контакты и ссылки: показываются в «О программе» и совпадают с документацией.
$AppRepoUrl      = 'https://github.com/AppArbiter/apparbiter'
$AppLatestUrl    = 'https://github.com/AppArbiter/apparbiter/releases/latest'
$AppEmail        = 'apparbiterwg@gmail.com'
$MonitorTaskName = 'AppArbiterMonitor'
$LogFile         = Join-Path $env:ProgramData 'AppArbiter\monitor.log'
$StatsFile       = Join-Path $env:ProgramData 'AppArbiter\stats.log'
$LogDir          = Split-Path $LogFile -Parent
$ConfigPath      = Join-Path $LogDir 'config.json'
$LearnedPath     = Join-Path $LogDir 'learned-rules.txt'
$PendingPath     = Join-Path $LogDir 'pending-decision.json'
$TrayLogFile     = Join-Path $LogDir 'tray.log'
$CheckIntervalMs = 2000
# Каталог скрипта фиксируем сразу: в обработчиках событий $PSScriptRoot
# может оказаться пустым, и Join-Path молча прервёт обработчик.
$ScriptDir       = $PSScriptRoot
$MonitorMutex    = 'Global\AppArbiterMonitor_v1'

$mutex = New-Object System.Threading.Mutex($false, 'Local\AppArbiterTray_v1')
if (-not $mutex.WaitOne(0)) { exit }

function New-CircleIcon([System.Drawing.Color]$color) {
    $bmp = New-Object System.Drawing.Bitmap 16,16
    $g   = [System.Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $g.Clear([System.Drawing.Color]::Transparent)
    $brush = New-Object System.Drawing.SolidBrush $color
    $g.FillEllipse($brush, 1, 1, 14, 14)
    $g.Dispose(); $brush.Dispose()
    return [System.Drawing.Icon]::FromHandle($bmp.GetHicon())
}

$iconRunning = New-CircleIcon ([System.Drawing.Color]::FromArgb(60, 180, 75))
$iconStopped = New-CircleIcon ([System.Drawing.Color]::FromArgb(200, 60, 60))
$iconMissing = New-CircleIcon ([System.Drawing.Color]::FromArgb(210, 160, 40))

# ---------- config ----------
function Write-TrayLog([string]$Message) {
    $line = (Get-Date).ToString('yyyy-MM-dd HH:mm:ss.fff') + '  [tray]  ' + $Message
    Add-Content -Path $TrayLogFile -Value $line -Encoding UTF8 -ErrorAction SilentlyContinue
}

# Полный пользовательский конфиг (чтобы не затирать activeClients/groups/learnedRules).
# Находка 20: «файла нет» (пустой объект — можно создавать) и «файл не разобран» ($null)
# различаются. Раньше битый JSON давал ту же заглушку, и следующее сохранение затирало
# config.json (customClients, groups, clientOverrides, serviceStartupOriginal) — молча.
function Get-RawConfig {
    if (Test-Path $ConfigPath) {
        try { return (Get-Content $ConfigPath -Raw -Encoding UTF8 | ConvertFrom-Json) }
        catch {
            Write-TrayLog "config: не удалось прочитать $ConfigPath ($($_.Exception.Message))"
            return $null
        }
    }
    return [pscustomobject]@{ StartupGraceSec = 10 }
}

# Находка 20: атомарная запись config.json — .tmp, затем File.Replace с .bak (если файл
# уже есть) или Move-Item. При $null (конфиг не прочитан) ничего не пишем: возвращаем $false.
function Save-RawConfig($Raw) {
    if ($null -eq $Raw) {
        Write-TrayLog 'config: правка не сохранена (config.json не прочитан)'
        return $false
    }
    $tmp = "$ConfigPath.tmp"
    try {
        $Raw | ConvertTo-Json -Depth 12 | Set-Content -Path $tmp -Encoding UTF8
        if (Test-Path $ConfigPath) {
            # атомарная замена на Windows; предыдущая версия остаётся в config.json.bak
            [System.IO.File]::Replace($tmp, $ConfigPath, "$ConfigPath.bak")
        } else {
            Move-Item -Path $tmp -Destination $ConfigPath -Force
        }
        return $true
    } catch {
        Write-TrayLog "config: не удалось записать $ConfigPath ($($_.Exception.Message))"
        Remove-Item $tmp -Force -ErrorAction SilentlyContinue
        return $false
    }
}

function Get-Config {
    $raw = Get-RawConfig
    $g = 10
    if ($null -ne $raw) {
        if ($raw.PSObject.Properties.Match('startupGraceSec').Count -gt 0) { $g = [int]$raw.startupGraceSec }
        elseif ($raw.PSObject.Properties.Match('StartupGraceSec').Count -gt 0) { $g = [int]$raw.StartupGraceSec }
        if ($g -lt 0 -or $g -gt 600) { $g = 10 }
    }
    return [pscustomobject]@{ StartupGraceSec = $g }
}

function Set-ConfigGrace([int]$sec) {
    try {
        if (-not (Test-Path $LogDir)) { New-Item -Path $LogDir -ItemType Directory -Force | Out-Null }
        $raw = Get-RawConfig
        # Находка 20: битый config.json не перезаписываем заглушкой
        if ($null -eq $raw) {
            [System.Windows.Forms.MessageBox]::Show(
                "config.json не разобран (ошибка в JSON). Настройка не сохранена — исправьте файл вручную.`r`n`r`nПодробности в tray.log.",
                $AppTitle, 'OK', 'Error') | Out-Null
            return
        }
        $raw | Add-Member -NotePropertyName startupGraceSec -NotePropertyValue $sec -Force
        if (-not (Save-RawConfig $raw)) { throw 'config.json не записан' }
    } catch {
        [System.Windows.Forms.MessageBox]::Show(
            "Не удалось сохранить настройку: $($_.Exception.Message)",
            $AppTitle, 'OK', 'Error') | Out-Null
        return
    }

    $r = [System.Windows.Forms.MessageBox]::Show(
        "Настройка сохранена (grace period = $sec сек).`r`n`r`n" +
        "Изменение применится после перезапуска монитора. Перезапустить сейчас?",
        $AppTitle, 'YesNo', 'Question')

    if ($r -eq [System.Windows.Forms.DialogResult]::Yes) {
        Invoke-Elevated 'restart'
    }
}

# ---------- обученные правила / решение по неоднозначному ядру ----------
# Находка 11: защита от повторного входа в модальные окна из таймера (2 с). WinForms
# Timer — это WM_TIMER, а модальный MessageBox продолжает прокачивать сообщения: без
# флага каждый тик открывал ещё один диалог решения, и ответы в накопившихся окнах
# дублировали правила (при разных ответах побеждал ignore). Enter-Modal возвращает
# $false, если модальное окно уже открыто.
$script:inModal = $false
function Enter-Modal {
    if ($script:inModal) { return $false }
    $script:inModal = $true
    return $true
}
function Exit-Modal { $script:inModal = $false }

# Находка 55: «не реагировать» (ignore) без пути (пустой pathContains) матчило бы ЛЮБОЙ
# процесс с таким именем (FieldMatch: пустое ограничение = совпадение) — такому правилу
# сохраняться нельзя. «Мониторить» (monitor) по одному имени — можно.
function Test-LearnedRuleAllowed([string]$action, [string]$folder) {
    if ($action -eq 'ignore' -and -not ([string]$folder).Trim()) { return $false }
    return $true
}

function Resolve-PendingDecision {
    if (-not (Test-Path $PendingPath)) { return }
    if ($script:pendingSuppressUntil -and (Get-Date) -lt $script:pendingSuppressUntil) { return }
    if (-not (Enter-Modal)) { return }
    try {
        try {
            $pRaw = Get-Content $PendingPath -Raw -Encoding UTF8
            $p = $pRaw | ConvertFrom-Json
        } catch { Remove-Item $PendingPath -Force -ErrorAction SilentlyContinue; return }

        $name = [string]$p.name
        $path = [string]$p.path
        $folder = [string]$p.folder
        $parent = [string]$p.parentName
        $emptyFolder = -not ([string]$folder).Trim()
        $msg = "Обнаружен и закрыт неоднозначный процесс:`r`n`r`n" +
               "Имя: $name`r`nПуть: $path`r`nРодитель: $parent`r`n`r`n" +
               "Это ядро вашего VPN-клиента — мониторить и закрывать при конфликте (Да),`r`n" +
               "или чужой exe с таким именем — не реагировать (Нет)?`r`n`r`n" +
               "Отмена — спросить позже."
        if ($emptyFolder) {
            # Находка 55: путь процесса неизвестен — правило будет по одному имени
            $msg += "`r`n`r`nВнимание: путь процесса неизвестен (монитор не смог его прочитать).`r`n" +
                    "Правило будет действовать по одному имени — для ВСЕХ процессов с именем $name.`r`n" +
                    "Ответ «Нет» (не реагировать) для такого случая не сохраняется."
        }
        # Находка 11: «прочитал — удалил»: файл убираем ДО показа диалога, чтобы
        # повторный тик не увидел pending-decision.json, пока пользователь отвечает.
        Remove-Item $PendingPath -Force -ErrorAction SilentlyContinue
        $defBtn = [System.Windows.Forms.MessageBoxDefaultButton]::Button1
        if ($emptyFolder) { $defBtn = [System.Windows.Forms.MessageBoxDefaultButton]::Button3 }
        $r = [System.Windows.Forms.MessageBox]::Show($msg, "$AppTitle — решение",
            [System.Windows.Forms.MessageBoxButtons]::YesNoCancel,
            [System.Windows.Forms.MessageBoxIcon]::Question, $defBtn)
        if ($r -eq [System.Windows.Forms.DialogResult]::Cancel) {
            $script:pendingSuppressUntil = (Get-Date).AddSeconds(30)
            # вернуть вопрос: если монитор не записал новый pending, восстановим прочитанный
            if (-not (Test-Path $PendingPath)) { Set-Content -Path $PendingPath -Value $pRaw -Encoding UTF8 -ErrorAction SilentlyContinue }
            return
        }
        $action = 'ignore'
        if ($r -eq [System.Windows.Forms.DialogResult]::Yes) { $action = 'monitor' }

        # Находка 55: ignore без пути не сохраняем — он отключил бы защиту для всех
        # процессов с этим именем (включая настоящее ядро VPN)
        if (-not (Test-LearnedRuleAllowed $action $folder)) {
            Write-TrayLog "learned: не сохранено «не реагировать» без пути ($name) — правило по одному имени опасно"
            if (-not (Test-Path $PendingPath)) { Set-Content -Path $PendingPath -Value $pRaw -Encoding UTF8 -ErrorAction SilentlyContinue }
            $script:pendingSuppressUntil = (Get-Date).AddSeconds(30)
            $notify.BalloonTipIcon  = [System.Windows.Forms.ToolTipIcon]::Warning
            $notify.BalloonTipTitle = $AppTitle
            $notify.BalloonTipText  = "Правило не сохранено: путь неизвестен — «не реагировать» по одному имени отключило бы защиту для всех $name."
            $notify.ShowBalloonTip(5000)
            return
        }

        $rule = [pscustomobject]@{
            action = $action; clientId = ''; group = 'personal'
            name = $name; pathContains = $folder; parentName = ''
        }
        try {
            $raw = Get-RawConfig
            # Находка 20: битый config.json не перезаписываем — throw уходит в catch ниже
            # (pending восстанавливается, пауза 30 с)
            if ($null -eq $raw) { throw 'config.json не прочитан' }
            $rules = @()
            if ($raw.PSObject.Properties.Match('learnedRules').Count -gt 0 -and $raw.learnedRules) { $rules = @($raw.learnedRules) }
            $rules += $rule
            $raw | Add-Member -NotePropertyName learnedRules -NotePropertyValue $rules -Force
            if (-not (Save-RawConfig $raw)) { throw 'config.json не записан' }

            $lines = foreach ($x in $rules) {
                ($x.action + "`t" + $x.clientId + "`t" + $x.group + "`t" + $x.name + "`t" + $x.pathContains + "`t" + $x.parentName)
            }
            $lines | Set-Content -Path $LearnedPath -Encoding UTF8
            Remove-Item $PendingPath -Force -ErrorAction SilentlyContinue
            Write-TrayLog "learned: $action '$name' (folder=$folder)"
            $notify.BalloonTipIcon  = [System.Windows.Forms.ToolTipIcon]::Info
            $notify.BalloonTipTitle = $AppTitle
            $notify.BalloonTipText  = "Правило сохранено: $action — $name (применится в течение 5 с)"
            $notify.ShowBalloonTip(3000)
        } catch {
            Write-TrayLog "learned: не удалось сохранить правило ($($_.Exception.Message))"
            # правило не записалось — вернуть вопрос (не перетирая более свежий pending)
            if (-not (Test-Path $PendingPath)) { Set-Content -Path $PendingPath -Value $pRaw -Encoding UTF8 -ErrorAction SilentlyContinue }
            $script:pendingSuppressUntil = (Get-Date).AddSeconds(30)
        }
    } finally { Exit-Modal }
}

# Имена процессов активных клиентов (каталог + config.activeClients).
# Находка 53: встроенный каталог — та же копия, что у монитора (here-string
# `fallback-catalog` в AppArbiter.ps1, генерируется tools/sync-fallback.py). Берём её
# прямо из AppArbiter.ps1, чтобы не держать третью копию каталога.
function Get-EmbeddedCatalog {
    try {
        $arb = Join-Path $ScriptDir 'AppArbiter.ps1'
        if (-not (Test-Path $arb)) { return $null }
        $txt = Get-Content $arb -Raw -Encoding UTF8
        $m = [regex]::Match($txt, "(?s)# >>> fallback-catalog.*?@'\r?\n(.*?)\r?\n'@")
        if (-not $m.Success) { return $null }
        return @($m.Groups[1].Value | ConvertFrom-Json)
    } catch { return $null }
}

# Находка 53: матчеры наблюдаемых клиентов для окна «Статус приложений» — тот же порядок
# слоёв, что у монитора (каталог → customClients → clientOverrides → activeClients) и
# уточнения (pathContains/parentName/cmdlineContains). Явный пустой activeClients — ничего
# не наблюдаем (находка 25); нет ключа — дефолтный набор.
function Get-TrackedMatchers($Catalog, $Raw) {
    $out = @()
    $active = $null
    if ($null -ne $Raw -and $Raw.PSObject.Properties.Match('activeClients').Count -gt 0) {
        $active = @($Raw.activeClients | Where-Object { $_ -and ([string]$_).Trim() })
    }
    if ($null -eq $active) { $active = @(@('ngate', 'iva', 'onyx', 'citrix') + @('happ', 'flclash', 'v2rayn')) }
    $byId = @{}
    if ($Catalog) { foreach ($c in $Catalog) { $byId[$c.id] = $c } }
    if ($null -ne $Raw -and $Raw.PSObject.Properties.Match('customClients').Count -gt 0 -and $Raw.customClients) {
        foreach ($cc in @($Raw.customClients)) {
            if (-not $cc -or -not $cc.id) { continue }
            $cid = [string]$cc.id
            if ($byId.ContainsKey($cid)) { continue }
            $cm = @()
            if ($cc.PSObject.Properties.Match('match').Count -gt 0) {
                foreach ($m in @($cc.match)) { if ($m -and $m.name) { $cm += $m } }
            }
            if (-not $cm) { continue }
            $cg = 'personal'
            if ($cc.PSObject.Properties.Match('group').Count -gt 0 -and $cc.group) { $cg = [string]$cc.group }
            $byId[$cid] = [pscustomobject]@{ id = $cid; match = $cm; defaultGroup = $cg }
        }
    }
    # Находка 70: группа клиента из config.groups → defaultGroup каталога; нужна для
    # заголовков «Рабочее ПО»/«Личное ПО» в окне «Статус приложений».
    $groupsMap = @{}
    if ($null -ne $Raw -and $Raw.PSObject.Properties.Match('groups').Count -gt 0 -and $Raw.groups) {
        foreach ($g in @($Raw.groups)) {
            if (-not $g -or -not $g.id) { continue }
            foreach ($mbr in @($g.members)) { if ($mbr) { $groupsMap[[string]$mbr] = [string]$g.id } }
        }
    }
    $overrides = $null
    if ($null -ne $Raw -and $Raw.PSObject.Properties.Match('clientOverrides').Count -gt 0) { $overrides = $Raw.clientOverrides }
    foreach ($id in $active) {
        if (-not $byId.ContainsKey($id)) { continue }
        $base = $byId[$id]
        $match = $base.match
        if ($overrides -and $overrides.PSObject.Properties.Match($id).Count -gt 0) {
            $o = $overrides.$id
            if ($o -and $o.PSObject.Properties.Match('match').Count -gt 0 -and $o.match) { $match = $o.match }
        }
        $grp = ''
        if ($groupsMap.ContainsKey($id)) { $grp = [string]$groupsMap[$id] }
        if (-not $grp -and $base.PSObject.Properties.Match('defaultGroup').Count -gt 0 -and $base.defaultGroup) { $grp = [string]$base.defaultGroup }
        if (-not $grp) {
            if ($base.PSObject.Properties.Match('category').Count -gt 0 -and $base.category -eq 'work') { $grp = 'work' } else { $grp = 'personal' }
        }
        foreach ($m in @($match)) {
            if (-not $m -or -not $m.name) { continue }
            # Находка 68: serviceOnly-процессы (демоны служб, например happd) не показываем
            # и не считаем наблюдаемыми процессами — ими управляет только ServiceManager.
            if ($m.PSObject.Properties.Match('serviceOnly').Count -gt 0 -and $m.serviceOnly) { continue }
            $pc = ''; $pn = ''; $cc2 = ''
            if ($m.PSObject.Properties.Match('pathContains').Count -gt 0 -and $m.pathContains) { $pc = [string]$m.pathContains }
            if ($m.PSObject.Properties.Match('parentName').Count -gt 0 -and $m.parentName) { $pn = [string]$m.parentName }
            if ($m.PSObject.Properties.Match('cmdlineContains').Count -gt 0 -and $m.cmdlineContains) { $cc2 = [string]$m.cmdlineContains }
            $out += [pscustomobject]@{ Name = [string]$m.name; PathContains = $pc; ParentName = $pn; CmdlineContains = $cc2; Group = $grp }
        }
    }
    return $out
}

# Находка 53: learnedRules из config.json — action/name/pathContains/parentName.
function Get-TrackedLearned($Raw) {
    $out = @()
    if ($null -eq $Raw -or $Raw.PSObject.Properties.Match('learnedRules').Count -eq 0 -or -not $Raw.learnedRules) { return $out }
    foreach ($r in @($Raw.learnedRules)) {
        if (-not $r -or -not $r.action -or -not $r.name) { continue }
        $pc = ''; $pn = ''
        if ($r.PSObject.Properties.Match('pathContains').Count -gt 0 -and $r.pathContains) { $pc = [string]$r.pathContains }
        if ($r.PSObject.Properties.Match('parentName').Count -gt 0 -and $r.parentName) { $pn = [string]$r.parentName }
        $out += [pscustomobject]@{ action = [string]$r.action; name = [string]$r.name; pathContains = $pc; parentName = $pn }
    }
    return $out
}

# Находка 53: отбор процессов для «Статус приложений» по той же логике, что атрибуция
# монитора: learned ignore — скрыть; learned monitor — показать; иначе матчер (имя +
# pathContains/parentName/cmdlineContains; пустое уточнение совпадает с любым значением).
function Select-TrackedProcesses($Processes, $Matchers, $Learned) {
    $out = @()
    foreach ($p in @($Processes)) {
        if ($null -eq $p) { continue }
        $name = [string]$p.Name; $path = [string]$p.Path; $parent = [string]$p.ParentName; $cmd = [string]$p.Cmdline
        $ignored = $false
        foreach ($r in @($Learned)) {
            if ($r.action -ne 'ignore') { continue }
            if (-not [string]::Equals([string]$r.name, $name, [StringComparison]::OrdinalIgnoreCase)) { continue }
            if ($r.pathContains -and $path.IndexOf([string]$r.pathContains, [StringComparison]::OrdinalIgnoreCase) -lt 0) { continue }
            if ($r.parentName -and -not [string]::Equals([string]$r.parentName, $parent, [StringComparison]::OrdinalIgnoreCase)) { continue }
            $ignored = $true; break
        }
        if ($ignored) { continue }
        $tracked = $false
        $grp = ''
        foreach ($r in @($Learned)) {
            if ($r.action -ne 'monitor') { continue }
            if (-not [string]::Equals([string]$r.name, $name, [StringComparison]::OrdinalIgnoreCase)) { continue }
            if ($r.pathContains -and $path.IndexOf([string]$r.pathContains, [StringComparison]::OrdinalIgnoreCase) -lt 0) { continue }
            if ($r.parentName -and -not [string]::Equals([string]$r.parentName, $parent, [StringComparison]::OrdinalIgnoreCase)) { continue }
            $tracked = $true; $grp = 'learned'; break
        }
        if (-not $tracked) {
            foreach ($m in @($Matchers)) {
                if (-not [string]::Equals([string]$m.Name, $name, [StringComparison]::OrdinalIgnoreCase)) { continue }
                if ($m.PathContains -and $path.IndexOf([string]$m.PathContains, [StringComparison]::OrdinalIgnoreCase) -lt 0) { continue }
                if ($m.ParentName -and -not [string]::Equals([string]$m.ParentName, $parent, [StringComparison]::OrdinalIgnoreCase)) { continue }
                if ($m.CmdlineContains -and $cmd.IndexOf([string]$m.CmdlineContains, [StringComparison]::OrdinalIgnoreCase) -lt 0) { continue }
                $tracked = $true
                if ($m.PSObject.Properties.Match('Group').Count -gt 0 -and $m.Group) { $grp = [string]$m.Group }
                break
            }
        }
        if ($tracked) {
            $out += [pscustomobject]@{
                Name = $name; Id = [int]$p.Id; Path = $path; ParentName = $parent; Cmdline = $cmd
                Group = $(if ($grp) { $grp } else { 'other' })
            }
        }
    }
    return $out
}

# Находка 70: текст окна «Статус приложений» с заголовками групп ПО.
function Format-StatusProcesses($Processes) {
    $list = @($Processes)
    if ($list.Count -eq 0) { return 'Ничего из отслеживаемых приложений не запущено.' }
    $sections = @(
        @{ Key = 'work';     Title = 'Рабочее ПО' },
        @{ Key = 'personal'; Title = 'Личное ПО' },
        @{ Key = 'learned';  Title = 'Наблюдаемые по learned-правилам' },
        @{ Key = 'other';    Title = 'Прочее наблюдаемое ПО' }
    )
    $known = @('work', 'personal', 'learned', 'other')
    $otherItems = @($list | Where-Object { $known -notcontains ([string]$_.Group) })
    $lines = @()
    foreach ($s in $sections) {
        $items = @($list | Where-Object { ([string]$_.Group) -eq $s.Key })
        if ($s.Key -eq 'other') { $items = @($items) + $otherItems }
        $items = @($items | Sort-Object Name, Id)
        if ($items.Count -eq 0) { continue }
        if ($lines.Count -gt 0) { $lines += '' }
        $lines += ($s.Title + ':')
        foreach ($it in $items) { $lines += ("  {0}  (PID {1})" -f $it.Name, $it.Id) }
    }
    return ($lines -join "`r`n")
}

# Снимок процессов с полями для атрибуции (имя без .exe, путь, родитель, командная строка).
function Get-RunningProcesses {
    $out = @()
    try { $all = @(Get-CimInstance Win32_Process -ErrorAction Stop) } catch { return $out }
    $byPid = @{}
    foreach ($x in $all) { $byPid[[int]$x.ProcessId] = $x }
    foreach ($x in $all) {
        $nm = ([string]$x.Name) -replace '\.exe$', ''
        $pn = ''
        $ppid = 0
        if ($x.ParentProcessId) { $ppid = [int]$x.ParentProcessId }
        if ($ppid -gt 0 -and $byPid.ContainsKey($ppid)) { $pn = ([string]$byPid[$ppid].Name) -replace '\.exe$', '' }
        $out += [pscustomobject]@{
            Name = $nm; Id = [int]$x.ProcessId; Path = [string]$x.ExecutablePath
            ParentName = $pn; Cmdline = [string]$x.CommandLine
        }
    }
    return $out
}

# Список для окна «Статус приложений»: процессы, которые монитор считает наблюдаемыми.
function Get-StatusProcesses {
    $catPath = Join-Path $ScriptDir 'clients.catalog.json'
    $catalog = $null
    if (Test-Path $catPath) {
        try { $catalog = (Get-Content $catPath -Raw -Encoding UTF8 | ConvertFrom-Json).clients } catch { $catalog = $null }
    }
    if (-not $catalog) { $catalog = Get-EmbeddedCatalog }
    $raw = Get-RawConfig
    $matchers = @(Get-TrackedMatchers $catalog $raw)
    $learned = @(Get-TrackedLearned $raw)
    return @(Select-TrackedProcesses @(Get-RunningProcesses) $matchers $learned)
}

# ---------- statistics ----------
function Get-Statistics {
    $empty = [pscustomobject]@{
        Today = 0; Week = 0; Month = 0; Total = 0
        TopVictim = ''; TopVictimCount = 0
    }
    if (-not (Test-Path $StatsFile)) { return $empty }
    $today      = (Get-Date).Date
    $weekStart  = $today.AddDays(-6)
    $monthStart = $today.AddDays(-29)
    $todayC = 0; $weekC = 0; $monthC = 0; $totalC = 0
    $victims = @{}
    try {
        foreach ($line in (Get-Content $StatsFile -Encoding UTF8)) {
            if ($line -match '^(\d{4}-\d{2}-\d{2})') {
                $d = [datetime]::ParseExact($matches[1], 'yyyy-MM-dd', $null)
                $totalC++
                if ($d -ge $monthStart) { $monthC++ }
                if ($d -ge $weekStart)  { $weekC++  }
                if ($d -eq $today)      { $todayC++ }

                $parts = $line -split '\s{2,}'
                if ($parts.Count -ge 2) {
                    $v = $parts[1]
                    if ($victims.ContainsKey($v)) { $victims[$v]++ } else { $victims[$v] = 1 }
                }
            }
        }
    } catch { return $empty }
    $topName = ''; $topCount = 0
    foreach ($k in $victims.Keys) {
        if ($victims[$k] -gt $topCount) { $topName = $k; $topCount = $victims[$k] }
    }
    return [pscustomobject]@{
        Today = $todayC; Week = $weekC; Month = $monthC; Total = $totalC
        TopVictim = $topName; TopVictimCount = $topCount
    }
}

# Русское согласование с числительным: 1 раз, 2 раза, 5 раз
function Get-RuPlural {
    param([int]$n, [string]$one, [string]$few, [string]$many)
    $a = [Math]::Abs($n) % 100
    $b = $a % 10
    if ($a -gt 10 -and $a -lt 20) { return $many }
    if ($b -eq 1) { return $one }
    if ($b -ge 2 -and $b -le 4) { return $few }
    return $many
}

function Show-About {
    $dlg = New-Object System.Windows.Forms.Form
    $dlg.Text = "О программе — $AppTitle"
    $dlg.FormBorderStyle = [System.Windows.Forms.FormBorderStyle]::FixedDialog
    $dlg.MaximizeBox = $false
    $dlg.MinimizeBox = $false
    $dlg.StartPosition = [System.Windows.Forms.FormStartPosition]::CenterScreen
    $dlg.TopMost = $true
    $dlg.ShowInTaskbar = $false

    $what = @(
        "$AppName $AppVersion — два компонента:",
        '',
        'Watch — сторож процессов. Следит за запуском программ и служб и гасит',
        'конфликт «личный VPN ↔ рабочее ПО» на этом компьютере.',
        '',
        'Gate — ярлыки с проверкой. Перед запуском смотрят страну выходного IP и,',
        'если настроено, доступность рабочего хоста.',
        '',
        'Программа работает локально: Watch не делает сетевых запросов, Gate только',
        'читает ответы трёх публичных geo-IP сервисов и ничего им не отправляет.'
    ) -join "`r`n"

    $lbl = New-Object System.Windows.Forms.Label
    $lbl.Text = $what
    $lbl.Location = New-Object System.Drawing.Point(14, 12)
    $lbl.Size = New-Object System.Drawing.Size(600, 170)
    $dlg.Controls.Add($lbl)

    $mkLink = {
        param([string]$label, [string]$value, [int]$y)
        $row = New-Object System.Windows.Forms.Label
        $row.Text = $label
        $row.Location = New-Object System.Drawing.Point(14, $y)
        $row.Size = New-Object System.Drawing.Size(150, 20)
        $dlg.Controls.Add($row)
        $lnk = New-Object System.Windows.Forms.LinkLabel
        $lnk.Text = $value
        $lnk.AutoSize = $true
        $lnk.Location = New-Object System.Drawing.Point(168, $y)
        $lnk.add_LinkClicked({
            param($sender, $e)
            $url = $sender.Text
            if ($url -eq $AppEmail) { $url = "mailto:$AppEmail" }
            try { Start-Process $url -ErrorAction Stop } catch {
                Write-TrayLog "ссылка: не удалось открыть $url ($($_.Exception.Message))"
                [void][System.Windows.Forms.MessageBox]::Show("Не удалось открыть: $url", $AppTitle)
            }
        })
        $dlg.Controls.Add($lnk)
        return $lnk
    }

    $null = & $mkLink 'Сайт проекта:' $AppRepoUrl 194
    $null = & $mkLink 'Последняя версия:' $AppLatestUrl 220
    $null = & $mkLink 'Почта:' $AppEmail 246

    $lblCredits = New-Object System.Windows.Forms.Label
    $lblCredits.Text = @(
        'Автор: Emvylton (https://github.com/AppArbiter/apparbiter)',
        'Лицензия: MIT — свободное использование, изменение и распространение с сохранением',
        'уведомления об авторстве; программа поставляется «как есть», без гарантий (LICENSE).'
    ) -join "`r`n"
    $lblCredits.Location = New-Object System.Drawing.Point(14, 274)
    $lblCredits.Size = New-Object System.Drawing.Size(600, 54)
    $dlg.Controls.Add($lblCredits)

    $lblData = New-Object System.Windows.Forms.Label
    $lblData.Text = "Папка данных: C:\ProgramData\AppArbiter (config.json, launchers.json, логи, QUICKSTART.md, docs\)"
    $lblData.ForeColor = [System.Drawing.Color]::DimGray
    $lblData.Location = New-Object System.Drawing.Point(14, 336)
    $lblData.Size = New-Object System.Drawing.Size(600, 20)
    $dlg.Controls.Add($lblData)

    $ok = New-Object System.Windows.Forms.Button
    $ok.Text = 'Закрыть'
    $ok.Size = New-Object System.Drawing.Size(96, 28)
    $ok.Location = New-Object System.Drawing.Point(518, 366)
    $ok.DialogResult = [System.Windows.Forms.DialogResult]::OK
    $dlg.Controls.Add($ok)
    $dlg.AcceptButton = $ok
    $dlg.CancelButton = $ok
    $dlg.ClientSize = New-Object System.Drawing.Size(628, 406)
    [void]$dlg.ShowDialog()
    $dlg.Dispose()
}

function Show-Statistics {
    $s = Get-Statistics
    $rows = @(
        @{ Label = 'Сегодня:';     Value = $s.Today },
        @{ Label = 'За 7 дней:';   Value = $s.Week  },
        @{ Label = 'За 30 дней:';  Value = $s.Month },
        @{ Label = 'Всего:';       Value = $s.Total }
    )
    $lines = @()
    $lines += 'Срабатываний (закрытий конфликтующего процесса):'
    $lines += ''
    foreach ($r in $rows) {
        $lines += ('  {0,-14}{1,8}' -f $r.Label, $r.Value)
    }
    $lines += ''
    if ($s.TopVictim) {
        $lines += ("Чаще всего закрывалось: {0}  ({1} {2})" -f $s.TopVictim, $s.TopVictimCount, (Get-RuPlural $s.TopVictimCount 'раз' 'раза' 'раз'))
        $lines += ''
    }
    $lines += "Файл: $StatsFile"
    $text = $lines -join "`r`n"

    # MessageBox рисует пропорциональный шрифт: выравнивание пробелами ({0,-14}{1,8})
    # в нём не даёт колонки. Моноширинный шрифт в своём окне даёт ровный столбик.
    $dlg = New-Object System.Windows.Forms.Form
    $dlg.Text = "$AppTitle — Статистика"
    $dlg.FormBorderStyle = [System.Windows.Forms.FormBorderStyle]::FixedDialog
    $dlg.MaximizeBox = $false
    $dlg.MinimizeBox = $false
    $dlg.StartPosition = [System.Windows.Forms.FormStartPosition]::CenterScreen
    $dlg.TopMost = $true
    $dlg.ShowInTaskbar = $false

    $lbl = New-Object System.Windows.Forms.Label
    $lbl.AutoSize = $true
    try { $lbl.Font = New-Object System.Drawing.Font('Consolas', 10.0) }
    catch { $lbl.Font = New-Object System.Drawing.Font('Courier New', 10.0) }
    $lbl.Location = New-Object System.Drawing.Point(14, 14)
    $lbl.Text = $text
    $dlg.Controls.Add($lbl)

    $ok = New-Object System.Windows.Forms.Button
    $ok.Text = 'OK'
    $ok.Size = New-Object System.Drawing.Size(84, 28)
    $ok.DialogResult = [System.Windows.Forms.DialogResult]::OK
    $dlg.Controls.Add($ok)
    $dlg.AcceptButton = $ok

    $sz = $lbl.PreferredSize
    $w = [Math]::Max($sz.Width + 28, 340)
    $h = $sz.Height + 72
    $dlg.ClientSize = New-Object System.Drawing.Size($w, $h)
    $ok.Location = New-Object System.Drawing.Point(($w - 98), ($h - 42))

    [void]$dlg.ShowDialog()
    $dlg.Dispose()
}

function Clear-Statistics {
    $r = [System.Windows.Forms.MessageBox]::Show(
        "Очистить всю статистику?`r`n`r`nФайл: $StatsFile",
        $AppTitle, 'YesNo', 'Question')
    if ($r -eq [System.Windows.Forms.DialogResult]::Yes) {
        try {
            if (Test-Path $StatsFile) { Remove-Item $StatsFile -Force }
        } catch {
            Write-TrayLog "статистика: не удалось удалить $StatsFile ($($_.Exception.Message))"
            [System.Windows.Forms.MessageBox]::Show(
                "Не удалось очистить статистику:`r`n$($_.Exception.Message)",
                $AppTitle, 'OK', 'Error') | Out-Null
        }
    }
}

# ---------- monitor state ----------
function Test-MonitorRunning {
    try {
        $m = [System.Threading.Mutex]::OpenExisting($MonitorMutex)
        $m.Dispose()
        return $true
    } catch { return $false }
}

# Находка 54: состояние задачи кэшируется на 15 с — иначе Get-ScheduledTask (CIM)
# дёргается каждые 2 секунды на каждом тике таймера.
$script:taskStateCache = 'NotInstalled'
$script:taskStateCacheUntil = [DateTime]::MinValue
function Get-MonitorTaskState {
    if ((Get-Date) -lt $script:taskStateCacheUntil) { return $script:taskStateCache }
    try { $script:taskStateCache = (Get-ScheduledTask -TaskName $MonitorTaskName -ErrorAction Stop).State }
    catch { $script:taskStateCache = 'NotInstalled' }
    $script:taskStateCacheUntil = (Get-Date).AddSeconds(15)
    return $script:taskStateCache
}

function Get-LogTail([int]$maxLines = 100) {
    if (-not (Test-Path $LogFile)) { return @() }
    try {
        # Находка 54: читаем только последние 64 КБ (а не весь файл до 1 МБ каждые 2 с)
        $fs = [System.IO.File]::Open($LogFile, 'Open', 'Read', 'ReadWrite')
        $partial = $false
        try {
            $len = $fs.Length
            $take = [Math]::Min([int64]$len, [int64]65536)
            $partial = ($take -lt $len)
            [void]$fs.Seek($len - $take, [System.IO.SeekOrigin]::Begin)
            $sr = New-Object System.IO.StreamReader($fs, [System.Text.Encoding]::UTF8)
            $content = $sr.ReadToEnd()
            $sr.Close()
        } finally { $fs.Close() }
        $arr = @(($content -split "`r?`n") | Where-Object { $_ })
        # первая строка усечённого куска может быть не с начала — отбрасываем
        if ($partial -and $arr.Count -gt 0) { $arr = @($arr | Select-Object -Skip 1) }
        return @($arr | Select-Object -Last $maxLines)
    } catch { return @() }
}

# Находка 09: команда для повышенного помощника (чистая функция — её текст проверяет
# харнесс tools/tray-test.ps1). Раньше помощник убивал сам себя: его командная строка
# (-Command "<текст с AppArbiter.ps1>") подходила под '*AppArbiter.ps1*', он делал
# Stop-Process себе и не доходил до Start-ScheduledTask. Теперь фильтр исключает $PID
# (сам помощник) и матчит только процесс задачи планировщика (-File ...AppArbiter.ps1),
# а перед стартом ждём освобождения мьютекса монитора.
function Get-ElevatedCommand([string]$action) {
    $stop = "Stop-ScheduledTask -TaskName '$MonitorTaskName' -ErrorAction SilentlyContinue; " +
            "Get-CimInstance Win32_Process -Filter `"Name='powershell.exe'`" | " +
            "Where-Object { `$_.ProcessId -ne `$PID -and `$_.CommandLine -like '*-File*AppArbiter.ps1*' } | " +
            "ForEach-Object { Stop-Process -Id `$_.ProcessId -Force -ErrorAction SilentlyContinue }; " +
            "for (`$i = 0; `$i -lt 30; `$i++) { try { `$m = [System.Threading.Mutex]::OpenExisting('$MonitorMutex'); `$m.Dispose() } catch { break }; Start-Sleep -Milliseconds 500 }"
    switch ($action) {
        'start'   { return "Start-ScheduledTask -TaskName '$MonitorTaskName'" }
        'stop'    { return $stop }
        'restart' { return "$stop; Start-ScheduledTask -TaskName '$MonitorTaskName'" }
    }
    return ''
}

function Invoke-Elevated([string]$action) {
    $cmd = Get-ElevatedCommand $action
    if (-not $cmd) { return }
    try {
        Start-Process powershell -Verb RunAs -ErrorAction Stop -WindowStyle Hidden `
            -ArgumentList "-NoProfile -ExecutionPolicy Bypass -Command `"$cmd`""
    } catch {
        # отказ UAC/запуск не удался — раньше глоталось SilentlyContinue
        [System.Windows.Forms.MessageBox]::Show(
            "Не удалось выполнить действие «$action» с правами администратора:`r`n$($_.Exception.Message)`r`n`r`nВозможно, отклонён запрос UAC.",
            $AppTitle, 'OK', 'Warning') | Out-Null
    }
}

# ---------- tray menu ----------
$notify = New-Object System.Windows.Forms.NotifyIcon
$notify.Visible = $true
$notify.Text = $AppTitle

$menu = New-Object System.Windows.Forms.ContextMenuStrip

# Заголовок с названием и версией
$itemTitle = New-Object System.Windows.Forms.ToolStripMenuItem
$itemTitle.Text = $AppTitle
$itemTitle.Font = New-Object System.Drawing.Font('Segoe UI', 9.75, [System.Drawing.FontStyle]::Bold)
$itemTitle.Enabled = $false
$menu.Items.Add($itemTitle) | Out-Null

$itemStatus = New-Object System.Windows.Forms.ToolStripMenuItem
$itemStatus.Enabled = $false
$menu.Items.Add($itemStatus) | Out-Null

$menu.Items.Add((New-Object System.Windows.Forms.ToolStripSeparator)) | Out-Null

$itemShowLog = New-Object System.Windows.Forms.ToolStripMenuItem 'Показать лог'
$itemShowLog.add_Click({
    if (Test-Path $LogFile) {
        try { Start-Process notepad.exe $LogFile -ErrorAction Stop }
        catch { Write-TrayLog "лог: не удалось открыть ($($_.Exception.Message))"; [void][System.Windows.Forms.MessageBox]::Show("Не удалось открыть лог:`r`n$($_.Exception.Message)", $AppTitle) }
    } else { [System.Windows.Forms.MessageBox]::Show('Лог пока пуст.', $AppTitle) | Out-Null }
})
$menu.Items.Add($itemShowLog) | Out-Null

$itemOpenFolder = New-Object System.Windows.Forms.ToolStripMenuItem 'Открыть папку программы'
$itemOpenFolder.add_Click({
    if (Test-Path $LogDir) {
        try { Start-Process explorer.exe $LogDir -ErrorAction Stop }
        catch { Write-TrayLog "папка лога: не удалось открыть ($($_.Exception.Message))"; [void][System.Windows.Forms.MessageBox]::Show("Не удалось открыть папку:`r`n$($_.Exception.Message)", $AppTitle) }
    }
})
$menu.Items.Add($itemOpenFolder) | Out-Null

$itemClearLog = New-Object System.Windows.Forms.ToolStripMenuItem 'Очистить лог'
$itemClearLog.add_Click({
    if (Test-Path $LogFile) { Clear-Content -Path $LogFile -ErrorAction SilentlyContinue }
})
$menu.Items.Add($itemClearLog) | Out-Null

$itemClearStats = New-Object System.Windows.Forms.ToolStripMenuItem 'Очистить статистику'
$itemClearStats.add_Click({ Clear-Statistics })
$menu.Items.Add($itemClearStats) | Out-Null

$menu.Items.Add((New-Object System.Windows.Forms.ToolStripSeparator)) | Out-Null

# --- настройки ---
$menuSettings = New-Object System.Windows.Forms.ToolStripMenuItem 'Настройки'
# Placeholder — чтобы стрелка подменю рисовалась сразу, до первого открытия
$menuSettings.DropDownItems.Add('_') | Out-Null
$menuSettings.add_DropDownOpening({
    $menuSettings.DropDownItems.Clear()

    $cfg = Get-Config
    $header = New-Object System.Windows.Forms.ToolStripMenuItem 'Grace period после старта, сек:'
    $header.Enabled = $false
    $menuSettings.DropDownItems.Add($header) | Out-Null

    foreach ($v in @(0, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 15, 20, 30)) {
        $it = New-Object System.Windows.Forms.ToolStripMenuItem ("$v")
        $it.Checked = ($cfg.StartupGraceSec -eq $v)
        $it.Tag = $v
        $it.add_Click({
            $val = [int]$this.Tag
            Set-ConfigGrace $val
        })
        $menuSettings.DropDownItems.Add($it) | Out-Null
    }

    $menuSettings.DropDownItems.Add((New-Object System.Windows.Forms.ToolStripSeparator)) | Out-Null

    $itemOpenConfig = New-Object System.Windows.Forms.ToolStripMenuItem 'Открыть config.json'
    $itemOpenConfig.add_Click({
        if (Test-Path $ConfigPath) {
            try { Start-Process notepad.exe $ConfigPath -ErrorAction Stop }
            catch { Write-TrayLog "config.json: не удалось открыть ($($_.Exception.Message))"; [void][System.Windows.Forms.MessageBox]::Show("Не удалось открыть config.json:`r`n$($_.Exception.Message)", $AppTitle) }
        } else { [System.Windows.Forms.MessageBox]::Show('Файл config.json не найден.', $AppTitle) | Out-Null }
    })
    $menuSettings.DropDownItems.Add($itemOpenConfig) | Out-Null

    # Редактор конфигурации — отдельный процесс: сбой формы не трогает трей.
    $itemEditor = New-Object System.Windows.Forms.ToolStripMenuItem 'Редактор конфигурации…'
    $itemEditor.add_Click({
        $editor = Join-Path $ScriptDir 'AppArbiterConfig.ps1'
        Write-TrayLog "editor: запуск $editor"
        if (-not (Test-Path -LiteralPath $editor)) {
            Write-TrayLog "editor: файл не найден — $editor"
            [System.Windows.Forms.MessageBox]::Show(
                'Файл AppArbiterConfig.ps1 не найден рядом с треем. Запустите установщик в режиме Update.',
                $AppTitle) | Out-Null
            return
        }
        # -ErrorAction Stop обязателен: в трее $ErrorActionPreference = 'SilentlyContinue',
        # иначе отказ Start-Process не дойдёт до catch и клик выглядит «пустым».
        # Без -WindowStyle Hidden: система применяет SW_HIDE из STARTUPINFO к первому
        # окну процесса, и форма редактора открывалась невидимой — в editor.log была
        # последняя строка «показ окна начат» и ни одного окна. Консоль редактор
        # скрывает сам, уже внутри процесса.
        try {
            Start-Process powershell -ErrorAction Stop `
                -ArgumentList "-NoProfile -STA -ExecutionPolicy Bypass -File `"$editor`""
        } catch {
            Write-TrayLog "editor: не удалось запустить ($($_.Exception.Message))"
            [System.Windows.Forms.MessageBox]::Show(
                "Не удалось запустить редактор конфигурации:`r`n$($_.Exception.Message)`r`n`r`nЛог: $TrayLogFile",
                $AppTitle, 'OK', 'Error') | Out-Null
        }
    })
    $menuSettings.DropDownItems.Add($itemEditor) | Out-Null

    # Конструктор ярлыков — утилита компонента Gate. Файл скрипта копируется и при
    # составе «только Watch», поэтому пункт показываем только когда стоят ярлыки.
    $shortcutsTool = Join-Path $ScriptDir 'AppArbiterShortcuts.ps1'
    if ((Test-Path -LiteralPath $shortcutsTool) -and (Test-Path -LiteralPath (Join-Path $ScriptDir 'launchers'))) {
        $itemShortcuts = New-Object System.Windows.Forms.ToolStripMenuItem 'Конструктор ярлыков…'
        $itemShortcuts.add_Click({
            $tool = Join-Path $ScriptDir 'AppArbiterShortcuts.ps1'
            Write-TrayLog "shortcuts: запуск $tool"
            try {
                Start-Process powershell -ErrorAction Stop `
                    -ArgumentList "-NoProfile -STA -ExecutionPolicy Bypass -File `"$tool`""
            } catch {
                Write-TrayLog "shortcuts: не удалось запустить ($($_.Exception.Message))"
                [System.Windows.Forms.MessageBox]::Show(
                    "Не удалось запустить Конструктор ярлыков:`r`n$($_.Exception.Message)`r`n`r`nЛог: $TrayLogFile",
                    $AppTitle, 'OK', 'Error') | Out-Null
            }
        })
        $menuSettings.DropDownItems.Add($itemShortcuts) | Out-Null
    }
})
$menu.Items.Add($menuSettings) | Out-Null

$menu.Items.Add((New-Object System.Windows.Forms.ToolStripSeparator)) | Out-Null

$itemRestart = New-Object System.Windows.Forms.ToolStripMenuItem 'Перезапустить монитор'
$itemRestart.add_Click({ Invoke-Elevated 'restart' })
$menu.Items.Add($itemRestart) | Out-Null

$itemStop = New-Object System.Windows.Forms.ToolStripMenuItem 'Остановить монитор'
$itemStop.add_Click({ Invoke-Elevated 'stop' })
$menu.Items.Add($itemStop) | Out-Null

$itemStart = New-Object System.Windows.Forms.ToolStripMenuItem 'Запустить монитор'
$itemStart.add_Click({ Invoke-Elevated 'start' })
$menu.Items.Add($itemStart) | Out-Null

$menu.Items.Add((New-Object System.Windows.Forms.ToolStripSeparator)) | Out-Null

$itemStats = New-Object System.Windows.Forms.ToolStripMenuItem 'Статистика'
$itemStats.add_Click({ Show-Statistics })
$menu.Items.Add($itemStats) | Out-Null

$itemApps = New-Object System.Windows.Forms.ToolStripMenuItem 'Статус приложений'
$itemApps.add_Click({
    $running = @(Get-StatusProcesses | Sort-Object Group, Name, Id)
    $text = Format-StatusProcesses $running
    [System.Windows.Forms.MessageBox]::Show($text, "$AppTitle — Статус") | Out-Null
})
$menu.Items.Add($itemApps) | Out-Null

$menu.Items.Add((New-Object System.Windows.Forms.ToolStripSeparator)) | Out-Null

# Находка 70: краткое руководство из папки программы (копируется установщиком).
$itemQuickstart = New-Object System.Windows.Forms.ToolStripMenuItem 'Открыть QUICKSTART.md'
$itemQuickstart.add_Click({
    $quick = Join-Path $ScriptDir 'QUICKSTART.md'
    if (Test-Path -LiteralPath $quick) {
        try { Start-Process notepad.exe $quick -ErrorAction Stop }
        catch { Write-TrayLog "quickstart: не удалось открыть ($($_.Exception.Message))"; [void][System.Windows.Forms.MessageBox]::Show("Не удалось открыть QUICKSTART.md:`r`n$($_.Exception.Message)", $AppTitle) }
    } else {
        Write-TrayLog "quickstart: файл не найден — $quick"
        [System.Windows.Forms.MessageBox]::Show("Файл QUICKSTART.md не найден в папке программы:`r`n$quick", $AppTitle) | Out-Null
    }
})
$menu.Items.Add($itemQuickstart) | Out-Null

$itemAbout = New-Object System.Windows.Forms.ToolStripMenuItem 'О программе'
$itemAbout.add_Click({ Show-About })
$menu.Items.Add($itemAbout) | Out-Null

$menu.Items.Add((New-Object System.Windows.Forms.ToolStripSeparator)) | Out-Null

$itemExit = New-Object System.Windows.Forms.ToolStripMenuItem 'Выход'
$itemExit.add_Click({
    $notify.Visible = $false
    $notify.Dispose()
    [System.Windows.Forms.Application]::Exit()
})
$menu.Items.Add($itemExit) | Out-Null

$notify.ContextMenuStrip = $menu
$notify.add_DoubleClick({
    if (Test-Path $LogFile) {
        try { Start-Process notepad.exe $LogFile -ErrorAction Stop }
        catch { Write-TrayLog "лог: не удалось открыть ($($_.Exception.Message))"; [void][System.Windows.Forms.MessageBox]::Show("Не удалось открыть лог:`r`n$($_.Exception.Message)", $AppTitle) }
    }
})

# Находка 54: один набор «уже виденных» строк лога и флаг первого прохода. Раньше два
# множества были пусты при старте, и первый Update-State (до Application.Run) показывал
# балуны о конфликтах прошлых дней; Clear() при >500 объявлял старые строки заново.
$script:seenLogEvents = New-Object 'System.Collections.Generic.HashSet[string]'
$script:firstLogPass = $true
$script:pendingSuppressUntil = $null

# Находка 54: события из хвоста monitor.log. Чистая функция (харнесс tray-test):
# строки, которых нет в $Seen, добавляются в набор; на первом проходе события не
# возвращаются (только заполняем набор — старые строки балунов не дают).
# Возвращает @{ Kind='conflict'|'service'; Victim; Pid; Time; Text; Line }.
function Get-NewLogEvents($Lines, $Seen, [bool]$FirstPass) {
    $out = @()
    foreach ($line in @($Lines)) {
        if (-not $line) { continue }
        if ($Seen.Contains($line)) { continue }
        [void]$Seen.Add($line)
        if ($FirstPass) { continue }
        $mc = [regex]::Match($line, 'conflict:\s+victim=''([^'']+)''\s+\(pid=(\d+)\)')
        if ($mc.Success) {
            $tm = ''
            $mt = [regex]::Match($line, '^(\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2})')
            if ($mt.Success) { $tm = $mt.Groups[1].Value }
            $out += [pscustomobject]@{ Kind = 'conflict'; Victim = $mc.Groups[1].Value; Pid = [int]$mc.Groups[2].Value; Time = $tm; Text = ''; Line = $line }
            continue
        }
        $ms = [regex]::Match($line, 'service-policy:\s+(.+)$')
        if ($ms.Success) {
            $out += [pscustomobject]@{ Kind = 'service'; Victim = ''; Pid = 0; Time = ''; Text = $ms.Groups[1].Value; Line = $line }
            continue
        }
        # 1.20.92: итоговая операция монитора со службой — раньше такие строки балун не давали,
        # и запуск TUN-службы перед падением Wi-Fi был виден только в логе. Промежуточные
        # «will start/stop in Ns», already running/stopped и kept by another owner якорем $
        # отсекаются; service-policy: и service rule: под «service:» не подпадают.
        $mo = [regex]::Match($line, 'service:\s+(\S+) (started|stopped)$')
        if ($mo.Success) {
            $svName = $mo.Groups[1].Value
            $svText = if ($mo.Groups[2].Value -eq 'started') { "Служба $svName запущена" } else { "Служба $svName остановлена" }
            $out += [pscustomobject]@{ Kind = 'svc'; Victim = $svName; Pid = 0; Time = ''; Text = $svText; Line = $line }
            continue
        }
        # 1.20.92: строка старта монитора — подтверждение «Запустить»/«Перезапустить монитор».
        $mv = [regex]::Match($line, 'AppArbiter (\S+) started \(')
        if ($mv.Success) {
            $out += [pscustomobject]@{ Kind = 'monitor'; Victim = ''; Pid = 0; Time = ''; Text = $mv.Groups[1].Value; Line = $line }
            continue
        }
    }
    return $out
}

function Update-State {
    $taskState = Get-MonitorTaskState
    $running   = Test-MonitorRunning

    if ($running) {
        $notify.Icon = $iconRunning
        $notify.Text = "${AppTitle}: работает"
        $itemStatus.Text = 'Статус: работает'
    } elseif ($taskState -eq 'NotInstalled') {
        $notify.Icon = $iconMissing
        $notify.Text = "${AppTitle}: задача не найдена"
        $itemStatus.Text = 'Задача не зарегистрирована'
    } else {
        $notify.Icon = $iconStopped
        $notify.Text = "${AppTitle}: остановлен"
        $itemStatus.Text = 'Статус: остановлен'
    }

    $itemStart.Enabled   = -not $running -and $taskState -ne 'NotInstalled'
    $itemStop.Enabled    = $running
    $itemRestart.Enabled = $taskState -ne 'NotInstalled'

    $logLines = @(Get-LogTail 100)
    $logEvents = @(Get-NewLogEvents $logLines $script:seenLogEvents $script:firstLogPass)
    $script:firstLogPass = $false
    foreach ($ev in $logEvents) {
        if ($ev.Kind -eq 'conflict') {
            # Находка 54: в балуне — жертва, PID и время, а не сырая строка лога с датой
            $notify.BalloonTipIcon  = [System.Windows.Forms.ToolTipIcon]::Warning
            $notify.BalloonTipTitle = "${AppTitle}: конфликт"
            $txt = "$($ev.Victim) (PID $($ev.Pid))"
            if ($ev.Time) { $txt = "$txt — $($ev.Time)" }
            $notify.BalloonTipText = $txt
            $notify.ShowBalloonTip(5000)
            continue
        }
        if ($ev.Kind -eq 'monitor') {
            # 1.20.92: рестарт занимает ~1 с, опрос раз в 2 с — иконка не успевает мигнуть,
            # и без балуна нажатие «Перезапустить монитор» выглядит как «ничего не произошло».
            $notify.BalloonTipIcon  = [System.Windows.Forms.ToolTipIcon]::Info
            $notify.BalloonTipTitle = $AppTitle
            $notify.BalloonTipText  = "Монитор запущен ($($ev.Text))"
            $notify.ShowBalloonTip(3000)
            continue
        }
        $msg = $ev.Text
        $notify.BalloonTipIcon  = [System.Windows.Forms.ToolTipIcon]::Info
        $notify.BalloonTipTitle = "${AppTitle}: службы"
        if ($msg -match 'не удалось удержать') {
            $notify.BalloonTipIcon  = [System.Windows.Forms.ToolTipIcon]::Warning
            $notify.BalloonTipTitle = "${AppTitle}: службу не удержать"
        }
        $notify.BalloonTipText = $msg
        $notify.ShowBalloonTip(5000)
    }
    # Находка 54: вместо Clear() (объявлял старые строки заново) — сжимаем набор до
    # текущего хвоста лога: эти строки уже просмотрены и повторно не всплывут.
    if ($script:seenLogEvents.Count -gt 500) {
        $script:seenLogEvents.Clear()
        foreach ($l in $logLines) { [void]$script:seenLogEvents.Add($l) }
    }

    Resolve-PendingDecision
}

$timer = New-Object System.Windows.Forms.Timer
$timer.Interval = $CheckIntervalMs
$timer.add_Tick({ Update-State })
$timer.Start()

Update-State
[System.Windows.Forms.Application]::Run()