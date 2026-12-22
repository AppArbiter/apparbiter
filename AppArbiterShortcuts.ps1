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

# Страховка от необработанных ошибок (находка 16): консоль скрыта, поэтому пишем
# в shortcuts.log и пытаемся показать MessageBox.
trap {
    $m = $_.Exception.Message
    try { Add-LauncherLog ("необработанная ошибка: {0}" -f $m) } catch { Write-Verbose ("shortcuts.log: " + $_.Exception.Message) }
    try {
        if (-not ('System.Windows.Forms.MessageBox' -as [type])) { Add-Type -AssemblyName System.Windows.Forms -ErrorAction Stop }
        [void][System.Windows.Forms.MessageBox]::Show("Ошибка Конструктора ярлыков: $m", 'AppArbiter', 'OK', 'Error')
    } catch { Write-Verbose ("MessageBox: " + $_.Exception.Message) }
    exit 1
}

$AppName    = 'AppArbiter'
$AppVersion = '1.20.92'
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

# Запись launchers.json как упорядоченный словарь: неизвестные поля сохраняются (находка 50).
function ConvertTo-OrderedMap($Object) {
    $map = [ordered]@{}
    if ($null -eq $Object) { return $map }
    if ($Object -is [System.Collections.IDictionary]) {
        foreach ($k in @($Object.Keys)) { $map[[string]$k] = $Object[$k] }
        return $map
    }
    foreach ($p in $Object.PSObject.Properties) { $map[$p.Name] = $p.Value }
    return $map
}

# Число в диапазоне: нечисловое/вне диапазона заменяется дефолтом с записью в лог (находка 51).
function ConvertTo-RangeInt($Value, [int]$Default, [int]$Min, [int]$Max, [string]$What, [string]$Id) {
    if ($null -eq $Value -or [string]$Value -eq '') { return $Default }
    $n = 0
    if ([int]::TryParse([string]$Value, [ref]$n) -and $n -ge $Min -and $n -le $Max) { return $n }
    Add-LauncherLog ("запись '{0}': {1}='{2}' вне диапазона {3}..{4} — используется {5}" -f $Id, $What, $Value, $Min, $Max, $Default)
    return $Default
}

# Читает launchers.json версии 1–3, приводит к единому виду.
function Get-CountryItems {
    # ISO 3166-1 alpha-2 + русское название; отсортировано по названию.
    $src = 'RU=Россия;BY=Беларусь;KZ=Казахстан;UA=Украина;AM=Армения;AZ=Азербайджан;GE=Грузия;KG=Кыргызстан;UZ=Узбекистан;TJ=Таджикистан;MD=Молдова;RS=Сербия;TR=Турция;AE=ОАЭ;IL=Израиль;DE=Германия;NL=Нидерланды;FI=Финляндия;SE=Швеция;NO=Норвегия;DK=Дания;EE=Эстония;LV=Латвия;LT=Литва;PL=Польша;CZ=Чехия;SK=Словакия;HU=Венгрия;AT=Австрия;CH=Швейцария;FR=Франция;BE=Бельгия;LU=Люксембург;GB=Великобритания;IE=Ирландия;ES=Испания;PT=Португалия;IT=Италия;GR=Греция;BG=Болгария;RO=Румыния;HR=Хорватия;SI=Словения;BA=Босния и Герцеговина;ME=Черногория;MK=Северная Македония;AL=Албания;CY=Кипр;MT=Мальта;IS=Исландия;US=США;CA=Канада;MX=Мексика;BR=Бразилия;AR=Аргентина;CL=Чили;ZA=ЮАР;EG=Египет;SA=Саудовская Аравия;IN=Индия;CN=Китай;HK=Гонконг;SG=Сингапур;JP=Япония;KR=Южная Корея;TW=Тайвань;TH=Таиланд;VN=Вьетнам;ID=Индонезия;MY=Малайзия;PH=Филиппины;AU=Австралия;NZ=Новая Зеландия;MZ=Мозамбик'
    $items = @()
    foreach ($pair in ($src -split ';')) {
        $kv = $pair -split '=', 2
        if ($kv.Count -eq 2) { $items += [pscustomobject]@{ Code = $kv[0]; Name = $kv[1] } }
    }
    return @($items | Sort-Object Name)
}

function Read-Launchers([string]$Path) {
    $apps = @()
    if (-not (Test-Path -LiteralPath $Path)) { return $apps }
    $rawText = ''
    try { $rawText = Get-Content -LiteralPath $Path -Raw -Encoding UTF8 }
    catch { throw "launchers.json: не читается: $($_.Exception.Message)" }
    if ($null -eq $rawText -or -not $rawText.Trim()) { throw 'launchers.json: файл пуст' }
    $cfg = $null
    try { $cfg = $rawText | ConvertFrom-Json }
    catch { throw "launchers.json: JSON не разбирается: $($_.Exception.Message)" }
    if ($null -eq $cfg) { return $apps }
    if ($cfg.PSObject.Properties.Name -notcontains 'apps') { return $apps }
    foreach ($a in @($cfg.apps)) {
        if ($null -eq $a) { continue }
        $id = [string](Get-Prop $a 'id')
        $label = [string](Get-Prop $a 'label')
        if (-not $id) { Add-LauncherLog ("запись без id ('{0}') сохранена" -f $label) }
        $check = Get-Prop $a 'check'
        $country = @{ enabled = $true; mode = 'allow'; code = 'RU' }
        $hostc = @{ enabled = $false; method = 'tcp'; host = ''; port = 443; url = ''; expect = 'up'; timeoutSec = 3 }
        $onFail = 'block'
        $onSuccess = 'launch'
        if ($check) {
            $of = [string](Get-Prop $check 'onFail')
            if ($of -eq 'warn' -or $of -eq 'allow') { $onFail = $of }
            $os = [string](Get-Prop $check 'onSuccess')
            if ($os -eq 'ask') { $onSuccess = 'ask' }
            $cc = Get-Prop $check 'country'
            if ($cc) {
                if ($null -ne (Get-Prop $cc 'enabled')) { $country.enabled = [bool](Get-Prop $cc 'enabled') }
                $m = [string](Get-Prop $cc 'mode')
                if ($m -eq 'deny') { $country.mode = 'deny' }
                $code = [string](Get-Prop $cc 'code')
                if ($code) { $country.code = $code.ToUpperInvariant() }
            } else {
                # старый формат 1.8–1.14
                $tp = [string](Get-Prop $check 'type')
                if ($tp -eq 'none') { $country.enabled = $false }
                $al = @(Get-List $check 'allow' | ForEach-Object { ([string]$_).ToUpperInvariant() } | Where-Object { $_ })
                if (@($al).Count -gt 0) { $country.code = $al[0] }
            }
            $hc = Get-Prop $check 'host'
            if ($hc) {
                if ($null -ne (Get-Prop $hc 'enabled')) { $hostc.enabled = [bool](Get-Prop $hc 'enabled') }
                $mm = [string](Get-Prop $hc 'method')
                if ($mm -eq 'ping' -or $mm -eq 'http') { $hostc.method = $mm }
                $hh = [string](Get-Prop $hc 'host'); if ($hh) { $hostc.host = $hh }
                $pp = Get-Prop $hc 'port'
                $hostc.port = ConvertTo-RangeInt $pp 443 1 65535 'port' $id
                $uu = [string](Get-Prop $hc 'url'); if ($uu) { $hostc.url = $uu }
                $ee = [string](Get-Prop $hc 'expect'); if ($ee -eq 'down') { $hostc.expect = 'down' }
                $ts = Get-Prop $hc 'timeoutSec'
                $hostc.timeoutSec = ConvertTo-RangeInt $ts 3 1 30 'timeoutSec' $id
            }
        }
        $locs = @(Get-List $a 'locations' | ForEach-Object { [string]$_ } | Where-Object { $_ })
        $apps += [pscustomobject]@{
            id        = $id
            label     = $label
            exePath   = [string](Get-Prop $a 'exePath')
            args      = [string](Get-Prop $a 'args')
            country   = $country
            host      = $hostc
            onFail    = $onFail
            onSuccess = $onSuccess
            guard     = [bool](Get-Prop $a 'guard')
            source    = [string](Get-Prop $a 'source')
            locations = @($locs)
            _raw      = $a
        }
    }
    return $apps
}

function Save-Launchers([string]$Path, $Apps) {
    # Слияние с существующим файлом: неизвестные поля записей/check/верхнего уровня
    # и версия сохраняются, известные поля обновляются (находка 50).
    $existing = $null
    $doc = [ordered]@{}
    if (Test-Path -LiteralPath $Path) {
        try {
            $existing = Get-Content -LiteralPath $Path -Raw -Encoding UTF8 | ConvertFrom-Json
            if ($existing) { $doc = ConvertTo-OrderedMap $existing }
        } catch { Write-Verbose ("launchers.json не прочитан для слияния: {0}" -f $_.Exception.Message) }
    }
    if (-not $doc.Contains('version')) { $doc['version'] = 3 }
    else {
        $ver = 0
        if (-not [int]::TryParse([string]$doc['version'], [ref]$ver) -or $ver -lt 3) { $doc['version'] = 3 }
    }
    $existingApps = @()
    if ($existing -and $existing.PSObject.Properties.Name -contains 'apps') { $existingApps = @($existing.apps) }
    $out = @()
    foreach ($a in @($Apps)) {
        $raw = $null
        if ($a.PSObject.Properties.Name -contains '_raw' -and $a._raw) { $raw = $a._raw }
        elseif ([string]$a.id) {
            $raw = $existingApps | Where-Object {
                $_.PSObject.Properties.Name -contains 'id' -and [string]$_.id -eq [string]$a.id
            } | Select-Object -First 1
        }
        $rec = [ordered]@{}
        if ($raw) { $rec = ConvertTo-OrderedMap $raw }
        if ([string]$a.id) { $rec['id'] = [string]$a.id }
        $rec['label'] = [string]$a.label
        $rec['exePath'] = [string]$a.exePath
        $rec['args'] = [string]$a.args
        $rawCheck = $null
        if ($rec.Contains('check')) { $rawCheck = $rec['check'] }
        $check = ConvertTo-OrderedMap $rawCheck
        if ($check.Contains('country')) { $country = ConvertTo-OrderedMap $check['country'] } else { $country = [ordered]@{} }
        $country['enabled'] = [bool]$a.country.enabled
        $country['mode'] = [string]$a.country.mode
        $country['code'] = [string]$a.country.code
        $check['country'] = $country
        if ($check.Contains('host')) { $hostc = ConvertTo-OrderedMap $check['host'] } else { $hostc = [ordered]@{} }
        $hostc['enabled'] = [bool]$a.host.enabled
        $hostc['method'] = [string]$a.host.method
        $hostc['host'] = [string]$a.host.host
        $hostc['port'] = [int]$a.host.port
        $hostc['url'] = [string]$a.host.url
        $hostc['expect'] = [string]$a.host.expect
        $hostc['timeoutSec'] = [int]$a.host.timeoutSec
        $check['host'] = $hostc
        $check['onFail'] = $a.onFail
        # onSuccess — новое поле (запустить / спросить); у записей без него сохраняется прежнее значение
        if ($a.PSObject.Properties.Name -contains 'onSuccess' -and [string]$a.onSuccess) { $check['onSuccess'] = [string]$a.onSuccess }
        $rec['check'] = $check
        $rec['guard'] = [bool]$a.guard
        $rec['locations'] = @($a.locations)
        # source переживает сохранение конструктором (находка 42); у старых записей поля нет
        if ($a.PSObject.Properties.Name -contains 'source' -and [string]$a.source) { $rec['source'] = [string]$a.source }
        $out += $rec
    }
    $doc['apps'] = @($out)
    $dir = Split-Path -Parent $Path
    if ($dir -and -not (Test-Path -LiteralPath $dir)) { New-Item -Path $dir -ItemType Directory -Force | Out-Null }
    $json = $doc | ConvertTo-Json -Depth 12
    $tmp = $Path + '.tmp'
    try {
        if (Test-Path -LiteralPath $Path) { Copy-Item -LiteralPath $Path -Destination ($Path + '.bak') -Force }
        Set-Content -LiteralPath $tmp -Value $json -Encoding UTF8
        Move-Item -LiteralPath $tmp -Destination $Path -Force
    } catch {
        if (Test-Path -LiteralPath $tmp) { Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue }
        Add-LauncherLog ("ошибка записи: {0}" -f $_.Exception.Message)
        throw
    }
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

# Проверка launchers.json без GUI: ошибки/предупреждения по записям (находка 17).
function Test-LaunchersIssues([string]$Path) {
    $issues = @()
    if (-not (Test-Path -LiteralPath $Path)) {
        $issues += [ordered]@{ level = 'error'; text = "файл не найден: $Path" }
        return $issues
    }
    $rawText = ''
    try { $rawText = Get-Content -LiteralPath $Path -Raw -Encoding UTF8 }
    catch { $issues += [ordered]@{ level = 'error'; text = "не читается: $($_.Exception.Message)" }; return $issues }
    if ($null -eq $rawText -or -not $rawText.Trim()) {
        $issues += [ordered]@{ level = 'error'; text = 'файл пуст' }
        return $issues
    }
    $cfg = $null
    try { $cfg = $rawText | ConvertFrom-Json }
    catch { $issues += [ordered]@{ level = 'error'; text = "JSON не разбирается: $($_.Exception.Message)" }; return $issues }
    if ($null -eq $cfg) { $issues += [ordered]@{ level = 'error'; text = 'JSON пуст (null)' }; return $issues }
    if ($cfg.PSObject.Properties.Name -notcontains 'apps') {
        $issues += [ordered]@{ level = 'error'; text = 'нет поля apps' }
        return $issues
    }
    $seen = @{}
    foreach ($a in @($cfg.apps)) {
        if ($null -eq $a) { $issues += [ordered]@{ level = 'error'; text = 'пустая запись' }; continue }
        $id = [string](Get-Prop $a 'id')
        $label = [string](Get-Prop $a 'label')
        $exe = [string](Get-Prop $a 'exePath')
        if (-not $id.Trim()) {
            $issues += [ordered]@{ level = 'error'; text = 'запись без id' }
        } elseif ($seen.ContainsKey($id)) {
            $issues += [ordered]@{ level = 'error'; text = "дубликат id '$id'" }
        } else { $seen[$id] = $true }
        $who = $id
        if (-not $who) { $who = '(без id)' }
        if (-not $label.Trim()) { $issues += [ordered]@{ level = 'error'; text = "${who}: пустой label" } }
        if (-not $exe.Trim()) { $issues += [ordered]@{ level = 'error'; text = "${who}: пустой exePath" } }
        elseif (-not (Test-Path -LiteralPath $exe)) { $issues += [ordered]@{ level = 'warn'; text = "${who}: exePath не найден — $exe" } }
        if ($a.PSObject.Properties.Name -contains 'locations') {
            foreach ($loc in @(Get-Prop $a 'locations')) {
                $ls = [string]$loc
                if (@('desktop', 'startmenu') -notcontains $ls) {
                    $issues += [ordered]@{ level = 'error'; text = "${who}: locations '$ls' (нужно desktop|startmenu)" }
                }
            }
        }
        $check = Get-Prop $a 'check'
        if ($null -ne $check) {
            $tp = [string](Get-Prop $check 'type')
            if ($tp -and (@('none', 'country', 'host') -notcontains $tp)) {
                $issues += [ordered]@{ level = 'error'; text = "${who}: check.type '$tp' (нужно none|country|host)" }
            }
            $cc = Get-Prop $check 'country'
            if ($null -ne $cc) {
                $mode = [string](Get-Prop $cc 'mode')
                if ($mode -and (@('allow', 'deny') -notcontains $mode)) {
                    $issues += [ordered]@{ level = 'error'; text = "${who}: country.mode '$mode' (нужно allow|deny)" }
                }
                $code = [string](Get-Prop $cc 'code')
                if ($code -and $code -notmatch '^[A-Za-z]{2}$') {
                    $issues += [ordered]@{ level = 'error'; text = "${who}: country.code '$code' (нужен ISO 3166-1 alpha-2)" }
                }
                if ([bool](Get-Prop $cc 'enabled') -and $code -notmatch '^[A-Za-z]{2}$') {
                    $issues += [ordered]@{ level = 'error'; text = "${who}: country.enabled=true, но country.code пуст/не ISO" }
                }
            } elseif ($tp -eq 'country') {
                $al = @(Get-List $check 'allow')
                if ($al.Count -eq 0) { $issues += [ordered]@{ level = 'warn'; text = "${who}: список allow пуст" } }
                foreach ($c in $al) {
                    $cs = [string]$c
                    if ($cs -notmatch '^[A-Za-z]{2}$') {
                        $issues += [ordered]@{ level = 'error'; text = "${who}: allow '$cs' (нужен ISO 3166-1 alpha-2)" }
                    }
                }
            }
            $hc = Get-Prop $check 'host'
            if ($null -ne $hc) {
                $m = [string](Get-Prop $hc 'method')
                $e = [string](Get-Prop $hc 'expect')
                $hen = [bool](Get-Prop $hc 'enabled')
                if ($m -and (@('tcp', 'ping', 'http') -notcontains $m)) {
                    $issues += [ordered]@{ level = 'error'; text = "${who}: host.method '$m' (нужно tcp|ping|http)" }
                }
                if ($e -and (@('up', 'down') -notcontains $e)) {
                    $issues += [ordered]@{ level = 'error'; text = "${who}: host.expect '$e' (нужно up|down)" }
                }
                if ($hen -and -not $m) { $issues += [ordered]@{ level = 'error'; text = "${who}: пустой host.method" } }
                if ($hen -and -not $e) { $issues += [ordered]@{ level = 'error'; text = "${who}: пустой host.expect" } }
                if ($hen -and -not ([string](Get-Prop $hc 'host')).Trim()) {
                    $issues += [ordered]@{ level = 'error'; text = "${who}: пустой host.host" }
                }
                $hp = Get-Prop $hc 'port'
                if ($null -ne $hp -and [string]$hp -ne '') {
                    $pv = 0
                    if (-not [int]::TryParse([string]$hp, [ref]$pv) -or $pv -lt 1 -or $pv -gt 65535) {
                        $issues += [ordered]@{ level = 'error'; text = "${who}: host.port '$hp' (нужно 1..65535)" }
                    }
                }
                $ht = Get-Prop $hc 'timeoutSec'
                if ($null -ne $ht -and [string]$ht -ne '') {
                    $tv = 0
                    if (-not [int]::TryParse([string]$ht, [ref]$tv) -or $tv -lt 1 -or $tv -gt 30) {
                        $issues += [ordered]@{ level = 'error'; text = "${who}: host.timeoutSec '$ht' (нужно 1..30)" }
                    }
                }
            }
            $of = Get-Prop $check 'onFail'
            if ($null -ne $of -and [string]$of -ne '' -and (@('block', 'warn', 'allow') -notcontains [string]$of)) {
                $issues += [ordered]@{ level = 'error'; text = "${who}: onFail '$of' (нужно block|warn|allow)" }
            }
            $os = Get-Prop $check 'onSuccess'
            if ($null -ne $os -and [string]$os -ne '' -and (@('launch', 'ask') -notcontains [string]$os)) {
                $issues += [ordered]@{ level = 'error'; text = "${who}: onSuccess '$os' (нужно launch|ask)" }
            }
        }
    }
    return $issues
}

if ($Validate) {
    $issues = @()
    try {
        $issues = @(Test-LaunchersIssues $ConfigPath)
    } catch {
        $vmsg = $_.Exception.Message
        Add-LauncherLog ("-Validate: {0}" -f $vmsg)
        [Console]::Error.WriteLine($vmsg)
        exit 1
    }
    $errors = @($issues | Where-Object { $_.level -eq 'error' })
    Write-Host ("конфиг: {0}" -f $ConfigPath)
    $apps = @()
    if (Test-Path -LiteralPath $ConfigPath) {
        try { $apps = @(Read-Launchers $ConfigPath) } catch { $apps = @() }
    }
    Write-Host ("записей: {0}" -f @($apps).Count)
    foreach ($a in $apps) {
        $cText = 'без проверки'
        if ($a.country.enabled) {
            $cText = 'страна = ' + $a.country.code
            if ($a.country.mode -eq 'deny') { $cText = 'страна != ' + $a.country.code }
        }
        if ($a.host.enabled) { $cText += '; хост ' + $a.host.method + ' ' + $a.host.host }
        if ($a.guard) { $cText += ' (личный VPN)' }
        Write-Host ("  {0} | {1} | {2} | {3} | {4}" -f $a.id, $a.label, $a.exePath, $cText, $a.onFail)
    }
    if (@($issues).Count -eq 0) { Write-Host 'ошибок нет' }
    foreach ($i in @($issues)) {
        if ($i.level -eq 'error') {
            Write-Host ("  [x] {0}" -f $i.text) -ForegroundColor Red
            [Console]::Error.WriteLine($i.text)
        } else {
            Write-Host ("  [!] {0}" -f $i.text) -ForegroundColor Yellow
        }
    }
    if ($errors.Count -gt 0) {
        Add-LauncherLog ("-Validate: ошибок {0}, предупреждений {1}" -f $errors.Count, (@($issues).Count - $errors.Count))
        exit 1
    }
    Add-LauncherLog ("-Validate: ошибок нет (записей {0})" -f @($apps).Count)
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

# ---------- чистые функции карточки и списка (виток shortcut-card-and-gate-report) ----------

# Тип записи карточки: включённая проверка хоста → «Личное ПО», иначе «Рабочее ПО»
# (в том числе запись без проверок и гибрид со страной и хостом — решение А2).
function Get-EntryType($Entry) {
    if ($null -ne $Entry -and $Entry.host -and [bool]$Entry.host.enabled) { return 'personal' }
    return 'work'
}

# Колонка «Где» списка: места записи по-русски через запятую.
function Get-LocationText($Locations) {
    $locs = @($Locations | ForEach-Object { [string]$_ })
    $parts = @()
    if ($locs -contains 'desktop') { $parts += 'Рабочий стол' }
    if ($locs -contains 'startmenu') { $parts += 'Меню Пуск' }
    return ($parts -join ', ')
}

# Уведомление после «Создать ярлыки»: разбивка по местам и строка про дату создания.
function Format-CreateReport([string]$Stamp, [int]$Desktop, [int]$StartMenu, $Failed) {
    $nl = [Environment]::NewLine
    $sb = "Ярлыки созданы — перезаписаны в $Stamp." + $nl
    $sb += "  Рабочий стол: $Desktop" + $nl
    $sb += "  Меню Пуск: $StartMenu" + $nl
    $sb += "  Всего: $($Desktop + $StartMenu)"
    $failList = @($Failed | Where-Object { $_ })
    if ($failList.Count -gt 0) {
        $fd = @($failList | Where-Object { $_ -eq 'desktop' }).Count
        $fs = @($failList | Where-Object { $_ -eq 'startmenu' }).Count
        if ($fd -gt 0) { $sb += $nl + "Не удалось создать: Рабочий стол ($fd)" }
        if ($fs -gt 0) { $sb += $nl + "Не удалось создать: Меню Пуск ($fs)" }
    }
    $sb += $nl + 'Windows сохраняет дату создания файла; свежесть видна по «Дате изменения».'
    return $sb
}

# Строка состояния: записи и файлы-ярлыки считаются раздельно (по отметкам мест записей).
function Format-StatusLine($Apps, [string]$ConfigPath) {
    $apps = @($Apps)
    $d = 0; $s = 0
    foreach ($a in $apps) {
        $locs = @()
        if ($a.PSObject.Properties.Name -contains 'locations') { $locs = @($a.locations) }
        if ($locs -contains 'desktop') { $d++ }
        if ($locs -contains 'startmenu') { $s++ }
    }
    return ("Записей: {0} · ярлыков: {1} (рабочий стол {2}, Пуск {3}). Конфиг: {4}" -f $apps.Count, ($d + $s), $d, $s, $ConfigPath)
}

# Разбор одного поля «Хост или URL» (вместо двух полей «Хост» и «URL»). Чистая функция:
# возвращает @{ ok; host; port; url; error }. Для tcp/ping — только имя или IP-литерал
# (схема, слэши и пробелы — ошибка); для http — полный URL (порт и путь из URL, без порта —
# 443/80), голый хост (http://<хост>:<порт>/) или «хост:порт/путь» без схемы (схема http).
function Resolve-HostInput([string]$Method, [string]$Text, [int]$Port) {
    $r = @{ ok = $false; host = ''; port = 0; url = ''; error = '' }
    $t = ([string]$Text).Trim()
    if (-not $t) { $r.error = 'Укажите хост или URL.'; return $r }
    $methodRu = 'TCP host:port'
    if ($Method -eq 'ping') { $methodRu = 'ping' }
    if ($Method -eq 'http') { $methodRu = 'HTTP-ответ 2xx/3xx' }
    $hasScheme = ($t -match '^[A-Za-z][A-Za-z0-9+.\-]*://')
    if ($Method -ne 'http') {
        if ($hasScheme) {
            $r.error = "Для способа $methodRu укажите только имя или IP, без https://."
            return $r
        }
        $ipObj = $null
        $isIp = [System.Net.IPAddress]::TryParse($t, [ref]$ipObj)
        if (-not $isIp -and $t -notmatch '^[A-Za-z0-9]([A-Za-z0-9.\-]*[A-Za-z0-9])?$') {
            $r.error = 'Недопустимое имя хоста.'
            return $r
        }
        $r.host = $t
        if ($Method -eq 'tcp') { $r.port = $Port }
        $r.ok = $true
        return $r
    }
    $u = $null
    if ($hasScheme) {
        if (-not [Uri]::TryCreate($t, [UriKind]::Absolute, [ref]$u)) { $r.error = 'Недопустимый адрес.'; return $r }
    } else {
        if (-not [Uri]::TryCreate('http://' + $t, [UriKind]::Absolute, [ref]$u)) { $r.error = 'Недопустимый адрес.'; return $r }
    }
    if ($u.Scheme -ne 'http' -and $u.Scheme -ne 'https') { $r.error = 'Недопустимый адрес: схема только http или https.'; return $r }
    if (-not $u.Host) { $r.error = 'Недопустимый адрес.'; return $r }
    $r.host = $u.Host
    if ($hasScheme) {
        if ($u.IsDefaultPort) {
            if ($u.Scheme -eq 'https') { $r.port = 443 } else { $r.port = 80 }
        } else {
            $r.port = $u.Port
        }
        $r.url = $u.AbsoluteUri
    } else {
        # без схемы: порт — из текста, иначе из поля «Порт»; путь сохраняем
        if ($u.IsDefaultPort) { $r.port = $Port } else { $r.port = $u.Port }
        $r.url = 'http://' + $u.Host + ':' + $r.port + $u.PathAndQuery
    }
    $r.ok = $true
    return $r
}

# Карточка «Добавить / Изменить». Первым идёт тип программы: «Рабочее ПО» — всегда проверка
# страны выходного IP, «Личное ПО» — всегда проверка доступности хоста; блок другого типа
# скрыт, выключить проверку нельзя. Действия: onSuccess (запустить / спросить) и onFail
# (не запускать / спросить; «Запустить всё равно» — только если уже есть в записи).
function Show-EntryCard($Entry) {
    $dlg = New-Object System.Windows.Forms.Form
    $dlg.Text = 'Ярлык'
    if ($Entry) { $dlg.Text = 'Ярлык — ' + $Entry.label }
    if ($Entry -and $Entry.guard) { $dlg.Text = 'Ярлык — ' + $Entry.label + ' (личный VPN)' }
    $dlg.StartPosition = 'CenterParent'
    $dlg.FormBorderStyle = 'FixedDialog'
    $dlg.MaximizeBox = $false
    $dlg.MinimizeBox = $false

    function New-Label([string]$Text, [int]$X, [int]$Y, [int]$W = 590, $Parent = $null) {
        $l = New-Object System.Windows.Forms.Label
        $l.Text = $Text
        $l.Location = New-Object System.Drawing.Point $X, $Y
        $l.Size = New-Object System.Drawing.Size $W, 18
        if ($null -eq $Parent) { $Parent = $dlg }
        $Parent.Controls.Add($l)
        return $l
    }

    # Горизонтальная линия-разделитель между логическими блоками карточки.
    function New-Sep([int]$Y) {
        $p = New-Object System.Windows.Forms.Panel
        $p.Location = New-Object System.Drawing.Point 12, $Y
        $p.Size = New-Object System.Drawing.Size 616, 1
        $p.BackColor = [System.Drawing.Color]::Silver
        $dlg.Controls.Add($p)
        return $p
    }

    # Блок карточки — панель: контролы внутри с фиксированными координатами, блок целиком
    # скрывается по типу и сдвигается при смене разметки.
    function New-Block([int]$Y, [int]$H) {
        $p = New-Object System.Windows.Forms.Panel
        $p.Location = New-Object System.Drawing.Point 0, $Y
        $p.Size = New-Object System.Drawing.Size 640, $H
        $dlg.Controls.Add($p)
        return $p
    }

    # Нижние блоки (линии, действия, места, сообщение, кнопки) и высота формы зависят от
    # показанного блока проверки: страна — 108 px, хост — 152 px.
    function Update-CardLayout {
        $isWork = [bool]$rbTypeWork.Checked
        $y = 364
        $cardHeight = 604
        if (-not $isWork) { $y = 408; $cardHeight = 648 }
        $sepCheck.Location = New-Object System.Drawing.Point 12, $y
        $blkActions.Location = New-Object System.Drawing.Point 0, ($y + 6)
        $y = $y + 6 + 80 + 6
        $sepActions.Location = New-Object System.Drawing.Point 12, $y
        $blkWhere.Location = New-Object System.Drawing.Point 0, ($y + 6)
        $y = $y + 6 + 50 + 6
        $lblMsg.Location = New-Object System.Drawing.Point 12, $y
        $btnY = $y + 50
        $ok.Location = New-Object System.Drawing.Point 420, $btnY
        $cancel.Location = New-Object System.Drawing.Point 524, $btnY
        $dlg.ClientSize = New-Object System.Drawing.Size(640, $cardHeight)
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

    [void](New-Sep 162)

    # ---------- тип программы ----------
    [void](New-Label 'Тип программы' 12 170)
    $pnlType = New-Object System.Windows.Forms.Panel
    $pnlType.Location = New-Object System.Drawing.Point 12, 190
    $pnlType.Size = New-Object System.Drawing.Size 616, 24
    $dlg.Controls.Add($pnlType)
    $rbTypeWork = New-Object System.Windows.Forms.RadioButton
    $rbTypeWork.Text = 'Рабочее ПО'
    $rbTypeWork.Checked = $true
    $rbTypeWork.Location = New-Object System.Drawing.Point 0, 2
    $rbTypeWork.Size = New-Object System.Drawing.Size 150, 22
    $pnlType.Controls.Add($rbTypeWork)
    $rbTypePersonal = New-Object System.Windows.Forms.RadioButton
    $rbTypePersonal.Text = 'Личное ПО'
    $rbTypePersonal.Location = New-Object System.Drawing.Point 170, 2
    $rbTypePersonal.Size = New-Object System.Drawing.Size 150, 22
    $pnlType.Controls.Add($rbTypePersonal)
    $hintWork = New-Label 'Рабочее ПО запускается, только если выходной IP в нужной стране.' 12 214 616
    $hintWork.ForeColor = [System.Drawing.Color]::DimGray
    $hintPersonal = New-Label 'Личное ПО — только если рабочий хост в нужном состоянии.' 12 230 616
    $hintPersonal.ForeColor = [System.Drawing.Color]::DimGray

    [void](New-Sep 244)

    # ---------- проверка страны (рабочее ПО) ----------
    $blkCountry = New-Block 250 108
    [void](New-Label 'Проверка страны выходного IP перед запуском' 12 0 590 $blkCountry)
    # Радиокнопки взаимоисключаются в пределах контейнера, поэтому «страна», «хост» и «тип» —
    # в разных Panel: иначе выбор в одной группе сбрасывает выбор в другой.
    $pnlCountry = New-Object System.Windows.Forms.Panel
    $pnlCountry.Location = New-Object System.Drawing.Point 12, 22
    $pnlCountry.Size = New-Object System.Drawing.Size 616, 30
    $blkCountry.Controls.Add($pnlCountry)

    $rbAllow = New-Object System.Windows.Forms.RadioButton
    $rbAllow.Text = 'страна должна быть'
    $rbAllow.Checked = $true
    $rbAllow.Location = New-Object System.Drawing.Point 4, 4
    $rbAllow.Size = New-Object System.Drawing.Size 170, 22
    $pnlCountry.Controls.Add($rbAllow)

    $rbDeny = New-Object System.Windows.Forms.RadioButton
    $rbDeny.Text = 'страна должна быть НЕ'
    $rbDeny.Location = New-Object System.Drawing.Point 184, 4
    $rbDeny.Size = New-Object System.Drawing.Size 200, 22
    $pnlCountry.Controls.Add($rbDeny)

    $cboCountry = New-Object System.Windows.Forms.ComboBox
    $cboCountry.DropDownStyle = 'DropDown'
    $cboCountry.Location = New-Object System.Drawing.Point 12, 60
    $cboCountry.Size = New-Object System.Drawing.Size 340, 24
    foreach ($ci in (Get-CountryItems)) { [void]$cboCountry.Items.Add(('{0} ({1})' -f $ci.Name, $ci.Code)) }
    $blkCountry.Controls.Add($cboCountry)

    $lblIso = New-Object System.Windows.Forms.Label
    $lblIso.Text = 'код ISO 3166-1 alpha-2'
    $lblIso.ForeColor = [System.Drawing.Color]::DimGray
    $lblIso.Location = New-Object System.Drawing.Point 362, 64
    $lblIso.Size = New-Object System.Drawing.Size 260, 18
    $blkCountry.Controls.Add($lblIso)

    # ---------- проверка доступности хоста (личное ПО) ----------
    $blkHost = New-Block 250 152
    [void](New-Label 'Проверка доступности хоста перед запуском' 12 0 590 $blkHost)
    [void](New-Label 'Способ' 12 26 90 $blkHost)
    [void](New-Label 'Хост или URL' 200 26 200 $blkHost)
    [void](New-Label 'Порт' 420 26 70 $blkHost)
    $cboMethod = New-Object System.Windows.Forms.ComboBox
    $cboMethod.DropDownStyle = 'DropDownList'
    $cboMethod.Location = New-Object System.Drawing.Point 12, 44
    $cboMethod.Size = New-Object System.Drawing.Size 170, 24
    [void]$cboMethod.Items.Add('TCP host:port')
    [void]$cboMethod.Items.Add('ping')
    [void]$cboMethod.Items.Add('HTTP-ответ 2xx/3xx')
    $cboMethod.SelectedIndex = 0
    $blkHost.Controls.Add($cboMethod)

    $tHost = New-Object System.Windows.Forms.TextBox
    $tHost.Location = New-Object System.Drawing.Point 200, 44
    $tHost.Size = New-Object System.Drawing.Size 200, 24
    $blkHost.Controls.Add($tHost)

    $numPort = New-Object System.Windows.Forms.NumericUpDown
    $numPort.Location = New-Object System.Drawing.Point 420, 44
    $numPort.Size = New-Object System.Drawing.Size 80, 24
    $numPort.Minimum = 1
    $numPort.Maximum = 65535
    $numPort.Value = 443
    $blkHost.Controls.Add($numPort)

    $hintHost = New-Label 'Например: host22.example.com или https://host22.example.com/health' 12 72 616 $blkHost
    $hintHost.ForeColor = [System.Drawing.Color]::DimGray

    $pnlHost = New-Object System.Windows.Forms.Panel
    $pnlHost.Location = New-Object System.Drawing.Point 4, 94
    $pnlHost.Size = New-Object System.Drawing.Size 632, 52
    $blkHost.Controls.Add($pnlHost)

    $rbDown = New-Object System.Windows.Forms.RadioButton
    $rbDown.Text = 'хост должен быть недоступен (рабочий VPN выключен)'
    $rbDown.Checked = $true
    $rbDown.Location = New-Object System.Drawing.Point 4, 2
    $rbDown.Size = New-Object System.Drawing.Size 620, 22
    $pnlHost.Controls.Add($rbDown)

    $rbUp = New-Object System.Windows.Forms.RadioButton
    $rbUp.Text = 'хост должен быть доступен (рабочий VPN нужен)'
    $rbUp.Location = New-Object System.Drawing.Point 4, 26
    $rbUp.Size = New-Object System.Drawing.Size 620, 22
    $pnlHost.Controls.Add($rbUp)

    $sepCheck = New-Sep 364

    # ---------- действия ----------
    $blkActions = New-Block 370 80
    [void](New-Label 'Действия' 12 0 590 $blkActions)
    $lblSucc = New-Label 'Если проверка пройдена' 12 26 200 $blkActions
    $cboSuccess = New-Object System.Windows.Forms.ComboBox
    $cboSuccess.DropDownStyle = 'DropDownList'
    $cboSuccess.Location = New-Object System.Drawing.Point 220, 24
    $cboSuccess.Size = New-Object System.Drawing.Size 330, 24
    [void]$cboSuccess.Items.Add('Запустить программу')
    [void]$cboSuccess.Items.Add('Спросить, запускать ли')
    $cboSuccess.SelectedIndex = 0
    $blkActions.Controls.Add($cboSuccess)
    $lblFail = New-Label 'Если проверка не пройдена' 12 58 200 $blkActions
    $cboFail = New-Object System.Windows.Forms.ComboBox
    $cboFail.DropDownStyle = 'DropDownList'
    $cboFail.Location = New-Object System.Drawing.Point 220, 56
    $cboFail.Size = New-Object System.Drawing.Size 330, 24
    [void]$cboFail.Items.Add('Не запускать')
    [void]$cboFail.Items.Add('Спросить, запускать ли')
    $cboFail.SelectedIndex = 0
    $blkActions.Controls.Add($cboFail)

    $sepActions = New-Sep 456

    # ---------- места ----------
    $blkWhere = New-Block 462 50
    $lblWhere = New-Label 'Где создать ярлык' 12 0 590 $blkWhere
    $cbDesktop = New-Object System.Windows.Forms.CheckBox
    $cbDesktop.Text = 'Рабочий стол'
    $cbDesktop.Location = New-Object System.Drawing.Point 12, 22
    $cbDesktop.Size = New-Object System.Drawing.Size 160, 24
    $blkWhere.Controls.Add($cbDesktop)
    $cbMenu = New-Object System.Windows.Forms.CheckBox
    $cbMenu.Text = 'Меню Пуск'
    $cbMenu.Location = New-Object System.Drawing.Point 180, 22
    $cbMenu.Size = New-Object System.Drawing.Size 160, 24
    $blkWhere.Controls.Add($cbMenu)

    $lblMsg = New-Object System.Windows.Forms.Label
    $lblMsg.Location = New-Object System.Drawing.Point 12, 518
    $lblMsg.Size = New-Object System.Drawing.Size 616, 44
    $dlg.Controls.Add($lblMsg)

    $ok = New-Object System.Windows.Forms.Button
    $ok.Text = 'OK'
    $ok.Location = New-Object System.Drawing.Point 420, 568
    $ok.Size = New-Object System.Drawing.Size 94, 30
    $dlg.Controls.Add($ok)
    $cancel = New-Object System.Windows.Forms.Button
    $cancel.Text = 'Отмена'
    $cancel.Location = New-Object System.Drawing.Point 524, 568
    $cancel.Size = New-Object System.Drawing.Size 98, 30
    $cancel.DialogResult = [System.Windows.Forms.DialogResult]::Cancel
    $dlg.Controls.Add($cancel)
    $dlg.CancelButton = $cancel
    $dlg.AcceptButton = $ok

    # Тип управляет видимостью блоков проверки и разметкой карточки.
    $syncTypeFields = {
        $isWork = [bool]$rbTypeWork.Checked
        $blkCountry.Visible = $isWork
        $blkHost.Visible = (-not $isWork)
        Update-CardLayout
    }
    $rbTypeWork.add_CheckedChanged({ & $syncTypeFields })
    $rbTypePersonal.add_CheckedChanged({ & $syncTypeFields })

    # Порт нужен только для tcp и http; для ping поле неактивно.
    $syncCheckFields = {
        $numPort.Enabled = ($cboMethod.SelectedIndex -ne 1)
    }
    $cboMethod.add_SelectedIndexChanged({ & $syncCheckFields })

    # --- заполнение из записи ---
    $setCountry = {
        param([string]$code)
        $code = $code.ToUpperInvariant()
        $found = $null
        foreach ($ci in (Get-CountryItems)) {
            if ($ci.Code -eq $code) { $found = ('{0} ({1})' -f $ci.Name, $ci.Code); break }
        }
        if ($found) { $cboCountry.Text = $found } else { $cboCountry.Text = $code }
    }

    if ($Entry) {
        $tLabel.Text = $Entry.label
        $tExe.Text = $Entry.exePath
        $tArgs.Text = $Entry.args
        if ($Entry.country.mode -eq 'deny') { $rbDeny.Checked = $true } else { $rbAllow.Checked = $true }
        & $setCountry ([string]$Entry.country.code)
        switch ([string]$Entry.host.method) {
            'ping' { $cboMethod.SelectedIndex = 1 }
            'http' { $cboMethod.SelectedIndex = 2 }
            default { $cboMethod.SelectedIndex = 0 }
        }
        # одно поле: для http показываем URL, для tcp/ping — хост
        $tHost.Text = [string]$Entry.host.host
        if ([string]$Entry.host.method -eq 'http' -and [string]$Entry.host.url) { $tHost.Text = [string]$Entry.host.url }
        if ($Entry.host.port) {
            $portVal = [int]$Entry.host.port
            if ($portVal -lt 1 -or $portVal -gt 65535) { $portVal = 443 }
            $numPort.Value = $portVal
        }
        if ($Entry.host.expect -eq 'up') { $rbUp.Checked = $true } else { $rbDown.Checked = $true }
        switch ([string]$Entry.onSuccess) {
            'ask' { $cboSuccess.SelectedIndex = 1 }
            default { $cboSuccess.SelectedIndex = 0 }
        }
        switch ($Entry.onFail) {
            'warn'  { $cboFail.SelectedIndex = 1 }
            'allow' { [void]$cboFail.Items.Add('Запустить всё равно'); $cboFail.SelectedIndex = 2 }
            default { $cboFail.SelectedIndex = 0 }
        }
        if (@($Entry.locations) -contains 'desktop') { $cbDesktop.Checked = $true }
        if (@($Entry.locations) -contains 'startmenu') { $cbMenu.Checked = $true }
        if (-not $cbDesktop.Checked -and -not $cbMenu.Checked) { $cbDesktop.Checked = $true }
        # тип записи: хост включён → личное ПО; гибрид (страна + хост) открывается как личное
        # с подсказкой — при сохранении проверка страны отключается (А2)
        $entryType = Get-EntryType $Entry
        $rbTypeWork.Checked = ($entryType -eq 'work')
        $rbTypePersonal.Checked = ($entryType -eq 'personal')
        $lblMsg.ForeColor = [System.Drawing.Color]::DimGray
        $lblMsg.Text = ''
        if ($Entry.guard) {
            $lblMsg.Text = 'Личный VPN: запуск разрешён, только когда рабочий хост не отвечает (рабочий VPN выключен).'
        }
        if ($Entry.country.enabled -and $Entry.host.enabled) {
            $lblMsg.Text = 'В записи включены обе проверки. Для личнего ПО проверка страны при сохранении отключается.'
        }
    } else {
        $rbTypeWork.Checked = $true
        & $setCountry 'RU'
        $cboSuccess.SelectedIndex = 0
        $cboFail.SelectedIndex = 0
        $cbDesktop.Checked = $true
    }

    & $syncCheckFields
    & $syncTypeFields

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

        $isWork = [bool]$rbTypeWork.Checked

        # страна: код берём из строки «Название (RU)» или из свободного ввода
        $code = ''
        $txt = ([string]$cboCountry.Text).Trim()
        $m = [regex]::Match($txt, '\(([A-Za-z]{2})\)\s*$')
        if ($m.Success) { $code = $m.Groups[1].Value.ToUpperInvariant() }
        elseif ($txt -match '^[A-Za-z]{2}$') { $code = $txt.ToUpperInvariant() }
        if ($isWork -and -not $code) {
            $lblMsg.ForeColor = [System.Drawing.Color]::Firebrick
            $lblMsg.Text = 'Выберите страну из списка или введите двухбуквенный код (RU, NL, US…).'
            return
        }
        $mode = 'allow'
        if ($rbDeny.Checked) { $mode = 'deny' }

        $method = 'tcp'
        if ($cboMethod.SelectedIndex -eq 1) { $method = 'ping' }
        if ($cboMethod.SelectedIndex -eq 2) { $method = 'http' }

        # хост: одно поле «Хост или URL»; для рабочего ПО проверка хоста выключена,
        # значения полей записи сохраняются как есть
        $hName = ''; $portNum = 443; $hUrl = ''
        if ($Entry) {
            $hName = [string]$Entry.host.host; $portNum = [int]$Entry.host.port; $hUrl = [string]$Entry.host.url
        }
        if (-not $isWork) {
            $res = Resolve-HostInput $method ([string]$tHost.Text) ([int]$numPort.Value)
            if (-not $res.ok) { $lblMsg.ForeColor = [System.Drawing.Color]::Firebrick; $lblMsg.Text = $res.error; return }
            $hName = $res.host; $portNum = $res.port; $hUrl = $res.url
        }
        $expect = 'up'
        if ($rbDown.Checked) { $expect = 'down' }
        if ($isWork) { $expect = 'up' }
        # таймаут пробы хоста: сохраняем значение записи, новым — единый дефолт 3 с
        $timeoutSec = 3
        if ($Entry -and $Entry.host -and $Entry.host.timeoutSec) { $timeoutSec = [int]$Entry.host.timeoutSec }

        $onSuccess = 'launch'
        if ($cboSuccess.SelectedIndex -eq 1) { $onSuccess = 'ask' }
        $onFail = 'block'
        if ($cboFail.SelectedIndex -eq 1) { $onFail = 'warn' }
        if ($cboFail.SelectedIndex -eq 2) { $onFail = 'allow' }

        $script:CardResult = [pscustomobject]@{
            label     = $lb
            exePath   = $ex
            args      = ([string]$tArgs.Text).Trim()
            country   = @{ enabled = $isWork; mode = $mode; code = $code }
            host      = @{ enabled = (-not $isWork); method = $method; host = $hName
                           port = $portNum; url = $hUrl; expect = $expect; timeoutSec = $timeoutSec }
            onSuccess = $onSuccess
            onFail    = $onFail
            guard     = [bool]($Entry -and $Entry.guard -and (-not $isWork) -and ($expect -eq 'down'))
            locations = @($locs)
        }
        $dlg.DialogResult = [System.Windows.Forms.DialogResult]::OK
        $dlg.Close()
    })

    [void]$dlg.ShowDialog()
    $dlg.Dispose()
    return $script:CardResult
}
try {
$script:Apps = @(Read-Launchers $ConfigPath)

$form = New-Object System.Windows.Forms.Form
$form.Text = $AppTitle
$form.StartPosition = 'CenterScreen'
$form.ClientSize = New-Object System.Drawing.Size 860, 472
$form.MinimumSize = New-Object System.Drawing.Size 720, 520

$lblHint = New-Object System.Windows.Forms.Label
$lblHint.Text = 'Рабочее ПО запускается, только если выходной IP в нужной стране. Личное ПО — только если рабочий хост в нужном состоянии.'
$lblHint.Location = New-Object System.Drawing.Point 12, 10
$lblHint.Size = New-Object System.Drawing.Size 830, 34
$form.Controls.Add($lblHint)

$list = New-Object System.Windows.Forms.ListView
$list.Location = New-Object System.Drawing.Point 12, 50
$list.Size = New-Object System.Drawing.Size 830, 320
$list.View = 'Details'
$list.FullRowSelect = $true
$list.MultiSelect = $false
[void]$list.Columns.Add('Название', 170)
[void]$list.Columns.Add('Программа', 280)
[void]$list.Columns.Add('Проверка', 130)
[void]$list.Columns.Add('Если не пройдена', 120)
[void]$list.Columns.Add('Где', 130)
$form.Controls.Add($list)

function Refresh-List {
    $list.BeginUpdate()
    $list.Items.Clear()
    foreach ($a in @($script:Apps)) {
        $dispLabel = [string]$a.label
        if (-not $a.id) {
            if ($dispLabel) { $dispLabel = $dispLabel + ' (без id)' } else { $dispLabel = '(без id)' }
        }
        $it = New-Object System.Windows.Forms.ListViewItem $dispLabel
        [void]$it.SubItems.Add($a.exePath)
        $checkText = 'нет'
        if ($a.guard) { $checkText = 'личный VPN' }
        if ($a.country.enabled) { $checkText = 'страна = ' + $a.country.code }
        if ($a.country.enabled -and $a.country.mode -eq 'deny') { $checkText = 'страна ≠ ' + $a.country.code }
        if ($a.host.enabled) {
            $hint = 'доступен'
            if ($a.host.expect -eq 'down') { $hint = 'недоступен' }
            $checkText += ('; хост ' + $a.host.method + ':' + $a.host.host + ' ' + $hint)
        }
        [void]$it.SubItems.Add($checkText)
        switch ($a.onFail) {
            'warn'  { [void]$it.SubItems.Add('спросить') }
            'allow' { [void]$it.SubItems.Add('запускать') }
            default { [void]$it.SubItems.Add('не запускать') }
        }
        [void]$it.SubItems.Add((Get-LocationText $a.locations))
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
$lblStatus.Size = New-Object System.Drawing.Size 830, 42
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
    $res | Add-Member -NotePropertyName source -NotePropertyValue 'ctor' -Force
    $script:Apps = @($script:Apps) + $res
    Save-Launchers $ConfigPath $script:Apps
    Refresh-List
    $statusLine = Format-StatusLine $script:Apps $ConfigPath
    $lblStatus.Text = $statusLine + [Environment]::NewLine + 'Добавлено: ' + $res.label
})

$btnEdit.add_Click({
    $id = Get-SelectedId
    if (-not $id) { [System.Windows.Forms.MessageBox]::Show('Выберите ярлык в списке.', $AppTitle) | Out-Null; return }
    $cur = Find-App $id
    $res = Show-EntryCard $cur
    if (-not $res) { return }
    $res | Add-Member -NotePropertyName id -NotePropertyValue $id -Force
    if ($cur -and $cur.PSObject.Properties.Name -contains 'source' -and [string]$cur.source) {
        $res | Add-Member -NotePropertyName source -NotePropertyValue ([string]$cur.source) -Force
    }
    $script:Apps = @($script:Apps | Where-Object { $_.id -ne $id }) + $res
    Save-Launchers $ConfigPath $script:Apps
    Refresh-List
    $statusLine = Format-StatusLine $script:Apps $ConfigPath
    $lblStatus.Text = $statusLine + [Environment]::NewLine + 'Изменено: ' + $res.label
})

$btnDel.add_Click({
    $id = Get-SelectedId
    if (-not $id) { return }
    $cur = Find-App $id
    if ([System.Windows.Forms.MessageBox]::Show("Удалить ярлык «$($cur.label)» из списка?", $AppTitle, 'YesNo', 'Question') -ne 'Yes') { return }
    $script:Apps = @($script:Apps | Where-Object { $_.id -ne $id })
    Save-Launchers $ConfigPath $script:Apps
    Refresh-List
    $statusLine = Format-StatusLine $script:Apps $ConfigPath
    $lblStatus.Text = $statusLine + [Environment]::NewLine + 'Удалено: ' + $cur.label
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
    $nDesktop = 0
    $nStart = 0
    $failed = @()
    foreach ($a in @($script:Apps)) {
        # запись без id (сохранена как есть, находка 50) ярлыка не создаёт
        if (-not $a.id) { continue }
        foreach ($loc in @($a.locations)) {
            if (New-Shortcut $a $loc) {
                $n++
                if ($loc -eq 'startmenu') { $nStart++ } else { $nDesktop++ }
            } else { $failed += $loc }
        }
    }
    Add-LauncherLog ("создано ярлыков: {0} (desktop={1}, startmenu={2})" -f $n, $nDesktop, $nStart)
    $stamp = (Get-Date).ToString('HH:mm:ss')
    $msg = Format-CreateReport $stamp $nDesktop $nStart $failed
    [System.Windows.Forms.MessageBox]::Show($msg, $AppTitle, 'OK', 'Information') | Out-Null
    $lblStatus.Text = "Создано ярлыков: $n (рабочий стол $nDesktop, Пуск $nStart) — $stamp"
})

$btnClose.add_Click({ $form.Close() })

Refresh-List
$lblStatus.Text = Format-StatusLine $script:Apps $ConfigPath
[void]$form.ShowDialog()
$form.Dispose()
} catch {
    $msg = $_.Exception.Message
    Add-LauncherLog ("ошибка запуска: {0}" -f $msg)
    $shown = "Ошибка запуска Конструктора ярлыков: $msg"
    if ($msg -match '^launchers\.json:\s*(.*)$') { $shown = 'Не удалось прочитать launchers.json: ' + $Matches[1] }
    try {
        if (-not ('System.Windows.Forms.MessageBox' -as [type])) { Add-Type -AssemblyName System.Windows.Forms -ErrorAction Stop }
        [void][System.Windows.Forms.MessageBox]::Show($shown + "`r`n`r`nЛог: $ShortcutLog", $AppTitle, 'OK', 'Error')
    } catch { Write-Verbose ("MessageBox: " + $_.Exception.Message) }
    exit 1
}