#Requires -Version 5.0
<#
    AppArbiterSetup.ps1 — единая точка входа (PowerShell 5.1, UTF-8 BOM).
    Действия: Install / Uninstall / Update / Status / Configure.
    Без параметров — интерактивное меню. Install/Uninstall/Update требуют админа.
    Пример тихой установки: AppArbiterSetup.ps1 -Action Install -Clients default -Silent
    Пример с ярлыками-лаунчерами: AppArbiterSetup.ps1 -Action Install -Clients default -Silent -Launchers all -LauncherLocations desktop,startmenu

    Шаг 3 (необязательный, по умолчанию пусто) — ярлыки с проверкой страны выходного IP
    перед запуском рабочего ПО. Защищает только от запуска при уже включённом VPN на роутере.
#>
param(
    [ValidateSet('', 'Install', 'Uninstall', 'Update', 'Status', 'Configure')]
    [string]$Action = '',
    [string]$Clients = '',
    [string]$Launchers = '',
    [string]$LauncherLocations = '',
    [switch]$Silent,
    [switch]$Gui,
    [switch]$TrayOnly,
    [switch]$KeepData
)

$ErrorActionPreference = 'Stop'
$AppVersion   = '1.8'
$AppName    = 'AppArbiter'
$TaskName   = 'AppArbiterMonitor'
$InstallDir = $PSScriptRoot
$DataDir    = Join-Path $env:ProgramData 'AppArbiter'
$CatalogSrc = Join-Path $InstallDir 'clients.catalog.json'
# Дефолтный набор отслеживаемых клиентов задан ДВУМЯ списками по группам.
# Это список «кого мониторить» (activeClients), а не принадлежность к группе:
# группа каждого клиента берётся из его defaultGroup в clients.catalog.json.
$DefaultWorkActive     = @('ngate', 'iva', 'onyx', 'citrix')  # рабочая группа
$DefaultPersonalActive = @('happ', 'flclash', 'v2rayn')       # личный VPN (Happ, FlClash, v2rayN)
$DefaultActive = @($DefaultWorkActive + $DefaultPersonalActive)
$RuntimeFiles  = @('AppArbiter.ps1', 'TrayIcon.ps1', 'clients.catalog.json')
# Лаунчер копируется отдельно — в подпапку launchers\ (см. Copy-LauncherRuntime).
$LauncherScript = 'Start-WorkApp.ps1'

# Программы для ярлыков-лаунчеров (шаг 3). Citrix исключён: запуск из скачиваемых
# файлов, своя специфика, и без NGate до них не добраться.
$LauncherApps = @(
    @{ id = 'ngate'; label = 'NGate';       dir = 'C:\Program Files\Crypto Pro\NGate'; proc = 'ngateclient' },
    @{ id = 'iva';   label = 'IVA Connect'; dir = 'C:\Program Files\IVA Connect';      proc = 'IVA Connect' },
    @{ id = 'onyx';  label = 'Onyx';        dir = 'C:\Program Files\Onyx';             proc = 'Onyx' }
)

# ---------- вывод ----------
function Show-Title([string]$t) {
    Write-Host ''
    Write-Host ("=== {0} ===" -f $t) -ForegroundColor Cyan
}
function Show-Ok([string]$t)   { Write-Host ("  [ok] {0}" -f $t) -ForegroundColor Green }
function Show-Warn([string]$t) { Write-Host ("  [!] {0}" -f $t) -ForegroundColor Yellow }
function Show-Err([string]$t)  { Write-Host ("  [x] {0}" -f $t) -ForegroundColor Red }
function Show-Info([string]$t) { Write-Host ("  {0}" -f $t) }

# ---------- проверки ----------
function Test-Admin {
    $id = [System.Security.Principal.WindowsIdentity]::GetCurrent()
    $pr = New-Object System.Security.Principal.WindowsPrincipal($id)
    return $pr.IsInRole([System.Security.Principal.WindowsBuiltInRole]::Administrator)
}
function Assert-Admin([string]$act) {
    if (-not (Test-Admin)) {
        throw "Действие '$act' требует запуска от администратора. Откройте PowerShell 'От имени администратора'."
    }
}

# ---------- каталог и конфиг ----------
function Get-Catalog {
    if (-not (Test-Path $CatalogSrc)) { throw "Не найден каталог: $CatalogSrc" }
    return (Get-Content $CatalogSrc -Raw -Encoding UTF8 | ConvertFrom-Json).clients
}
function Get-ExistingConfig {
    $p = Join-Path $DataDir 'config.json'
    if (Test-Path $p) {
        try { return (Get-Content $p -Raw -Encoding UTF8 | ConvertFrom-Json) }
        catch { Show-Warn "Не удалось прочитать текущий config.json: $($_.Exception.Message)" }
    }
    return $null
}
function Get-ClientGroup($cat, [string]$id) {
    $c = $cat | Where-Object { $_.id -eq $id } | Select-Object -First 1
    if ($null -eq $c) { return 'personal' }
    if ($c.defaultGroup -eq 'work') { return 'work' }
    return 'personal'
}

# Разбор -Clients в выбор: @{ active; work; personal }
function Resolve-ClientParam([string]$spec, $cat) {
    $ids = @()
    if ($spec -eq 'default' -or $spec -eq '') { $ids = $DefaultActive }
    elseif ($spec -eq 'all') { $ids = @($cat | ForEach-Object { $_.id }) }
    else { $ids = @($spec -split ',' | ForEach-Object { $_.Trim() } | Where-Object { $_ }) }
    # только известные каталогу id
    $known = @($cat | ForEach-Object { $_.id })
    $ids = @($ids | Where-Object { $known -contains $_ } | Select-Object -Unique)
    $work = @($ids | Where-Object { (Get-ClientGroup $cat $_) -eq 'work' })
    $personal = @($ids | Where-Object { (Get-ClientGroup $cat $_) -eq 'personal' })
    return @{ active = $ids; work = $work; personal = $personal }
}

# ---------- выбор клиентов: GUI (CheckedListBox) ----------
function Select-ClientsGui($clients, [string]$title, [string[]]$preselect) {
    try {
        Add-Type -AssemblyName System.Windows.Forms -ErrorAction Stop
        Add-Type -AssemblyName System.Drawing -ErrorAction Stop
    } catch { return $null }
    $form = New-Object System.Windows.Forms.Form
    $form.Text = $title
    $form.StartPosition = 'CenterScreen'
    $form.FormBorderStyle = 'FixedDialog'
    $form.MaximizeBox = $false
    $form.MinimizeBox = $false
    $form.ClientSize = New-Object System.Drawing.Size(460, 420)
    $list = New-Object System.Windows.Forms.CheckedListBox
    $list.CheckOnClick = $true
    $list.Location = New-Object System.Drawing.Point(12, 12)
    $list.Size = New-Object System.Drawing.Size(436, 320)
    foreach ($c in $clients) {
        $label = "{0}  ({1})" -f $c.label, $c.id
        if ($c.confidence -and $c.confidence -ne 'verified') { $label += "  [уточнить]" }
        $idx = $list.Items.Add($label)
        if ($preselect -contains $c.id) { $list.SetItemChecked($idx, $true) }
    }
    $ok = New-Object System.Windows.Forms.Button
    $ok.Text = 'ОК'
    $ok.DialogResult = [System.Windows.Forms.DialogResult]::OK
    $ok.Location = New-Object System.Drawing.Point(280, 350)
    $cancel = New-Object System.Windows.Forms.Button
    $cancel.Text = 'Отмена'
    $cancel.DialogResult = [System.Windows.Forms.DialogResult]::Cancel
    $cancel.Location = New-Object System.Drawing.Point(360, 350)
    $hint = New-Object System.Windows.Forms.Label
    $hint.Text = 'Отметьте клиентов для мониторинга'
    $hint.Location = New-Object System.Drawing.Point(12, 355)
    $hint.Size = New-Object System.Drawing.Size(260, 20)
    $form.Controls.AddRange(@($list, $ok, $cancel, $hint))
    $form.AcceptButton = $ok
    $form.CancelButton = $cancel
    $res = $form.ShowDialog()
    if ($res -ne [System.Windows.Forms.DialogResult]::OK) { $form.Dispose(); return $null }
    $picked = @()
    for ($i = 0; $i -lt $list.Items.Count; $i++) {
        if ($list.GetItemChecked($i)) { $picked += $clients[$i].id }
    }
    $form.Dispose()
    return ,$picked
}

# ---------- выбор клиентов: консоль ----------
function Select-ClientsConsole($clients, [string]$title, [string[]]$preselect) {
    Show-Title $title
    for ($i = 0; $i -lt $clients.Count; $i++) {
        $mark = ' '
        if ($preselect -contains $clients[$i].id) { $mark = 'x' }
        $conf = ''
        if ($clients[$i].confidence -and $clients[$i].confidence -ne 'verified') { $conf = ' [уточнить]' }
        Show-Info ("[{0}] [{1}] {2} ({3}){4}" -f ($i + 1), $mark, $clients[$i].label, $clients[$i].id, $conf)
    }
    Show-Info "Введите номера через запятую, 'all', 'none' или Enter — оставить отмеченные [x]."
    $ans = Read-Host 'Выбор'
    if ($null -eq $ans) { $ans = '' }
    $ans = $ans.Trim()
    if ($ans -eq '') { return ,@($preselect) }
    if ($ans -eq 'all') { return ,@($clients | ForEach-Object { $_.id }) }
    if ($ans -eq 'none') { return ,@() }
    $picked = @()
    foreach ($n in ($ans -split ',')) {
        $k = 0
        if ([int]::TryParse($n.Trim(), [ref]$k)) {
            if ($k -ge 1 -and $k -le $clients.Count) { $picked += $clients[$k - 1].id }
        }
    }
    return ,@($picked | Select-Object -Unique)
}

function Select-Clients($clients, [string]$title, [string[]]$preselect, [bool]$useGui) {
    if ($useGui) {
        $g = Select-ClientsGui $clients $title $preselect
        if ($null -ne $g) { return ,$g }
        Show-Warn 'GUI недоступен — переключаюсь на консольный выбор.'
    }
    $c = Select-ClientsConsole $clients $title $preselect
    return ,$c
}

# Трёхшаговый интерактивный выбор (item 3): VPN-клиенты, рабочая группа, ярлыки-лаунчеры
function Resolve-InteractiveSelection($cat, [bool]$useGui) {
    $personalClients = @($cat | Where-Object { $_.defaultGroup -ne 'work' })
    $workClients = @($cat | Where-Object { $_.defaultGroup -eq 'work' })
    $defPersonal = @($DefaultActive | Where-Object { (Get-ClientGroup $cat $_) -eq 'personal' })
    $defWork = @($workClients | ForEach-Object { $_.id })

    Show-Title 'Шаг 1 из 3 — VPN-клиенты (личная группа)'
    Show-Info 'Какие VPN/прокси-клиенты мониторить. Общие ядра (xray/sing-box/mihomo) различаются по пути/родителю.'
    $personal = Select-Clients $personalClients 'Личная группа — VPN-клиенты' $defPersonal $useGui

    Show-Title 'Шаг 2 из 3 — рабочая группа (NGate, IVA, Onyx, Citrix)'
    Show-Info 'По умолчанию выбраны все. Можно выбрать отдельные или ничего (свой конфиг загрузите позже).'
    $work = Select-Clients $workClients 'Рабочая группа' $defWork $useGui

    $launchers = Resolve-LauncherSelection $useGui

    $active = @(@($personal) + @($work) | Select-Object -Unique)
    return @{ active = $active; work = @($work); personal = @($personal); launchers = $launchers }
}

# Сборка config.json (сохраняет learnedRules/clientOverrides/grace)
function Build-Config($selection, $existing) {
    $grace = 10
    $overrides = @{}
    $learned = @()
    if ($null -ne $existing) {
        if ($existing.PSObject.Properties.Name -contains 'startupGraceSec') { $grace = [int]$existing.startupGraceSec }
        elseif ($existing.PSObject.Properties.Name -contains 'StartupGraceSec') { $grace = [int]$existing.StartupGraceSec }
        if ($existing.PSObject.Properties.Name -contains 'clientOverrides' -and $existing.clientOverrides) { $overrides = $existing.clientOverrides }
        if ($existing.PSObject.Properties.Name -contains 'learnedRules' -and $existing.learnedRules) { $learned = @($existing.learnedRules) }
    }
    $groups = @(
        @{ id = 'work'; label = 'Рабочие'; members = @($selection.work) },
        @{ id = 'personal'; label = 'Личные'; members = @($selection.personal) }
    )
    return [ordered]@{
        schemaVersion   = 1
        startupGraceSec = $grace
        activeClients   = @($selection.active)
        groups          = $groups
        clientOverrides = $overrides
        learnedRules    = $learned
    }
}
function Save-Config($cfg) {
    if (-not (Test-Path $DataDir)) { New-Item -Path $DataDir -ItemType Directory -Force | Out-Null }
    $p = Join-Path $DataDir 'config.json'
    $cfg | ConvertTo-Json -Depth 12 | Set-Content -Path $p -Encoding UTF8
    Show-Ok "config.json записан: $p (активных клиентов: $(@($cfg.activeClients).Count))"
}

# ---------- процессы / задача / ярлык ----------
function Stop-MonitorProcesses {
    Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" -ErrorAction SilentlyContinue |
        Where-Object { $_.ProcessId -ne $PID -and $_.CommandLine -like '*AppArbiter.ps1*' } |
        ForEach-Object {
            Show-Info ("Останавливаю монитор PID {0}" -f $_.ProcessId)
            Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue
        }
}
function Stop-TrayProcesses {
    Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" -ErrorAction SilentlyContinue |
        Where-Object { $_.ProcessId -ne $PID -and $_.CommandLine -like '*TrayIcon.ps1*' } |
        ForEach-Object {
            Show-Info ("Останавливаю трей PID {0}" -f $_.ProcessId)
            Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue
        }
}
function Set-DataAcl {
    if (-not (Test-Path $DataDir)) { New-Item -Path $DataDir -ItemType Directory -Force | Out-Null }
    try {
        $usersSid = New-Object System.Security.Principal.SecurityIdentifier(
            [System.Security.Principal.WellKnownSidType]::BuiltinUsersSid, $null)
        $acl = Get-Acl $DataDir
        $rule = New-Object System.Security.AccessControl.FileSystemAccessRule(
            $usersSid, 'Modify', 'ContainerInherit,ObjectInherit', 'None', 'Allow')
        $acl.AddAccessRule($rule)
        Set-Acl -Path $DataDir -AclObject $acl
        Show-Ok "ACL: Users modify на $DataDir"
    } catch { Show-Warn "Не удалось выдать ACL: $($_.Exception.Message)" }
}
function Copy-RuntimeFiles {
    foreach ($f in $RuntimeFiles) {
        $src = Join-Path $InstallDir $f
        if (-not (Test-Path $src)) { throw "Не найден файл: $src. Положите установщик рядом с файлами приложения." }
        Copy-Item $src (Join-Path $DataDir $f) -Force
    }
    Show-Ok "Файлы скопированы в $DataDir"
}
function Register-MonitorTask {
    $destScript = Join-Path $DataDir 'AppArbiter.ps1'
    $action = New-ScheduledTaskAction -Execute 'powershell.exe' `
        -Argument "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$destScript`""
    $trigger = New-ScheduledTaskTrigger -AtLogOn -User "$env:USERDOMAIN\$env:USERNAME"
    $principal = New-ScheduledTaskPrincipal -UserId "$env:USERDOMAIN\$env:USERNAME" `
        -LogonType Interactive -RunLevel Highest
    $settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries `
        -ExecutionTimeLimit ([TimeSpan]::Zero) -RestartCount 3 -RestartInterval (New-TimeSpan -Minutes 1)
    Register-ScheduledTask -TaskName $TaskName -Action $action -Trigger $trigger `
        -Principal $principal -Settings $settings -Force | Out-Null
    Show-Ok "Задача '$TaskName' зарегистрирована (RunLevel Highest)"
}
function New-TrayShortcut {
    param([string]$Dir = $DataDir)
    $trayScript = Join-Path $Dir 'TrayIcon.ps1'
    $startupDir = [Environment]::GetFolderPath('Startup')
    $lnkPath = Join-Path $startupDir "$AppName Tray.lnk"
    $ws = New-Object -ComObject WScript.Shell
    $lnk = $ws.CreateShortcut($lnkPath)
    $lnk.TargetPath = "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe"
    $lnk.Arguments = "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$trayScript`""
    $lnk.WorkingDirectory = $Dir
    $lnk.WindowStyle = 7
    $lnk.Description = "$AppName — tray icon"
    $lnk.Save()
    Show-Ok "Ярлык трея: $lnkPath"
}
function Start-TrayNow {
    param([string]$Dir = $DataDir)
    $trayScript = Join-Path $Dir 'TrayIcon.ps1'
    Start-Process -FilePath 'powershell.exe' `
        -ArgumentList "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$trayScript`"" | Out-Null
    Show-Ok 'Трей запущен'
}

# ---------- ярлыки-лаунчеры (шаг 3) ----------
# Костыль против VPN на роутере: на ПК нет процесса/адаптера/маршрута, монитор слеп.
# Лаунчер спрашивает 3 внешних сервиса о стране выходного IP перед запуском.
$LauncherExplanation = @(
    'Что это: ярлыки, которые перед запуском спрашивают 3 внешних сервиса,',
    'в какой стране выходной IP, и запускают программу только при RU.',
    '',
    'Защищает: от запуска рабочего ПО, когда VPN на роутере УЖЕ включён.',
    'Не защищает: VPN включили во время работы; запуск в обход ярлыка',
    '(старый ярлык, прямой exe, автозапуск); VPN с российским выходом;',
    'split-routing на роутере (часть трафика идёт мимо туннеля).',
    '',
    'Если сервисы не ответили или вернули разные страны — спросит,',
    'проверили ли вы вручную, что VPN на роутере выключен.'
)
$LauncherScheme = @(
    'Ярлык -> 3 сервиса: страна выходного IP?',
    '   RU                 -> окно "Регион RU" 3 с -> запуск',
    '   не RU              -> стоп + "Всё равно запустить"',
    '   нет ответа/разные  -> вопрос: проверьте VPN вручную'
)
$LauncherOldWarn = 'Прежние ярлыки и прямой запуск exe обходят проверку. Старые ярлыки не удаляются.'
$LauncherTaskbarNote = 'Панель задач не предлагается: Windows не даёт закрепить ярлык программно.'

function Get-LauncherApp([string]$id) {
    return ($LauncherApps | Where-Object { $_.id -eq $id } | Select-Object -First 1)
}
function Find-LauncherExe($app) {
    if (-not (Test-Path $app.dir)) { return $null }
    $found = Get-ChildItem -Path $app.dir -Filter ($app.proc + '.exe') -Recurse -File -ErrorAction SilentlyContinue |
        Select-Object -First 1
    if ($null -eq $found) { return $null }
    return $found.FullName
}
function Get-LauncherShortcutDir([string]$location) {
    if ($location -eq 'startmenu') {
        $programs = [Environment]::GetFolderPath('Programs')
        if (-not $programs) { return $null }
        return (Join-Path $programs 'AppArbiter')
    }
    return [Environment]::GetFolderPath('Desktop')
}
function Show-LauncherStepText {
    Show-Title 'Шаг 3 из 3 — ярлыки с проверкой страны выходного IP (необязательно)'
    foreach ($line in $LauncherExplanation) { Show-Info $line }
    Write-Host ''
    foreach ($line in $LauncherScheme) { Show-Info $line }
    Write-Host ''
    Show-Warn $LauncherOldWarn
    Show-Info $LauncherTaskbarNote
    Write-Host ''
}

function Select-LaunchersGui {
    try {
        Add-Type -AssemblyName System.Windows.Forms -ErrorAction Stop
        Add-Type -AssemblyName System.Drawing -ErrorAction Stop
    } catch { return $null }

    $form = New-Object System.Windows.Forms.Form
    $form.Text = 'AppArbiter — шаг 3 из 3: ярлыки с проверкой VPN'
    $form.StartPosition = 'CenterScreen'
    $form.FormBorderStyle = 'FixedDialog'
    $form.MaximizeBox = $false
    $form.MinimizeBox = $false
    $form.TopMost = $true

    $title = New-Object System.Windows.Forms.Label
    $title.Text = 'Шаг 3 из 3 — ярлыки с проверкой страны выходного IP'
    $title.Font = New-Object System.Drawing.Font('Segoe UI', 11, [System.Drawing.FontStyle]::Bold)
    $title.Location = New-Object System.Drawing.Point(12, 12)
    $title.Size = New-Object System.Drawing.Size(660, 24)

    $expl = New-Object System.Windows.Forms.Label
    $expl.Text = ($LauncherExplanation -join "`r`n")
    $expl.Location = New-Object System.Drawing.Point(12, 42)
    $expl.Size = New-Object System.Drawing.Size(660, 150)

    $scheme = New-Object System.Windows.Forms.Label
    $scheme.Text = ($LauncherScheme -join "`r`n")
    $scheme.Font = New-Object System.Drawing.Font('Consolas', 9)
    $scheme.Location = New-Object System.Drawing.Point(12, 196)
    $scheme.Size = New-Object System.Drawing.Size(660, 72)

    $warn = New-Object System.Windows.Forms.Label
    $warn.Text = $LauncherOldWarn
    $warn.ForeColor = [System.Drawing.Color]::DarkRed
    $warn.Location = New-Object System.Drawing.Point(12, 272)
    $warn.Size = New-Object System.Drawing.Size(660, 32)

    $lbl = New-Object System.Windows.Forms.Label
    $lbl.Text = 'Программы (по умолчанию ничего не выбрано):'
    $lbl.Location = New-Object System.Drawing.Point(12, 308)
    $lbl.Size = New-Object System.Drawing.Size(660, 18)

    $list = New-Object System.Windows.Forms.CheckedListBox
    $list.CheckOnClick = $true
    $list.Location = New-Object System.Drawing.Point(12, 330)
    $list.Size = New-Object System.Drawing.Size(660, 76)
    foreach ($a in $LauncherApps) {
        $mark = ''
        if (-not (Test-Path $a.dir)) { $mark = '   [папка не найдена]' }
        [void]$list.Items.Add(('{0}  —  {1}{2}' -f $a.label, $a.dir, $mark))
    }

    $cbDesktop = New-Object System.Windows.Forms.CheckBox
    $cbDesktop.Text = 'Рабочий стол'
    $cbDesktop.Checked = $true
    $cbDesktop.Location = New-Object System.Drawing.Point(12, 414)
    $cbDesktop.Size = New-Object System.Drawing.Size(180, 22)

    $cbMenu = New-Object System.Windows.Forms.CheckBox
    $cbMenu.Text = 'Меню Пуск'
    $cbMenu.Checked = $false
    $cbMenu.Location = New-Object System.Drawing.Point(200, 414)
    $cbMenu.Size = New-Object System.Drawing.Size(180, 22)

    $note = New-Object System.Windows.Forms.Label
    $note.Text = $LauncherTaskbarNote
    $note.ForeColor = [System.Drawing.Color]::DimGray
    $note.Location = New-Object System.Drawing.Point(12, 440)
    $note.Size = New-Object System.Drawing.Size(660, 18)

    $ok = New-Object System.Windows.Forms.Button
    $ok.Text = 'Создать выбранные'
    $ok.Location = New-Object System.Drawing.Point(390, 466)
    $ok.Size = New-Object System.Drawing.Size(150, 30)
    $ok.DialogResult = [System.Windows.Forms.DialogResult]::OK
    $skip = New-Object System.Windows.Forms.Button
    $skip.Text = 'Пропустить'
    $skip.Location = New-Object System.Drawing.Point(550, 466)
    $skip.Size = New-Object System.Drawing.Size(120, 30)
    $skip.DialogResult = [System.Windows.Forms.DialogResult]::Cancel

    $form.Controls.AddRange(@($title, $expl, $scheme, $warn, $lbl, $list, $cbDesktop, $cbMenu, $note, $ok, $skip))
    $form.AcceptButton = $ok
    $form.CancelButton = $skip
    $form.ClientSize = New-Object System.Drawing.Size(684, 508)

    $res = $form.ShowDialog()
    $apps = @()
    $locations = @()
    if ($res -eq [System.Windows.Forms.DialogResult]::OK) {
        for ($i = 0; $i -lt $list.Items.Count; $i++) {
            if ($list.GetItemChecked($i)) { $apps += $LauncherApps[$i].id }
        }
        if ($cbDesktop.Checked) { $locations += 'desktop' }
        if ($cbMenu.Checked) { $locations += 'startmenu' }
    }
    $form.Dispose()
    return @{ apps = @($apps); locations = @($locations) }
}

function Select-LaunchersConsole {
    Show-LauncherStepText
    Show-Info 'Программы (по умолчанию ничего не выбрано):'
    for ($i = 0; $i -lt $LauncherApps.Count; $i++) {
        $a = $LauncherApps[$i]
        $mark = ''
        if (-not (Test-Path $a.dir)) { $mark = '  [папка не найдена]' }
        Show-Info ("  {0}. {1}  —  {2}{3}" -f ($i + 1), $a.label, $a.dir, $mark)
    }
    $ans = Read-Host 'Номера через запятую (Enter — пропустить шаг)'
    if ($null -eq $ans) { $ans = '' }
    $apps = @()
    foreach ($part in ($ans -split ',')) {
        $n = 0
        if ([int]::TryParse($part.Trim(), [ref]$n)) {
            if ($n -ge 1 -and $n -le $LauncherApps.Count) { $apps += $LauncherApps[$n - 1].id }
        }
    }
    $apps = @($apps | Select-Object -Unique)
    $locations = @()
    if ($apps.Count -gt 0) {
        Show-Info 'Куда положить ярлыки: 1 — рабочий стол (по умолчанию), 2 — рабочий стол + меню Пуск, 3 — только меню Пуск'
        $l = Read-Host 'Выбор [1]'
        if ($null -eq $l) { $l = '' }
        switch ($l.Trim()) {
            '2' { $locations = @('desktop', 'startmenu') }
            '3' { $locations = @('startmenu') }
            default { $locations = @('desktop') }
        }
    }
    return @{ apps = $apps; locations = $locations }
}

function Resolve-LauncherSelection([bool]$useGui) {
    if ($useGui) {
        $g = Select-LaunchersGui
        if ($null -ne $g) { return $g }
        Show-Warn 'GUI недоступен — переключаюсь на консольный выбор.'
    }
    return Select-LaunchersConsole
}

# Тихий режим: -Launchers ''|none|all|id,id  и  -LauncherLocations ''|none|desktop|startmenu|desktop,startmenu
function Resolve-LauncherParam([string]$spec, [string]$locSpec) {
    $known = @($LauncherApps | ForEach-Object { $_.id })
    $apps = @()
    $s = $spec.Trim().ToLowerInvariant()
    if ($s -eq '' -or $s -eq 'none') { $apps = @() }
    elseif ($s -eq 'all') { $apps = $known }
    else {
        foreach ($id in ($s -split ',' | ForEach-Object { $_.Trim() } | Where-Object { $_ })) {
            if ($known -notcontains $id) {
                Show-Err "Неизвестная программа для ярлыка: '$id'. Допустимо: $($known -join ', '), all, none."
                exit 1
            }
            $apps += $id
        }
    }
    $locations = @()
    if ($apps.Count -gt 0) {
        $l = $locSpec.Trim().ToLowerInvariant()
        if ($l -eq 'none') { $locations = @() }
        elseif ($l -eq '') { $locations = @('desktop') }
        else {
            foreach ($loc in ($l -split ',' | ForEach-Object { $_.Trim() } | Where-Object { $_ })) {
                if (@('desktop', 'startmenu') -notcontains $loc) {
                    Show-Err "Неизвестное место ярлыка: '$loc'. Допустимо: desktop, startmenu, none."
                    exit 1
                }
                $locations += $loc
            }
        }
    }
    return @{ apps = @($apps | Select-Object -Unique); locations = @($locations | Select-Object -Unique) }
}

function Copy-LauncherRuntime {
    $src = Join-Path $InstallDir $LauncherScript
    if (-not (Test-Path $src)) {
        Show-Warn "Нет $LauncherScript рядом с установщиком — ярлыки-лаунчеры работать не будут."
        return
    }
    $dst = Join-Path $DataDir 'launchers'
    New-Item -Path $dst -ItemType Directory -Force | Out-Null
    Copy-Item $src (Join-Path $dst $LauncherScript) -Force
    Show-Ok "Лаунчер: $(Join-Path $dst $LauncherScript)"
}

function New-LauncherShortcut($entry, [string]$location, [string]$scriptPath) {
    $dir = Get-LauncherShortcutDir $location
    if (-not $dir) { Show-Warn "Не удалось определить папку для '$location' — ярлык не создан."; return $false }
    New-Item -Path $dir -ItemType Directory -Force | Out-Null
    $lnkPath = Join-Path $dir ($entry.label + ' (проверка VPN).lnk')
    $ws = New-Object -ComObject WScript.Shell
    $lnk = $ws.CreateShortcut($lnkPath)
    $lnk.TargetPath = "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe"
    $lnk.Arguments = '-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "' + $scriptPath + '" -App ' + $entry.id
    $lnk.WorkingDirectory = (Split-Path $entry.exePath -Parent)
    $lnk.IconLocation = $entry.exePath + ',0'
    $lnk.WindowStyle = 7
    $lnk.Description = 'AppArbiter: проверка страны выходного IP перед запуском ' + $entry.label
    $lnk.Save()
    Show-Ok "Ярлык: $lnkPath"
    return $true
}

function Install-Launchers($sel) {
    $ids = @()
    if ($null -ne $sel -and $sel.apps) { $ids = @($sel.apps) }
    if ($ids.Count -eq 0) { Show-Info 'Шаг 3: ярлыки-лаунчеры не создавались.'; return }
    $locations = @()
    if ($sel.locations) { $locations = @($sel.locations) }
    if ($locations.Count -eq 0) {
        Show-Warn 'Шаг 3: программы выбраны, но места ярлыков не выбраны — ярлыки не созданы.'
        return
    }

    $entries = @()
    foreach ($id in $ids) {
        $a = Get-LauncherApp $id
        if ($null -eq $a) { Show-Warn "Неизвестная программа '$id' — пропускаю."; continue }
        $exe = Find-LauncherExe $a
        if ($null -eq $exe) {
            Show-Warn ("Не найден {0}.exe в {1} — пропускаю {2}." -f $a.proc, $a.dir, $a.label)
            continue
        }
        $entries += @{ id = $a.id; label = $a.label; exePath = $exe }
        Show-Ok ("{0}: {1}" -f $a.label, $exe)
    }
    if ($entries.Count -eq 0) { Show-Warn 'Ни один exe не найден — launchers.json и ярлыки не созданы.'; return }

    $cfgPath = Join-Path $DataDir 'launchers.json'
    @{ version = 1; apps = $entries } | ConvertTo-Json -Depth 6 | Set-Content -Path $cfgPath -Encoding UTF8
    Show-Ok "Конфиг лаунчеров: $cfgPath"

    $scriptPath = Join-Path (Join-Path $DataDir 'launchers') $LauncherScript
    $n = 0
    foreach ($e in $entries) {
        foreach ($loc in $locations) {
            if (New-LauncherShortcut $e $loc $scriptPath) { $n++ }
        }
    }
    Show-Ok "Создано ярлыков: $n"
    Show-Warn $LauncherOldWarn
}

function Remove-LauncherShortcuts {
    $labels = @()
    $cfgPath = Join-Path $DataDir 'launchers.json'
    if (Test-Path $cfgPath) {
        try {
            $cfg = Get-Content $cfgPath -Raw -Encoding UTF8 | ConvertFrom-Json
            if ($cfg.PSObject.Properties.Name -contains 'apps') {
                foreach ($a in @($cfg.apps)) { $labels += [string]$a.label }
            }
        } catch { Show-Warn "Не удалось прочитать launchers.json: $($_.Exception.Message)" }
    }
    # Конфиг мог быть удалён раньше — снимаем по известному списку программ.
    if ($labels.Count -eq 0) { $labels = @($LauncherApps | ForEach-Object { $_.label }) }
    foreach ($loc in @('desktop', 'startmenu')) {
        $dir = Get-LauncherShortcutDir $loc
        if (-not $dir -or -not (Test-Path $dir)) { continue }
        foreach ($label in $labels) {
            $lnk = Join-Path $dir ($label + ' (проверка VPN).lnk')
            if (Test-Path $lnk) { Remove-Item $lnk -Force; Show-Ok "Удалён ярлык: $lnk" }
        }
    }
    $menuDir = Get-LauncherShortcutDir 'startmenu'
    if ($menuDir -and (Test-Path $menuDir)) {
        $left = @(Get-ChildItem $menuDir -Force -ErrorAction SilentlyContinue)
        if ($left.Count -eq 0) { Remove-Item $menuDir -Force; Show-Ok "Удалена пустая папка: $menuDir" }
    }
}

# ---------- действия ----------
function Invoke-Install {
    Show-Title 'Установка AppArbiter'
    if ($TrayOnly) {
        # только трей: ярлык на исходный TrayIcon.ps1, без админа и копирования в ProgramData
        $traySrc = Join-Path $InstallDir 'TrayIcon.ps1'
        if (-not (Test-Path $traySrc)) { throw "Не найден $traySrc. Положите Install-Tray.ps1 рядом с TrayIcon.ps1." }
        New-TrayShortcut $InstallDir
        Start-TrayNow $InstallDir
        Show-Ok 'Готово (только трей). Трей запустится автоматически при следующем входе.'
        return
    }
    Assert-Admin 'Install'
    $cat = Get-Catalog
    # выбор клиентов
    $selection = $null
    $launcherSel = $null
    if ($Clients -ne '') {
        $selection = Resolve-ClientParam $Clients $cat
        $launcherSel = Resolve-LauncherParam $Launchers $LauncherLocations
        Show-Info ("Набор клиентов: {0}" -f ($selection.active -join ', '))
    } elseif ($Silent) {
        $selection = Resolve-ClientParam 'default' $cat
        $launcherSel = Resolve-LauncherParam $Launchers $LauncherLocations
    } else {
        $useGui = $true
        if ($Gui) { $useGui = $true }
        $selection = Resolve-InteractiveSelection $cat $useGui
        $launcherSel = $selection.launchers
    }
    if (@($selection.active).Count -eq 0) {
        Show-Warn 'Не выбрано ни одного клиента. Установка продолжится; конфиг можно дозагрузить позже (Configure).'
    }
    if ($Clients -eq 'all' -or (@($selection.active).Count -gt 15)) {
        Show-Warn 'Выбрано много клиентов: общие ядра (xray/sing-box/mihomo) могут совпадать по имени. Неопознанные процессы сначала убиваются, затем трей спросит решение.'
    }

    Stop-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue
    Stop-MonitorProcesses
    Start-Sleep -Milliseconds 500
    Set-DataAcl
    Copy-RuntimeFiles
    $existing = Get-ExistingConfig
    $cfg = Build-Config $selection $existing
    Save-Config $cfg
    Register-MonitorTask
    Copy-LauncherRuntime
    Install-Launchers $launcherSel
    New-TrayShortcut
    Start-ScheduledTask -TaskName $TaskName
    Start-Sleep -Seconds 3
    $state = (Get-ScheduledTask -TaskName $TaskName).State
    Show-Info "Состояние задачи: $state"
    if ($state -ne 'Running') {
        Show-Warn 'Задача не запущена. Диагностика:'
        Get-ScheduledTaskInfo -TaskName $TaskName | Format-List | Out-String | Write-Host
    } else {
        Show-Ok 'AppArbiter активен.'
    }
    if (-not $Silent) { Start-TrayNow }
    Show-Info "Конфиг: $(Join-Path $DataDir 'config.json')"
    Show-Info "Логи:   $(Join-Path $DataDir 'monitor.log'), stats.log, tray.log, launcher.log"
}

function Invoke-Uninstall {
    Assert-Admin 'Uninstall'
    Show-Title 'Удаление AppArbiter'
    if (-not $Silent) {
        $ans = Read-Host 'Удалить задачу, ярлык и процессы AppArbiter? (y/N)'
        if ($ans -notmatch '^(y|yes|д|да)$') { Show-Info 'Отменено.'; return }
    }
    Stop-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue
    Unregister-ScheduledTask -TaskName $TaskName -Confirm:$false -ErrorAction SilentlyContinue
    Stop-MonitorProcesses
    Stop-TrayProcesses
    $lnk = Join-Path ([Environment]::GetFolderPath('Startup')) "$AppName Tray.lnk"
    if (Test-Path $lnk) { Remove-Item $lnk -Force; Show-Ok 'Ярлык трея удалён' }
    Remove-LauncherShortcuts
    $keep = $KeepData
    if (-not $Silent -and -not $KeepData) {
        $k = Read-Host 'Сохранить конфиг и логи (config.json, *.log)? (y/N)'
        if ($k -match '^(y|yes|д|да)$') { $keep = $true }
    }
    if (Test-Path $DataDir) {
        if ($keep) {
            foreach ($f in $RuntimeFiles) {
                $p = Join-Path $DataDir $f
                if (Test-Path $p) { Remove-Item $p -Force }
            }
            $launcherDir = Join-Path $DataDir 'launchers'
            if (Test-Path $launcherDir) { Remove-Item $launcherDir -Recurse -Force }
            Show-Ok "Скрипты удалены; конфиг и логи сохранены в $DataDir"
        } else {
            Remove-Item $DataDir -Recurse -Force
            Show-Ok "Папка удалена: $DataDir"
        }
    }
    Show-Ok 'Удаление завершено.'
    Show-Info "Исходную папку установщика ($InstallDir) можно удалить вручную."
}

function Invoke-Update {
    Assert-Admin 'Update'
    Show-Title 'Обновление AppArbiter'
    Stop-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue
    Stop-MonitorProcesses
    Stop-TrayProcesses
    Start-Sleep -Milliseconds 500
    Set-DataAcl
    Copy-RuntimeFiles
    Copy-LauncherRuntime
    Show-Ok 'Файлы обновлены; config.json сохранён'
    Register-MonitorTask
    Start-ScheduledTask -TaskName $TaskName
    New-TrayShortcut
    if (-not $Silent) { Start-TrayNow }
    Show-Ok 'Обновление завершено, монитор перезапущен.'
}

function Invoke-Status {
    Show-Title 'Состояние AppArbiter'
    $task = Get-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue
    if ($task) { Show-Info "Задача '$TaskName': $($task.State)" } else { Show-Warn "Задача '$TaskName' не зарегистрирована" }
    $mon = @(Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" -ErrorAction SilentlyContinue |
        Where-Object { $_.CommandLine -like '*AppArbiter.ps1*' })
    $tray = @(Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" -ErrorAction SilentlyContinue |
        Where-Object { $_.CommandLine -like '*TrayIcon.ps1*' })
    Show-Info "Процессы монитора: $($mon.Count); трея: $($tray.Count)"
    $cfg = Get-ExistingConfig
    if ($cfg) {
        $active = @()
        if ($cfg.PSObject.Properties.Name -contains 'activeClients') { $active = @($cfg.activeClients) }
        Show-Info "Активные клиенты ($($active.Count)): $($active -join ', ')"
        if ($active.Count -gt 0 -and (Test-Path $CatalogSrc)) {
            $cat = Get-Catalog
            $svc = @($cat | Where-Object { $active -contains $_.id -and $_.service })
            foreach ($s in $svc) {
                $st = (Get-Service -Name $s.service -ErrorAction SilentlyContinue)
                if ($st) { Show-Info ("служба {0}: {1}" -f $s.service, $st.Status) }
                else { Show-Info ("служба {0}: не установлена" -f $s.service) }
            }
        }
    } else { Show-Warn 'config.json не найден' }
    $lcfg = Join-Path $DataDir 'launchers.json'
    if (Test-Path $lcfg) {
        try {
            $lj = Get-Content $lcfg -Raw -Encoding UTF8 | ConvertFrom-Json
            $lapps = @()
            if ($lj.PSObject.Properties.Name -contains 'apps') { $lapps = @($lj.apps) }
            Show-Info "Ярлыки-лаунчеры ($($lapps.Count)): $(($lapps | ForEach-Object { $_.label }) -join ', ')"
        } catch { Show-Warn "Не удалось прочитать launchers.json: $($_.Exception.Message)" }
    } else { Show-Info 'Ярлыки-лаунчеры: не настроены' }
    Show-Info "Папка данных: $DataDir"
    Show-Info "Логи: monitor.log, stats.log, tray.log, launcher.log"
}

function Invoke-Configure {
    Assert-Admin 'Configure'
    Show-Title 'Настройка клиентов'
    $cat = Get-Catalog
    $existing = Get-ExistingConfig
    $selection = $null
    if ($Clients -ne '') {
        $selection = Resolve-ClientParam $Clients $cat
    } elseif ($Silent) {
        $selection = Resolve-ClientParam 'default' $cat
    } else {
        $pre = @()
        if ($existing -and $existing.PSObject.Properties.Name -contains 'activeClients') { $pre = @($existing.activeClients) }
        $personalClients = @($cat | Where-Object { $_.defaultGroup -ne 'work' })
        $workClients = @($cat | Where-Object { $_.defaultGroup -eq 'work' })
        $prePersonal = @($pre | Where-Object { (Get-ClientGroup $cat $_) -eq 'personal' })
        $preWork = @($pre | Where-Object { (Get-ClientGroup $cat $_) -eq 'work' })
        $personal = Select-Clients $personalClients 'Личная группа — VPN-клиенты' $prePersonal $true
        $work = Select-Clients $workClients 'Рабочая группа' $preWork $true
        $selection = @{ active = @(@($personal) + @($work) | Select-Object -Unique); work = @($work); personal = @($personal) }
    }
    $cfg = Build-Config $selection $existing
    Save-Config $cfg
    if (Get-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue) {
        Stop-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue
        Stop-MonitorProcesses
        Start-Sleep -Milliseconds 500
        Start-ScheduledTask -TaskName $TaskName
        Show-Ok 'Монитор перезапущен с новым набором клиентов.'
    } else { Show-Warn 'Задача не зарегистрирована — запустите Install.' }
}

# ---------- меню ----------
function Show-Menu {
    Write-Host ''
    Write-Host ("  {0} {1} — единый установщик" -f $AppName, $AppVersion) -ForegroundColor Cyan
    Write-Host '  ----------------------------------------'
    Write-Host '  [1] Install    — установить (клиенты + ярлыки с проверкой VPN)' -ForegroundColor Green
    Write-Host '  [2] Update     — обновить файлы, перезапустить'
    Write-Host '  [3] Configure  — выбрать отслеживаемых клиентов'
    Write-Host '  [4] Status     — состояние задачи/процессов/служб'
    Write-Host '  [5] Uninstall  — удалить' -ForegroundColor Yellow
    Write-Host '  [0] Выход'
    Write-Host ''
    $c = Read-Host 'Выберите действие'
    switch ($c) {
        '1' { Invoke-Install }
        '2' { Invoke-Update }
        '3' { Invoke-Configure }
        '4' { Invoke-Status }
        '5' { Invoke-Uninstall }
        '0' { Show-Info 'Выход.' }
        default { Show-Warn 'Неизвестный пункт.' }
    }
}

# ---------- вход ----------
try {
    if ($Action -eq '') {
        if ($Silent) { throw 'Для -Silent укажите -Action.' }
        Show-Menu
    } else {
        switch ($Action) {
            'Install'   { Invoke-Install }
            'Uninstall' { Invoke-Uninstall }
            'Update'    { Invoke-Update }
            'Status'    { Invoke-Status }
            'Configure' { Invoke-Configure }
        }
    }
} catch {
    Show-Err $_.Exception.Message
    exit 1
}