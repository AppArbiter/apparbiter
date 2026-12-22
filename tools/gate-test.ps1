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
foreach ($t in (Get-FunctionText 'Start-WorkApp.ps1' @('Normalize-Country','Get-Verdict','Get-CountryDecision','Get-GateAction','Get-EntryValue','Get-LaunchArguments','Invoke-GeoProbe','New-ReportLines','Get-SecondsWord','Format-ReportCountdown','Get-SuccessAction','Test-TcpPort','Test-IcmpHost','Test-HttpHost','Test-HostCheck'))) {
    . ([ScriptBlock]::Create($t))
}
foreach ($t in (Get-FunctionText 'AppArbiterShortcuts.ps1' @('Get-Prop','Get-List','ConvertTo-OrderedMap','ConvertTo-RangeInt','Get-CountryItems','Read-Launchers','Save-Launchers','Add-LauncherLog'))) {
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

Write-Host '--- страна: полные имена и мусор (находка 02) ---'
Check 'Poland -> PL' ((Normalize-Country 'Poland') -eq 'PL')
Check 'Germany -> DE' ((Normalize-Country 'Germany') -eq 'DE')
Check 'United States -> US' ((Normalize-Country 'United States') -eq 'US')
Check 'United Kingdom -> GB' ((Normalize-Country 'United Kingdom') -eq 'GB')
Check 'Russian Federation -> RU' ((Normalize-Country 'Russian Federation') -eq 'RU')
Check 'Russia -> RU' ((Normalize-Country 'Russia') -eq 'RU')
Check 'South Korea -> KR' ((Normalize-Country 'South Korea') -eq 'KR')
Check 'строчные de -> DE' ((Normalize-Country 'de') -eq 'DE')
Check 'пробелы вокруг имени' ((Normalize-Country '  Poland  ') -eq 'PL')
Check 'JSON 429 -> пусто' ((Normalize-Country '{"status":429,"error":{"title":"Rate limit hit"}}') -eq '')
Check 'Rate limit -> пусто' ((Normalize-Country 'Rate limit exceeded') -eq '')
Check 'HTML -> пусто' ((Normalize-Country '<!DOCTYPE html><html></html>') -eq '')
Check 'Somewhere -> пусто' ((Normalize-Country 'Somewhere') -eq '')

$r4 = @(@{ country = 'DE' }, @{ country = 'DE' }, @{ country = 'DE' })
Check 'DE,DE,DE — DE' ((Get-Verdict $r4) -eq 'DE')
$r5 = @(@{ country = 'DE' }, @{ country = 'PL' }, @{ country = 'DE' })
Check 'DE,PL,DE — mixed (настоящий разнобой)' ((Get-Verdict $r5) -eq 'mixed')
$r6 = @(@{ country = '' }, @{ country = '' }, @{ country = '' })
Check 'три пустых (мусор) — noanswer' ((Get-Verdict $r6) -eq 'noanswer')
Check 'DE + allow RU + block -> fail' ((Get-CountryDecision 'DE' 'allow' 'RU') -eq 'fail')

Write-Host '--- geo-проба: curl -f, тело ошибки — не ответ, имена стран ---'
$ProbeTimeoutSec = 2
if (Get-Command chmod -ErrorAction SilentlyContinue) {
    $stubDir = Join-Path ([System.IO.Path]::GetTempPath()) ('arb-curl-' + [guid]::NewGuid().ToString('N'))
    New-Item -Path $stubDir -ItemType Directory -Force | Out-Null
    $stub = Join-Path $stubDir 'curl-stub'
    $stubLog = Join-Path $stubDir 'args.log'
    $stubSrc = @'
#!/bin/sh
printf '%s\n' "$*" >> "@LOG@"
printf '%s' "$STUB_BODY"
if [ -n "$STUB_EXIT" ]; then exit "$STUB_EXIT"; fi
exit 0
'@
    [System.IO.File]::WriteAllText($stub, $stubSrc.Replace('@LOG@', $stubLog))
    & chmod +x $stub
    function Invoke-Stub([string]$body, [string]$exitCode, $svc) {
        $env:STUB_BODY = $body
        if ($exitCode) { $env:STUB_EXIT = $exitCode } else { Remove-Item Env:STUB_EXIT -ErrorAction SilentlyContinue }
        return Invoke-GeoProbe $svc $stub
    }
    $svcJson  = @{ name = 'ipapi';  url = 'https://api.ipapi.is/';           kind = 'json'  }
    $svcText  = @{ name = 'ipinfo'; url = 'https://ipinfo.io/country';       kind = 'text'  }
    $svcTrace = @{ name = 'cf';     url = 'https://cloudflare.com/cdn-cgi/trace'; kind = 'trace' }

    $p = Invoke-Stub '{"country":"Poland","ip":"5.6.7.8"}' '' $svcJson
    Check 'ipapi: Poland -> PL' ($p.country -eq 'PL')
    Check 'ipapi: ip прочитан' ($p.ip -eq '5.6.7.8')
    $p = Invoke-Stub '{"country":"Germany"}' '' $svcJson
    Check 'ipapi: Germany -> DE' ($p.country -eq 'DE')
    $p = Invoke-Stub '{"status":429,"error":{"title":"Rate limit hit"}}' '22' $svcJson
    Check '429 (curl -f exit 22) — нет ответа' ($p.country -eq '' -and $p.ip -eq '')
    $p = Invoke-Stub '{"status":429,"error":{"title":"Rate limit hit"}}' '' $svcText
    Check 'ipinfo: JSON ошибки даже с кодом 0 — не страна' ($p.country -eq '')
    $p = Invoke-Stub 'DE' '' $svcText
    Check 'ipinfo: DE -> DE' ($p.country -eq 'DE')
    $p = Invoke-Stub "loc=DE`nip=5.175.248.115" '' $svcTrace
    Check 'cf: loc=DE -> DE' (($p.country -eq 'DE') -and ($p.ip -eq '5.175.248.115'))

    $argLine = (Get-Content -LiteralPath $stubLog -Raw)
    Check 'curl: -f (HTTP-ошибка — ошибка)' ($argLine -match ' -f ')
    Check 'curl: -q (игнор .curlrc)' ($argLine -match '(^| )-q ')
    Check 'curl: --noproxy' ($argLine -match '--noproxy')
    Check 'curl: -4 (форс IPv4)' ($argLine -match ' -4 ')
    Remove-Item Env:STUB_BODY, Env:STUB_EXIT -ErrorAction SilentlyContinue
    Remove-Item -LiteralPath $stubDir -Recurse -Force -ErrorAction SilentlyContinue
} else {
    Write-Host '  (geo-проба с заглушкой curl пропущена: нет chmod)'
}

Write-Host '--- матрица решений Gate: определённый провал важнее unknown (находка 13) ---'
Check 'обе ok (RU + хост доступен) → launch' ((Get-GateAction $true 'RU' 'allow' 'RU' $true $true 'up' 'block') -eq 'launch')
Check 'страна DE + allow RU + block → block' ((Get-GateAction $true 'DE' 'allow' 'RU' $false $false 'up' 'block') -eq 'block')
Check 'noanswer + хост ok + block → manual' ((Get-GateAction $true 'noanswer' 'allow' 'RU' $true $true 'up' 'block') -eq 'manual')
Check 'noanswer + хост провален + block → block' ((Get-GateAction $true 'noanswer' 'allow' 'RU' $true $false 'up' 'block') -eq 'block')
Check 'сторож: noanswer + хост отвечает (ждём down) → block' ((Get-GateAction $true 'noanswer' 'deny' 'RU' $true $true 'down' 'block') -eq 'block')
Check 'сторож: noanswer + хост недоступен (ждём down) → manual' ((Get-GateAction $true 'noanswer' 'deny' 'RU' $true $false 'down' 'block') -eq 'manual')
Check 'mixed + хост ok + block → manual' ((Get-GateAction $true 'mixed' 'allow' 'RU' $true $true 'up' 'block') -eq 'manual')
Check 'noanswer + хост провал + warn → warn' ((Get-GateAction $true 'noanswer' 'allow' 'RU' $true $false 'up' 'warn') -eq 'warn')
Check 'noanswer + хост провал + allow → override' ((Get-GateAction $true 'noanswer' 'allow' 'RU' $true $false 'up' 'allow') -eq 'override')
Check 'обе провалены (DE + хост) + allow → override' ((Get-GateAction $true 'DE' 'allow' 'RU' $true $false 'up' 'allow') -eq 'override')
Check 'только хост, провал + block → block' ((Get-GateAction $false '' 'allow' 'RU' $true $false 'up' 'block') -eq 'block')
Check 'только хост, ok + block → launch' ((Get-GateAction $false '' 'allow' 'RU' $true $true 'up' 'block') -eq 'launch')
Check 'проверок нет → launch' ((Get-GateAction $false '' 'allow' 'RU' $false $false 'up' 'block') -eq 'launch')
Check 'страна ok + хост провал + block → block' ((Get-GateAction $true 'RU' 'allow' 'RU' $true $false 'up' 'block') -eq 'block')
Check 'страна ok + хост провал + warn → warn' ((Get-GateAction $true 'RU' 'allow' 'RU' $true $false 'up' 'warn') -eq 'warn')

$swM = [System.IO.File]::ReadAllText((Join-Path $repo 'Start-WorkApp.ps1'))
Check 'main: решение через Get-GateAction' ($swM.Contains('$gateAction = Get-GateAction'))
$decStart = $swM.IndexOf('$gateAction = Get-GateAction')
$decEnd = $swM.IndexOf('if ($launch)', $decStart)
$decBlock = $swM.Substring($decStart, $decEnd - $decStart)
Check 'main: ветка manual, без if ($unknown) до onFail' ($decBlock.Contains("`$gateAction -eq 'manual'") -and -not ($decBlock -match 'if \(\$unknown\)'))

Write-Host '--- отчёт при провале: строки всех включённых проверок (и пройденных тоже) ---'
Check 'отчёт: строки через New-ReportLines ($linesIn)' ($swM.Contains('$reportLines = New-ReportLines $linesIn') -and -not $swM.Contains('$reportLines += '))
Check 'main: отчёт передаётся в Show-Report как -Lines' ([regex]::IsMatch($swM, 'Show-Report -Lines \$reportLines'))
Check 'отчёт: main не собирает $head из $failLines' (-not $swM.Contains('$head = ($failLines -join'))
Check 'отчёт: строка о пройденной стране' ([regex]::IsMatch($swM, 'Проверка страны пройдена: регион \{0\}\.'))
Check 'отчёт: строка о пройденном хосте' ([regex]::IsMatch($swM, 'Проверка хоста \{0\}: \{1\} \(ожидалось — \{2\}\) — пройдена\.'))
Check 'отчёт: пройденный хост добавляется в else-ветке проверки' ([regex]::IsMatch($swM, '\} else \{\r?\n\s+\$lines \+= @\{ g = ''ok''; t = \("Проверка хоста \{0\}'))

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

Add-Type -TypeDefinition @'
using System; using System.Net; using System.Net.Sockets; using System.Text; using System.Threading;
public static class ArbTinyHttp {
    public static int Port;
    public static string Mode = "redir";
    static TcpListener _l; static Thread _t;
    public static void Start(string mode) {
        Mode = mode;
        _l = new TcpListener(IPAddress.Loopback, 0);
        _l.Start();
        Port = ((IPEndPoint)_l.LocalEndpoint).Port;
        _t = new Thread(Loop); _t.IsBackground = true; _t.Start();
    }
    static void Loop() {
        while (true) {
            try {
                TcpClient c = _l.AcceptTcpClient();
                NetworkStream st = c.GetStream();
                byte[] buf = new byte[8192];
                int n = st.Read(buf, 0, buf.Length);
                string req = Encoding.ASCII.GetString(buf, 0, n < 0 ? 0 : n);
                string resp;
                if (Mode == "redir" && req.StartsWith("GET /ok")) resp = "HTTP/1.1 200 OK\r\nContent-Length: 2\r\nConnection: close\r\n\r\nok";
                else if (Mode == "redir") resp = "HTTP/1.1 302 Found\r\nLocation: /ok\r\nContent-Length: 0\r\nConnection: close\r\n\r\n";
                else if (Mode == "200") resp = "HTTP/1.1 200 OK\r\nContent-Length: 2\r\nConnection: close\r\n\r\nok";
                else if (Mode == "403") resp = "HTTP/1.1 403 Forbidden\r\nContent-Length: 0\r\nConnection: close\r\n\r\n";
                else if (Mode == "500") resp = "HTTP/1.1 500 Oops\r\nContent-Length: 0\r\nConnection: close\r\n\r\n";
                else resp = "HTTP/1.1 404 Not Found\r\nContent-Length: 0\r\nConnection: close\r\n\r\n";
                byte[] b = Encoding.ASCII.GetBytes(resp);
                st.Write(b, 0, b.Length); st.Flush();
                c.Close();
            } catch { break; }
        }
    }
    public static void Stop() { try { _l.Stop(); } catch { } }
}
'@
Write-Host '--- HTTP-проверка хоста: редирект и ответы 4xx/5xx (находка 15) ---'
[ArbTinyHttp]::Start('redir')
$uRedir = "http://127.0.0.1:$([ArbTinyHttp]::Port)/"
Check 'http: 302 → 200 считается доступен' ((Test-HttpHost $uRedir 3) -eq $true)
Check 'http: редирект — предел 5 переходов' ([regex]::IsMatch($swM, 'MaximumAutomaticRedirections\s*=\s*5'))
$hR1 = Test-HostCheck @{ method = 'http'; url = $uRedir; timeoutSec = 3; expect = 'up' }
Check 'http: Test-HostCheck 302→200, expect up — Up' ($hR1.Up -eq $true)
[ArbTinyHttp]::Stop()
[ArbTinyHttp]::Start('403')
$u403 = "http://127.0.0.1:$([ArbTinyHttp]::Port)/"
Check 'http: 403 при expect up — не доступен' ((Test-HttpHost $u403 3) -eq $false)
Check 'http: 403 при expect down (сторож) — доступен' ((Test-HttpHost $u403 3 $true) -eq $true)
$hR2 = Test-HostCheck @{ method = 'http'; url = $u403; timeoutSec = 3; expect = 'down' }
Check 'http: Test-HostCheck 403, expect down — Up' ($hR2.Up -eq $true)
$hR3 = Test-HostCheck @{ method = 'http'; url = $u403; timeoutSec = 3; expect = 'up' }
Check 'http: Test-HostCheck 403, expect up — Down' ($hR3.Up -eq $false)
[ArbTinyHttp]::Stop()
[ArbTinyHttp]::Start('500')
$u500 = "http://127.0.0.1:$([ArbTinyHttp]::Port)/"
Check 'http: 500 при expect down — доступен' ((Test-HttpHost $u500 3 $true) -eq $true)
Check 'http: 500 при expect up — не доступен' ((Test-HttpHost $u500 3) -eq $false)
[ArbTinyHttp]::Stop()
Check 'http: нет соединения — Down для обоих ожиданий' (((Test-HttpHost 'http://127.0.0.1:9/' 1) -eq $false) -and ((Test-HttpHost 'http://127.0.0.1:9/' 1 $true) -eq $false))
Check 'паритет: curl на macOS с -L и --max-redirs 5' ([System.IO.File]::ReadAllText((Join-Path $repo 'macos/AppArbiterGate.sh')).Contains('--max-redirs 5'))

Write-Host '--- отчёт перед запуском: строки со знаком и цветом, 5 с, onSuccess ---'
$lc = New-ReportLines @{ countryOn = $true; countryDec = 'ok'; verdict = 'RU'; details = "  cf: RU (IP 1.2.3.4)`r`n  ipapi: RU"; hostOn = $false }
Check 'страна: строка о проверке страны, знак ok' ($lc.Count -eq 2 -and $lc[0].g -eq 'ok' -and $lc[0].t -eq 'Проверка страны пройдена: регион RU.')
Check 'страна: значения сервисов отдельной серой строкой' ($lc[1].g -eq 'info' -and $lc[1].t -eq "  cf: RU (IP 1.2.3.4)`r`n  ipapi: RU")
$lh = @(New-ReportLines @{ countryOn = $false; hostOn = $true; hostFail = $false; hostDetail = 'ping vpn.example.com'; gotRu = 'недоступен'; expectRu = 'недоступен'; wantUp = $false })
Check 'только хост: строка о проверке хоста, знак ok' ($lh.Count -eq 1 -and $lh[0].g -eq 'ok' -and $lh[0].t -eq 'Проверка хоста ping vpn.example.com: недоступен (ожидалось — недоступен) — пройдена.')
$lhu = @(New-ReportLines @{ countryOn = $false; hostOn = $true; hostFail = $false; hostDetail = 'TCP corp.local:443'; gotRu = 'доступен'; expectRu = 'доступен'; wantUp = $true })
Check 'хост (ожидание доступен): доступен' ($lhu[0].t.Contains('доступен (ожидалось — доступен)'))
$lb = New-ReportLines @{ countryOn = $true; countryDec = 'ok'; verdict = 'RU'; details = '  cf: RU'; hostOn = $true; hostFail = $false; hostDetail = 'TCP corp:443'; gotRu = 'доступен'; expectRu = 'доступен'; wantUp = $true }
Check 'обе проверки: обе строки' (@($lb | Where-Object { $_.t -like 'Проверка страны пройдена*' }).Count -eq 1 -and @($lb | Where-Object { $_.t -like 'Проверка хоста TCP corp:443*' }).Count -eq 1)
$ln = @(New-ReportLines @{ countryOn = $false; hostOn = $false })
Check 'без проверок: нейтральная строка' ($ln.Count -eq 1 -and $ln[0].g -eq 'info' -and $ln[0].t -eq 'Проверки не настроены: ни страна, ни хост не проверяются.')
$lf = New-ReportLines @{ countryOn = $true; countryDec = 'fail'; verdict = 'PL'; want = 'должна быть RU'; details = '  cf: PL'; hostOn = $true; hostFail = $false; hostDetail = 'TCP corp:443'; gotRu = 'доступен'; expectRu = 'доступен'; wantUp = $true }
Check 'провал страны + пройденный хост: ✘ красным, ✔ зелёным, сервисы серые' ($lf[0].g -eq 'fail' -and $lf[0].t -eq 'Страна выхода: PL. Ожидалось: должна быть RU.' -and $lf[1].g -eq 'info' -and $lf[2].g -eq 'ok')
$lg = @(New-ReportLines @{ countryOn = $false; hostOn = $true; hostFail = $true; hostDetail = 'TCP corp:443'; gotRu = 'доступен'; expectRu = 'недоступен'; wantUp = $false })
Check 'сторож: хост отвечает — fail + подсказка про рабочий VPN' ($lg[0].g -eq 'fail' -and $lg[0].t -eq 'Проверка хоста TCP corp:443: доступен, ожидалось — недоступен.' -and $lg[1].g -eq '' -and $lg[1].t -like 'Похоже, рабочий VPN включён*')
$lm = @(New-ReportLines @{ countryOn = $true; countryDec = 'unknown'; mixed = $true; verdict = 'mixed'; details = '  cf: RU'; hostOn = $false })
Check 'разнобой стран: нейтральная строка' ($lm[0].g -eq 'info' -and $lm[0].t -eq 'Сервисы проверки гео-IP вернули разные страны.')
Check 'слово «секунд»: 5 → секунд, 3 → секунды, 1 → секунду, 21 → секунду' ((Get-SecondsWord 5) -eq 'секунд' -and (Get-SecondsWord 3) -eq 'секунды' -and (Get-SecondsWord 1) -eq 'секунду' -and (Get-SecondsWord 21) -eq 'секунду' -and (Get-SecondsWord 11) -eq 'секунд')
Check 'Format-ReportCountdown: 5 → секунд' ((Format-ReportCountdown 'Запускаю X. Окно закроется через {0} {1}.' 5) -eq 'Запускаю X. Окно закроется через 5 секунд.')
Check 'Format-ReportCountdown: 4 → секунды' ((Format-ReportCountdown 'Запускаю X. Окно закроется через {0} {1}.' 4) -eq 'Запускаю X. Окно закроется через 4 секунды.')
Check 'Format-ReportCountdown: 1 → секунду' ((Format-ReportCountdown 'Запускаю X. Окно закроется через {0} {1}.' 1) -eq 'Запускаю X. Окно закроется через 1 секунду.')
Check 'onSuccess: ask → ask, остальное → launch' ((Get-SuccessAction 'ask') -eq 'ask' -and (Get-SuccessAction 'launch') -eq 'launch' -and (Get-SuccessAction '') -eq 'launch' -and (Get-SuccessAction 'maybe') -eq 'launch')

$swAll = [System.IO.File]::ReadAllText((Join-Path $repo 'Start-WorkApp.ps1'))
$succ = [regex]::Match($swAll, 'if \(\$gateAction -eq ''launch''\) \{[\s\S]*?\r?\n\} else \{').Value
Check 'успех: Show-Report без условия country' ($succ.Contains('Show-Report') -and -not $succ.Contains('if ($checkCountry.enabled)'))
Check 'успех: строки через New-ReportLines' ($swAll.Contains('New-ReportLines $linesIn'))
Check 'успех: автозакрытие 5 с ($ReportSeconds)' ($swAll.Contains('$ReportSeconds  = 5') -and [regex]::IsMatch($swAll, 'if \(\$gateAction -eq ''launch''\) \{[\s\S]{0,900}Show-Report[^\r\n]*-AutoCloseSec \$ReportSeconds'))
Check 'успех: хвост с шаблоном отсчёта «через {0} {1}»' ($swAll.Contains('Окно закроется через {0} {1}.'))
Check 'onFail=allow: окно 5 с перед запуском' ([regex]::IsMatch($swAll, '\$gateAction -eq ''override''\) \{[\s\S]{0,600}Show-Report[^\r\n]*-AutoCloseSec \$ReportSeconds'))
Check 'onFail=allow: хвост с шаблоном отсчёта' ($swAll.Contains('Запускаю $label через {0} {1}.'))
Check 'Show-Report: кнопка «Запустить» в окне с автозакрытием' ($swAll.Contains('$runBtn.Text = ''Запустить''') -and $swAll.Contains("`$script:ReportAnswer = 'launch'"))
Check 'Show-Report: отсчёт — таймер 1 с и Format-ReportCountdown' ([regex]::IsMatch($swAll, 'function Show-Report[\s\S]*?\$timer\.Interval = 1000[\s\S]*?Format-ReportCountdown \$script:ReportCountdownTpl \$script:ReportRemaining'))
Check 'onSuccess: читается из check.onSuccess' ($swAll.Contains("-contains 'onSuccess'") -and $swAll.Contains('Get-SuccessAction'))
Check 'onSuccess=ask: отчёт с вопросом Да/Нет, без автозакрытия' ($swAll.Contains("-eq 'ask') {") -and [regex]::IsMatch($swAll, "-eq 'ask'\) \{[\s\S]{0,700}Show-Report[^\r\n]*-Question") -and $swAll.Contains('Запустить $label?'))
Check 'текст «через 3 секунды» больше не встречается' (-not $swAll.Contains('через 3 секунды') -and -not $swAll.Contains("'AppArbiter — проверка VPN' 64)"))
Check 'блок: хвост «Запуск X отменён: проверка не пройдена.», слова «заблокирован» в лаунчере нет' ($swAll.Contains('-Tail "Запуск $label отменён: проверка не пройдена."') -and -not $swAll.Contains('заблокирован'))
Check 'Show-Report: зелёный/красный/серый и знаки ✔/✘' ($swAll.Contains('FromArgb(0,128,0)') -and $swAll.Contains('FromArgb(192,0,0)') -and $swAll.Contains("'✔'") -and $swAll.Contains("'✘'"))
Check 'Show-Report: цвет строки по признаку g' ($swAll.Contains('function Show-Report') -and $swAll.Contains('if ($g -eq ''ok'')') -and $swAll.Contains('elseif ($g -eq ''fail'')'))
Write-Host '--- Show-Popup / Show-Report: аргументы не склеиваются в массив ---'
# «Show-Popup (текст), 0, ''…'', 16» — в аргументном режиме запятые создают ОДИН
# массив из четырёх аргументов: текст склеивается («… 0 AppArbiter — проверка VPN 16»),
# а заголовок остаётся пустым. Правильно: пробелы между аргументами.
$swSrc = [System.IO.File]::ReadAllText((Join-Path $repo 'Start-WorkApp.ps1'))
$badPopup = [regex]::Matches($swSrc, 'Show-(Popup|Report)\s*\([^\r\n]*\)\s*,')
Check 'Show-Popup/Show-Report: нет вызовов с запятой после скобки' ($badPopup.Count -eq 0)

Write-Host '--- список стран ---'
$items = Get-CountryItems
Check 'стран в списке не меньше 60' (@($items).Count -ge 60)
Check 'RU есть в списке' (@($items | Where-Object { $_.Code -eq 'RU' }).Count -eq 1)
$names = @($items | ForEach-Object { $_.Name })
$sorted = @($names | Sort-Object)
Check 'список отсортирован по названию' ((($names -join '|') -eq ($sorted -join '|')))

Write-Host '--- конструктор: старый формат читается ---'
$tmp = Join-Path ([System.IO.Path]::GetTempPath()) ('arb-gate-' + [guid]::NewGuid().ToString('N'))
New-Item -Path $tmp -ItemType Directory -Force | Out-Null
$oldCfg = Join-Path $tmp 'old.json'
@{ version = 2; apps = @(@{ id = 'a1'; label = 'A'; exePath = 'C:\a.exe'; check = @{ type = 'country'; allow = @('RU'); onFail = 'warn' }; locations = @('desktop') }) } |
    ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $oldCfg -Encoding UTF8
$a = @(Read-Launchers $oldCfg)[0]
Check 'старый check.type=country -> country.enabled' ($a.country.enabled -eq $true)
Check 'старый allow -> country.code' ($a.country.code -eq 'RU')
Check 'onFail прочитан' ($a.onFail -eq 'warn')
Check 'host по умолчанию выключен' ($a.host.enabled -eq $false)
Check 'старая запись без source: поле пустое' ([string]$a.source -eq '')

Write-Host '--- конструктор: новый формат сохраняется и читается ---'
$newCfg = Join-Path $tmp 'new.json'
Save-Launchers $newCfg @([pscustomobject]@{
    id = 'b1'; label = 'B'; exePath = 'C:\b.exe'; args = '--x'
    country = @{ enabled = $true; mode = 'deny'; code = 'NL' }
    host = @{ enabled = $true; method = 'http'; host = 'corp.local'; port = 8443; url = 'https://corp.local/health'; expect = 'down'; timeoutSec = 4 }
    onFail = 'allow'; locations = @('desktop','startmenu'); source = 'ctor'
})
$b = @(Read-Launchers $newCfg)[0]
Check 'страна: deny и код' (($b.country.mode -eq 'deny') -and ($b.country.code -eq 'NL'))
Check 'хост: метод, порт, url, ожидание' (($b.host.method -eq 'http') -and ($b.host.port -eq 8443) -and ($b.host.url -eq 'https://corp.local/health') -and ($b.host.expect -eq 'down'))
Check 'onFail allow сохранён' ($b.onFail -eq 'allow')
Check 'места ярлыков сохранены' ((@($b.locations) -join ',') -eq 'desktop,startmenu')
Check 'source переживает сохранение' ([string]$b.source -eq 'ctor')
$rawJson = Get-Content -LiteralPath $newCfg -Raw -Encoding UTF8 | ConvertFrom-Json
Check 'в файле version 3' ($rawJson.version -eq 3)
Check 'в файле есть check.country.mode' ($rawJson.apps[0].check.country.mode -eq 'deny')
Check 'в файле есть source' ($rawJson.apps[0].source -eq 'ctor')

Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue

Write-Host '--- сторож рабочего VPN (ярлык личного VPN) ---'
$g = New-GuardCheck 'tcp' 'corp.local' 443 ''
Check 'сторож: страна не проверяется'   ($g['country']['enabled'] -eq $false)
Check 'сторож: хост включён'            ($g['host']['enabled'] -eq $true)
Check 'сторож: способ tcp'              ($g['host']['method'] -eq 'tcp')
Check 'сторож: ожидание down'           ($g['host']['expect'] -eq 'down')
Check 'сторож: таймаут 3 с (единый дефолт)' ($g['host']['timeoutSec'] -eq 3)
Check 'сторож: при провале блок'        ($g['onFail'] -eq 'block')
$g2 = New-GuardCheck 'http' 'iva.corp' 8443 'https://iva.corp/health'
Check 'сторож: способ http и url'       (($g2['host']['method'] -eq 'http') -and ($g2['host']['url'] -eq 'https://iva.corp/health') -and ($g2['host']['port'] -eq 8443))
$g3 = New-GuardCheck 'dig' 'h' 0 ''
Check 'сторож: мусорный способ → tcp'   ($g3['host']['method'] -eq 'tcp')
Check 'сторож: порт вне диапазона → 443' ($g3['host']['port'] -eq 443)

Write-Host '--- находка 12: аргументы командной строки передаются при запуске ---'
Check 'args: без поля → пусто' ((Get-LaunchArguments ([pscustomobject]@{ id = 'a'; label = 'A' })) -eq '')
Check 'args: строка сохраняется как есть' ((Get-LaunchArguments ([pscustomobject]@{ args = '--profile=work' })) -eq '--profile=work')
Check 'args: кавычки не ломаются' ((Get-LaunchArguments ([pscustomobject]@{ args = '"C:\путь с пробелом" -x' })) -eq '"C:\путь с пробелом" -x')
Check 'args: hashtable тоже читается' ((Get-LaunchArguments @{ args = '--x 1' }) -eq '--x 1')
Check 'args: пробелы по краям обрезаются' ((Get-LaunchArguments ([pscustomobject]@{ args = '  -x  ' })) -eq '-x')
Check 'args: null → пусто' ((Get-LaunchArguments $null) -eq '')
$swAll12 = [System.IO.File]::ReadAllText((Join-Path $repo 'Start-WorkApp.ps1'))
Check 'args: main читает args записи' ($swAll12.Contains('$launchArgs = Get-LaunchArguments $entry'))
Check 'args: Start-Process c -ArgumentList' ($swAll12.Contains('Start-Process -FilePath $exePath -ArgumentList $launchArgs -WorkingDirectory'))
Check 'args: факт передачи в лог (длина)' ($swAll12.Contains("(' args=' + `$launchArgs.Length)"))

Write-Host '--- находка 56: прокси, .curlrc, единый таймаут ---'
$httpFnT = @(Get-FunctionText 'Start-WorkApp.ps1' @('Test-HttpHost'))[0]
Check 'Test-HttpHost: прокси отключён ($req.Proxy = $null)' ($httpFnT -match '\$req\.Proxy\s*=\s*\$null')
$geoFnT = @(Get-FunctionText 'Start-WorkApp.ps1' @('Invoke-GeoProbe'))[0]
Check 'Invoke-GeoProbe: fallback без curl тоже без прокси' ($geoFnT -match 'DefaultWebProxy')
$setupSrc56 = [System.IO.File]::ReadAllText((Join-Path $repo 'AppArbiterSetup.ps1'))
Check 'установщик: нет timeoutSec = 2' (-not $setupSrc56.Contains('timeoutSec = 2'))
$ctorSrc56 = [System.IO.File]::ReadAllText((Join-Path $repo 'AppArbiterShortcuts.ps1'))
Check 'карточка: сохраняет timeoutSec записи' ($ctorSrc56.Contains('if ($Entry -and $Entry.host -and $Entry.host.timeoutSec) { $timeoutSec = [int]$Entry.host.timeoutSec }'))
Check 'карточка: timeoutSec попадает в результат' ($ctorSrc56.Contains('expect = $expect; timeoutSec = $timeoutSec'))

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