#Requires -Version 5.0
<#
    Start-WorkApp.ps1 — запуск рабочего ПО с проверкой страны выходного IP.
    PowerShell 5.1, UTF-8 BOM. Вызывается ярлыком: -App <id> из launchers.json.

    Костыль против VPN на роутере: на ПК нет ни процесса, ни адаптера, ни маршрута,
    поэтому монитор такой VPN не видит. Лаунчер спрашивает три внешних сервиса,
    в какой стране выходной IP, и не даёт запустить программу при не-RU.

    Границы: защищает ТОЛЬКО от запуска при уже включённом VPN на роутере.
    Не защищает от включения VPN во время работы, от запуска в обход ярлыка,
    от VPN с российским выходом и от split-routing на роутере.
#>
param(
    [Parameter(Mandatory = $true)]
    [string]$App,
    [string]$ConfigPath = ''
)

$ErrorActionPreference = 'Stop'

$DataDir         = Join-Path $env:ProgramData 'AppArbiter'
$LogPath         = Join-Path $DataDir 'launcher.log'
$Utf8Bom         = New-Object System.Text.UTF8Encoding($true)
$ProbeTimeoutSec = 2

# Три независимых сервиса, замеренные из RU. Остальные кандидаты (ip-api, ifconfig.co,
# ipwho.is, freeipapi, api.country.is) из RU не отвечали — см. docs/plans/2026-12-01-geo-launcher-design.md.
$GeoServices = @(
    @{ name = 'cf';     url = 'https://cloudflare.com/cdn-cgi/trace'; kind = 'trace' },
    @{ name = 'ipapi';  url = 'https://api.ipapi.is/';                kind = 'json'  },
    @{ name = 'ipinfo'; url = 'https://ipinfo.io/country';            kind = 'text'  }
)

# ---------- лог ----------
# Отдельный файл: monitor.log парсит трей регулярками, туда не пишем.
function Write-LauncherLog([string]$line) {
    try {
        if (-not (Test-Path $DataDir)) { New-Item -Path $DataDir -ItemType Directory -Force | Out-Null }
        [System.IO.File]::AppendAllText($LogPath, $line + "`r`n", $Utf8Bom)
    } catch {
        Write-Warning "Не удалось записать launcher.log: $($_.Exception.Message)"
    }
}
function Write-Result([string]$appId, [string]$verdict, [string]$services, [string]$action, [string]$extra = '') {
    $line = "[launcher] {0} app={1} verdict={2} services={3} action={4}" -f `
        (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $appId, $verdict, $services, $action
    if ($extra) { $line += ' ' + $extra }
    Write-LauncherLog $line
}
function Get-CleanReason([string]$msg) {
    $t = $msg -replace "[`r`n]+", ' '
    $t = $t -replace '"', "'"
    return 'reason="' + $t.Trim() + '"'
}

# ---------- страна ----------
function Normalize-Country([string]$value) {
    if ([string]::IsNullOrWhiteSpace($value)) { return '' }
    $t = $value.Trim()
    if ($t -match '^[A-Za-z]{2}$') { return $t.ToUpperInvariant() }
    # api.ipapi.is отдаёт полное имя страны, а не ISO-код.
    $names = @{ 'russia' = 'RU'; 'russian federation' = 'RU' }
    $key = $t.ToLowerInvariant()
    if ($names.ContainsKey($key)) { return $names[$key] }
    # Нераспознанное значение НЕ считаем Россией.
    return $t.ToUpperInvariant()
}

# ---------- опрос ----------
function Invoke-GeoProbe($svc, [string]$curlExe) {
    $res = @{ name = $svc.name; country = ''; ip = '' }
    $body = $null
    try {
        if ($curlExe) {
            # Форс IPv4 обязателен: без него Cloudflare ответил по IPv6, и IPv4-туннель был бы пропущен.
            $body = & $curlExe -4 -s --max-time $ProbeTimeoutSec $svc.url
            if ($LASTEXITCODE -ne 0) { $body = $null }
        } else {
            $body = Invoke-RestMethod -Uri $svc.url -TimeoutSec $ProbeTimeoutSec -UseBasicParsing
        }
    } catch {
        Write-Warning ("Сервис {0} не ответил: {1}" -f $svc.name, $_.Exception.Message)
    }
    if ($null -eq $body) { return $res }

    $text = ''
    if ($body -is [string]) { $text = $body }
    elseif ($body -is [array]) { $text = ($body -join "`n") }
    else { $text = ($body | ConvertTo-Json -Depth 6 -Compress) }

    if ($svc.kind -eq 'trace') {
        if ($text -match '(?m)^loc=([A-Za-z]{2})') { $res.country = Normalize-Country $Matches[1] }
        if ($text -match '(?m)^ip=(\S+)') { $res.ip = $Matches[1] }
    } elseif ($svc.kind -eq 'json') {
        $obj = $null
        if ($body -is [string] -or $body -is [array]) {
            try { $obj = $text | ConvertFrom-Json } catch { Write-Warning ("Не разобрал JSON от {0}: {1}" -f $svc.name, $_.Exception.Message) }
        } else { $obj = $body }
        if ($null -ne $obj) {
            if ($obj.PSObject.Properties.Name -contains 'country') { $res.country = Normalize-Country ([string]$obj.country) }
            if ($obj.PSObject.Properties.Name -contains 'ip') { $res.ip = [string]$obj.ip }
        }
    } else {
        $res.country = Normalize-Country $text
    }
    return $res
}

function Get-Verdict($results) {
    $answered = @($results | Where-Object { $_.country -ne '' })
    if ($answered.Count -eq 0) { return 'noanswer' }
    $ru = @($answered | Where-Object { $_.country -eq 'RU' })
    if ($ru.Count -eq $answered.Count) { return 'ru' }
    if ($ru.Count -eq 0) { return 'nonru' }
    return 'mixed'
}
function Format-Services($results) {
    $parts = @()
    foreach ($r in $results) {
        if ($r.country -ne '') { $parts += ("{0}:{1}" -f $r.name, $r.country) }
        else { $parts += ("{0}:none" -f $r.name) }
    }
    return ($parts -join '|')
}
function Format-ServiceDetails($results) {
    $lines = @()
    foreach ($r in $results) {
        if ($r.country -ne '') {
            $ipPart = ''
            if ($r.ip) { $ipPart = " (IP $($r.ip))" }
            $lines += ("  {0}: {1}{2}" -f $r.name, $r.country, $ipPart)
        } else {
            $lines += ("  {0}: нет ответа" -f $r.name)
        }
    }
    return ($lines -join "`r`n")
}

# ---------- диалоги ----------
# WScript.Shell.Popup умеет автозакрытие и Yes/No без WinForms.
# 4096 (vbSystemModal) — окно поверх остальных: процесс скрытый, иначе окно уходит назад.
function Show-Popup([string]$text, [int]$seconds, [string]$title, [int]$flags) {
    $ws = New-Object -ComObject WScript.Shell
    return $ws.Popup($text, $seconds, $title, ($flags -bor 4096))
}

# ---------- основной поток ----------
$cfgPath = $ConfigPath
if (-not $cfgPath) { $cfgPath = Join-Path $DataDir 'launchers.json' }

$label   = $App
$exePath = ''
try {
    if (-not (Test-Path $cfgPath)) { throw "Не найден конфиг лаунчеров: $cfgPath" }
    $cfg = Get-Content $cfgPath -Raw -Encoding UTF8 | ConvertFrom-Json
    $apps = @()
    if ($cfg.PSObject.Properties.Name -contains 'apps') { $apps = @($cfg.apps) }
    $entry = $apps | Where-Object { $_.id -eq $App } | Select-Object -First 1
    if ($null -eq $entry) { throw "Программа '$App' не найдена в launchers.json" }
    if ($entry.PSObject.Properties.Name -contains 'label') { $label = [string]$entry.label }
    $exePath = [string]$entry.exePath
} catch {
    $reason = Get-CleanReason $_.Exception.Message
    Write-Result $App 'error' '-' 'error' $reason
    [void](Show-Popup ("AppArbiter: не удалось прочитать настройки запуска.`r`n`r`n$($_.Exception.Message)"), 0, 'AppArbiter', 48)
    exit 1
}

if (-not $exePath -or -not (Test-Path $exePath)) {
    Write-Result $App 'noexe' '-' 'noexe'
    [void](Show-Popup ("AppArbiter: не найден исполняемый файл для '$label'.`r`n`r`nОжидался: $exePath`r`n`r`nПересоздайте ярлыки: AppArbiterSetup.ps1, шаг 3."), 0, 'AppArbiter', 48)
    exit 1
}

$curlExe = $null
$curlCmd = Get-Command 'curl.exe' -ErrorAction SilentlyContinue
if ($null -ne $curlCmd) { $curlExe = $curlCmd.Source }
$extra = ''
if ($null -eq $curlExe) { $extra = 'ipv4=unavailable' }

$results = @()
foreach ($svc in $GeoServices) { $results += (Invoke-GeoProbe $svc $curlExe) }
$verdict = Get-Verdict $results
$svcLog  = Format-Services $results
$details = Format-ServiceDetails $results

$launch  = $false
$action  = 'cancel'
$failMsg = ''

switch ($verdict) {
    'ru' {
        [void](Show-Popup ("Регион RU — запускаю $label.`r`n`r`n$details`r`n`r`nОкно закроется через 3 секунды."), 3, 'AppArbiter — проверка VPN', 64)
        $launch = $true
        $action = 'launch'
    }
    'nonru' {
        $text = "Выходной IP НЕ в России — вероятно, VPN на роутере включён.`r`n`r`n$details`r`n`r`nЗапуск '$label' заблокирован.`r`nВыключите VPN на роутере и попробуйте снова.`r`n`r`nВсё равно запустить ${label}?"
        $ans = Show-Popup $text 0 'AppArbiter — проверка VPN' (4 + 48)
        if ($ans -eq 6) { $launch = $true; $action = 'override' }
    }
    'mixed' {
        $text = "Сервисы проверки гео-IP вернули разные страны.`r`n`r`n$details`r`n`r`nПеред запуском '$label' проверьте вручную, что VPN на роутере выключен.`r`n`r`nПроверено: VPN выключен — запустить ${label}?"
        $ans = Show-Popup $text 0 'AppArbiter — проверка VPN' (4 + 32)
        if ($ans -eq 6) { $launch = $true; $action = 'manual' }
    }
    'noanswer' {
        $text = "Нет ответа от сервисов проверки гео-IP.`r`n`r`n$details`r`n`r`nПеред запуском '$label' проверьте вручную, что VPN на роутере выключен.`r`n`r`nПроверено: VPN выключен — запустить ${label}?"
        $ans = Show-Popup $text 0 'AppArbiter — проверка VPN' (4 + 32)
        if ($ans -eq 6) { $launch = $true; $action = 'manual' }
    }
}

if ($launch) {
    try {
        Start-Process -FilePath $exePath -WorkingDirectory (Split-Path $exePath -Parent)
    } catch {
        $action  = 'error'
        $failMsg = $_.Exception.Message
        $extra   = ((($extra + ' ' + (Get-CleanReason $failMsg)).Trim()))
    }
}

Write-Result $App $verdict $svcLog $action $extra

if ($failMsg) {
    [void](Show-Popup ("AppArbiter: не удалось запустить '$label'.`r`n`r`n$failMsg"), 0, 'AppArbiter', 48)
    exit 1
}
exit 0
