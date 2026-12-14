# Харнесс чистой логики Gate и конструктора ярлыков (без WinForms и без сети).
# Запуск: pwsh -NoProfile -File tools/gate-test.ps1
$ErrorActionPreference = 'Stop'
$repo = Split-Path $PSScriptRoot -Parent

function Get-FunctionText([string]$File, [string[]]$Names) {
    $src = Get-Content (Join-Path $repo $File) -Raw
    $ast = [System.Management.Automation.Language.Parser]::ParseInput($src, [ref]$null, [ref]$null)
    $defs = $ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)
    $out = @()
    foreach ($name in $Names) {
        $f = $defs | Where-Object { $_.Name -eq $name }
        if (-not $f) { throw "функция не найдена: $name в $File" }
        $out += $f.Extent.Text
    }
    return $out
}

# dot-source на уровне скрипта: внутри функции . $sb создаёт функции в её области
foreach ($t in (Get-FunctionText 'Start-WorkApp.ps1' @('Normalize-Country','Get-Verdict','Get-CountryDecision','Get-EntryValue','Test-TcpPort','Test-IcmpHost','Test-HttpHost','Test-HostCheck'))) {
    . ([ScriptBlock]::Create($t))
}
foreach ($t in (Get-FunctionText 'AppArbiterShortcuts.ps1' @('Get-Prop','Get-List','Get-CountryItems','Read-Launchers','Save-Launchers','Add-LauncherLog'))) {
    . ([ScriptBlock]::Create($t))
}
foreach ($t in (Get-FunctionText 'AppArbiterSetup.ps1' @('New-GuardCheck'))) {
    . ([ScriptBlock]::Create($t))
}

$ShortcutLog = Join-Path ([System.IO.Path]::GetTempPath()) 'arb-shortcuts-test.log'
$script:pass = 0
$script:fail = 0
function Check([string]$Name, [bool]$Cond) {
    if ($Cond) { $script:pass++; Write-Host ("  ok   {0}" -f $Name) -ForegroundColor Green }
    else { $script:fail++; Write-Host ("  FAIL {0}" -f $Name) -ForegroundColor Red }
}

Write-Host '--- страна: решение ---'
Check 'allow: совпало — ok' ((Get-CountryDecision 'RU' 'allow' 'RU') -eq 'ok')
Check 'allow: не совпало — fail' ((Get-CountryDecision 'NL' 'allow' 'RU') -eq 'fail')
Check 'deny: совпало — fail' ((Get-CountryDecision 'RU' 'deny' 'RU') -eq 'fail')
Check 'deny: не совпало — ok' ((Get-CountryDecision 'NL' 'deny' 'RU') -eq 'ok')
Check 'mixed — unknown' ((Get-CountryDecision 'mixed' 'allow' 'RU') -eq 'unknown')
Check 'noanswer — unknown' ((Get-CountryDecision 'noanswer' 'deny' 'RU') -eq 'unknown')

Write-Host '--- страна: вердикт по ответам сервисов ---'
$r1 = @(@{ country = 'RU' }, @{ country = 'RU' }, @{ country = '' })
Check 'все ответившие RU — RU' ((Get-Verdict $r1) -eq 'RU')
$r2 = @(@{ country = 'RU' }, @{ country = 'NL' })
Check 'разные страны — mixed' ((Get-Verdict $r2) -eq 'mixed')
$r3 = @(@{ country = '' }, @{ country = '' })
Check 'нет ответов — noanswer' ((Get-Verdict $r3) -eq 'noanswer')

Write-Host '--- проверка хоста (Test-HostCheck) ---'
# Живой TCP-порт на loopback и заведомо закрытый. Основной поток Start-WorkApp.ps1
# собирает проверку хоста в ХЕШ-ТАБЛИЦУ, поэтому здесь вызовы с Hashtable должны
# работать так же, как с PSCustomObject из launchers.json.
$listener = [System.Net.Sockets.TcpListener]::new([System.Net.IPAddress]::Loopback, 0)
$listener.Start()
$openPort = ($listener.LocalEndpoint).Port
$closed = [System.Net.Sockets.TcpListener]::new([System.Net.IPAddress]::Loopback, 0)
$closed.Start()
$closedPort = ($closed.LocalEndpoint).Port
$closed.Stop()

$hA = Test-HostCheck @{ method = 'tcp'; host = '127.0.0.1'; port = $openPort; timeoutSec = 2 }
Check 'tcp: открытый порт — Up' ($hA.Up -eq $true)
Check 'tcp: Detail содержит хост и порт' ($hA.Detail -eq ("TCP 127.0.0.1:" + $openPort))
Check 'tcp: Detail не «TCP :443» при заданном хосте' ($hA.Detail -ne 'TCP :443')

$hB = Test-HostCheck @{ method = 'tcp'; host = '127.0.0.1'; port = $closedPort; timeoutSec = 2 }
Check 'tcp: закрытый порт — Down' ($hB.Up -eq $false)
Check 'tcp: Detail закрытого порта содержит хост' ($hB.Detail -eq ("TCP 127.0.0.1:" + $closedPort))

$hC = Test-HostCheck @{ method = 'ping'; host = '127.0.0.1'; timeoutSec = 1 }
Check 'ping: Detail содержит хост' ($hC.Detail -eq 'ping 127.0.0.1')

$hF = Test-HostCheck @{ method = 'http'; url = 'http://127.0.0.1:9/'; timeoutSec = 1 }
Check 'http: Detail содержит url' ($hF.Detail -eq 'HTTP http://127.0.0.1:9/')

$hE = Test-HostCheck ([pscustomobject]@{ method = 'tcp'; host = '127.0.0.1'; port = $openPort; timeoutSec = 2 })
Check 'Hashtable и PSCustomObject дают одинаковый вердикт' (($hE.Up -eq $hA.Up) -and ($hE.Detail -eq $hA.Detail))

$hG = Test-HostCheck @{}
Check 'пустая запись — умолчание TCP :443' ($hG.Detail -eq 'TCP :443')
$hH = Test-HostCheck ([pscustomobject]@{})
Check 'пустой PSCustomObject — умолчание TCP :443' ($hH.Detail -eq 'TCP :443')
$listener.Stop()

Write-Host '--- Show-Popup: аргументы не склеиваются в массив ---'
# «Show-Popup (текст), 0, ''…'', 16» — в аргументном режиме запятые создают ОДИН
# массив из четырёх аргументов: текст склеивается («… 0 AppArbiter — проверка VPN 16»),
# а заголовок остаётся пустым. Правильно: пробелы между аргументами.
$swSrc = [System.IO.File]::ReadAllText((Join-Path $repo 'Start-WorkApp.ps1'))
$badPopup = [regex]::Matches($swSrc, 'Show-Popup\s*\([^\r\n]*\)\s*,')
Check 'Show-Popup: нет вызовов с запятой после скобки' ($badPopup.Count -eq 0)

Write-Host '--- список стран ---'
$items = Get-CountryItems
Check 'стран в списке не меньше 60' (@($items).Count -ge 60)
Check 'RU есть в списке' (@($items | Where-Object { $_.Code -eq 'RU' }).Count -eq 1)
$names = @($items | ForEach-Object { $_.Name })
$sorted = @($names | Sort-Object)
Check 'список отсортирован по названию' ((($names -join '|') -eq ($sorted -join '|')))

Write-Host '--- конструктор: старый формат читается ---'
$tmp = Join-Path $env:TEMP ('arb-gate-' + [guid]::NewGuid().ToString('N'))
New-Item -Path $tmp -ItemType Directory -Force | Out-Null
$oldCfg = Join-Path $tmp 'old.json'
@{ version = 2; apps = @(@{ id = 'a1'; label = 'A'; exePath = 'C:\a.exe'; check = @{ type = 'country'; allow = @('RU'); onFail = 'warn' }; locations = @('desktop') }) } |
    ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $oldCfg -Encoding UTF8
$a = @(Read-Launchers $oldCfg)[0]
Check 'старый check.type=country -> country.enabled' ($a.country.enabled -eq $true)
Check 'старый allow -> country.code' ($a.country.code -eq 'RU')
Check 'onFail прочитан' ($a.onFail -eq 'warn')
Check 'host по умолчанию выключен' ($a.host.enabled -eq $false)

Write-Host '--- конструктор: новый формат сохраняется и читается ---'
$newCfg = Join-Path $tmp 'new.json'
Save-Launchers $newCfg @([pscustomobject]@{
    id = 'b1'; label = 'B'; exePath = 'C:\b.exe'; args = '--x'
    country = @{ enabled = $true; mode = 'deny'; code = 'NL' }
    host = @{ enabled = $true; method = 'http'; host = 'corp.local'; port = 8443; url = 'https://corp.local/health'; expect = 'down'; timeoutSec = 4 }
    onFail = 'allow'; locations = @('desktop','startmenu')
})
$b = @(Read-Launchers $newCfg)[0]
Check 'страна: deny и код' (($b.country.mode -eq 'deny') -and ($b.country.code -eq 'NL'))
Check 'хост: метод, порт, url, ожидание' (($b.host.method -eq 'http') -and ($b.host.port -eq 8443) -and ($b.host.url -eq 'https://corp.local/health') -and ($b.host.expect -eq 'down'))
Check 'onFail allow сохранён' ($b.onFail -eq 'allow')
Check 'места ярлыков сохранены' ((@($b.locations) -join ',') -eq 'desktop,startmenu')
$rawJson = Get-Content -LiteralPath $newCfg -Raw -Encoding UTF8 | ConvertFrom-Json
Check 'в файле version 3' ($rawJson.version -eq 3)
Check 'в файле есть check.country.mode' ($rawJson.apps[0].check.country.mode -eq 'deny')

Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue

Write-Host '--- сторож рабочего VPN (ярлык личного VPN) ---'
$g = New-GuardCheck 'tcp' 'corp.local' 443 ''
Check 'сторож: страна не проверяется'   ($g['country']['enabled'] -eq $false)
Check 'сторож: хост включён'            ($g['host']['enabled'] -eq $true)
Check 'сторож: способ tcp'              ($g['host']['method'] -eq 'tcp')
Check 'сторож: ожидание down'           ($g['host']['expect'] -eq 'down')
Check 'сторож: таймаут 2 с'             ($g['host']['timeoutSec'] -eq 2)
Check 'сторож: при провале блок'        ($g['onFail'] -eq 'block')
$g2 = New-GuardCheck 'http' 'iva.corp' 8443 'https://iva.corp/health'
Check 'сторож: способ http и url'       (($g2['host']['method'] -eq 'http') -and ($g2['host']['url'] -eq 'https://iva.corp/health') -and ($g2['host']['port'] -eq 8443))
$g3 = New-GuardCheck 'dig' 'h' 0 ''
Check 'сторож: мусорный способ → tcp'   ($g3['host']['method'] -eq 'tcp')
Check 'сторож: порт вне диапазона → 443' ($g3['host']['port'] -eq 443)

Write-Host '--- каталог клиентов ---'
$cat = Get-Content (Join-Path $repo 'clients.catalog.json') -Raw -Encoding UTF8 | ConvertFrom-Json
$incy = @($cat.clients | Where-Object { $_.id -eq 'incy' })
Check 'каталог: INCY есть'               ($incy.Count -eq 1)
Check 'каталог: INCY в личной группе'    ($incy[0].defaultGroup -eq 'personal')
Check 'каталог: процесс incy'            (@($incy[0].match | Where-Object { $_.name -eq 'incy' }).Count -eq 1)
Check 'каталог: процесс incy-worker'     (@($incy[0].match | Where-Object { $_.name -eq 'incy-worker' }).Count -eq 1)

Write-Host '--- установщик: шаг личного VPN ---'
$setup = Get-Content (Join-Path $repo 'AppArbiterSetup.ps1') -Raw -Encoding UTF8
Check 'параметр -PersonalGuard'          ($setup -match '\[string\]\$PersonalGuard')
Check 'параметр -GuardMethod'            ($setup -match '\[string\]\$GuardMethod')
Check 'вопрос в консоли'                 ($setup -match 'Resolve-PersonalGuardConsole')
Check 'галочка в окне ярлыков'           ($setup -match 'Ярлык личного VPN')
Check 'сторож в описании ярлыка'         ($setup -match 'если включён рабочий VPN')
$launcher = Get-Content (Join-Path $repo 'Start-WorkApp.ps1') -Raw -Encoding UTF8
Check 'подсказка про рабочий VPN'        ($launcher -match 'рабочий VPN включён')

Write-Host ''
Write-Host ("итог: {0}/{1}" -f $script:pass, ($script:pass + $script:fail))
if ($script:fail -gt 0) { exit 1 }
exit 0