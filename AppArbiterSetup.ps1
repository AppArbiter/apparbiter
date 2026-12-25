#Requires -Version 5.0
<#
    AppArbiterSetup.ps1 — единая точка входа (PowerShell 5.1, UTF-8 BOM).
    Действия: Install / Uninstall / Update / Status / Validate / Configure.
    Без параметров — интерактивное меню. Install/Uninstall/Update/Configure требуют админа.
    Пример тихой установки: AppArbiterSetup.ps1 -Action Install -Clients default -Silent
    Пример с ярлыками-лаунчерами: AppArbiterSetup.ps1 -Action Install -Clients default -Silent -Launchers all -LauncherLocations desktop,startmenu

    Пример только ярлыков: AppArbiterSetup.ps1 -Action Install -Silent -Components launcher -Launchers all

    Интерактивная установка начинается с экрана-знакомства и выбора состава:
    -Components all (сторож процессов + проверка страны), guard (только сторож),
    launcher (только ярлыки с проверкой страны выходного IP перед запуском рабочего ПО).
#>
param(
    [ValidateSet('', 'Install', 'Uninstall', 'Update', 'Status', 'Configure', 'Validate')]
    [string]$Action = '',
    [switch]$Json,
    [string]$Clients = '',
    [string]$Launchers = '',
    [string]$LauncherLocations = '',
    [ValidateSet('', 'all', 'guard', 'launcher')]
    [string]$Components = '',
    [switch]$Silent,
    [switch]$TrayOnly,
    [switch]$KeepData,
    [ValidateSet('', 'none', 'happ', 'incy')]
    [string]$PersonalGuard = '',
    [ValidateSet('', 'tcp', 'ping', 'http')]
    [string]$GuardMethod = '',
    [string]$GuardHost = '',
    [int]$GuardPort = 443,
    [string]$GuardUrl = '',
    [switch]$KeepServiceStartup
)

$ErrorActionPreference = 'Stop'
$AppVersion   = '1.20.96'
$AppName    = 'AppArbiter'
$TaskName   = 'AppArbiterMonitor'
$InstallDir = $PSScriptRoot
# Папка данных инициализируется внутри try (находка 44): при пустом ProgramData
# (урезанное окружение, планировщик) не должно быть неформатированной ошибки.
$DataDir = ''
# Лог установщика (74): ход шагов и все сообщения видны и после закрытия консоли.
# В системах без ProgramData (харнессы на Linux) лог отключён.
$InstallLogFile = ''
$CatalogSrc = Join-Path $InstallDir 'clients.catalog.json'
# Дефолтный набор отслеживаемых клиентов задан ДВУМЯ списками по группам.
# Это список «кого мониторить» (activeClients), а не принадлежность к группе:
# группа каждого клиента берётся из его defaultGroup в clients.catalog.json.
$DefaultWorkActive     = @('ngate', 'iva', 'onyx', 'citrix')  # рабочая группа
$DefaultPersonalActive = @('happ')                            # личный VPN: по умолчанию только Happ
$DefaultActive = @($DefaultWorkActive + $DefaultPersonalActive)
# Единая схема ACL (находка 29): список защищаемых скриптов, правила Users на папку
# данных и функции защиты — в AppArbiter.Acl.ps1, общем для установщика и монитора.
. (Join-Path $InstallDir 'AppArbiter.Acl.ps1')
$RuntimeFiles  = @($script:ArbRuntimeFiles)
# Лаунчер копируется отдельно — в подпапку launchers\ (см. Copy-LauncherRuntime).
$LauncherScript = $script:ArbLauncherScript

# Программы для ярлыков-лаунчеров (шаг 3). Citrix исключён: запуск из скачиваемых
# файлов, своя специфика, и без NGate до них не добраться.
$LauncherApps = @(
    @{ id = 'ngate'; label = 'NGate';       dir = 'C:\Program Files\Crypto Pro\NGate'; proc = 'ngateclient' },
    @{ id = 'iva';   label = 'IVA Connect'; dir = 'C:\Program Files\IVA Connect';      proc = 'IVA Connect' },
    @{ id = 'onyx';  label = 'Onyx';        dir = 'C:\Program Files\Onyx';             proc = 'Onyx' }
)

# Личный VPN: ярлык-сторож «не запускать, если рабочий VPN включён».
# Список строится по каталогу (defaultGroup = personal) и найденным exe; это же
# значение используется, если поиск ничего не нашёл — чтобы шаг не остался пустым.
$PersonalLauncherFallback = @(
    @{ id = 'happ'; label = 'Happ'; patterns = @('Happ.exe') },
    @{ id = 'incy'; label = 'INCY'; patterns = @('incy.exe') }
)
$PersonalLauncherApps = @($PersonalLauncherFallback)

# ---------- знакомство и состав установки (1.9) ----------
# Тексты общие для GUI и консоли: расхождение формулировок между ветками запрещено.
# Границы защиты совпадают с USER_INSTRUCTIONS.md — не сокращать «не защищает».
$IntroLead = @(
    'AppArbiter не даёт программам из «личного» и «рабочего» списков работать одновременно.',
    'Два компонента закрывают разные случаи. Можно поставить оба или один.'
)
$ComponentCards = @(
    @{
        key   = 'guard'
        name  = '1. Watch — сторож процессов (монитор + значок в трее)'
        does  = 'Следит за запуском программ и служб, гасит конфликт за миллисекунды.'
        plus  = 'Личный VPN не заработает рядом с рабочим ПО на этом компьютере.'
        minus = 'Не видит VPN на роутере.'
    },
    @{
        key   = 'launcher'
        name  = '2. Gate — проверка страны перед запуском (ярлыки)'
        does  = 'Ярлык спрашивает 3 сервиса о стране выходного IP и запускает ПО только при RU.'
        plus  = 'Рабочее ПО не запустится, если VPN на роутере уже включён.'
        minus = 'Не поймает VPN, включённый во время работы, и запуск мимо ярлыка.'
    }
)
$IntroFooter = @(
    'Вместе они закрывают оба случая — это рекомендуемый вариант.',
    'Watch — сторож работает локально и не выполняет сетевых запросов.',
    'Gate — при запуске через ярлык скрипт делает 3 HTTPS-запроса к публичным geo-ip',
    'сервисам для определения выходного IP; никаких данных не передаёт — только получает.'
)
$ComponentChoices = @(
    @{ key = 'all';      label = 'Watch + Gate — всё вместе (рекомендуется)'; hint = 'Сторож процессов + ярлыки с проверкой на VPN перед запуском. Закрывает оба случая.' },
    @{ key = 'guard';    label = 'Только Watch — сторож процессов';           hint = 'Предотвращает одновременный запуск программ из «личного» и «рабочего» списков, например, личного и рабочего VPN.' },
    @{ key = 'launcher'; label = 'Только Gate — ярлыки с проверкой на VPN перед запуском'; hint = 'Рабочее ПО не стартует при включённом VPN. Не спасёт от включения VPN на роутере в процессе использования рабочего ПО.' }
)

# ---------- вывод ----------
function Write-InstallLog([string]$line) {
    if (-not $InstallLogFile) { return }
    try {
        if (Test-Path -LiteralPath $InstallLogFile) {
            if ((Get-Item -LiteralPath $InstallLogFile).Length -gt 1MB) {
                Move-Item -LiteralPath $InstallLogFile -Destination ($InstallLogFile + '.old') -Force
            }
        } else {
            New-Item -ItemType Directory -Force -Path (Split-Path -Parent $InstallLogFile) | Out-Null
        }
        Add-Content -LiteralPath $InstallLogFile -Value ("{0}  {1}" -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $line) -Encoding UTF8
    } catch { Write-Verbose ("install.log не записан: {0}" -f $_.Exception.Message) }
}

function Show-Title([string]$t) {
    Write-InstallLog ("=== $t ===")
    Write-Host ''
    Write-Host ("=== {0} ===" -f $t) -ForegroundColor Cyan
}
function Show-Ok([string]$t)   { Write-InstallLog ("[ok] $t"); Write-Host ("  [ok] {0}" -f $t) -ForegroundColor Green }
function Show-Warn([string]$t) { Write-InstallLog ("[!] $t"); Write-Host ("  [!] {0}" -f $t) -ForegroundColor Yellow }
function Show-Err([string]$t)  { Write-InstallLog ("[x] $t"); Write-Host ("  [x] {0}" -f $t) -ForegroundColor Red }
function Show-Info([string]$t) { Write-InstallLog $t; Write-Host ("  {0}" -f $t) }

# ---------- долгие операции ----------
# Пауза без пояснений выглядит как зависание. Каждая долгая операция начинается
# строкой в консоли; при установке с окнами дополнительно показывается карточка,
# потому что окно предыдущего шага к этому моменту уже закрыто.
function Start-StepNotice([string]$text, [bool]$useGui) {
    Show-Info ($text + '…')
    if (-not $useGui) { return $null }
    $form = $null
    try {
        Add-Type -AssemblyName System.Windows.Forms -ErrorAction Stop
        Add-Type -AssemblyName System.Drawing -ErrorAction Stop
        $form = New-Object System.Windows.Forms.Form
        $form.Text = 'AppArbiter — установка'
        $form.FormBorderStyle = [System.Windows.Forms.FormBorderStyle]::FixedDialog
        $form.MaximizeBox = $false
        $form.MinimizeBox = $false
        $form.ControlBox = $false
        $form.ShowInTaskbar = $true
        $form.TopMost = $true
        $form.StartPosition = [System.Windows.Forms.FormStartPosition]::CenterScreen
        $form.ClientSize = New-Object System.Drawing.Size(460, 88)
        $lbl = New-Object System.Windows.Forms.Label
        $lbl.Text = $text + '…'
        $lbl.AutoSize = $false
        $lbl.Location = New-Object System.Drawing.Point(18, 18)
        $lbl.Size = New-Object System.Drawing.Size(424, 52)
        $lbl.Font = New-Object System.Drawing.Font('Segoe UI', 10)
        $form.Controls.Add($lbl)
        $form.Show()
        # во время долгого обхода дисков карточка должна отвечать: Get-ExeIndex
        # вызывает этот pump каждые 50 папок, иначе через ~5 с Windows пишет «Не отвечает»
        $script:StepPump = { try { [System.Windows.Forms.Application]::DoEvents() } catch { Write-InstallLog ("DoEvents: {0}" -f $_.Exception.Message) } }
        [System.Windows.Forms.Application]::DoEvents()
    } catch {
        $form = $null
        $script:StepPump = $null
    }
    return $form
}
function Stop-StepNotice($form, [string]$doneText) {
    $script:StepPump = $null
    if ($form) { try { $form.Close(); $form.Dispose() } catch { $form = $null } }
    if ($doneText) { Show-Info $doneText }
}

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
function Select-ClientsGui($clients, [string]$title, [string[]]$preselect, [bool]$ShowNote = $true) {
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
    $form.ClientSize = New-Object System.Drawing.Size(520, 566)
    $list = New-Object System.Windows.Forms.CheckedListBox
    $list.CheckOnClick = $true
    $list.Location = New-Object System.Drawing.Point(12, 12)
    $list.Size = New-Object System.Drawing.Size(496, 300)
    foreach ($c in $clients) {
        $label = "{0}  ({1})" -f $c.label, $c.id
        # «не проверялся» понятнее, чем «уточнить»: поддержка есть, но на практике клиент не проверен
        if ($c.confidence -and $c.confidence -ne 'verified') { $label += '  (не тестировался)' }
        $idx = $list.Items.Add($label)
        if ($preselect -contains $c.id) { $list.SetItemChecked($idx, $true) }
    }
    # «Выбрать все»: включает все отметки, повторное нажатие снимает все.
    $all = New-Object System.Windows.Forms.CheckBox
    $all.Text = 'Выбрать все'
    $all.Location = New-Object System.Drawing.Point(12, 318)
    $all.Size = New-Object System.Drawing.Size(200, 24)
    $script:AllSync = $false
    $all.add_CheckedChanged({
        if ($script:AllSync) { return }
        $script:AllSync = $true
        for ($i = 0; $i -lt $list.Items.Count; $i++) { $list.SetItemChecked($i, $all.Checked) }
        $script:AllSync = $false
    })
    # ручное снятие одной отметки снимает и «Выбрать все»
    $list.add_ItemCheck({
        if ($script:AllSync) { return }
        $script:AllSync = $true
        $checked = 0
        for ($i = 0; $i -lt $list.Items.Count; $i++) {
            $v = $list.GetItemChecked($i)
            if ($i -eq $_.Index) { $v = ($_.NewValue -eq [System.Windows.Forms.CheckState]::Checked) }
            if ($v) { $checked++ }
        }
        $all.Checked = ($checked -eq $list.Items.Count)
        $script:AllSync = $false
    })
    $ok = New-Object System.Windows.Forms.Button
    $ok.Text = 'ОК'
    $ok.DialogResult = [System.Windows.Forms.DialogResult]::OK
    $ok.Location = New-Object System.Drawing.Point(330, 524)
    $cancel = New-Object System.Windows.Forms.Button
    $cancel.Text = 'Отмена'
    $cancel.DialogResult = [System.Windows.Forms.DialogResult]::Cancel
    $cancel.Location = New-Object System.Drawing.Point(410, 524)
    $hint = New-Object System.Windows.Forms.Label
    $hint.Text = 'Выберите программы'
    $hint.Location = New-Object System.Drawing.Point(12, 346)
    $hint.Size = New-Object System.Drawing.Size(496, 18)
    $tip = New-Object System.Windows.Forms.Label
    $tip.Text = 'Свою программу можно добавить после установки: меню трея → «Настройки» → «Редактор конфигурации…» → «Добавить программу».'
    $tip.ForeColor = [System.Drawing.Color]::DimGray
    $tip.Location = New-Object System.Drawing.Point(12, 462)
    $tip.Size = New-Object System.Drawing.Size(496, 46)
    $form.Controls.AddRange(@($list, $all, $hint, $tip, $ok, $cancel))
    if ($ShowNote) {
        $note = New-Object System.Windows.Forms.Label
        $note.Text = '(не тестировался) — поддержка есть, но этого клиента мы ещё не проверяли.' + "`r`n" +
                     'Отклик: apparbiterwg@gmail.com — сообщите о проверке, снимем пометку «не тестировался»' + "`r`n" +
                     'и по необходимости внесём правки.'
        $note.ForeColor = [System.Drawing.Color]::DimGray
        $note.Location = New-Object System.Drawing.Point(12, 368)
        $note.Size = New-Object System.Drawing.Size(496, 88)
        $form.Controls.Add($note)
    }
    $form.AcceptButton = $ok
    $form.CancelButton = $cancel
    $script:AllSync = $true
    $cnt = 0
    for ($i = 0; $i -lt $list.Items.Count; $i++) { if ($list.GetItemChecked($i)) { $cnt++ } }
    $all.Checked = ($list.Items.Count -gt 0 -and $cnt -eq $list.Items.Count)
    $script:AllSync = $false
    $res = $form.ShowDialog()
    if ($res -ne [System.Windows.Forms.DialogResult]::OK) { $form.Dispose(); return @{ cancelled = $true } }
    $picked = @()
    for ($i = 0; $i -lt $list.Items.Count; $i++) {
        if ($list.GetItemChecked($i)) { $picked += $clients[$i].id }
    }
    $form.Dispose()
    return ,$picked
}

# ---------- выбор клиентов: консоль ----------
function Select-ClientsConsole($clients, [string]$title, [string[]]$preselect, [bool]$ShowNote = $true) {
    Show-Title $title
    for ($i = 0; $i -lt $clients.Count; $i++) {
        $mark = ' '
        if ($preselect -contains $clients[$i].id) { $mark = 'x' }
        $conf = ''
        if ($clients[$i].confidence -and $clients[$i].confidence -ne 'verified') { $conf = ' (не тестировался)' }
        Show-Info ("[{0}] [{1}] {2} ({3}){4}" -f ($i + 1), $mark, $clients[$i].label, $clients[$i].id, $conf)
    }
    $unverified = @($clients | Where-Object { $_.confidence -and $_.confidence -ne 'verified' })
    if ($ShowNote -and $unverified.Count -gt 0) {
        Show-Info '(не тестировался) — поддержка есть, но этого клиента мы ещё не проверяли.'
        Show-Info 'Отклик: apparbiterwg@gmail.com — сообщите о проверке, снимем пометку «не тестировался»'
        Show-Info 'и по необходимости внесём правки.'
    }
    Show-Info 'Свою программу можно добавить после установки: меню трея → «Настройки» → «Редактор конфигурации…».'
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

# Отмена в GUI — отдельный сигнал @{ cancelled = $true }; $null значит только «WinForms недоступен».
function Test-GuiCancelled($value) {
    if ($null -eq $value) { return $false }
    if ($value -is [System.Collections.IDictionary]) { return [bool]$value['cancelled'] }
    return $false
}
function Select-Clients($clients, [string]$title, [string[]]$preselect, [bool]$useGui, [bool]$ShowNote = $true) {
    if ($useGui) {
        $g = Select-ClientsGui $clients $title $preselect $ShowNote
        if (Test-GuiCancelled $g) { throw (New-Object System.OperationCanceledException 'Установка отменена.') }
        if ($null -ne $g) { return ,$g }
        Show-Warn 'GUI недоступен — переключаюсь на консольный выбор.'
    }
    $c = Select-ClientsConsole $clients $title $preselect $ShowNote
    return ,$c
}

# Интерактивный выбор: состав шагов зависит от выбранных компонентов (1.9).
# guard -> 2 шага (VPN-клиенты, рабочая группа), launcher -> 1 шаг (ярлыки), all -> 3.
function Resolve-InteractiveSelection($cat, [bool]$useGui, [string]$components) {
    $wantGuard = ($components -ne 'launcher')
    $wantLauncher = ($components -ne 'guard')
    $total = 0
    if ($wantGuard) { $total += 2 }
    if ($wantLauncher) { $total += 1 }
    # шаг типов запуска служб показывается отдельным шагом (последним)
    if ($wantGuard) { $total += 1 }
    $step = 0
    $personal = @()
    $work = @()
    $launchers = $null

    if ($wantGuard) {
        $personalClients = @($cat | Where-Object { $_.defaultGroup -ne 'work' })
        $workClients = @($cat | Where-Object { $_.defaultGroup -eq 'work' })
        $defPersonal = @($DefaultActive | Where-Object { (Get-ClientGroup $cat $_) -eq 'personal' })
        $defWork = @($workClients | ForEach-Object { $_.id })

        $step++
        $titlePersonal = "Шаг {0} из {1} — VPN-клиенты (личная группа)" -f $step, $total
        Show-Info 'Какие VPN/прокси-клиенты мониторить? Общие ядра (xray/sing-box/mihomo) различаются по пути/родителю.'
        $personal = Select-Clients $personalClients $titlePersonal $defPersonal $useGui

        $step++
        $titleWork = "Шаг {0} из {1} — рабочая группа (NGate, IVA, Onyx, Citrix)" -f $step, $total
        Show-Info 'По умолчанию выбраны все. Можно выбрать отдельные программы или ничего (свой конфиг загрузите позже).'
        # рабочая группа проверена целиком — пометку «не тестировался» здесь не показываем
        $work = Select-Clients $workClients $titleWork $defWork $useGui $false
    }

    if ($wantLauncher) {
        $step++
        Ensure-LauncherLists $cat $useGui
        $launchers = Resolve-LauncherSelection $useGui $step $total
    }

    $active = @(@($personal) + @($work) | Select-Object -Unique)
    return @{ active = $active; work = @($work); personal = @($personal); launchers = $launchers
              svcStep = ($step + 1); total = $total }
}

# Сборка config.json (сохраняет learnedRules/clientOverrides/grace и активные свои программы,
# находка 08: выбор установщика строится по каталогу, поэтому customClients переносим из
# существующего конфига вместе с группами)
function Build-Config($selection, $existing) {
    $grace = 10
    $svcCheck = 60
    $overrides = @{}
    $learned = @()
    $svcOriginal = @{}
    $custom = @()
    if ($null -ne $existing) {
        if ($existing.PSObject.Properties.Name -contains 'startupGraceSec') { $grace = [int]$existing.startupGraceSec }
        if ($existing.PSObject.Properties.Name -contains 'serviceCheckSec') { $svcCheck = [int]$existing.serviceCheckSec }
        if ($existing.PSObject.Properties.Name -contains 'clientOverrides' -and $existing.clientOverrides) {
            foreach ($n in $existing.clientOverrides.PSObject.Properties.Name) {
                $h = @{}
                foreach ($k in $existing.clientOverrides.$n.PSObject.Properties.Name) { $h[$k] = $existing.clientOverrides.$n.$k }
                $overrides[$n] = $h
            }
        }
        if ($existing.PSObject.Properties.Name -contains 'learnedRules' -and $existing.learnedRules) { $learned = @($existing.learnedRules) }
        if ($existing.PSObject.Properties.Name -contains 'customClients' -and $existing.customClients) { $custom = @($existing.customClients) }
        if ($existing.PSObject.Properties.Name -contains 'serviceStartupOriginal' -and $existing.serviceStartupOriginal) {
            foreach ($n in $existing.serviceStartupOriginal.PSObject.Properties.Name) { $svcOriginal[$n] = $existing.serviceStartupOriginal.$n }
        }
    }
    # политика manual проставляется только с согласия пользователя на шаге служб
    $manualIds = @(Get-SelectionValue $selection 'serviceManual' | Where-Object { $_ })
    foreach ($id in $manualIds) {
        if (-not $overrides.ContainsKey($id)) { $overrides[$id] = @{} }
        $overrides[$id]['serviceStartup'] = 'manual'
    }
    $newOriginal = Get-SelectionValue $selection 'serviceOriginal'
    if ($newOriginal) { foreach ($n in $newOriginal.Keys) { $svcOriginal[$n] = $newOriginal[$n] } }
    # Select-Clients возвращает результат через `,$g`, поэтому при пустом выборе
    # в active/members попадал вложенный пустой массив, а в JSON — элемент без id
    # (редактор потом ругался «activeClients: пустой id» и не давал сохранить).
    $clean = {
        param($v)
        return @($v | ForEach-Object { [string]$_ } | Where-Object { $_.Trim() } | Select-Object -Unique)
    }
    $activeIds = & $clean $selection.active
    $workIds = @(& $clean $selection.work)
    $personalIds = @(& $clean $selection.personal)
    # Находка 08: свои программы (customClients) в выборе установщика отсутствуют — те,
    # что были активны (activeClients или members групп), сохраняем в их группе
    # (старая группа → customClients[].group → personal).
    $customById = @{}
    foreach ($cc in $custom) {
        if ($cc -and $cc.PSObject.Properties.Name -contains 'id' -and $cc.id) { $customById[[string]$cc.id] = $cc }
    }
    $keepCustom = @{}
    $keepGroup = @{}
    if ($null -ne $existing) {
        if ($existing.PSObject.Properties.Name -contains 'activeClients' -and $existing.activeClients) {
            foreach ($cid in @($existing.activeClients)) {
                if ($cid -and $customById.ContainsKey([string]$cid)) { $keepCustom[[string]$cid] = $true }
            }
        }
        if ($existing.PSObject.Properties.Name -contains 'groups' -and $existing.groups) {
            foreach ($g in @($existing.groups)) {
                if (-not $g -or -not $g.members) { continue }
                $gid = [string]$g.id
                foreach ($m in @($g.members)) {
                    if ($m -and $customById.ContainsKey([string]$m)) {
                        $keepCustom[[string]$m] = $true
                        if ($gid -eq 'work' -or $gid -eq 'personal') { $keepGroup[[string]$m] = $gid }
                    }
                }
            }
        }
    }
    foreach ($cid in @($keepCustom.Keys | Sort-Object)) {
        $grp = 'personal'
        if ($keepGroup.ContainsKey($cid)) { $grp = $keepGroup[$cid] }
        elseif (($customById[$cid].PSObject.Properties.Name -contains 'group') -and [string]$customById[$cid].group -eq 'work') { $grp = 'work' }
        if ($grp -eq 'work') { if ($workIds -notcontains $cid) { $workIds += $cid } }
        else { if ($personalIds -notcontains $cid) { $personalIds += $cid } }
    }
    $groups = @(
        @{ id = 'work'; label = 'Рабочие'; members = @($workIds) },
        @{ id = 'personal'; label = 'Личные'; members = @($personalIds) }
    )
    return [ordered]@{
        schemaVersion   = 2
        startupGraceSec = $grace
        serviceCheckSec = $svcCheck
        activeClients   = @(@($workIds) + @($personalIds) | Where-Object { $_ } | Select-Object -Unique)
        groups          = $groups
        clientOverrides = $overrides
        learnedRules    = $learned
        customClients   = @($custom)
        serviceStartupOriginal = $svcOriginal
    }
}
function Save-Config($cfg) {
    if (-not (Test-Path $DataDir)) { New-Item -Path $DataDir -ItemType Directory -Force | Out-Null }
    $p = Join-Path $DataDir 'config.json'
    $cfg | ConvertTo-Json -Depth 12 | Set-Content -Path $p -Encoding UTF8
    Show-Ok "config.json записан: $p (активных клиентов: $(@($cfg.activeClients).Count), своих программ: $(@($cfg.customClients).Count))"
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
function Get-TrayProcesses {
    return @(Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" -ErrorAction SilentlyContinue |
        Where-Object { $_.ProcessId -ne $PID -and $_.CommandLine -like '*TrayIcon.ps1*' })
}
function Test-TrayRunning {
    return (@(Get-TrayProcesses).Count -gt 0)
}
function Stop-TrayProcesses {
    foreach ($p in @(Get-TrayProcesses)) {
        Show-Info ("Останавливаю трей PID {0}" -f $p.ProcessId)
        Stop-Process -Id $p.ProcessId -Force -ErrorAction SilentlyContinue
    }
}
function Set-DataAcl {
    if (-not (Test-Path $DataDir)) { New-Item -Path $DataDir -ItemType Directory -Force | Out-Null }
    try {
        $usersSid = New-Object System.Security.Principal.SecurityIdentifier(
            [System.Security.Principal.WellKnownSidType]::BuiltinUsersSid, $null)
        $acl = Get-Acl $DataDir
        # Наследуемые от ProgramData права записи Users снимаются только после отключения
        # наследования: RemoveAccessRule не трогает наследуемые ACE.
        $needProtect = $false
        foreach ($r in @($acl.Access)) {
            if ($r.AccessControlType -ne 'Allow' -or -not $r.IsInherited) { continue }
            if ([string]$r.PropagationFlags -eq 'InheritOnly') { continue }
            $isU = $false
            try { $isU = ($r.IdentityReference.Translate([System.Security.Principal.SecurityIdentifier]).Value -eq $usersSid.Value) } catch { $isU = $false }
            if ($isU -and (($r.FileSystemRights -band [System.Security.AccessControl.FileSystemRights]::Write) -or
                           ($r.FileSystemRights -band [System.Security.AccessControl.FileSystemRights]::Delete))) { $needProtect = $true }
        }
        if ($needProtect -and -not $acl.AreAccessRulesProtected) { $acl.SetAccessRuleProtection($true, $true) }
        # миграция: до 1.12 Users имели Modify на всю папку, включая скрипты,
        # которые задача планировщика исполняет с админ-правами
        foreach ($r in @($acl.Access)) {
            if ($r.AccessControlType -ne 'Allow') { continue }
            $isUsers = $false
            try { $isUsers = ($r.IdentityReference.Translate([System.Security.Principal.SecurityIdentifier]).Value -eq $usersSid.Value) } catch { $isUsers = $false }
            if ($isUsers) { [void]$acl.RemoveAccessRule($r) }
        }
        # Эталонные правила Users — из AppArbiter.Acl.ps1 (один набор для установщика и
        # монитора: папка RX+создание, файлы Modify, подпапки и файлы в них RX).
        foreach ($d in @(Get-ArbDataFolderRules $usersSid)) { $acl.AddAccessRule($d) }
        Set-Acl -Path $DataDir -AclObject $acl
        Show-Ok "ACL: Users чтение/выполнение папки, Modify на файлы данных"
    } catch { Show-Warn "Не удалось выдать ACL папки: $($_.Exception.Message)" }
    Set-DataFilesAcl
    Protect-RuntimeFiles
}

# Get-ScriptWriteDenyRights, Test-RuleForSid — в AppArbiter.Acl.ps1 (общая схема ACL).

function Protect-RuntimeFiles {
    # Список скриптов (включая AppArbiterShortcuts.ps1) и лаунчер — в
    # AppArbiter.Acl.ps1 (Protect-ArbScripts): единая схема для установщика и монитора.
    $protected = @(Protect-ArbScripts $DataDir { param($m) Show-Warn ($m -replace '^ERROR: ', '') })
    if (@($protected).Count -gt 0) { Show-Ok "Скрипты защищены от записи Users ($(@($protected).Count) шт.)" }
}

# Снятие запрета перед перезаписью файла установщиком.
function Unprotect-RuntimeFile([string]$Path) {
    [void](Unprotect-ArbFile $Path { param($m) Show-Warn ($m -replace '^ERROR: ', '') })
}

# Снятие защиты перед удалением. Явный Deny для BUILTIN\Users включает Delete,
# а удаление идёт под тем же пользователем (он входит в Users), поэтому запрет
# сильнее админских прав: Remove-Item падал с «Access to the path is denied».
function Clear-DataFolderAcl {
    if (-not (Test-Path -LiteralPath $DataDir)) { return }
    $users = New-Object System.Security.Principal.SecurityIdentifier(
        [System.Security.Principal.WellKnownSidType]::BuiltinUsersSid, $null)
    $items = @(Get-Item -LiteralPath $DataDir -Force -ErrorAction SilentlyContinue)
    $items += @(Get-ChildItem -LiteralPath $DataDir -Force -Recurse -ErrorAction SilentlyContinue)
    foreach ($it in $items) {
        try {
            if ($it.Attributes -band [System.IO.FileAttributes]::ReadOnly) {
                $it.Attributes = $it.Attributes -bxor [System.IO.FileAttributes]::ReadOnly
            }
            $acl = Get-Acl -LiteralPath $it.FullName
            $dirty = $false
            foreach ($r in @($acl.Access)) {
                if ($r.AccessControlType -ne 'Deny') { continue }
                if (-not (Test-RuleForSid $r $users)) { continue }
                [void]$acl.RemoveAccessRuleSpecific($r); $dirty = $true
            }
            # наследование возвращаем: админам придёт FullControl от ProgramData
            if ($acl.AreAccessRulesProtected) { $acl.SetAccessRuleProtection($false, $true); $dirty = $true }
            if ($dirty) { Set-Acl -LiteralPath $it.FullName -AclObject $acl }
        } catch { Show-Warn "Не удалось снять защиту $($it.FullName): $($_.Exception.Message)" }
    }
}

function Remove-PathWithRetry([string]$Path) {
    for ($i = 1; $i -le 3; $i++) {
        try {
            if (Test-Path -LiteralPath $Path) {
                Remove-Item -LiteralPath $Path -Recurse -Force -ErrorAction Stop
            }
            return $true
        } catch {
            if ($i -eq 3) { Show-Warn "Не удалось удалить $Path : $($_.Exception.Message)"; return $false }
            Start-Sleep -Milliseconds 400
        }
    }
    return $false
}

# Явный Modify на уже существующие файлы данных (страховка для файлов,
# созданных до миграции ACL, когда наследование могло быть отключено).
function Set-DataFilesAcl {
    $names = @('config.json', 'config.json.bak', 'config.json.tmp', 'launchers.json',
               'learned-rules.txt', 'pending-decision.json', 'monitor.log', 'stats.log', 'tray.log')
    $files = @()
    foreach ($n in $names) { $files += (Join-Path $DataDir $n) }
    try {
        $usersSid = New-Object System.Security.Principal.SecurityIdentifier(
            [System.Security.Principal.WellKnownSidType]::BuiltinUsersSid, $null)
    } catch { return }
    $done = 0
    foreach ($f in $files) {
        if (-not (Test-Path -LiteralPath $f)) { continue }
        try {
            $acl = Get-Acl -Path $f
            $hasMod = $false
            foreach ($r in @($acl.Access)) {
                if ($r.AccessControlType -ne 'Allow') { continue }
                $isUsers = $false
                try { $isUsers = ($r.IdentityReference.Translate([System.Security.Principal.SecurityIdentifier]).Value -eq $usersSid.Value) } catch { $isUsers = $false }
                if ($isUsers -and (($r.FileSystemRights -band [System.Security.AccessControl.FileSystemRights]::Modify) -eq [System.Security.AccessControl.FileSystemRights]::Modify)) { $hasMod = $true }
            }
            if (-not $hasMod) {
                $rule = New-Object System.Security.AccessControl.FileSystemAccessRule($usersSid, 'Modify', 'None', 'None', 'Allow')
                $acl.AddAccessRule($rule)
                Set-Acl -Path $f -AclObject $acl
                $done++
            }
        } catch { Show-Warn "ACL $(Split-Path $f -Leaf): $($_.Exception.Message)" }
    }
    if ($done -gt 0) { Show-Ok "ACL: Users Modify на файлы данных ($done шт.)" }
}

function Get-StartTypeRu([string]$t) {
    switch ($t) {
        'Automatic' { 'Автоматически' }
        'AutomaticDelayed' { 'Автоматически (отложенный запуск)' }
        'Manual' { 'Вручную' }
        'Disabled' { 'Отключена' }
        default { $t }
    }
}

function Get-SelectionValue($sel, [string]$key) {
    if ($sel -is [hashtable]) { if ($sel.ContainsKey($key)) { return $sel[$key] }; return $null }
    if ($sel -and $sel.PSObject.Properties.Name -contains $key) { return $sel.$key }
    return $null
}

# Службы выбранных клиентов, реально существующие в системе.
function Get-ServiceStartType([string]$name) {
    try {
        $p = Get-ItemProperty -Path "HKLM:\SYSTEM\CurrentControlSet\Services\$name" -ErrorAction Stop
        switch ([int]$p.Start) {
            2 { if ([int]$p.DelayedAutostart -eq 1) { return 'AutomaticDelayed' } else { return 'Automatic' } }
            3 { return 'Manual' }
            4 { return 'Disabled' }
        }
    } catch { return 'Unknown' }
    return 'Unknown'
}
function Get-ClientServices($cat, $active, $cfg = $null, [switch]$IncludeMissing) {
    # Эффективные службы активных клиентов по той же логике, что применяет монитор
    # (Resolve-AppConfig): каталог (service / services) → customClients из конфига →
    # clientOverrides.<id> (services / service заменяют список, пустое — служб нет).
    # Находка 31: раньше смотрели только каталог, и окно согласия/Status расходились
    # с тем, что реально переводит монитор (override заменял службу, custom не виделся).
    # $cfg — существующий config.json; по умолчанию читается Get-ExistingConfig.
    # -IncludeMissing — включить службы, которых нет в системе (start = $null, installed = $false).
    if (-not $PSBoundParameters.ContainsKey('cfg')) {
        try { $cfg = Get-ExistingConfig } catch { $cfg = $null }
    }
    $byId = @{}
    foreach ($c in @($cat)) { if ($c -and $c.id) { $byId[[string]$c.id] = $c } }
    $overrides = $null
    if ($cfg) {
        if ($cfg.PSObject.Properties.Name -contains 'clientOverrides' -and $cfg.clientOverrides) { $overrides = $cfg.clientOverrides }
        if ($cfg.PSObject.Properties.Name -contains 'customClients' -and $cfg.customClients) {
            foreach ($cc in @($cfg.customClients)) {
                if (-not $cc -or -not $cc.id) { continue }
                $cid = [string]$cc.id
                if ($byId.ContainsKey($cid)) { continue }
                $csvc = $null
                if ($cc.PSObject.Properties.Name -contains 'service' -and $cc.service) { $csvc = [string]$cc.service }
                $clbl = $cid
                if ($cc.PSObject.Properties.Name -contains 'label' -and $cc.label) { $clbl = [string]$cc.label }
                $byId[$cid] = [pscustomobject]@{ id = $cid; label = $clbl; service = $csvc; match = @($cc.match) }
            }
        }
    }
    # Эффективный список служб каждого известного клиента (каталог + customClients +
    # clientOverrides) и владельцы служб: общая служба (OpenVPNService и т. п.) не должна
    # гаситься, пока жив GUI любого владельца (находка 33, как AnyOwnerRunning монитора).
    $eff = @{}
    $owners = @{}
    foreach ($key in @($byId.Keys)) {
        $c = $byId[$key]
        $svcs = @()
        if ($c.PSObject.Properties.Name -contains 'services' -and $c.services) { $svcs = @($c.services) }
        elseif ($c.service) { $svcs = @([string]$c.service) }
        $lbl = [string]$c.label
        if ($overrides -and $overrides.PSObject.Properties.Name -contains $key) {
            $o = $overrides.$key
            if ($o.PSObject.Properties.Name -contains 'services') { $svcs = @($o.services) }
            elseif ($o.PSObject.Properties.Name -contains 'service') {
                if ($o.service) { $svcs = @([string]$o.service) } else { $svcs = @() }
            }
            if ($o.PSObject.Properties.Name -contains 'label' -and $o.label) { $lbl = [string]$o.label }
        }
        $gui = ''
        foreach ($m in @($c.match)) { if ($m -and $m.name) { $gui = [string]$m.name; break } }
        $names = @($svcs | Where-Object { $_ } | ForEach-Object { [string]$_ })
        $eff[$key] = [pscustomobject]@{ label = $lbl; gui = $gui; services = $names }
        if ($gui) {
            foreach ($n in $names) {
                $k = $n.ToLowerInvariant()
                if (-not $owners.ContainsKey($k)) { $owners[$k] = @() }
                if (@($owners[$k]) -notcontains $gui) { $owners[$k] += $gui }
            }
        }
    }
    $found = @()
    foreach ($id in @($active)) {
        $key = [string]$id
        if (-not $eff.ContainsKey($key)) { continue }
        $e = $eff[$key]
        foreach ($name in @($e.services)) {
            if (-not $name) { continue }
            $guis = @($owners[$name.ToLowerInvariant()])
            if (@($guis).Count -eq 0) { $guis = @($e.gui) }
            $svc = Get-Service -Name $name -ErrorAction SilentlyContinue
            if (-not $svc) {
                if (-not $IncludeMissing) { Show-Info "Служба $name ($($e.label)) не найдена — пропущена"; continue }
                $found += [pscustomobject]@{ id = $key; label = $e.label; service = [string]$name; gui = $e.gui; guis = $guis; start = $null; installed = $false }
                continue
            }
            $start = Get-ServiceStartType $name
            $found += [pscustomobject]@{ id = $key; label = $e.label; service = [string]$name; gui = $e.gui; guis = $guis; start = $start; installed = $true }
        }
    }
    return ,$found
}

# Согласие на перевод служб в «Вручную»: список с текущим типом, галка по умолчанию включена.
function Show-ServiceStartupConsent($services, [bool]$useGui) {
    $lines = @($services | ForEach-Object { "{0}: {1} — сейчас «{2}»" -f $_.label, $_.service, (Get-StartTypeRu $_.start) })
    if (-not $useGui) {
        Show-Title 'Тип запуска служб клиентов'
        foreach ($l in $lines) { Show-Info $l }
        Show-Info 'Служба с типом «Автоматически» поднимается при загрузке Windows и работает без клиента.'
        Show-Info '«Вручную» — служба запускается только вместе с клиентом. Исходный тип вернётся при удалении AppArbiter.'
        Show-Info 'Службы, уже стоящие «Вручную», тип не меняют: они просто будут управляться без GUI (без остановки).'
        $ans = Read-Host 'Перевести эти службы в «Вручную»? (Y/n)'
        return ($ans -notmatch '^(n|no|н|нет)$')
    }
    try {
        Add-Type -AssemblyName System.Windows.Forms -ErrorAction Stop
        Add-Type -AssemblyName System.Drawing -ErrorAction Stop
    } catch { return $false }
    $form = New-Object System.Windows.Forms.Form
    $form.Text = 'AppArbiter — тип запуска служб'
    $form.StartPosition = 'CenterScreen'
    $form.FormBorderStyle = 'FixedDialog'
    $form.MaximizeBox = $false
    $form.MinimizeBox = $false
    $form.ClientSize = New-Object System.Drawing.Size(520, 372)
    $intro = New-Object System.Windows.Forms.Label
    $intro.Text = 'Служба с типом «Автоматически» работает без запущенного клиента. «Вручную» — только вместе с клиентом.'
    $intro.Location = New-Object System.Drawing.Point(12, 12)
    $intro.Size = New-Object System.Drawing.Size(496, 34)
    $list = New-Object System.Windows.Forms.ListView
    $list.Location = New-Object System.Drawing.Point(12, 52)
    $list.Size = New-Object System.Drawing.Size(496, 150)
    $list.View = 'Details'
    $list.FullRowSelect = $true
    $list.MultiSelect = $false
    $list.HeaderStyle = 'Nonclickable'
    [void]$list.Columns.Add('Программа', 150)
    [void]$list.Columns.Add('Служба', 190)
    [void]$list.Columns.Add('Сейчас', 140)
    $boldFont = New-Object System.Drawing.Font($list.Font, [System.Drawing.FontStyle]::Bold)
    foreach ($s in $services) {
        $it = New-Object System.Windows.Forms.ListViewItem $s.label
        [void]$it.SubItems.Add($s.service)
        [void]$it.SubItems.Add((Get-StartTypeRu $s.start))
        if ($s.start -ne 'Manual') {
            # подсветка: именно эти службы предлагается перевести в «Вручную»
            $it.ForeColor = [System.Drawing.Color]::FromArgb(192, 64, 0)
            $it.Font = $boldFont
        } else {
            $it.ForeColor = [System.Drawing.Color]::Gray
        }
        [void]$list.Items.Add($it)
    }
    $legend = New-Object System.Windows.Forms.Label
    $legend.Text = 'Выделено то, что будет переведено в «Вручную». Серые — уже «Вручную»: тип не меняется, будут управляться без GUI.'
    $legend.ForeColor = [System.Drawing.Color]::FromArgb(192, 64, 0)
    $legend.Location = New-Object System.Drawing.Point(12, 206)
    # две строки: при высоте 18 текст обрезался (находка 70)
    $legend.Size = New-Object System.Drawing.Size(496, 36)
    $chk = New-Object System.Windows.Forms.CheckBox
    $chk.Text = 'Перевести эти службы в «Вручную» (рекомендуется)'
    $chk.Checked = $true
    $chk.Location = New-Object System.Drawing.Point(12, 248)
    $chk.Size = New-Object System.Drawing.Size(496, 24)
    $hint = New-Object System.Windows.Forms.Label
    $hint.Text = 'Исходный тип запомнится и будет возвращён при удалении AppArbiter.'
    $hint.Location = New-Object System.Drawing.Point(12, 276)
    $hint.Size = New-Object System.Drawing.Size(496, 20)
    $ok = New-Object System.Windows.Forms.Button
    $ok.Text = 'ОК'
    $ok.DialogResult = [System.Windows.Forms.DialogResult]::OK
    $ok.Location = New-Object System.Drawing.Point(340, 320)
    $cancel = New-Object System.Windows.Forms.Button
    $cancel.Text = 'Отмена'
    $cancel.DialogResult = [System.Windows.Forms.DialogResult]::Cancel
    $cancel.Location = New-Object System.Drawing.Point(425, 320)
    $form.Controls.AddRange(@($intro, $list, $legend, $chk, $hint, $ok, $cancel))
    $form.AcceptButton = $ok
    $form.CancelButton = $cancel
    $res = $form.ShowDialog()
    $checked = $chk.Checked
    $form.Dispose()
    return ($res -eq [System.Windows.Forms.DialogResult]::OK -and $checked)
}

# Применяет «Вручную», запоминает исходный тип, гасит службу без запущенного клиента.
function Apply-ServiceStartup($services) {
    $manual = @(); $original = @{}
    foreach ($s in @($services)) {
        if ($s.start -eq 'Manual') {
            # Уже «Вручную» (находка 32): тип не меняем, в serviceStartupOriginal не пишем
            # (возвращать нечего) и службу НЕ останавливаем — только записываем политику
            # manual. Раньше Install гасил её без согласия и писал original='Manual'.
            $manual += $s.id
            Show-Info "$($s.label): $($s.service) — уже «Вручную»: тип не меняется, будет управляться без GUI"
            continue
        }
        try {
            Set-Service -Name $s.service -StartupType Manual -ErrorAction Stop
        } catch { Show-Warn "$($s.service): не удалось изменить тип запуска ($($_.Exception.Message))"; continue }
        $original[$s.service] = $s.start
        $manual += $s.id
        Show-Ok "$($s.label): $($s.service) — «$(Get-StartTypeRu $s.start)» -> «Вручную»"
        # смена типа не останавливает работающую службу; общую службу не гасим, пока
        # запущен GUI любого владельца (guis из Get-ClientServices; находка 33).
        $guiRunning = $false
        $ownerNames = @()
        if ($s.PSObject.Properties.Name -contains 'guis' -and @($s.guis).Count -gt 0) { $ownerNames = @($s.guis) }
        elseif ($s.gui) { $ownerNames = @($s.gui) }
        foreach ($gn in $ownerNames) {
            if (-not $gn) { continue }
            if (@(Get-Process -Name $gn -ErrorAction SilentlyContinue).Count -gt 0) { $guiRunning = $true; break }
        }
        if ($guiRunning) { Show-Info "$($s.service): клиент запущен — служба не останавливается" }
        if (-not $guiRunning) {
            try {
                $svc = Get-Service -Name $s.service -ErrorAction Stop
                if ($svc.Status -eq 'Running') {
                    Stop-Service -Name $s.service -Force -ErrorAction Stop
                    Show-Info "$($s.service) остановлена (клиент не запущен)"
                }
            } catch { Show-Warn "$($s.service): не удалось остановить ($($_.Exception.Message))" }
        }
    }
    return @{ manual = $manual; original = $original }
}

# Дописывает политику служб в существующий config.json, не перезаписывая остальные поля.
# Нужна при Update: раньше обновление вообще не трогало типы запуска, и служба оставалась
# «Автоматически», хотя пользователь считал, что установка перевела её в «Вручную».
function Merge-ServicePolicy($applied) {
    $cfg = Get-ExistingConfig
    if (-not $cfg) { Show-Warn 'config.json не найден — политика служб не записана'; return }
    $overrides = @{}
    if ($cfg.PSObject.Properties.Name -contains 'clientOverrides' -and $cfg.clientOverrides) {
        foreach ($n in $cfg.clientOverrides.PSObject.Properties.Name) {
            $h = @{}
            foreach ($k in $cfg.clientOverrides.$n.PSObject.Properties.Name) { $h[$k] = $cfg.clientOverrides.$n.$k }
            $overrides[$n] = $h
        }
    }
    foreach ($id in @($applied.manual)) {
        if (-not $id) { continue }
        if (-not $overrides.ContainsKey($id)) { $overrides[$id] = @{} }
        $overrides[$id]['serviceStartup'] = 'manual'
    }
    $orig = @{}
    if ($cfg.PSObject.Properties.Name -contains 'serviceStartupOriginal' -and $cfg.serviceStartupOriginal) {
        foreach ($n in $cfg.serviceStartupOriginal.PSObject.Properties.Name) { $orig[$n] = $cfg.serviceStartupOriginal.$n }
    }
    if ($applied.original) { foreach ($n in $applied.original.Keys) { $orig[$n] = $applied.original[$n] } }
    $cfg | Add-Member -NotePropertyName clientOverrides -NotePropertyValue $overrides -Force
    $cfg | Add-Member -NotePropertyName serviceStartupOriginal -NotePropertyValue $orig -Force
    $p = Join-Path $DataDir 'config.json'
    $cfg | ConvertTo-Json -Depth 12 | Set-Content -Path $p -Encoding UTF8
    Show-Ok "Политика служб дописана в config.json (вручную: $(@($applied.manual).Count))"
}

# Возврат исходных типов запуска при удалении.
function Restore-ServiceStartup {
    $p = Join-Path $DataDir 'config.json'
    if (-not (Test-Path $p)) { return }
    try { $cfg = Get-Content $p -Raw -Encoding UTF8 | ConvertFrom-Json } catch { return }
    if (-not $cfg -or $cfg.PSObject.Properties.Name -notcontains 'serviceStartupOriginal') { return }
    foreach ($name in $cfg.serviceStartupOriginal.PSObject.Properties.Name) {
        $type = [string]$cfg.serviceStartupOriginal.$name
        if ($type -ne 'Automatic' -and $type -ne 'AutomaticDelayed' -and $type -ne 'Manual' -and $type -ne 'Disabled') {
            Show-Warn "Исходный тип '$type' для $name не распознан — пропущен"
            continue
        }
        if (-not (Get-Service -Name $name -ErrorAction SilentlyContinue)) {
            Show-Info "Служба $name отсутствует — возврат не требуется"
            continue
        }
        try {
            $setType = $type
            if ($type -eq 'AutomaticDelayed') { $setType = 'Automatic' }
            Set-Service -Name $name -StartupType $setType -ErrorAction Stop
            if ($type -eq 'AutomaticDelayed') {
                New-ItemProperty -Path "HKLM:\SYSTEM\CurrentControlSet\Services\$name" -Name DelayedAutostart -Value 1 -PropertyType DWord -Force -ErrorAction Stop | Out-Null
            }
            Show-Ok "$name возвращён тип запуска: $(Get-StartTypeRu $type)"
        } catch { Show-Warn "$name не удалось вернуть тип ($($_.Exception.Message))" }
    }
}
function Copy-RuntimeFiles {
    foreach ($f in $RuntimeFiles) {
        $src = Join-Path $InstallDir $f
        if (-not (Test-Path $src)) { throw "Не найден файл: $src. Положите установщик рядом с файлами приложения." }
        $dst = Join-Path $DataDir $f
        Unprotect-RuntimeFile $dst
        Copy-Item $src $dst -Force
    }
    Protect-RuntimeFiles
    Show-Ok "Файлы скопированы в $DataDir"
}
# Находка 70: в папку данных копируется пользовательская документация: QUICKSTART.md,
# LICENSE и содержимое docs/ (USER_INSTRUCTIONS, ARCHITECTURE, VPN_CLIENT_CATALOG,
# AGENT-GUIDE, agent-manifest). Трей открывает её из папки программы.
function Copy-Documentation {
    $copied = 0
    foreach ($name in @('QUICKSTART.md', 'LICENSE')) {
        $src = Join-Path $InstallDir $name
        if (-not (Test-Path -LiteralPath $src) -and $name -eq 'QUICKSTART.md') {
            $src = Join-Path (Join-Path $InstallDir 'docs') 'QUICKSTART.md'
        }
        if (Test-Path -LiteralPath $src) {
            Copy-Item -LiteralPath $src -Destination (Join-Path $DataDir $name) -Force
            $copied++
        }
    }
    $srcDocs = Join-Path $InstallDir 'docs'
    if (Test-Path -LiteralPath $srcDocs) {
        $dstDocs = Join-Path $DataDir 'docs'
        if (-not (Test-Path -LiteralPath $dstDocs)) { New-Item -Path $dstDocs -ItemType Directory -Force | Out-Null }
        foreach ($f in @(Get-ChildItem -LiteralPath $srcDocs -File -ErrorAction SilentlyContinue)) {
            Copy-Item -LiteralPath $f.FullName -Destination (Join-Path $dstDocs $f.Name) -Force
            $copied++
        }
    }
    if ($copied -gt 0) { Show-Ok ("Документация скопирована в {0} (QUICKSTART.md, docs\, {1} файлов)" -f $DataDir, $copied) }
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

# ---------- знакомство и выбор состава (1.9) ----------
function Get-ComponentsLabel([string]$key) {
    foreach ($c in $ComponentChoices) { if ($c.key -eq $key) { return $c.label } }
    return $key
}
function Test-GuiAvailable {
    try {
        Add-Type -AssemblyName System.Windows.Forms -ErrorAction Stop
        Add-Type -AssemblyName System.Drawing -ErrorAction Stop
        return $true
    } catch { return $false }
}
function New-IntroCard($card, [int]$y) {
    $gb = New-Object System.Windows.Forms.GroupBox
    $gb.Text = $card.name
    $gb.Location = New-Object System.Drawing.Point(12, $y)
    $gb.Size = New-Object System.Drawing.Size(676, 118)
    $rows = @(
        @{ text = ('Что делает:  ' + $card.does);  color = [System.Drawing.Color]::Black },
        @{ text = ('Защищает:    ' + $card.plus);  color = [System.Drawing.Color]::FromArgb(0, 110, 40) },
        @{ text = ('Не защищает: ' + $card.minus); color = [System.Drawing.Color]::FromArgb(150, 30, 30) }
    )
    $ry = 22
    foreach ($r in $rows) {
        $l = New-Object System.Windows.Forms.Label
        $l.Text = $r.text
        $l.ForeColor = $r.color
        $l.Location = New-Object System.Drawing.Point(12, $ry)
        $l.Size = New-Object System.Drawing.Size(650, 30)
        $gb.Controls.Add($l)
        $ry += 31
    }
    return $gb
}
function Show-IntroGui {
    if (-not (Test-GuiAvailable)) { return $null }
    $form = New-Object System.Windows.Forms.Form
    $form.Text = "AppArbiter $AppVersion — знакомство"
    $form.StartPosition = 'CenterScreen'
    $form.FormBorderStyle = 'FixedDialog'
    $form.MaximizeBox = $false
    $form.MinimizeBox = $false
    $form.TopMost = $true

    $title = New-Object System.Windows.Forms.Label
    $title.Text = 'Что делает AppArbiter'
    $title.Font = New-Object System.Drawing.Font('Segoe UI', 12, [System.Drawing.FontStyle]::Bold)
    $title.Location = New-Object System.Drawing.Point(12, 10)
    $title.Size = New-Object System.Drawing.Size(692, 26)

    $lead = New-Object System.Windows.Forms.Label
    $lead.Text = ($IntroLead -join "`r`n")
    $lead.Location = New-Object System.Drawing.Point(12, 42)
    $lead.Size = New-Object System.Drawing.Size(676, 40)

    $card1 = New-IntroCard $ComponentCards[0] 88
    $card2 = New-IntroCard $ComponentCards[1] 212

    $foot = New-Object System.Windows.Forms.Label
    $foot.Text = ($IntroFooter -join "`r`n")
    $foot.ForeColor = [System.Drawing.Color]::DimGray
    $foot.Location = New-Object System.Drawing.Point(12, 338)
    $foot.Size = New-Object System.Drawing.Size(676, 54)

    $ok = New-Object System.Windows.Forms.Button
    $ok.Text = 'Далее'
    $ok.Location = New-Object System.Drawing.Point(452, 400)
    $ok.Size = New-Object System.Drawing.Size(110, 30)
    $ok.DialogResult = [System.Windows.Forms.DialogResult]::OK
    $cancel = New-Object System.Windows.Forms.Button
    $cancel.Text = 'Отмена'
    $cancel.Location = New-Object System.Drawing.Point(572, 400)
    $cancel.Size = New-Object System.Drawing.Size(116, 30)
    $cancel.DialogResult = [System.Windows.Forms.DialogResult]::Cancel

    $form.Controls.AddRange(@($title, $lead, $card1, $card2, $foot, $ok, $cancel))
    $form.AcceptButton = $ok
    $form.CancelButton = $cancel
    $form.ClientSize = New-Object System.Drawing.Size(700, 442)
    $res = $form.ShowDialog()
    $form.Dispose()
    return ($res -eq [System.Windows.Forms.DialogResult]::OK)
}
function Show-IntroConsole {
    Show-Title ("AppArbiter {0} — знакомство" -f $AppVersion)
    foreach ($line in $IntroLead) { Show-Info $line }
    Write-Host ''
    foreach ($card in $ComponentCards) {
        Write-Host ('  ' + $card.name) -ForegroundColor Cyan
        Show-Info ('    Что делает:  ' + $card.does)
        Write-Host ('    Защищает:    ' + $card.plus) -ForegroundColor Green
        Write-Host ('    Не защищает: ' + $card.minus) -ForegroundColor Yellow
        Write-Host ''
    }
    foreach ($line in $IntroFooter) { Show-Info $line }
    Write-Host ''
    $ans = Read-Host 'Продолжить установку? (Y/n)'
    if ($null -eq $ans) { $ans = '' }
    return ($ans -notmatch '^(n|no|н|нет)$')
}
function Show-Intro([bool]$useGui) {
    if ($useGui) {
        $r = Show-IntroGui
        if ($null -ne $r) { return [bool]$r }
        Show-Warn 'GUI недоступен — переключаюсь на консоль.'
    }
    return (Show-IntroConsole)
}
function Select-ComponentsGui {
    if (-not (Test-GuiAvailable)) { return $null }
    $form = New-Object System.Windows.Forms.Form
    $form.Text = "AppArbiter $AppVersion — что установить"
    $form.StartPosition = 'CenterScreen'
    $form.FormBorderStyle = 'FixedDialog'
    $form.MaximizeBox = $false
    $form.MinimizeBox = $false
    $form.TopMost = $true

    $title = New-Object System.Windows.Forms.Label
    $title.Text = 'Что установить?'
    $title.Font = New-Object System.Drawing.Font('Segoe UI', 12, [System.Drawing.FontStyle]::Bold)
    $title.Location = New-Object System.Drawing.Point(12, 10)
    $title.Size = New-Object System.Drawing.Size(692, 26)

    $lead = New-Object System.Windows.Forms.Label
    $lead.Text = 'Каждый компонент закрывает свой случай. Можно поставить оба или один.'
    $lead.Location = New-Object System.Drawing.Point(12, 42)
    $lead.Size = New-Object System.Drawing.Size(692, 20)

    $radios = @()
    $y = 72
    foreach ($c in $ComponentChoices) {
        $rb = New-Object System.Windows.Forms.RadioButton
        $rb.Text = $c.label
        $rb.Tag = $c.key
        $rb.Checked = ($c.key -eq 'all')
        $rb.Font = New-Object System.Drawing.Font('Segoe UI', 10, [System.Drawing.FontStyle]::Bold)
        $rb.Location = New-Object System.Drawing.Point(16, $y)
        $rb.Size = New-Object System.Drawing.Size(680, 24)
        $hint = New-Object System.Windows.Forms.Label
        $hint.Text = $c.hint
        $hint.ForeColor = [System.Drawing.Color]::DimGray
        # подсказки длинные и переносятся на две строки — иначе низ срезался
        $hint.Location = New-Object System.Drawing.Point(36, ($y + 26))
        $hint.Size = New-Object System.Drawing.Size(660, 38)
        $form.Controls.Add($rb)
        $form.Controls.Add($hint)
        $radios += $rb
        $y += 76
    }

    $ok = New-Object System.Windows.Forms.Button
    $ok.Text = 'Далее'
    $ok.Location = New-Object System.Drawing.Point(452, ($y + 6))
    $ok.Size = New-Object System.Drawing.Size(110, 30)
    $ok.DialogResult = [System.Windows.Forms.DialogResult]::OK
    $cancel = New-Object System.Windows.Forms.Button
    $cancel.Text = 'Отмена'
    $cancel.Location = New-Object System.Drawing.Point(572, ($y + 6))
    $cancel.Size = New-Object System.Drawing.Size(116, 30)
    $cancel.DialogResult = [System.Windows.Forms.DialogResult]::Cancel
    $form.Controls.AddRange(@($title, $lead, $ok, $cancel))
    $form.AcceptButton = $ok
    $form.CancelButton = $cancel
    $form.ClientSize = New-Object System.Drawing.Size(716, ($y + 56))

    $res = $form.ShowDialog()
    if ($res -ne [System.Windows.Forms.DialogResult]::OK) { $form.Dispose(); return @{ cancelled = $true } }
    $key = 'all'
    foreach ($rb in $radios) { if ($rb.Checked) { $key = [string]$rb.Tag } }
    $form.Dispose()
    return $key
}
function Select-ComponentsConsole {
    Show-Title 'Что установить?'
    for ($i = 0; $i -lt $ComponentChoices.Count; $i++) {
        $c = $ComponentChoices[$i]
        Show-Info ("{0}. {1}" -f ($i + 1), $c.label)
        Show-Info ('     ' + $c.hint)
    }
    $ans = Read-Host 'Выбор [1]'
    if ($null -eq $ans) { $ans = '' }
    $n = 0
    if ([int]::TryParse($ans.Trim(), [ref]$n)) {
        if ($n -ge 1 -and $n -le $ComponentChoices.Count) { return $ComponentChoices[$n - 1].key }
        Show-Warn 'Неизвестный пункт — выбран вариант «всё вместе».'
    }
    return 'all'
}
function Select-Components([bool]$useGui) {
    if ($useGui) {
        $r = Select-ComponentsGui
        if (Test-GuiCancelled $r) { throw (New-Object System.OperationCanceledException 'Установка отменена.') }
        if ($null -ne $r -and $r -ne '') { return $r }
        Show-Warn 'GUI недоступен — переключаюсь на консольный выбор.'
    }
    return (Select-ComponentsConsole)
}
# Интерактивная установка только без -Silent, -Clients и -Components (находка 44).
function Test-InteractiveInstall([bool]$silent, [string]$clients, [string]$components) {
    return (-not $silent -and $clients -eq '' -and $components -eq '')
}
# Неинтерактивный состав: без -Components сохраняем прежнее поведение (только сторож),
# но заданный -Launchers (кроме none) поднимает состав до «всё вместе».
function Resolve-ComponentsParam([string]$value, [string]$launchers) {
    if ($value -ne '') {
        $v = $value.Trim().ToLowerInvariant()
        if (@('all', 'guard', 'launcher') -contains $v) { return $v }
        throw "Неизвестный -Components '$value'. Допустимо: all, guard, launcher."
    }
    if ($launchers -ne '' -and $launchers.Trim().ToLowerInvariant() -ne 'none') { return 'all' }
    return 'guard'
}
# Фактически установленные компоненты — для Update и Status.
function Get-InstalledComponents {
    $guard = [bool](Get-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue)
    $launcher = Test-Path (Join-Path $DataDir 'launchers')
    if (-not $guard -and -not $launcher) { return 'none' }
    if ($guard -and -not $launcher) { return 'guard' }
    if ($launcher -and -not $guard) { return 'launcher' }
    return 'all'
}

# ---------- ярлыки-лаунчеры (шаг 3) ----------
# Костыль против VPN на роутере: на ПК нет процесса/адаптера/маршрута, монитор слеп.
# Лаунчер спрашивает 3 внешних сервиса о стране выходного IP перед запуском.
$LauncherExplanation = @(
    'Что это: ярлыки, которые перед запуском спрашивают 3 внешних сервиса,',
    'в какой стране выходной IP, и запускают программу только при RU.',
    '',
    'Защищает:',
    '  - от запуска рабочего ПО, когда VPN на роутере УЖЕ включён.',
    '',
    'Не защищает:',
    '  - VPN включили на роутере во время работы программы;',
    '  - запуск в обход ярлыка: старый ярлык, прямой exe, автозапуск;',
    '  - VPN с российским выходным IP;',
    '  - split-routing на роутере (часть трафика идёт мимо туннеля).',
    '',
    'Если сервисы не ответили или вернули разные страны — спросит,',
    'проверили ли вы вручную, что VPN на роутере выключен.',
    '',
    'Программы из списка получают эту проверку страны. Для правила',
    '«не запускать, пока рабочий VPN включён» ниже есть отдельный блок:',
    'он даёт один ярлык на рабочем столе и проверку хоста, а не страны.'
)
$LauncherScheme = @(
    'Ярлык -> 3 сервиса: страна выходного IP?',
    '   RU                 -> окно "Регион RU" 3 с -> запуск',
    '   не RU              -> стоп + "Всё равно запустить"',
    '   нет ответа/разные  -> вопрос: проверьте VPN вручную'
)
$LauncherOldWarn = 'Прежние ярлыки и прямой запуск exe обходят проверку. Старые ярлыки не удаляются.'

function Get-LauncherApp([string]$id) {
    return ($LauncherApps | Where-Object { $_.id -eq $id } | Select-Object -First 1)
}
function Find-LauncherExe($app) {
    if ($app.ContainsKey('exePath') -and $app.exePath) {
        if (Test-Path -LiteralPath $app.exePath) { return $app.exePath }
        return $null
    }
    if (-not $app.dir) { return $null }
    if (-not (Test-Path $app.dir)) { return $null }
    $found = Get-ChildItem -Path $app.dir -Filter ($app.proc + '.exe') -Recurse -File -ErrorAction SilentlyContinue |
        Select-Object -First 1
    if ($null -eq $found) { return $null }
    return $found.FullName
}

# Индекс установленных exe: имя файла без расширения -> полный путь.
# Нужен, чтобы предлагать ярлыки для всех клиентов каталога, а не только для трёх рабочих.
# Обход дисков долгий, поэтому строится один раз за запуск и переиспользуется.
# Перебор идёт средствами .NET: без объекта PowerShell на каждый файл и без захода
# в junction и символьные ссылки, по которым Get-ChildItem уходит по кругу.
function Get-ExeIndex {
    param($Pump = $null)
    if ($script:ExeIndexReady) { return $script:ExeIndexCache }
    if (-not $Pump -and $script:StepPump) { $Pump = $script:StepPump }
    $visited = 0
    $sw = [System.Diagnostics.Stopwatch]::StartNew()
    $map = @{}
    $unreadable = 0   # папки, к которым нет доступа: не мешают поиску, но учитываются
    $seen = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
    $roots = @($env:ProgramFiles, ${env:ProgramFiles(x86)}, (Join-Path $env:LOCALAPPDATA 'Programs'), $env:LOCALAPPDATA)
    foreach ($root in $roots) {
        if (-not $root) { continue }
        if (-not [System.IO.Directory]::Exists($root)) { continue }
        $queue = New-Object System.Collections.Queue
        $queue.Enqueue(@($root, 0))
        while ($queue.Count -gt 0) {
            $node = $queue.Dequeue()
            $dir = [string]$node[0]
            $depth = [int]$node[1]
            # LocalAppData\Programs лежит внутри LocalAppData: каждую папку посещаем один раз
            if (-not $seen.Add($dir.TrimEnd('\'))) { continue }
            $visited++
            if ($Pump -and (($visited % 50) -eq 0)) { & $Pump }
            $di = New-Object System.IO.DirectoryInfo $dir
            try {
                foreach ($f in $di.EnumerateFiles('*.exe')) {
                    # маска *.exe в Windows попадает и в имена вида name.exe1 — их отбрасываем
                    if (-not $f.Name.EndsWith('.exe', [System.StringComparison]::OrdinalIgnoreCase)) { continue }
                    $key = $f.Name.Substring(0, $f.Name.Length - 4).ToLowerInvariant()
                    if (-not $map.ContainsKey($key)) { $map[$key] = $f.FullName }
                }
            } catch { $unreadable++ }
            if ($depth -lt 4) {
                try {
                    foreach ($d in $di.EnumerateDirectories()) {
                        # символьные ссылки и junction не проходим: они ведут по кругу и наружу корня
                        if (([int]$d.Attributes -band [int][System.IO.FileAttributes]::ReparsePoint) -ne 0) { continue }
                        $queue.Enqueue(@($d.FullName, ($depth + 1)))
                    }
                } catch { $unreadable++ }
            }
        }
    }
    $sw.Stop()
    $script:ExeIndexSecs = [math]::Round($sw.Elapsed.TotalSeconds, 1)
    $script:ExeIndexUnreadable = $unreadable
    $script:ExeIndexBuilds = ([int]$script:ExeIndexBuilds) + 1
    $script:ExeIndexCache = $map
    $script:ExeIndexReady = $true
    return $map
}
function Reset-ExeIndex {
    $script:ExeIndexCache = $null
    $script:ExeIndexReady = $false
    $script:ExeIndexUnreadable = 0
}

# Клиенты каталога, у которых нашёлся exe. Порядок — как в каталоге.
function Get-InstalledLauncherApps($catalog) {
    $out = @()
    if ($null -eq $catalog) { return $out }
    $map = Get-ExeIndex
    foreach ($c in @($catalog)) {
        # CLI-ядра (xray, sing-box: файлы внутри папок GUI-клиентов) не предлагают
        # как программы для ярлыков — их ярлык запускал бы ядро без GUI.
        if ($c.PSObject.Properties.Name -contains 'noLauncher' -and $c.noLauncher) { continue }
        $names = @()
        foreach ($m in @($c.match)) {
            if ($null -eq $m) { continue }
            if ($m.PSObject.Properties.Name -contains 'parentName' -and $m.parentName) { continue }
            if ($m.name) { $names += ([string]$m.name).ToLowerInvariant() }
        }
        $hit = $null
        foreach ($n in $names) {
            if ($map.ContainsKey($n)) { $hit = $map[$n]; break }
        }
        if ($hit) { $out += @{ id = $c.id; label = $c.label; exePath = $hit } }
    }
    return $out
}

# Итоговый список для шага ярлыков: найденные в системе клиенты каталога;
# если ничего не нашли — прежние три рабочих приложения по папкам.
function Build-LauncherAppList($catalog) {
    $found = @(Get-InstalledLauncherApps $catalog)
    if ($found.Count -gt 0) { return $found }
    return @($LauncherApps)
}
# Поиск exe личного VPN: папка установки у клиентов разная, ищем по имени файла.
# Обычное имя берётся из индекса мгновенно; обход дисков остался только для масок.
function Find-AnyExe([string[]]$patterns) {
    $map = Get-ExeIndex
    foreach ($pat in $patterns) {
        if (-not $pat) { continue }
        if ($pat.IndexOfAny([char[]]'*?') -ge 0) { continue }
        $key = ([System.IO.Path]::GetFileNameWithoutExtension($pat)).ToLowerInvariant()
        if ($map.ContainsKey($key) -and (Test-Path -LiteralPath $map[$key])) { return $map[$key] }
    }
    $roots = @($env:ProgramFiles, ${env:ProgramFiles(x86)}, (Join-Path $env:LOCALAPPDATA 'Programs'), $env:LOCALAPPDATA)
    foreach ($root in $roots) {
        if (-not $root) { continue }
        if (-not (Test-Path -LiteralPath $root)) { continue }
        foreach ($pat in $patterns) {
            $hit = Get-ChildItem -LiteralPath $root -Filter $pat -Recurse -Depth 4 -File -ErrorAction SilentlyContinue |
                Select-Object -First 1
            if ($hit) { return $hit.FullName }
        }
    }
    return $null
}

function Get-PersonalLauncherApp([string]$id) {
    return ($PersonalLauncherApps | Where-Object { $_.id -eq $id } | Select-Object -First 1)
}

# Личные клиенты для шага сторожа: из каталога, у которых найден exe.
# Если не нашли ни одного — прежняя пара Happ/INCY, чтобы шаг остался рабочим.
function Build-PersonalLauncherList($catalog) {
    $out = @()
    if ($null -ne $catalog) {
        $map = Get-ExeIndex
        foreach ($c in @($catalog)) {
            if ($c.defaultGroup -eq 'work') { continue }
            # CLI-ядра не показываем и в стороже: ярлык запускал бы ядро без GUI
            if ($c.PSObject.Properties.Name -contains 'noLauncher' -and $c.noLauncher) { continue }
            $names = @()
            foreach ($m in @($c.match)) {
                if ($null -eq $m) { continue }
                if ($m.PSObject.Properties.Name -contains 'parentName' -and $m.parentName) { continue }
                if ($m.name) { $names += ([string]$m.name).ToLowerInvariant() }
            }
            $hit = $null
            foreach ($n in $names) {
                if ($map.ContainsKey($n)) { $hit = $map[$n]; break }
            }
            if ($hit) {
                $out += @{ id = $c.id; label = $c.label; exePath = $hit; patterns = @($names | ForEach-Object { $_ + '.exe' }) }
            }
        }
    }
    if ($out.Count -eq 0) { return @($PersonalLauncherFallback) }
    return $out
}

# Списки программ для шага ярлыков. Строятся один раз и только когда ярлыки нужны:
# для состава «только Watch» обход дисков не требуется. Карточка закрывает паузу поиска.
function Ensure-LauncherLists($catalog, [bool]$useGui) {
    if ($script:LauncherListsReady) { return }
    $notice = Start-StepNotice 'Ищу установленные программы (Program Files, LocalAppData)' $useGui
    # @(): результат функции из одного элемента PowerShell разворачивает в голую
    # хеш-таблицу, и $list[0] стал бы $null (индексация хеша по ключу 0) — сторож терял appId.
    $script:LauncherApps = @(Build-LauncherAppList $catalog)
    $script:PersonalLauncherApps = @(Build-PersonalLauncherList $catalog)
    $script:LauncherListsReady = $true
    $done = "Программы каталога найдены: {0}, из них личных: {1} ({2} с)" -f @($script:LauncherApps).Count, @($script:PersonalLauncherApps).Count, $script:ExeIndexSecs
    if ($null -eq $script:ExeIndexSecs) { $done = "Программы каталога найдены: {0}, из них личных: {1}" -f @($script:LauncherApps).Count, @($script:PersonalLauncherApps).Count }
    if ([int]$script:ExeIndexUnreadable -gt 0) { $done += ", папок без доступа: $($script:ExeIndexUnreadable)" }
    Stop-StepNotice $notice $done
}

# Проверка-сторож: рабочий хост должен быть НЕдоступен (значит рабочий VPN выключен).
function New-GuardCheck([string]$method, [string]$guardHost, [int]$port, [string]$url) {
    if (@('tcp', 'ping', 'http') -notcontains $method) { $method = 'tcp' }
    if ($port -lt 1 -or $port -gt 65535) { $port = 443 }
    return [ordered]@{
        country = [ordered]@{ enabled = $false; mode = 'allow'; code = 'RU' }
        host    = [ordered]@{ enabled = $true; method = $method; host = $guardHost; port = $port; url = $url; expect = 'down'; timeoutSec = 3 }
        onFail  = 'block'
    }
}

function Resolve-PersonalGuardConsole {
    Show-Info 'Ярлык личного VPN — отдельный ярлык для программы из списка поддерживаемых личных VPN (например, Happ).'
    Show-Info '  создаётся один ярлык на рабочем столе; проверка — доступность рабочего хоста.'
    Show-Info 'Он не запустит личный VPN, если рабочий VPN уже включён: Gate проверяет рабочий'
    Show-Info 'хост, который виден только из-под рабочего VPN, и требует, чтобы хост был НЕдоступен.'
    Show-Info '  Хост доступен  -> рабочий VPN включён, запуск блокируется с подсказкой.'
    Show-Info '  Хост недоступен -> рабочий VPN выключен, личный VPN запускается.'
    Show-Info 'Способы: TCP host:port (надёжнее всего), ping (часто режется файрволом), HTTP-ответ 2xx/3xx (редиректы учитываются).'
    Show-Info 'Хост вводите сами: например, mob22.example.com (внутренний адрес рабочего портала).'
    Show-Info 'Порт и URL уточняются позже в Конструкторе ярлыков (трей -> Настройки).'
    Show-Info 'Список программ — установленные поддерживаемые личные VPN из каталога AppArbiter.'
    Show-Info 'Если нужной программы нет: установите её и запустите установщик снова.'
    $a = Read-Host 'Создать ярлык личного VPN с такой проверкой? (y/N)'
    if ($a -notmatch '^(y|yes|д|да)$') { return @{ enabled = $false } }

    for ($i = 0; $i -lt $PersonalLauncherApps.Count; $i++) {
        $pa = $PersonalLauncherApps[$i]
        $exe = Find-AnyExe $pa.patterns
        $mark = ''
        if ($null -eq $exe) { $mark = '  [не найдена]' } else { $mark = '  —  ' + $exe }
        Show-Info ("  {0}. {1}{2}" -f ($i + 1), $pa.label, $mark)
    }
    $pick = Read-Host 'Программа [1]'
    $idx = 0
    if (-not [int]::TryParse(($pick -replace '\s', ''), [ref]$idx)) { $idx = 1 }
    if ($idx -lt 1 -or $idx -gt $PersonalLauncherApps.Count) { $idx = 1 }
    $app = $PersonalLauncherApps[$idx - 1]

    Show-Info 'Способ проверки: 1 — TCP host:port (надёжнее всего), 2 — ping, 3 — HTTP-ответ 2xx/3xx'
    $m = Read-Host 'Способ [1]'
    $method = 'tcp'
    switch (($m -replace '\s', '')) {
        '2' { $method = 'ping' }
        '3' { $method = 'http' }
        default { $method = 'tcp' }
    }

    $hostName = ''
    for ($try = 0; $try -lt 3 -and -not $hostName; $try++) {
        $hAns = Read-Host 'Рабочий хост (имя или IP, например mob22.example.com)'
        if ($null -ne $hAns) { $hostName = ([string]$hAns).Trim() }
        if (-not $hostName) { Show-Warn 'Хост обязателен для сторожа: введите имя или IP.' }
    }
    if (-not $hostName) {
        Show-Warn 'Хост не указан — ярлык личного VPN не создаётся.'
        return @{ enabled = $false }
    }

    $port = 443
    if ($method -ne 'ping') {
        $p = Read-Host 'Порт (Enter — 443)'
        $pn = 0
        if ([int]::TryParse((([string]$p) -replace '\s', ''), [ref]$pn) -and $pn -ge 1 -and $pn -le 65535) { $port = $pn }
    }
    $url = ''
    if ($method -eq 'http') {
        $u = Read-Host 'URL для проверки (Enter — http://хост:порт/)'
        if ($null -ne $u) { $url = ([string]$u).Trim() }
    }
    return @{ enabled = $true; appId = $app.id; method = $method; host = $hostName; port = $port; url = $url }
}

function Get-LauncherShortcutDir([string]$location) {
    if ($location -eq 'startmenu') {
        $programs = [Environment]::GetFolderPath('Programs')
        if (-not $programs) { return $null }
        return (Join-Path $programs 'AppArbiter')
    }
    return [Environment]::GetFolderPath('Desktop')
}
function Show-LauncherStepText([string]$StepTitle) {
    Show-Title $StepTitle
    foreach ($line in $LauncherExplanation) { Show-Info $line }
    Write-Host ''
    foreach ($line in $LauncherScheme) { Show-Info $line }
    Write-Host ''
    Show-Warn $LauncherOldWarn
    Write-Host ''
}

function Select-LaunchersConsole([string]$StepTitle) {
    Show-LauncherStepText $StepTitle
    Show-Info 'Программы (по умолчанию выбраны все):'
    for ($i = 0; $i -lt $LauncherApps.Count; $i++) {
        $a = $LauncherApps[$i]
        $path = ''
        if ($a.ContainsKey('exePath')) { $path = $a.exePath } else { $path = $a.dir }
        $mark = ''
        if (-not (Test-Path -LiteralPath $path)) { $mark = '  [не найдено]' }
        Show-Info ("  {0}. {1}  —  {2}{3}" -f ($i + 1), $a.label, $path, $mark)
    }
    $ans = Read-Host 'Номера через запятую (Enter — все программы, 0 — пропустить шаг)'
    if ($null -eq $ans) { $ans = '' }
    $raw = ([string]$ans).Trim()
    $apps = @()
    if ($raw -eq '') {
        $apps = @($LauncherApps | ForEach-Object { $_.id })
    } elseif (@('0', 'none', 'нет') -contains $raw.ToLowerInvariant()) {
        $apps = @()
    } else {
        foreach ($part in ($raw -split ',')) {
            $n = 0
            if ([int]::TryParse($part.Trim(), [ref]$n)) {
                if ($n -ge 1 -and $n -le $LauncherApps.Count) { $apps += $LauncherApps[$n - 1].id }
            }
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
    $c = Read-Host 'Установить Конструктор ярлыков — отдельную программу? (y/N)'
    $wantCtor = $false
    if ($c -match '^(y|yes|д|да)$') { $wantCtor = $true }
    $guard = Resolve-PersonalGuardConsole
    return @{ apps = $apps; locations = $locations; ctor = $wantCtor; guard = $guard }
}

function Select-LaunchersGui([string]$StepTitle) {
    try {
        Add-Type -AssemblyName System.Windows.Forms -ErrorAction Stop
        Add-Type -AssemblyName System.Drawing -ErrorAction Stop
    } catch { return $null }

    $form = New-Object System.Windows.Forms.Form
    $form.Text = "AppArbiter — $StepTitle"
    $form.StartPosition = 'CenterScreen'
    $form.FormBorderStyle = 'FixedDialog'
    $form.MaximizeBox = $false
    $form.MinimizeBox = $false
    $form.TopMost = $true

    $title = New-Object System.Windows.Forms.Label
    $title.Text = "$StepTitle (необязательно)"
    $title.Font = New-Object System.Drawing.Font('Segoe UI', 11, [System.Drawing.FontStyle]::Bold)
    $title.Location = New-Object System.Drawing.Point(12, 12)
    $title.Size = New-Object System.Drawing.Size(660, 24)

    $expl = New-Object System.Windows.Forms.Label
    $expl.Text = ($LauncherExplanation -join "`r`n")
    $expl.Location = New-Object System.Drawing.Point(12, 42)
    $expl.Size = New-Object System.Drawing.Size(660, 200)

    $scheme = New-Object System.Windows.Forms.Label
    $scheme.Text = ($LauncherScheme -join "`r`n")
    $scheme.Font = New-Object System.Drawing.Font('Consolas', 9)
    $scheme.Location = New-Object System.Drawing.Point(12, 246)
    $scheme.Size = New-Object System.Drawing.Size(660, 72)

    $warn = New-Object System.Windows.Forms.Label
    $warn.Text = $LauncherOldWarn
    $warn.ForeColor = [System.Drawing.Color]::DarkRed
    $warn.Location = New-Object System.Drawing.Point(12, 322)
    $warn.Size = New-Object System.Drawing.Size(660, 32)

    $lbl = New-Object System.Windows.Forms.Label
    $lbl.Text = 'Обычные ярлыки — проверка страны = RU (все программы выбраны по умолчанию, лишние снимите):'
    $lbl.Location = New-Object System.Drawing.Point(12, 358)
    $lbl.Size = New-Object System.Drawing.Size(660, 18)

    $list = New-Object System.Windows.Forms.CheckedListBox
    $list.CheckOnClick = $true
    $list.Location = New-Object System.Drawing.Point(12, 380)
    $list.Size = New-Object System.Drawing.Size(660, 76)
    foreach ($a in $LauncherApps) {
        $path = ''
        if ($a.ContainsKey('exePath')) { $path = $a.exePath } else { $path = $a.dir }
        $mark = ''
        if (-not (Test-Path -LiteralPath $path)) { $mark = '   [не найдено]' }
        # по умолчанию отмечены все найденные программы; лишние пользователь снимает
        [void]$list.Items.Add(('{0}  —  {1}{2}' -f $a.label, $path, $mark), $true)
    }

    $cbDesktop = New-Object System.Windows.Forms.CheckBox
    $cbDesktop.Text = 'Рабочий стол'
    $cbDesktop.Checked = $true
    $cbDesktop.Location = New-Object System.Drawing.Point(12, 464)
    $cbDesktop.Size = New-Object System.Drawing.Size(180, 22)

    $cbMenu = New-Object System.Windows.Forms.CheckBox
    $cbMenu.Text = 'Меню Пуск'
    $cbMenu.Checked = $false
    $cbMenu.Location = New-Object System.Drawing.Point(200, 464)
    $cbMenu.Size = New-Object System.Drawing.Size(180, 22)

    # «Выбрать все» влияет ТОЛЬКО на программы списка, места ярлыков не трогает
    $all3 = New-Object System.Windows.Forms.Button
    $all3.Text = 'Выбрать все'
    $all3.Location = New-Object System.Drawing.Point(400, 462)
    $all3.Size = New-Object System.Drawing.Size(140, 26)
    $all3.add_Click({
        $allOn = $true
        for ($i = 0; $i -lt $list.Items.Count; $i++) { if (-not $list.GetItemChecked($i)) { $allOn = $false; break } }
        for ($i = 0; $i -lt $list.Items.Count; $i++) { $list.SetItemChecked($i, (-not $allOn)) }
    })

    $ok = New-Object System.Windows.Forms.Button
    $ok.Text = 'Создать выбранные'
    $ok.Location = New-Object System.Drawing.Point(390, 716)
    $ok.Size = New-Object System.Drawing.Size(150, 30)
    $ok.DialogResult = [System.Windows.Forms.DialogResult]::OK
    $skip = New-Object System.Windows.Forms.Button
    $skip.Text = 'Пропустить'
    $skip.Location = New-Object System.Drawing.Point(550, 716)
    $skip.Size = New-Object System.Drawing.Size(120, 30)
    $skip.DialogResult = [System.Windows.Forms.DialogResult]::Cancel

    $cbCtor = New-Object System.Windows.Forms.CheckBox
    $cbCtor.Text = 'Установить Конструктор ярлыков'
    $cbCtor.Location = New-Object System.Drawing.Point(12, 492)
    $cbCtor.Size = New-Object System.Drawing.Size(320, 22)
    $cbCtor.Checked = $true
    $lblCtor = New-Object System.Windows.Forms.Label
    $lblCtor.Text = 'Отдельная программа: добавляет свои программы и проверки, не трогая уже созданные ярлыки. Запускается из меню трея или своим ярлыком.'
    $lblCtor.ForeColor = [System.Drawing.Color]::DimGray
    $lblCtor.Location = New-Object System.Drawing.Point(32, 514)
    $lblCtor.Size = New-Object System.Drawing.Size(640, 32)

    # ---------- личный VPN: ярлык-сторож ----------
    $cbGuard = New-Object System.Windows.Forms.CheckBox
    $cbGuard.Text = 'Ярлык личного VPN: не запускать, если рабочий VPN включён'
    $cbGuard.Location = New-Object System.Drawing.Point(12, 552)
    $cbGuard.Size = New-Object System.Drawing.Size(536, 22)

    $lblPers = New-Object System.Windows.Forms.Label
    $lblPers.Text = 'Программа'
    $lblPers.Location = New-Object System.Drawing.Point(12, 580)
    $lblPers.Size = New-Object System.Drawing.Size(120, 18)
    $cboPers = New-Object System.Windows.Forms.ComboBox
    $cboPers.DropDownStyle = 'DropDownList'
    $cboPers.Location = New-Object System.Drawing.Point(12, 600)
    $cboPers.Size = New-Object System.Drawing.Size(140, 24)
    foreach ($pa in $PersonalLauncherApps) { [void]$cboPers.Items.Add($pa.label) }
    if ($cboPers.Items.Count -gt 0) { $cboPers.SelectedIndex = 0 }

    $lblM = New-Object System.Windows.Forms.Label
    $lblM.Text = 'Способ проверки'
    $lblM.Location = New-Object System.Drawing.Point(164, 580)
    $lblM.Size = New-Object System.Drawing.Size(150, 18)
    $cboM = New-Object System.Windows.Forms.ComboBox
    $cboM.DropDownStyle = 'DropDownList'
    $cboM.Location = New-Object System.Drawing.Point(164, 600)
    $cboM.Size = New-Object System.Drawing.Size(140, 24)
    foreach ($m in @('TCP host:port — надёжнее', 'ping — часто режется файрволом', 'HTTP-ответ 2xx/3xx — редиректы учитываются')) {
        [void]$cboM.Items.Add($m)
    }
    $cboM.SelectedIndex = 0

    $lblH = New-Object System.Windows.Forms.Label
    $lblH.Text = 'Рабочий хост (имя или IP)'
    $lblH.Location = New-Object System.Drawing.Point(316, 580)
    $lblH.Size = New-Object System.Drawing.Size(200, 18)
    $txtH = New-Object System.Windows.Forms.TextBox
    $txtH.Location = New-Object System.Drawing.Point(316, 600)
    $txtH.Size = New-Object System.Drawing.Size(200, 24)

    $lblP = New-Object System.Windows.Forms.Label
    $lblP.Text = 'Порт'
    $lblP.Location = New-Object System.Drawing.Point(528, 580)
    $lblP.Size = New-Object System.Drawing.Size(60, 18)
    $numP = New-Object System.Windows.Forms.NumericUpDown
    $numP.Location = New-Object System.Drawing.Point(528, 600)
    $numP.Size = New-Object System.Drawing.Size(70, 24)
    $numP.Minimum = 1
    $numP.Maximum = 65535
    $numP.Value = 443

    $lblGuardHint = New-Object System.Windows.Forms.Label
    $lblGuardHint.Text = @(
        'Ярлык не запустит личный VPN, если рабочий VPN уже включён.',
        'Gate проверяет рабочий хост, который виден только из-под рабочего VPN:',
        'он должен быть НЕдоступен. Хост вводите сами — например, mob22.example.com',
        '(внутренний адрес рабочего портала). Порт и URL можно уточнить позже в Конструкторе ярлыков.',
        'Список программ — установленные поддерживаемые личные VPN из каталога AppArbiter.',
        'Если нужной программы нет: установите её и запустите установщик снова.'
    ) -join "`r`n"
    $lblGuardHint.ForeColor = [System.Drawing.Color]::DimGray
    $lblGuardHint.Location = New-Object System.Drawing.Point(12, 630)
    $lblGuardHint.Size = New-Object System.Drawing.Size(660, 76)

    $btnGuardHelp = New-Object System.Windows.Forms.Button
    $btnGuardHelp.Text = 'Что это?'
    $btnGuardHelp.Location = New-Object System.Drawing.Point(556, 550)
    $btnGuardHelp.Size = New-Object System.Drawing.Size(116, 26)
    $btnGuardHelp.add_Click({
        $helpText = @(
            'Ярлык личного VPN',
            '',
            'Это отдельный ярлык для программы из списка поддерживаемых личных VPN (например, Happ). Он нужен,',
            'чтобы личный VPN не поднялся, пока работает рабочий: два туннеля конфликтуют.',
            '',
            'Как работает проверка:',
            '  1. Вы указываете рабочий хост (например, mob22.example.com) — виден только из-под рабочего VPN.',
            '  2. При запуске ярлыка Gate проверяет этот хост выбранным способом.',
            '  3. Хост доступен — значит рабочий VPN включён, ярлык блокирует запуск',
            '     и показывает подсказку закрыть рабочий VPN.',
            '  4. Хост недоступен — рабочий VPN выключен, личный VPN запускается.',
            '',
            'Способы проверки:',
            '  TCP host:port — надёжнее всего: проверяет, что порт отвечает.',
            '  ping — ждёт эхо-ответ; часто режется файрволом.',
            '  HTTP-ответ 2xx/3xx — успех при коде 2xx/3xx после редиректов; для сторожа любой ответ, даже 403, значит «хост жив».',
            '',
            'Если проверка не нужна — оставьте галочку снятой: ярлык для рабочего ПО',
            'создаётся отдельно, выше.',
            '',
            'Порт и URL можно уточнить позже: трей → Настройки → Конструктор ярлыков.'
        ) -join "`r`n"
        [void][System.Windows.Forms.MessageBox]::Show($helpText, 'AppArbiter — ярлык личного VPN')
    })

    $guardCtrls = @($cboPers, $cboM, $txtH, $numP)
    foreach ($gc in $guardCtrls) { $gc.Enabled = $false }
    $syncGuardFields = {
        $on = [bool]$cbGuard.Checked
        $cboPers.Enabled = $on
        $cboM.Enabled = $on
        $txtH.Enabled = $on
        # ping не использует порт; для http порт входит в URL по умолчанию
        $numP.Enabled = ($on -and ($cboM.SelectedIndex -ne 1))
    }
    $cbGuard.add_Click({ & $syncGuardFields })
    $cboM.add_SelectedIndexChanged({ & $syncGuardFields })

    $form.Controls.AddRange(@($title, $expl, $scheme, $warn, $lbl, $list, $cbDesktop, $cbMenu, $all3, $cbCtor, $lblCtor, $cbGuard, $btnGuardHelp, $lblPers, $cboPers, $lblM, $cboM, $lblH, $txtH, $lblP, $numP, $lblGuardHint, $ok, $skip))
    $form.AcceptButton = $ok
    $form.CancelButton = $skip
    # диалог не должен вылезать за экран: на 1366x768 рабочая область ниже 760 px
    $wc = 700
    $hc = 764
    $wa = [System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea
    if ($wa.Height - 56 -lt $hc) { $hc = [Math]::Max(420, ($wa.Height - 56)) }
    $form.AutoScroll = $true
    $form.ClientSize = New-Object System.Drawing.Size($wc, $hc)

    $res = [System.Windows.Forms.DialogResult]::None
    while ($true) {
        $form.DialogResult = [System.Windows.Forms.DialogResult]::None
        $res = $form.ShowDialog()
        if ($res -ne [System.Windows.Forms.DialogResult]::OK) { break }
        # галочка личного VPN без хоста: не закрываем диалог молча, а переспрашиваем
        if ($cbGuard.Checked -and -not ([string]$txtH.Text).Trim()) {
            [void][System.Windows.Forms.MessageBox]::Show('Укажите рабочий хост или снимите галочку «Ярлык личного VPN».', 'AppArbiter')
            continue
        }
        break
    }
    $apps = @()
    $locations = @()
    $wantCtor = $false
    if ($res -eq [System.Windows.Forms.DialogResult]::OK) {
        for ($i = 0; $i -lt $list.Items.Count; $i++) {
            if ($list.GetItemChecked($i)) { $apps += $LauncherApps[$i].id }
        }
        if ($cbDesktop.Checked) { $locations += 'desktop' }
        if ($cbMenu.Checked) { $locations += 'startmenu' }
        $wantCtor = $cbCtor.Checked
    }

    $guard = @{ enabled = $false }
    if ($res -eq [System.Windows.Forms.DialogResult]::OK -and $cbGuard.Checked) {
        $ghost = ([string]$txtH.Text).Trim()
        $gapp = $PersonalLauncherApps[$cboPers.SelectedIndex]
        $gmethod = 'tcp'
        if ($cboM.SelectedIndex -ge 0) { $gmethod = @('tcp', 'ping', 'http')[$cboM.SelectedIndex] }
        $guard = @{ enabled = $true; appId = $gapp.id; method = $gmethod; host = $ghost; port = [int]$numP.Value; url = '' }
        # одна программа — один ярлык: сторож заменяет обычный ярлык той же программы
        $apps = @($apps | Where-Object { $_ -ne $guard.appId })
    }

    $selText = 'шаг ярлыков: обычные=[' + ($apps -join ', ') + '] места=[' + ($locations -join ', ') + '] конструктор=' + $wantCtor
    if ($guard.enabled) { $selText += ' личный VPN=' + $guard.appId + ' ' + $guard.method + ' ' + $guard.host + ':' + $guard.port }
    else { $selText += ' личный VPN=нет' }
    Write-InstallLog $selText

    $form.Dispose()
    return @{ apps = @($apps); locations = @($locations); ctor = $wantCtor; guard = $guard }
}

function Resolve-LauncherSelection([bool]$useGui, [int]$step, [int]$total) {
    $title = "Шаг {0} из {1} — ярлыки с проверкой страны выходного IP" -f $step, $total
    if ($useGui) {
        $gui = Select-LaunchersGui $title
        if ($null -ne $gui) { return $gui }
        Show-Warn 'GUI недоступен — переключаюсь на консольный выбор.'
    }
    return Select-LaunchersConsole $title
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
    $target = Join-Path $dst $LauncherScript
    # старая копия защищена Deny записи для Users (а через Users — и для админа):
    # снимаем запрет перед перезаписью, затем защищаем заново (находка 03).
    Unprotect-RuntimeFile $target
    Copy-Item $src $target -Force
    Protect-RuntimeFiles
    Show-Ok "Лаунчер: $target"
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
    if ($entry.ContainsKey('guard') -and $entry.guard) {
        $lnk.Description = 'AppArbiter: не запускать ' + $entry.label + ', если включён рабочий VPN'
    } else {
        $lnk.Description = 'AppArbiter: проверка страны выходного IP перед запуском ' + $entry.label
    }
    $lnk.Save()
    Show-Ok "Ярлык: $lnkPath"
    return $true
}

# Конструктор ярлыков: отдельная утилита + её ярлык.
function Install-ShortcutBuilder($locations) {
    $src = Join-Path $InstallDir 'AppArbiterShortcuts.ps1'
    $dst = Join-Path $DataDir 'AppArbiterShortcuts.ps1'
    if (Test-Path -LiteralPath $src) {
        Unprotect-RuntimeFile $dst
        Copy-Item -LiteralPath $src -Destination $dst -Force
        # После копирования скрипт снова защищается от записи Users (находка 29): без
        # этого при составе «только Gate» он оставался с наследуемым Users: Modify.
        Protect-RuntimeFiles
        Show-Ok "Конструктор: $dst"
    }
    if (-not (Test-Path -LiteralPath $dst)) { Show-Warn 'AppArbiterShortcuts.ps1 не найден — Конструктор не установлен.'; return }
    $locs = @($locations)
    if ($locs.Count -eq 0) { $locs = @('desktop') }
    $n = 0
    foreach ($loc in $locs) {
        $dir = Get-LauncherShortcutDir $loc
        if (-not $dir) { continue }
        if (-not (Test-Path -LiteralPath $dir)) { New-Item -Path $dir -ItemType Directory -Force | Out-Null }
        $lnkPath = Join-Path $dir 'Конструктор ярлыков.lnk'
        $ws = New-Object -ComObject WScript.Shell
        $lnk = $ws.CreateShortcut($lnkPath)
        $lnk.TargetPath = "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe"
        $lnk.Arguments = '-NoProfile -STA -ExecutionPolicy Bypass -File "' + $dst + '"'
        $lnk.WorkingDirectory = $DataDir
        $lnk.WindowStyle = 7
        $lnk.Description = 'AppArbiter: конструктор ярлыков с проверкой VPN перед запуском'
        $lnk.Save()
        $n++
    }
    if ($n -gt 0) { Show-Ok "Ярлык «Конструктор ярлыков»: $n" }
}

function Get-GuardSelection($sel) {
    # Возвращает настройки сторожа личного VPN или $null.
    # Работает и с хеш-таблицей (GUI, консоль), и с PSCustomObject.
    $g = Get-EntryValue $sel 'guard'
    if (-not [bool](Get-EntryValue $g 'enabled')) { return $null }
    $appId = [string](Get-EntryValue $g 'appId')
    $hostName = [string](Get-EntryValue $g 'host')
    if (-not $appId -or -not $hostName) { return $null }
    $method = [string](Get-EntryValue $g 'method')
    if (@('tcp', 'ping', 'http') -notcontains $method) { $method = 'tcp' }
    $port = 0
    [void][int]::TryParse([string](Get-EntryValue $g 'port'), [ref]$port)
    if ($port -le 0 -or $port -gt 65535) { $port = 443 }
    $url = [string](Get-EntryValue $g 'url')
    return @{ appId = $appId; method = $method; host = $hostName; port = $port; url = $url }
}

# Обычная (не сторожевая) проверка ярлыка: страна RU allow, хост выключен, onFail block.
function New-DefaultLauncherCheck {
    return [ordered]@{
        country = [ordered]@{ enabled = $true; mode = 'allow'; code = 'RU' }
        host    = [ordered]@{ enabled = $false; method = 'tcp'; host = ''; port = 443; url = ''; expect = 'up'; timeoutSec = 3 }
        onFail  = 'block'
    }
}

# Находка 35: слияние check с прежней записью launchers.json при переустановке.
# Тип проверки — выбор пользователя на шаге установки, а не «правка конструктора»:
#   обычный ← сторож: инвертированную проверку хоста НЕ наследуем (собираем обычный
#     check), из прежней берём только onFail;
#   сторож: новый guard-check (New-GuardCheck), из прежней — только onFail; если прежняя
#     тоже была сторожем — ещё правки страны и timeoutSec хоста;
#   обычный ← обычный: сохраняем прежний check целиком (onFail/country/timeoutSec);
#   без прежней: обычный — дефолтный, сторож — guard-check.
function Get-MergedLauncherCheck($PrevCheck, [bool]$PrevIsGuard, [bool]$NewIsGuard, $NewGuardCheck) {
    $prevOnFail = ''
    if ($PrevCheck) { $prevOnFail = [string](Get-EntryValue $PrevCheck 'onFail') }
    if ($NewIsGuard) {
        $c = $NewGuardCheck
        if (-not $c) { $c = New-GuardCheck 'tcp' '' 443 '' }
        if ($PrevCheck) {
            if ($prevOnFail) { $c.onFail = $prevOnFail }
            # правки страны/таймаута сохраняем только если прежняя запись тоже была сторожем:
            # у обычного ярлыка country включена, и перенос сделал бы из сторожа двойную проверку
            if ($PrevIsGuard) {
                $pc = Get-EntryValue $PrevCheck 'country'
                if ($pc) { $c.country = $pc }
                $ph = Get-EntryValue $PrevCheck 'host'
                $ts = 0
                if ($ph) { $ts = [int](Get-EntryValue $ph 'timeoutSec') }
                if ($ts -gt 0) { $c.host.timeoutSec = $ts }
            }
        }
        return $c
    }
    if ($PrevCheck -and -not $PrevIsGuard) { return $PrevCheck }
    $d = New-DefaultLauncherCheck
    if ($prevOnFail) { $d.onFail = $prevOnFail }
    return $d
}

# Находка 36: места ярлыка при переустановке. Приоритет: собственные места записи
# (сторож — всегда рабочий стол) → места, выбранные в ЭТОМ запуске (непустые) →
# прежние из launchers.json (когда в этом запуске места не заданы, например тихий режим).
function Get-MergedLauncherLocations([bool]$HasOwn, $OwnLocs, $Current, $Prev) {
    if ($HasOwn -and @($OwnLocs).Count -gt 0) { return @($OwnLocs) }
    if (@($Current).Count -gt 0) { return @($Current) }
    if (@($Prev).Count -gt 0) { return @($Prev) }
    return @()
}

function Install-Launchers($sel) {
    $ids = @()
    $idsRaw = Get-EntryValue $sel 'apps'
    if ($idsRaw) { $ids = @($idsRaw) }
    $wantCtor = [bool](Get-EntryValue $sel 'ctor')
    $locsForCtor = @()
    $locsRaw = Get-EntryValue $sel 'locations'
    if ($locsRaw) { $locsForCtor = @($locsRaw) }
    $guardSel = Get-GuardSelection $sel
    $guardOn = ($null -ne $guardSel)
    if ($ids.Count -eq 0 -and -not $wantCtor -and -not $guardOn) { Show-Info 'Шаг 3: ярлыки-лаунчеры не создавались.'; return }
    $locations = @()
    if ($locsRaw) { $locations = @($locsRaw) }
    if ($locations.Count -eq 0 -and $guardOn) { $locations = @('desktop') }
    # Места нужны только для ярлыков программ. Без мест остаётся «Конструктор ярлыков»
    # (он сам подставит рабочий стол) или сторож личного VPN (получил desktop выше):
    # ранний return здесь не давал поставить «только конструктор» (находка 34).
    $noLocs = $false
    if ($locations.Count -eq 0) {
        if ($ids.Count -gt 0) {
            Show-Warn 'Шаг 3: программы выбраны, но места ярлыков не выбраны — ярлыки не созданы.'
            $ids = @()
        }
        $noLocs = $true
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

    if ($guardOn) {
        $ga = Get-PersonalLauncherApp $guardSel.appId
        if ($null -eq $ga) {
            Show-Err ("Ярлык личного VPN НЕ создан: неизвестная программа '{0}'. Создайте его в Конструкторе ярлыков." -f $guardSel.appId)
        } else {
            $gexe = Find-AnyExe $ga.patterns
            if ($null -eq $gexe) {
                Show-Err ("Ярлык личного VPN НЕ создан: не найден {0}. Создайте его в Конструкторе ярлыков." -f ($ga.patterns -join ', '))
            } else {
                # одна программа — один ярлык: обычная запись того же клиента уступает сторожу
                $entries = @($entries | Where-Object { $_.id -ne $ga.id })
                $entries += @{
                    id = $ga.id; label = $ga.label; exePath = $gexe; guard = $true
                    locations = @('desktop')
                    check = (New-GuardCheck ([string]$guardSel.method) ([string]$guardSel.host) ([int]$guardSel.port) ([string]$guardSel.url))
                }
                Show-Ok ("{0} (личный VPN): {1}" -f $ga.label, $gexe)
                $guardText = "не запустится, если {0}:{1} доступен" -f $guardSel.host, $guardSel.port
                if ($guardSel.method -eq 'ping') { $guardText = "не запустится, если хост $($guardSel.host) отвечает на ping" }
                if ($guardSel.method -eq 'http') { $guardText = "не запустится, если $($guardSel.url) отвечает кодом 200" }
                Show-Info ("  проверка: {0} — {1}" -f $guardSel.method, $guardText)
                Show-Info '  ярлык: рабочий стол (один)'
            }
        }
    }
    if ($entries.Count -eq 0 -and -not $wantCtor) {
        if (-not $noLocs) { Show-Warn 'Ни один exe не найден — launchers.json и ярлыки не созданы.' }
        return
    }

    $cfgPath = Join-Path $DataDir 'launchers.json'
    # Находка 36: фактические места ярлыков каждой записи после слияния (для создания
    # и для удаления устаревших ярлыков)
    $recLocs = @{}
    if ($entries.Count -gt 0 -or $wantCtor -or -not (Test-Path -LiteralPath $cfgPath)) {
        # сохраняем правки из конструктора: проверки, аргументы и места ярлыков
        $existingApps = @()
        if (Test-Path -LiteralPath $cfgPath) {
            try {
                $old = Get-Content -LiteralPath $cfgPath -Raw -Encoding UTF8 | ConvertFrom-Json
                if ($old.PSObject.Properties.Name -contains 'apps') { $existingApps = @($old.apps) }
            } catch { Write-Verbose "launchers.json не прочитан: $_" }
        }
        $merged = @()
        foreach ($e in $entries) {
            $prev = $existingApps | Where-Object { $_.id -eq $e.id } | Select-Object -First 1
            $argsText = ''
            $locs = @($locations)
            $prevLocs = @()
            $isGuard = ($e.ContainsKey('guard') -and $e.guard)
            $prevCheck = $null
            $prevIsGuard = $false
            if ($prev) {
                if ($prev.PSObject.Properties.Name -contains 'check') { $prevCheck = $prev.check }
                if ($prev.PSObject.Properties.Name -contains 'args') { $argsText = [string]$prev.args }
                if ($prev.PSObject.Properties.Name -contains 'locations' -and $prev.locations) { $prevLocs = @($prev.locations) }
                if ($prev.PSObject.Properties.Name -contains 'guard' -and $prev.guard) { $prevIsGuard = $true }
                elseif ($prevCheck -and $prevCheck.PSObject.Properties.Match('host').Count -gt 0 -and $prevCheck.host -and $prevCheck.host.enabled -and ([string]$prevCheck.host.expect -eq 'down')) { $prevIsGuard = $true }
            }
            # Находка 36: места, выбранные в ЭТОМ запуске (непустые), — приоритет; прежние
            # сохраняем только когда в этом запуске места не заданы
            $hasOwnLocs = ($e.ContainsKey('locations') -and $e.locations)
            $ownLocs = $null
            if ($hasOwnLocs) { $ownLocs = $e.locations }
            $locs = @(Get-MergedLauncherLocations $hasOwnLocs $ownLocs $locations $prevLocs)
            # Находка 35: тип проверки — выбор на этом шаге; наследуем только то, что
            # безопасно (onFail и т.п.), а не инвертированный host-сторож от обычного ярлыка
            $newGuardCheck = $null
            if ($isGuard) { $newGuardCheck = $e.check }
            $check = Get-MergedLauncherCheck $prevCheck $prevIsGuard $isGuard $newGuardCheck
            $rec = [ordered]@{
                id = $e.id; label = $e.label; exePath = $e.exePath; args = $argsText
                check = $check; locations = @($locs)
            }
            # признак «ярлык личного VPN»: конструктор по нему требует «хост НЕдоступен»
            if ($e.ContainsKey('guard') -and $e.guard) { $rec['guard'] = $true }
            $rec['source'] = 'installer'
            $merged += $rec
            $recLocs[[string]$e.id] = @($locs)
        }
        # записи конструктора (source != 'installer' или без поля) не теряем;
        # записи установщика, снятые в этом запуске, удаляем вместе с ярлыками (находка 42)
        $knownIds = @($entries | ForEach-Object { $_.id })
        $removedInstaller = @()
        foreach ($pa in $existingApps) {
            if (-not $pa.id) { continue }
            if ($knownIds -contains $pa.id) { continue }
            $srcKind = ''
            if ($pa.PSObject.Properties.Name -contains 'source') { $srcKind = [string]$pa.source }
            if ($srcKind -eq 'installer') { $removedInstaller += $pa; continue }
            $merged += $pa
        }
        @{ version = 3; apps = $merged } | ConvertTo-Json -Depth 8 | Set-Content -Path $cfgPath -Encoding UTF8
        Show-Ok "Конфиг лаунчеров: $cfgPath"
        foreach ($pa in $removedInstaller) {
            $remLabel = [string]$pa.label
            Show-Warn ("Ярлык '{0}' снят вместе с записью установщика." -f $remLabel)
            if (-not $remLabel) { continue }
            foreach ($loc in @('desktop', 'startmenu')) {
                $dir = Get-LauncherShortcutDir $loc
                if (-not $dir) { continue }
                $lnkPath = Join-Path $dir ($remLabel + ' (проверка VPN).lnk')
                if (Test-Path -LiteralPath $lnkPath) {
                    Remove-Item -LiteralPath $lnkPath -Force -ErrorAction SilentlyContinue
                    if (-not (Test-Path -LiteralPath $lnkPath)) { Show-Info ("Удалён ярлык снятой программы: {0}" -f $lnkPath) }
                }
            }
        }
    }

    $scriptPath = Join-Path (Join-Path $DataDir 'launchers') $LauncherScript
    $n = 0
    foreach ($e in $entries) {
        $locsForEntry = @($locations)
        if ($recLocs.ContainsKey([string]$e.id)) { $locsForEntry = @($recLocs[[string]$e.id]) }
        foreach ($loc in $locsForEntry) {
            if (New-LauncherShortcut $e $loc $scriptPath) { $n++ }
        }
    }
    Show-Ok "Создано ярлыков: $n"
    # лишние ярлыки там, где запись больше не разрешает место (например, после выбора личного VPN
    # или переноса ярлыка с рабочего стола в меню Пуск в этом запуске — находка 36)
    foreach ($e in $entries) {
        $locsForEntry = @($locations)
        if ($recLocs.ContainsKey([string]$e.id)) { $locsForEntry = @($recLocs[[string]$e.id]) }
        elseif ($e.ContainsKey('locations') -and $e.locations) { $locsForEntry = @($e.locations) }
        foreach ($loc in @('desktop', 'startmenu')) {
            if ($locsForEntry -contains $loc) { continue }
            $dir = Get-LauncherShortcutDir $loc
            if (-not $dir) { continue }
            $lnkPath = Join-Path $dir ($e.label + ' (проверка VPN).lnk')
            if (Test-Path -LiteralPath $lnkPath) {
                Remove-Item -LiteralPath $lnkPath -Force -ErrorAction SilentlyContinue
                if (-not (Test-Path -LiteralPath $lnkPath)) { Show-Info ("Удалён лишний ярлык: {0}" -f $lnkPath) }
            }
        }
    }
    if ($wantCtor) { Install-ShortcutBuilder $locsForCtor }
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
        # ярлык Конструктора ярлыков создаётся установщиком вне launchers.json
        $ctorLnk = Join-Path $dir 'Конструктор ярлыков.lnk'
        if (Test-Path -LiteralPath $ctorLnk) { Remove-Item -LiteralPath $ctorLnk -Force; Show-Ok "Удалён ярлык: $ctorLnk" }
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

    # 1.9: знакомство -> выбор состава -> шаги выбранных компонентов
    $interactive = Test-InteractiveInstall $Silent $Clients $Components
    $components = Resolve-ComponentsParam $Components $Launchers
    $useGui = $true
    # Любой состав (включая «только Gate») пишет в C:\ProgramData\AppArbiter: папку
    # данных, ACL, launchers.json, launchers\Start-WorkApp.ps1 — нужны права
    # администратора. Проверяем до диалогов, чтобы отказ был ранним и понятным
    # (находка 21; заодно закрывает «Assert-Admin после диалогов»).
    Assert-Admin 'Install'
    if ($interactive) {
        if (-not (Show-Intro $useGui)) { Show-Info 'Установка отменена.'; return }
        $picked = Select-Components $useGui
        if ($null -eq $picked -or $picked -eq '') { Show-Info 'Установка отменена.'; return }
        $components = $picked
    }
    $wantGuard = ($components -ne 'launcher')
    $wantLauncher = ($components -ne 'guard')
    Show-Info ("Состав установки: {0}" -f (Get-ComponentsLabel $components))
    if (-not $wantGuard -and $Clients -ne '') {
        Show-Warn 'Параметр -Clients проигнорирован: выбран состав «только проверка страны».'
    }
    if (-not $interactive -and $wantLauncher -and $Launchers -eq '') {
        Show-Warn 'Ярлыки не выбраны (-Launchers не задан) — будут настроены позже повторным запуском.'
    }
    $cat = Get-Catalog
    # Списки для шага ярлыков строит Ensure-LauncherLists — при первом обращении.
    $selection = $null
    $launcherSel = $null
    if ($interactive) {
        $selection = Resolve-InteractiveSelection $cat $useGui $components
        $launcherSel = $selection.launchers
    } else {
        if ($wantGuard) {
            $c = $Clients
            if ($c -eq '') { $c = 'default' }
            $selection = Resolve-ClientParam $c $cat
            Show-Info ("Набор клиентов: {0}" -f ($selection.active -join ', '))
        }
        if ($wantLauncher) {
            Ensure-LauncherLists $cat $false
            $launcherSel = Resolve-LauncherParam $Launchers $LauncherLocations
            $launcherSel.guard = @{ enabled = $false }
            $pg = ([string]$PersonalGuard).Trim().ToLowerInvariant()
            if ($pg -and $pg -ne 'none') {
                if (-not ([string]$GuardHost).Trim()) {
                    Show-Warn '-PersonalGuard задан без -GuardHost — ярлык личного VPN не создаётся.'
                } else {
                    $gm = ([string]$GuardMethod).Trim().ToLowerInvariant()
                    if (-not $gm) { $gm = 'tcp' }
                    $launcherSel.guard = @{
                        enabled = $true; appId = $pg; method = $gm
                        host = ([string]$GuardHost).Trim(); port = [int]$GuardPort; url = ([string]$GuardUrl).Trim()
                    }
                }
            }
        }
    }

    # шаг служб: перевод в «Вручную» только с явного согласия
    if ($wantGuard) {
        if ($interactive) {
            $svcStepNo = 1
            $svcTotalNo = 1
            if ($selection -and $selection.ContainsKey('svcStep')) { $svcStepNo = [int]$selection.svcStep }
            if ($selection -and $selection.ContainsKey('total')) { $svcTotalNo = [int]$selection.total }
            Show-Title ("Шаг {0} из {1} — тип запуска служб" -f $svcStepNo, $svcTotalNo)
        }
        $svcs = Get-ClientServices $cat $selection.active
        if (@($svcs).Count -eq 0) { Show-Info 'Служб у выбранных программ нет — менять нечего.' }
        if (@($svcs).Count -gt 0) {
            $consent = $false
            if ($KeepServiceStartup) {
                Show-Info 'Перевод служб в «Вручную» отключён (-KeepServiceStartup).'
            } elseif ($Silent) {
                $consent = $true
                Show-Info 'Тихая установка: службы выбранных клиентов переводятся в «Вручную» (-KeepServiceStartup отключает).'
            } else {
                $consent = Show-ServiceStartupConsent $svcs $useGui
            }
            if ($consent) {
                $applied = Apply-ServiceStartup $svcs
                if ($selection -is [hashtable]) {
                    $selection['serviceManual'] = $applied.manual
                    $selection['serviceOriginal'] = $applied.original
                } else {
                    $selection | Add-Member -NotePropertyName serviceManual -NotePropertyValue $applied.manual -Force
                    $selection | Add-Member -NotePropertyName serviceOriginal -NotePropertyValue $applied.original -Force
                }
            } else {
                Show-Info 'Типы запуска служб не изменены. Политику можно задать позже в редакторе конфигурации.'
            }
        }
    }

    if ($wantGuard) {
        if (@($selection.active).Count -eq 0) {
            Show-Warn 'Не выбрано ни одного клиента. Установка продолжится; конфиг можно дозагрузить позже (Configure).'
        }
        if ($Clients -eq 'all' -or (@($selection.active).Count -gt 15)) {
            Show-Warn 'Выбрано много клиентов: общие ядра (xray/sing-box/mihomo) могут совпадать по имени. Неопознанные процессы сначала убиваются, затем трей запросит решение.'
        }
        $notice = Start-StepNotice 'Останавливаю монитор, настраиваю права и копирую файлы' $interactive
        Stop-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue
        Stop-MonitorProcesses
        Start-Sleep -Milliseconds 500
        Set-DataAcl
        Copy-RuntimeFiles
        $existing = Get-ExistingConfig
        $cfg = Build-Config $selection $existing
        Save-Config $cfg
        Set-DataFilesAcl
        Register-MonitorTask
        New-TrayShortcut
        Stop-StepNotice $notice 'Файлы скопированы, права настроены, задача монитора зарегистрирована'
        $notice = Start-StepNotice 'Запускаю монитор и жду до 3 секунд' $interactive
        Start-ScheduledTask -TaskName $TaskName
        Start-Sleep -Seconds 3
        Stop-StepNotice $notice $null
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
        Show-Info "Логи:   $(Join-Path $DataDir 'monitor.log'), stats.log, tray.log"
    }

    if ($wantLauncher) {
        # Права администратора проверены в начале установки (Assert-Admin): пишем в
        # ProgramData (Set-DataAcl, launchers\), ярлыки создаём от имени пользователя.
        try {
            $notice = Start-StepNotice 'Настраиваю папку данных и создаю ярлыки' $interactive
            Set-DataAcl
            Copy-LauncherRuntime
            Stop-StepNotice $notice $null
            Install-Launchers $launcherSel
        } catch {
            $hint = ''
            if (-not (Test-Admin)) { $hint = ' Запустите установщик от администратора.' }
            throw "Не удалось установить проверку страны в $DataDir.$hint $($_.Exception.Message)"
        }
        Show-Info "Лог проверок: $(Join-Path $DataDir 'launcher.log')"
    }
    Copy-Documentation
    Show-Ok 'Установка завершена.'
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
    Restore-ServiceStartup
    $keep = $KeepData
    if (-not $Silent -and -not $KeepData) {
        $k = Read-Host 'Сохранить конфиг и логи (config.json, *.log)? (y/N)'
        if ($k -match '^(y|yes|д|да)$') { $keep = $true }
    }
    if (Test-Path $DataDir) {
        # сначала снимаем запрет записи Users: он включает Delete и блокирует удаление
        Clear-DataFolderAcl
        if ($keep) {
            foreach ($f in $RuntimeFiles) {
                $p = Join-Path $DataDir $f
                if (Test-Path -LiteralPath $p) { [void](Remove-PathWithRetry $p) }
            }
            $launcherDir = Join-Path $DataDir 'launchers'
            if (Test-Path -LiteralPath $launcherDir) { [void](Remove-PathWithRetry $launcherDir) }
            Show-Ok "Скрипты удалены; конфиг и логи сохранены в $DataDir"
        } else {
            if (Remove-PathWithRetry $DataDir) { Show-Ok "Папка удалена: $DataDir" }
        }
    }
    Show-Ok 'Удаление завершено.'
    Show-Info "Исходную папку установщика ($InstallDir) можно удалить вручную."
}

function Invoke-Update {
    # 1.9: обновляем только то, что реально установлено (иначе Update ставил сторож поверх «только ярлыков»).
    $components = Get-InstalledComponents
    if ($components -eq 'none') {
        throw 'AppArbiter не установлен — выполните -Action Install.'
    }
    $wantGuard = ($components -ne 'launcher')
    $wantLauncher = ($components -ne 'guard')
    Show-Title 'Обновление AppArbiter'
    # Обновление любого состава пишет в ProgramData (Set-DataAcl, launchers\) — админ
    # нужен всегда, а не только когда обновляется сторож (находка 21).
    Assert-Admin 'Update'
    Show-Info ("Обновляемые компоненты: {0}" -f (Get-ComponentsLabel $components))
    if ($wantGuard) {
        # тихий Update не должен «терять» работавший трей: запоминаем до остановки
        $trayWasRunning = Test-TrayRunning
        Stop-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue
        Stop-MonitorProcesses
        Stop-TrayProcesses
        Start-Sleep -Milliseconds 500
    }
    Set-DataAcl
    if ($wantGuard) { Copy-RuntimeFiles }
    if ($wantLauncher) { Copy-LauncherRuntime }
    Copy-Documentation
    Show-Ok 'Файлы обновлены; config.json сохранён'
    if ($wantGuard) {
        # Update обязан сверить типы запуска: иначе служба остаётся «Автоматически»,
        # а монитор не применяет политику, которой нет в config.json.
        $cfg0 = Get-ExistingConfig
        $active0 = @()
        if ($cfg0 -and $cfg0.PSObject.Properties.Name -contains 'activeClients') { $active0 = @($cfg0.activeClients) }
        if (@($active0).Count -gt 0) {
            $svcs0 = Get-ClientServices (Get-Catalog) $active0 $cfg0
            $need = @($svcs0 | Where-Object { $_.start -ne 'Manual' })
            if (@($need).Count -gt 0) {
                $consent = $false
                if ($KeepServiceStartup) {
                    Show-Info 'Перевод служб в «Вручную» отключён (-KeepServiceStartup).'
                } elseif ($Silent) {
                    $consent = $true
                    Show-Info 'Тихое обновление: службы выбранных клиентов переводятся в «Вручную».'
                } else {
                    $consent = Show-ServiceStartupConsent $need (-not $Silent)
                }
                if ($consent) {
                    Merge-ServicePolicy (Apply-ServiceStartup $need)
                } else {
                    Show-Info 'Типы запуска служб не изменены. Политику можно задать позже в редакторе конфигурации.'
                }
            }
            # службы уже «Вручную», но политики в конфиге нет: записываем без изменения типа
            $havePolicy = @{}
            if ($cfg0 -and $cfg0.PSObject.Properties.Name -contains 'clientOverrides' -and $cfg0.clientOverrides) {
                foreach ($n in $cfg0.clientOverrides.PSObject.Properties.Name) {
                    $o = $cfg0.clientOverrides.$n
                    if ($o.PSObject.Properties.Name -contains 'serviceStartup' -and $o.serviceStartup -eq 'manual') { $havePolicy[$n] = $true }
                }
            }
            $recIds = @(); $recOrig = @{}
            foreach ($s in @($svcs0)) {
                if ($s.start -eq 'Manual' -and -not $havePolicy.ContainsKey($s.id)) {
                    # Возвращать типу Manual нечего — в serviceStartupOriginal не пишем
                    # (находка 32); политика manual записывается без изменения типа.
                    $recIds += $s.id
                }
            }
            if (@($recIds).Count -gt 0) {
                Merge-ServicePolicy @{ manual = $recIds; original = $recOrig }
            }
        }
        Register-MonitorTask
        Start-ScheduledTask -TaskName $TaskName
        New-TrayShortcut
        if ($trayWasRunning -or -not $Silent) { Start-TrayNow }
        Show-Ok 'Обновление завершено, монитор перезапущен.'
    } else {
        Show-Ok 'Обновление завершено (только проверка страны, сторож не затрагивался).'
    }
}

# Значение поля у объекта из JSON (PSCustomObject) или из хеш-таблицы.
function Get-EntryValue($obj, [string]$name) {
    if ($null -eq $obj) { return $null }
    if ($obj -is [System.Collections.IDictionary]) {
        if ($obj.Contains($name)) { return $obj[$name] }
        return $null
    }
    if ($obj.PSObject.Properties.Name -contains $name) { return $obj.$name }
    return $null
}

# Сводка по ярлыкам для Status -Json: что проверяет каждый и чем он ограничен.
function Get-LauncherStatusSummary($apps) {
    $out = @()
    foreach ($a in @($apps)) {
        if ($null -eq $a) { continue }
        $check = Get-EntryValue $a 'check'
        $guard = $false
        $country = $null
        $hostCheck = $null
        $onFail = 'block'
        if ($check) {
            $h = Get-EntryValue $check 'host'
            if ($h -and (Get-EntryValue $h 'enabled')) {
                $expect = [string](Get-EntryValue $h 'expect')
                $hostCheck = [ordered]@{
                    method = [string](Get-EntryValue $h 'method')
                    host   = [string](Get-EntryValue $h 'host')
                    port   = (Get-EntryValue $h 'port')
                    expect = $expect
                }
                if ($expect -eq 'down') { $guard = $true }
            }
            $c = Get-EntryValue $check 'country'
            if ($c -and (Get-EntryValue $c 'enabled')) {
                $country = [ordered]@{
                    mode = [string](Get-EntryValue $c 'mode')
                    code = [string](Get-EntryValue $c 'code')
                }
            }
            $of = Get-EntryValue $check 'onFail'
            if ($of) { $onFail = [string]$of }
        }
        $out += [ordered]@{
            id = [string](Get-EntryValue $a 'id')
            label = [string](Get-EntryValue $a 'label')
            exePath = [string](Get-EntryValue $a 'exePath')
            personalVpnGuard = $guard
            country = $country
            host = $hostCheck
            onFail = $onFail
            locations = @((Get-EntryValue $a 'locations'))
        }
    }
    return $out
}

# Состояние без текста для человека: агент читает JSON.
function Get-StatusReport {
    $task = Get-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue
    $mon = @(Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" -ErrorAction SilentlyContinue |
        Where-Object { $_.CommandLine -like '*AppArbiter.ps1*' })
    $tray = @(Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" -ErrorAction SilentlyContinue |
        Where-Object { $_.CommandLine -like '*TrayIcon.ps1*' })
    $cfg = Get-ExistingConfig
    $active = @()
    if ($cfg -and $cfg.PSObject.Properties.Name -contains 'activeClients') { $active = @($cfg.activeClients) }

    $services = @()
    if ($active.Count -gt 0 -and (Test-Path $CatalogSrc)) {
        $cat = Get-Catalog
        # Эффективные службы (с учётом clientOverrides и customClients), как у монитора;
        # не установленные остаются в отчёте с installed = false (находка 31).
        foreach ($s in @(Get-ClientServices $cat $active $cfg -IncludeMissing)) {
            $st = Get-Service -Name $s.service -ErrorAction SilentlyContinue
            $services += [ordered]@{
                name = [string]$s.service
                installed = [bool]$st
                status = if ($st) { [string]$st.Status } else { $null }
                startType = $s.start
            }
        }
    }

    $launchers = @()
    $launchersPath = Join-Path $DataDir 'launchers.json'
    $launchersPresent = Test-Path -LiteralPath $launchersPath
    if ($launchersPresent) {
        try {
            $lj = Get-Content $launchersPath -Raw -Encoding UTF8 | ConvertFrom-Json
            if ($lj.PSObject.Properties.Name -contains 'apps') { $launchers = Get-LauncherStatusSummary $lj.apps }
        } catch { $launchers = @() }
    }

    return [ordered]@{
        app = $AppName
        version = $AppVersion
        platform = 'windows'
        dataDir = $DataDir
        task = [ordered]@{
            name = $TaskName
            registered = [bool]$task
            state = if ($task) { [string]$task.State } else { $null }
        }
        components = [ordered]@{
            guard = [bool]$task
            launcher = (Test-Path (Join-Path $DataDir 'launchers'))
        }
        processes = [ordered]@{ monitor = $mon.Count; tray = $tray.Count }
        config = [ordered]@{
            present = [bool]$cfg
            schemaVersion = if ($cfg -and $cfg.PSObject.Properties.Name -contains 'schemaVersion') { $cfg.schemaVersion } else { $null }
        }
        activeClients = $active
        services = $services
        launchers = $launchers
        logs = [ordered]@{
            monitor = (Join-Path $DataDir 'monitor.log')
            stats = (Join-Path $DataDir 'stats.log')
            tray = (Join-Path $DataDir 'tray.log')
            launcher = (Join-Path $DataDir 'launcher.log')
        }
    }
}

# Проверка launchers.json без запуска: JSON, обязательные поля, значения проверок.
function Test-LaunchersFile([string]$Path) {
    $issues = @()
    if (-not (Test-Path -LiteralPath $Path)) {
        # отсутствие файла — не ошибка (установка «только Watch»): итог считает Get-ValidateOk
        return [ordered]@{ ok = $false; present = $false; version = $null; apps = 0; issues = @() }
    }
    $raw = ''
    try { $raw = Get-Content -LiteralPath $Path -Raw -Encoding UTF8 }
    catch { $issues += [ordered]@{ level = 'error'; text = "не читается: $($_.Exception.Message)" } }
    $j = $null
    if ($raw) {
        try { $j = $raw | ConvertFrom-Json }
        catch { $issues += [ordered]@{ level = 'error'; text = "JSON не разбирается: $($_.Exception.Message)" } }
    }
    $apps = @()
    $version = $null
    if ($j) {
        if ($j.PSObject.Properties.Name -contains 'version') { $version = $j.version }
        if ($j.PSObject.Properties.Name -contains 'apps') { $apps = @($j.apps) }
    }
    $seen = @{}
    foreach ($a in $apps) {
        $id = ''
        if ($a.PSObject.Properties.Name -contains 'id') { $id = [string]$a.id }
        if (-not $id) { $issues += [ordered]@{ level = 'error'; text = 'запись без id' }; continue }
        if ($seen.ContainsKey($id)) { $issues += [ordered]@{ level = 'error'; text = "дубликат id '$id'" } }
        $seen[$id] = $true
        $exe = ''
        if ($a.PSObject.Properties.Name -contains 'exePath') { $exe = [string]$a.exePath }
        if (-not $exe) { $issues += [ordered]@{ level = 'error'; text = "${id}: пустой exePath" } }
        elseif (-not (Test-Path -LiteralPath $exe)) { $issues += [ordered]@{ level = 'warn'; text = "${id}: exePath не найден — $exe" } }
        $aArgs = ''
        if ($a.PSObject.Properties.Name -contains 'args') { $aArgs = [string]$a.args }
        if ($aArgs.Trim() -and -not $exe) { $issues += [ordered]@{ level = 'warn'; text = "${id}: заданы args, но exePath пуст — аргументы некуда передавать" } }
        if (-not ($a.PSObject.Properties.Name -contains 'check')) { continue }
        $check = $a.check
        if ($null -eq $check) { continue }
        if ($check.PSObject.Properties.Name -contains 'host' -and $check.host -and $check.host.enabled) {
            $m = [string]$check.host.method
            if (@('tcp', 'ping', 'http') -notcontains $m) {
                $issues += [ordered]@{ level = 'error'; text = "${id}: host.method '${m}' (нужно tcp|ping|http)" }
            }
            if (-not ([string]$check.host.host)) {
                $issues += [ordered]@{ level = 'error'; text = "${id}: пустой host.host" }
            }
            $e = [string]$check.host.expect
            if (@('up', 'down') -notcontains $e) {
                $issues += [ordered]@{ level = 'error'; text = "${id}: host.expect '${e}' (нужно up|down)" }
            }
            $hv = $check.host
            if ($hv.PSObject.Properties.Name -contains 'port' -and [string]$hv.port -ne '') {
                $pv = 0
                if (-not [int]::TryParse([string]$hv.port, [ref]$pv) -or $pv -lt 1 -or $pv -gt 65535) {
                    $issues += [ordered]@{ level = 'error'; text = "${id}: host.port '$($hv.port)' (нужно 1..65535)" }
                }
            }
            if ($hv.PSObject.Properties.Name -contains 'timeoutSec' -and [string]$hv.timeoutSec -ne '') {
                $tv = 0
                if (-not [int]::TryParse([string]$hv.timeoutSec, [ref]$tv) -or $tv -lt 1 -or $tv -gt 30) {
                    $issues += [ordered]@{ level = 'error'; text = "${id}: host.timeoutSec '$($hv.timeoutSec)' (нужно 1..30)" }
                }
            }
        }
        if ($check.PSObject.Properties.Name -contains 'country' -and $check.country -and $check.country.enabled) {
            $mode = [string]$check.country.mode
            if (@('allow', 'deny') -notcontains $mode) {
                $issues += [ordered]@{ level = 'error'; text = "${id}: country.mode '${mode}' (нужно allow|deny)" }
            }
            $code = [string]$check.country.code
            if ($code -notmatch '^[A-Za-z]{2}$') {
                $issues += [ordered]@{ level = 'error'; text = "${id}: country.code '${code}' (нужен ISO 3166-1 alpha-2)" }
            }
        }
        if ($check.PSObject.Properties.Name -contains 'onFail' -and $check.onFail) {
            $f = [string]$check.onFail
            if (@('block', 'warn', 'allow') -notcontains $f) {
                $issues += [ordered]@{ level = 'error'; text = "${id}: onFail '${f}' (нужно block|warn|allow)" }
            }
        }
    }
    $errors = @($issues | Where-Object { $_.level -eq 'error' })
    return [ordered]@{
        ok = ($errors.Count -eq 0)
        present = $true
        version = $version
        apps = $apps.Count
        issues = $issues
    }
}

# Итог -Action Validate: отсутствие launchers.json (установка «только Watch») — не ошибка.
function Get-ValidateOk([bool]$ConfigOk, $Launchers) {
    $present = [bool](Get-EntryValue $Launchers 'present')
    $lOk = [bool](Get-EntryValue $Launchers 'ok')
    return [bool]($ConfigOk -and ((-not $present) -or $lOk))
}

# Одна команда «проверь конфигурацию»: config.json через валидатор редактора, launchers.json локально.
function Invoke-Validate {
    $cfgScript = Join-Path $DataDir 'AppArbiterConfig.ps1'
    if (-not (Test-Path -LiteralPath $cfgScript)) { $cfgScript = Join-Path $InstallDir 'AppArbiterConfig.ps1' }
    $configOk = $false
    $configCode = 127
    $configText = ''
    if (Test-Path -LiteralPath $cfgScript) {
        $configText = (& powershell.exe -NoProfile -ExecutionPolicy Bypass -File $cfgScript -Validate 2>&1 | Out-String)
        $configCode = $LASTEXITCODE
        $configOk = ($configCode -eq 0)
    } else {
        $configText = "AppArbiterConfig.ps1 не найден: $cfgScript"
    }
    $l = Test-LaunchersFile (Join-Path $DataDir 'launchers.json')
    $ok = Get-ValidateOk $configOk $l

    if ($Json) {
        [ordered]@{
            app = $AppName; version = $AppVersion; ok = $ok
            config = [ordered]@{ ok = $configOk; exitCode = $configCode; output = $configText.Trim() }
            launchers = $l
        } | ConvertTo-Json -Depth 8
        if ($ok) { exit 0 } else { exit 1 }
    }

    Show-Title 'Проверка конфигурации'
    if ($configOk) { Show-Ok 'config.json: ошибок нет' }
    else {
        Show-Err "config.json: проверка не прошла (код $configCode)"
        if ($configText.Trim()) { Show-Info $configText.Trim() }
    }
    if (-not $l.present) { Show-Warn 'launchers.json не найден — ярлыки не настроены' }
    elseif ($l.ok) { Show-Ok ("launchers.json: {0} записей, ошибок нет" -f $l.apps) }
    else { Show-Err 'launchers.json: есть ошибки' }
    foreach ($i in @($l.issues)) {
        if ($i.level -eq 'error') { Show-Err $i.text } else { Show-Warn $i.text }
    }
    Write-Host ''
    if ($ok) { Show-Ok 'Итог: конфигурация корректна'; exit 0 }
    Show-Err 'Итог: есть ошибки — исправьте по списку выше'
    exit 1
}

function Invoke-Status {
    if ($Json) {
        Get-StatusReport | ConvertTo-Json -Depth 8
        return
    }
    Show-Title 'Состояние AppArbiter'
    $task = Get-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue
    if ($task) { Show-Info "Задача '$TaskName': $($task.State)" } else { Show-Warn "Задача '$TaskName' не зарегистрирована" }
    $hasLauncherDir = Test-Path (Join-Path $DataDir 'launchers')
    $guardText = 'не установлен'; if ($task) { $guardText = 'установлен' }
    $launcherText = 'не установлена'; if ($hasLauncherDir) { $launcherText = 'установлена' }
    Show-Info ("Компоненты: сторож процессов — {0}; проверка страны — {1}" -f $guardText, $launcherText)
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
            $svc = @(Get-ClientServices $cat $active $cfg -IncludeMissing)
            foreach ($s in $svc) {
                $st = (Get-Service -Name $s.service -ErrorAction SilentlyContinue)
                if ($st) { Show-Info ("служба {0}: {1}, запуск: {2}" -f $s.service, $st.Status, (Get-StartTypeRu (Get-ServiceStartType $s.service))) }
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
    Write-Host '  [1] Install    — установить (знакомство, выбор состава, настройка)' -ForegroundColor Green
    Write-Host '  [2] Update     — обновить файлы, перезапустить'
    Write-Host '  [3] Configure  — выбрать отслеживаемых клиентов'
    Write-Host '  [4] Status     — состояние задачи/процессов/служб'
    Write-Host '  [5] Uninstall  — удалить' -ForegroundColor Yellow
    Write-Host '  [6] Validate   — проверить config.json и launchers.json'
    Write-Host '  [0] Выход'
    Write-Host ''
    $c = Read-Host 'Выберите действие'
    switch ($c) {
        '1' { Invoke-Install }
        '2' { Invoke-Update }
        '3' { Invoke-Configure }
        '4' { Invoke-Status }
        '5' { Invoke-Uninstall }
        '6' { Invoke-Validate }
        '0' { Show-Info 'Выход.' }
        default { Show-Warn 'Неизвестный пункт.' }
    }
}

# ---------- вход ----------
try {
    if ($env:ProgramData) {
        $DataDir = Join-Path $env:ProgramData 'AppArbiter'
        $InstallLogFile = Join-Path $DataDir 'install.log'
    }
    Write-InstallLog ("=== AppArbiterSetup {0} — {1} ===" -f $AppVersion, $(if ($Action) { $Action } else { 'меню' }))
    if (-not $DataDir -and -not ($Action -eq 'Install' -and $TrayOnly)) {
        throw 'Переменная окружения ProgramData не задана — папка данных AppArbiter недоступна.'
    }
    if ($Action -eq '') {
        if ($Silent) { throw 'Для -Silent укажите -Action.' }
        Show-Menu
    } else {
        switch ($Action) {
            'Install'   { Invoke-Install }
            'Uninstall' { Invoke-Uninstall }
            'Update'    { Invoke-Update }
            'Status'    { Invoke-Status }
            'Validate'  { Invoke-Validate }
            'Configure' { Invoke-Configure }
        }
    }
} catch [System.OperationCanceledException] {
    Show-Info 'Установка отменена.'
    exit 0
} catch {
    Show-Err $_.Exception.Message
    exit 1
}