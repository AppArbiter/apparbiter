# AppArbiterShortcuts.ps1 — конструктор ярлыков с проверкой VPN перед запуском.
# Отдельная утилита: правит launchers.json и создаёт ярлыки.
# PowerShell 5.1, UTF-8 BOM.
#
# Запуск: powershell -NoProfile -STA -ExecutionPolicy Bypass -File AppArbiterShortcuts.ps1
# Проверка конфига без GUI: -Validate

[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseCompatibleCommands', '', Justification='Add-LauncherLog — локальная функция файла, не внешняя команда')]
[CmdletBinding()]
param(
    [string]$ConfigPath = '',
    [switch]$Validate
)

$ErrorActionPreference = 'Stop'
$AppName    = 'AppArbiter'
$AppVersion = '1.14.1'
$AppTitle   = "$AppName $AppVersion — конструктор ярлыков"
$DataDir    = Join-Path $env:ProgramData 'AppArbiter'
if (-not $ConfigPath) { $ConfigPath = Join-Path $DataDir 'launchers.json' }
$LauncherScript = Join-Path (Join-Path $DataDir 'launchers') 'Start-WorkApp.ps1'
$ShortcutLog    = Join-Path $DataDir 'shortcuts.log'
$AllowDefault   = @('RU')

function Add-LauncherLog([string]$Message) {
    try {
        $line = '{0} | {1}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $Message
        [System.IO.File]::AppendAllText($ShortcutLog, $line + "`r`n", [System.Text.Encoding]::UTF8)
    } catch { Write-Verbose "shortcuts.log недоступен: $_" }
}

function New-EntryId([string]$Label) {
    $slug = ($Label.ToLowerInvariant() -replace '[^a-z0-9]+', '-').Trim('-')
    if (-not $slug) { $slug = 'app' }
    if ($slug.Length -gt 20) { $slug = $slug.Substring(0, 20) }
    return ('{0}-{1}' -f $slug, ([guid]::NewGuid().ToString('N').Substring(0, 4)))
}

function Get-Prop($Object, [string]$Name) {
    if ($null -eq $Object) { return $null }
    if ($Object.PSObject.Properties.Match($Name).Count -eq 0) { return $null }
    return $Object.$Name
}

function Get-List($Object, [string]$Name) {
    $v = Get-Prop $Object $Name
    if ($null -eq $v) { return @() }
    return @($v)
}

# Читает launchers.json версии 1 и 2, приводит к единому виду.
function Read-Launchers([string]$Path) {
    $apps = @()
    if (-not (Test-Path -LiteralPath $Path)) { return $apps }
    $cfg = Get-Content -LiteralPath $Path -Raw -Encoding UTF8 | ConvertFrom-Json
    foreach ($a in @($cfg.apps)) {
        if ($null -eq $a) { continue }
        $id = [string](Get-Prop $a 'id')
        if (-not $id) { continue }
        $check = Get-Prop $a 'check'
        $type = 'country'
        $allow = @($AllowDefault)
        $onFail = 'block'
        if ($check) {
            $t = [string](Get-Prop $check 'type')
            if ($t -eq 'none') { $type = 'none' }
            $al = @(Get-List $check 'allow' | ForEach-Object { ([string]$_).ToUpperInvariant() } | Where-Object { $_ })
            if (@($al).Count -gt 0) { $allow = $al }
            $of = [string](Get-Prop $check 'onFail')
            if ($of -eq 'warn' -or $of -eq 'allow') { $onFail = $of }
        }
        $locs = @(Get-List $a 'locations' | ForEach-Object { [string]$_ } | Where-Object { $_ })
        $apps += [pscustomobject]@{
            id        = $id
            label     = [string](Get-Prop $a 'label')
            exePath   = [string](Get-Prop $a 'exePath')
            args      = [string](Get-Prop $a 'args')
            type      = $type
            allow     = @($allow)
            onFail    = $onFail
            locations = @($locs)
        }
    }
    return $apps
}

function Save-Launchers([string]$Path, $Apps) {
    $out = @()
    foreach ($a in @($Apps)) {
        $out += [ordered]@{
            id        = $a.id
            label     = $a.label
            exePath   = $a.exePath
            args      = $a.args
            check     = [ordered]@{
                type   = $a.type
                allow  = @($a.allow)
                onFail = $a.onFail
            }
            locations = @($a.locations)
        }
    }
    $dir = Split-Path -Parent $Path
    if ($dir -and -not (Test-Path -LiteralPath $dir)) { New-Item -Path $dir -ItemType Directory -Force | Out-Null }
    $json = @{ version = 2; apps = $out } | ConvertTo-Json -Depth 8
    Set-Content -LiteralPath $Path -Value $json -Encoding UTF8
    Add-LauncherLog ("сохранено записей: {0} -> {1}" -f @($out).Count, $Path)
}

function Get-ShortcutDir([string]$Location) {
    switch ($Location) {
        'desktop'   { return [Environment]::GetFolderPath('Desktop') }
        'startmenu' { return (Join-Path ([Environment]::GetFolderPath('Programs')) 'AppArbiter') }
        default     { return $null }
    }
}

function New-Shortcut($Entry, [string]$Location) {
    $dir = Get-ShortcutDir $Location
    if (-not $dir) { return $false }
    if (-not (Test-Path -LiteralPath $dir)) { New-Item -Path $dir -ItemType Directory -Force | Out-Null }
    $lnkPath = Join-Path $dir ($Entry.label + ' (проверка VPN).lnk')
    $ws = New-Object -ComObject WScript.Shell
    $lnk = $ws.CreateShortcut($lnkPath)
    $lnk.TargetPath = "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe"
    $lnk.Arguments = '-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "' + $LauncherScript + '" -App ' + $Entry.id
    if ($Entry.exePath) { $lnk.WorkingDirectory = (Split-Path $Entry.exePath -Parent) }
    if ($Entry.exePath) { $lnk.IconLocation = $Entry.exePath + ',0' }
    $lnk.WindowStyle = 7
    $lnk.Description = 'AppArbiter: проверка VPN перед запуском ' + $Entry.label
    $lnk.Save()
    return $true
}

if ($Validate) {
    $apps = Read-Launchers $ConfigPath
    Write-Host ("конфиг: {0}" -f $ConfigPath)
    Write-Host ("записей: {0}" -f @($apps).Count)
    foreach ($a in $apps) {
        Write-Host ("  {0} | {1} | {2} | {3} | {4}" -f $a.id, $a.label, $a.exePath, $a.type, $a.onFail)
    }
    exit 0
}

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
[System.Windows.Forms.Application]::EnableVisualStyles()

# Видимая консоль не нужна: окно рисуем сами.
try {
    $sig = '[DllImport("kernel32.dll")] public static extern IntPtr GetConsoleWindow(); [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr hWnd, int nCmdShow);'
    $w32 = Add-Type -MemberDefinition $sig -Name ArbShortcutsConsole -Namespace Arb -PassThru
    $hCon = $w32::GetConsoleWindow()
    if ($hCon -ne [IntPtr]::Zero) { [void]$w32::ShowWindow($hCon, 0) }
} catch { Write-Verbose "консоль не скрыта: $_" }

function Show-EntryCard($Entry) {
    $dlg = New-Object System.Windows.Forms.Form
    $dlg.Text = 'Ярлык'
    if ($Entry) { $dlg.Text = 'Ярлык — ' + $Entry.label }
    $dlg.StartPosition = 'CenterParent'
    $dlg.FormBorderStyle = 'FixedDialog'
    $dlg.MaximizeBox = $false
    $dlg.MinimizeBox = $false
    $dlg.ClientSize = New-Object System.Drawing.Size(620, 400)

    function New-Label([string]$Text, [int]$X, [int]$Y, [int]$W = 590) {
        $l = New-Object System.Windows.Forms.Label
        $l.Text = $Text
        $l.Location = New-Object System.Drawing.Point $X, $Y
        $l.Size = New-Object System.Drawing.Size $W, 18
        $dlg.Controls.Add($l)
        return $l
    }

    [void](New-Label 'Название (как будет называться ярлык)' 12 10)
    $tLabel = New-Object System.Windows.Forms.TextBox
    $tLabel.Location = New-Object System.Drawing.Point 12, 30
    $tLabel.Size = New-Object System.Drawing.Size 590, 24
    $dlg.Controls.Add($tLabel)

    [void](New-Label 'Программа (.exe)' 12 62)
    $tExe = New-Object System.Windows.Forms.TextBox
    $tExe.Location = New-Object System.Drawing.Point 12, 82
    $tExe.Size = New-Object System.Drawing.Size 490, 24
    $dlg.Controls.Add($tExe)
    $btnBrowse = New-Object System.Windows.Forms.Button
    $btnBrowse.Text = 'Обзор…'
    $btnBrowse.Location = New-Object System.Drawing.Point 508, 81
    $btnBrowse.Size = New-Object System.Drawing.Size 94, 26
    $dlg.Controls.Add($btnBrowse)

    [void](New-Label 'Аргументы командной строки (необязательно)' 12 114)
    $tArgs = New-Object System.Windows.Forms.TextBox
    $tArgs.Location = New-Object System.Drawing.Point 12, 134
    $tArgs.Size = New-Object System.Drawing.Size 590, 24
    $dlg.Controls.Add($tArgs)

    [void](New-Label 'Проверка перед запуском' 12 168)
    $cboCheck = New-Object System.Windows.Forms.ComboBox
    $cboCheck.DropDownStyle = 'DropDownList'
    $cboCheck.Location = New-Object System.Drawing.Point 12, 188
    $cboCheck.Size = New-Object System.Drawing.Size 300, 24
    [void]$cboCheck.Items.Add('Страна выхода — должна быть RU')
    [void]$cboCheck.Items.Add('Без проверки')
    $dlg.Controls.Add($cboCheck)

    [void](New-Label 'Если проверка не прошла' 330 168 270)
    $cboFail = New-Object System.Windows.Forms.ComboBox
    $cboFail.DropDownStyle = 'DropDownList'
    $cboFail.Location = New-Object System.Drawing.Point 330, 188
    $cboFail.Size = New-Object System.Drawing.Size 272, 24
    [void]$cboFail.Items.Add('Не запускать')
    [void]$cboFail.Items.Add('Спросить и разрешить запуск')
    [void]$cboFail.Items.Add('Запускать всегда')
    $dlg.Controls.Add($cboFail)

    [void](New-Label 'Где создать ярлык' 12 222)
    $cbDesktop = New-Object System.Windows.Forms.CheckBox
    $cbDesktop.Text = 'Рабочий стол'
    $cbDesktop.Location = New-Object System.Drawing.Point 12, 242
    $cbDesktop.Size = New-Object System.Drawing.Size 160, 24
    $dlg.Controls.Add($cbDesktop)
    $cbMenu = New-Object System.Windows.Forms.CheckBox
    $cbMenu.Text = 'Меню Пуск'
    $cbMenu.Location = New-Object System.Drawing.Point 180, 242
    $cbMenu.Size = New-Object System.Drawing.Size 160, 24
    $dlg.Controls.Add($cbMenu)

    $lblMsg = New-Object System.Windows.Forms.Label
    $lblMsg.Location = New-Object System.Drawing.Point 12, 274
    $lblMsg.Size = New-Object System.Drawing.Size 590, 70
    $dlg.Controls.Add($lblMsg)

    $ok = New-Object System.Windows.Forms.Button
    $ok.Text = 'OK'
    $ok.Location = New-Object System.Drawing.Point 420, 356
    $ok.Size = New-Object System.Drawing.Size 84, 30
    $dlg.Controls.Add($ok)
    $cancel = New-Object System.Windows.Forms.Button
    $cancel.Text = 'Отмена'
    $cancel.Location = New-Object System.Drawing.Point 514, 356
    $cancel.Size = New-Object System.Drawing.Size 88, 30
    $cancel.DialogResult = [System.Windows.Forms.DialogResult]::Cancel
    $dlg.Controls.Add($cancel)
    $dlg.CancelButton = $cancel
    $dlg.AcceptButton = $ok

    if ($Entry) {
        $tLabel.Text = $Entry.label
        $tExe.Text = $Entry.exePath
        $tArgs.Text = $Entry.args
        if ($Entry.type -eq 'none') { $cboCheck.SelectedIndex = 1 } else { $cboCheck.SelectedIndex = 0 }
        switch ($Entry.onFail) {
            'warn'  { $cboFail.SelectedIndex = 1 }
            'allow' { $cboFail.SelectedIndex = 2 }
            default { $cboFail.SelectedIndex = 0 }
        }
        if (@($Entry.locations) -contains 'desktop') { $cbDesktop.Checked = $true }
        if (@($Entry.locations) -contains 'startmenu') { $cbMenu.Checked = $true }
        if (-not $cbDesktop.Checked -and -not $cbMenu.Checked) { $cbDesktop.Checked = $true }
    } else {
        $cboCheck.SelectedIndex = 0
        $cboFail.SelectedIndex = 0
        $cbDesktop.Checked = $true
    }

    $btnBrowse.add_Click({
        $ofd = New-Object System.Windows.Forms.OpenFileDialog
        $ofd.Filter = 'Программы (*.exe)|*.exe|Все файлы (*.*)|*.*'
        if ($ofd.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
            $tExe.Text = $ofd.FileName
            if (-not $tLabel.Text) {
                $tLabel.Text = [System.IO.Path]::GetFileNameWithoutExtension($ofd.FileName)
            }
        }
    })

    $script:CardResult = $null
    $ok.add_Click({
        $lb = ([string]$tLabel.Text).Trim()
        $ex = ([string]$tExe.Text).Trim().Trim('"')
        if (-not $lb) { $lblMsg.ForeColor = [System.Drawing.Color]::Firebrick; $lblMsg.Text = 'Укажите название.'; return }
        if (-not $ex -or -not (Test-Path -LiteralPath $ex)) {
            $lblMsg.ForeColor = [System.Drawing.Color]::Firebrick
            $lblMsg.Text = 'Укажите существующий файл программы.'
            return
        }
        $locs = @()
        if ($cbDesktop.Checked) { $locs += 'desktop' }
        if ($cbMenu.Checked) { $locs += 'startmenu' }
        if (@($locs).Count -eq 0) { $lblMsg.ForeColor = [System.Drawing.Color]::Firebrick; $lblMsg.Text = 'Выберите хотя бы одно место для ярлыка.'; return }
        $onFail = 'block'
        if ($cboFail.SelectedIndex -eq 1) { $onFail = 'warn' }
        if ($cboFail.SelectedIndex -eq 2) { $onFail = 'allow' }
        $type = 'country'
        if ($cboCheck.SelectedIndex -eq 1) { $type = 'none' }
        $script:CardResult = [pscustomobject]@{
            label     = $lb
            exePath   = $ex
            args      = ([string]$tArgs.Text).Trim()
            type      = $type
            allow     = @($AllowDefault)
            onFail    = $onFail
            locations = @($locs)
        }
        $dlg.DialogResult = [System.Windows.Forms.DialogResult]::OK
        $dlg.Close()
    })

    [void]$dlg.ShowDialog()
    $dlg.Dispose()
    return $script:CardResult
}

$script:Apps = @(Read-Launchers $ConfigPath)

$form = New-Object System.Windows.Forms.Form
$form.Text = $AppTitle
$form.StartPosition = 'CenterScreen'
$form.ClientSize = New-Object System.Drawing.Size 860, 460
$form.MinimumSize = New-Object System.Drawing.Size 720, 420

$lblHint = New-Object System.Windows.Forms.Label
$lblHint.Text = 'Ярлык проверяет страну выходного IP перед запуском программы. Нужен, когда VPN включён на роутере: локального процесса в этом случае нет.'
$lblHint.Location = New-Object System.Drawing.Point 12, 10
$lblHint.Size = New-Object System.Drawing.Size 830, 34
$form.Controls.Add($lblHint)

$list = New-Object System.Windows.Forms.ListView
$list.Location = New-Object System.Drawing.Point 12, 50
$list.Size = New-Object System.Drawing.Size 830, 320
$list.View = 'Details'
$list.FullRowSelect = $true
$list.MultiSelect = $false
[void]$list.Columns.Add('Название', 200)
[void]$list.Columns.Add('Программа', 380)
[void]$list.Columns.Add('Проверка', 130)
[void]$list.Columns.Add('Если не прошла', 115)
$form.Controls.Add($list)

function Refresh-List {
    $list.BeginUpdate()
    $list.Items.Clear()
    foreach ($a in @($script:Apps)) {
        $it = New-Object System.Windows.Forms.ListViewItem $a.label
        [void]$it.SubItems.Add($a.exePath)
        if ($a.type -eq 'none') { [void]$it.SubItems.Add('нет') } else { [void]$it.SubItems.Add('страна RU') }
        switch ($a.onFail) {
            'warn'  { [void]$it.SubItems.Add('спросить') }
            'allow' { [void]$it.SubItems.Add('запускать') }
            default { [void]$it.SubItems.Add('не запускать') }
        }
        $it.Tag = $a.id
        [void]$list.Items.Add($it)
    }
    $list.EndUpdate()
}

$btnAdd = New-Object System.Windows.Forms.Button
$btnAdd.Text = 'Добавить'
$btnAdd.Location = New-Object System.Drawing.Point 12, 380
$btnAdd.Size = New-Object System.Drawing.Size 130, 30
$form.Controls.Add($btnAdd)

$btnEdit = New-Object System.Windows.Forms.Button
$btnEdit.Text = 'Изменить…'
$btnEdit.Location = New-Object System.Drawing.Point 150, 380
$btnEdit.Size = New-Object System.Drawing.Size 130, 30
$form.Controls.Add($btnEdit)

$btnDel = New-Object System.Windows.Forms.Button
$btnDel.Text = 'Удалить'
$btnDel.Location = New-Object System.Drawing.Point 288, 380
$btnDel.Size = New-Object System.Drawing.Size 130, 30
$form.Controls.Add($btnDel)

$btnCreate = New-Object System.Windows.Forms.Button
$btnCreate.Text = 'Создать ярлыки'
$btnCreate.Location = New-Object System.Drawing.Point 470, 380
$btnCreate.Size = New-Object System.Drawing.Size 170, 30
$form.Controls.Add($btnCreate)

$btnClose = New-Object System.Windows.Forms.Button
$btnClose.Text = 'Закрыть'
$btnClose.Location = New-Object System.Drawing.Point 712, 380
$btnClose.Size = New-Object System.Drawing.Size 130, 30
$form.Controls.Add($btnClose)

$lblStatus = New-Object System.Windows.Forms.Label
$lblStatus.Location = New-Object System.Drawing.Point 12, 418
$lblStatus.Size = New-Object System.Drawing.Size 830, 20
$form.Controls.Add($lblStatus)

function Get-SelectedId {
    if ($list.SelectedItems.Count -gt 0) { return [string]$list.SelectedItems[0].Tag }
    return $null
}

function Find-App([string]$Id) {
    foreach ($a in @($script:Apps)) { if ($a.id -eq $Id) { return $a } }
    return $null
}

$btnAdd.add_Click({
    $res = Show-EntryCard $null
    if (-not $res) { return }
    $res | Add-Member -NotePropertyName id -NotePropertyValue (New-EntryId $res.label) -Force
    $script:Apps = @($script:Apps) + $res
    Save-Launchers $ConfigPath $script:Apps
    Refresh-List
    $lblStatus.Text = 'Добавлено: ' + $res.label
})

$btnEdit.add_Click({
    $id = Get-SelectedId
    if (-not $id) { [System.Windows.Forms.MessageBox]::Show('Выберите ярлык в списке.', $AppTitle) | Out-Null; return }
    $cur = Find-App $id
    $res = Show-EntryCard $cur
    if (-not $res) { return }
    $res | Add-Member -NotePropertyName id -NotePropertyValue $id -Force
    $script:Apps = @($script:Apps | Where-Object { $_.id -ne $id }) + $res
    Save-Launchers $ConfigPath $script:Apps
    Refresh-List
    $lblStatus.Text = 'Изменено: ' + $res.label
})

$btnDel.add_Click({
    $id = Get-SelectedId
    if (-not $id) { return }
    $cur = Find-App $id
    if ([System.Windows.Forms.MessageBox]::Show("Удалить ярлык «$($cur.label)» из списка?", $AppTitle, 'YesNo', 'Question') -ne 'Yes') { return }
    $script:Apps = @($script:Apps | Where-Object { $_.id -ne $id })
    Save-Launchers $ConfigPath $script:Apps
    Refresh-List
    $lblStatus.Text = 'Удалено: ' + $cur.label
})

$btnCreate.add_Click({
    if (@($script:Apps).Count -eq 0) { [System.Windows.Forms.MessageBox]::Show('Список пуст.', $AppTitle) | Out-Null; return }
    if (-not (Test-Path -LiteralPath $LauncherScript)) {
        [System.Windows.Forms.MessageBox]::Show(
            "Не найден скрипт проверки:`r`n$LauncherScript`r`n`r`nУстановите компонент «ярлыки» установщиком.",
            $AppTitle, 'OK', 'Warning') | Out-Null
        return
    }
    $n = 0
    $skipped = @()
    foreach ($a in @($script:Apps)) {
        foreach ($loc in @($a.locations)) {
            if (New-Shortcut $a $loc) { $n++ } else { $skipped += $loc }
        }
    }
    Add-LauncherLog ("создано ярлыков: {0}" -f $n)
    $msg = "Создано ярлыков: $n"
    if (@($skipped).Count -gt 0) { $msg += "`r`nНе удалось: " + (@($skipped) -join ', ') }
    [System.Windows.Forms.MessageBox]::Show($msg, $AppTitle, 'OK', 'Information') | Out-Null
    $lblStatus.Text = $msg
})

$btnClose.add_Click({ $form.Close() })

Refresh-List
$lblStatus.Text = "Ярлыков: $(@($script:Apps).Count). Конфиг: $ConfigPath"
[void]$form.ShowDialog()
$form.Dispose()