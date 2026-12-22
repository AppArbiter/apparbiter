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
$ReportSeconds  = 5    # окно отчёта перед запуском (автозакрытие), сек

# Три независимых сервиса, замеренные из RU. Остальные кандидаты (ip-api, ifconfig.co,
# ipwho.is, freeipapi, api.country.is) из RU не отвечали.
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
# Значение страны из ответа сервиса: ISO-код (2 буквы) или полное английское имя.
# Нераспознанное (JSON HTTP-ошибки, HTML, произвольный текст) — пустая строка,
# то есть «нет ответа»; страной такое значение не считается (находка 02).
function Normalize-Country([string]$value) {
    if ([string]::IsNullOrWhiteSpace($value)) { return '' }
    $t = ($value.Trim() -replace '\s+', ' ')
    # ISO 3166-1 alpha-2: ровно две латинские буквы
    if ($t -match '^[A-Za-z]{2}$') { return $t.ToUpperInvariant() }
    # api.ipapi.is отдаёт полное английское имя страны («Poland», «Russian Federation»),
    # а не ISO-код: переводим по встроенной таблице (ISO 3166-1 + распространённые варианты).
    $table = @'
afghanistan=AF
aland islands=AX
albania=AL
algeria=DZ
america=US
american samoa=AS
andorra=AD
angola=AO
anguilla=AI
antarctica=AQ
antigua & barbuda=AG
antigua and barbuda=AG
argentina=AR
armenia=AM
aruba=AW
australia=AU
austria=AT
azerbaijan=AZ
bahamas=BS
bahrain=BH
bangladesh=BD
barbados=BB
belarus=BY
belgium=BE
belize=BZ
benin=BJ
bermuda=BM
bhutan=BT
bolivia=BO
bolivia, plurinational state of=BO
bosnia=BA
bosnia & herzegovina=BA
bosnia and herzegovina=BA
botswana=BW
bouvet island=BV
brazil=BR
britain=GB
britain (uk)=GB
british indian ocean territory=IO
british virgin islands=VG
brunei=BN
brunei darussalam=BN
bulgaria=BG
burkina faso=BF
burma=MM
burundi=BI
cabo verde=CV
cambodia=KH
cameroon=CM
canada=CA
cape verde=CV
caribbean netherlands=BQ
caribbean nl=BQ
cayman islands=KY
central african rep.=CF
central african republic=CF
chad=TD
chile=CL
china=CN
christmas island=CX
cocos (keeling) islands=CC
colombia=CO
comoros=KM
congo=CG
congo (dem. rep.)=CD
congo (rep.)=CG
congo, republic of the=CG
congo, the democratic republic of the=CD
cook islands=CK
costa rica=CR
cote d’ivoire=CI
croatia=HR
cuba=CU
curacao=CW
curaçao=CW
cyprus=CY
czech republic=CZ
czechia=CZ
côte d’ivoire=CI
democratic republic of the congo=CD
denmark=DK
djibouti=DJ
dominica=DM
dominican republic=DO
dr congo=CD
east timor=TL
ecuador=EC
egypt=EG
el salvador=SV
equatorial guinea=GQ
eritrea=ER
estonia=EE
eswatini=SZ
eswatini (swaziland)=SZ
ethiopia=ET
falkland islands=FK
falkland islands (malvinas)=FK
faroe islands=FO
federated states of micronesia=FM
fiji=FJ
finland=FI
france=FR
french guiana=GF
french polynesia=PF
french s. terr.=TF
french southern territories=TF
gabon=GA
gambia=GM
georgia=GE
germany=DE
ghana=GH
gibraltar=GI
great britain=GB
greece=GR
greenland=GL
grenada=GD
guadeloupe=GP
guam=GU
guatemala=GT
guernsey=GG
guinea=GN
guinea-bissau=GW
guyana=GY
haiti=HT
heard island & mcdonald islands=HM
heard island and mcdonald islands=HM
herzegovina=BA
holland=NL
holy see=VA
honduras=HN
hong kong=HK
hong kong sar=HK
hungary=HU
iceland=IS
india=IN
indonesia=ID
iran=IR
iran, islamic republic of=IR
iraq=IQ
ireland=IE
isle of man=IM
israel=IL
italy=IT
ivory coast=CI
jamaica=JM
japan=JP
jersey=JE
jordan=JO
kazakhstan=KZ
kenya=KE
kiribati=KI
korea (north)=KP
korea (south)=KR
korea, republic of=KR
kosovo=XK
kuwait=KW
kyrgyzstan=KG
lao=LA
laos=LA
latvia=LV
lebanon=LB
lesotho=LS
liberia=LR
libya=LY
liechtenstein=LI
lithuania=LT
luxembourg=LU
macao=MO
macao sar=MO
macau=MO
macedonia=MK
madagascar=MG
malawi=MW
malaysia=MY
maldives=MV
mali=ML
malta=MT
marshall islands=MH
martinique=MQ
mauritania=MR
mauritius=MU
mayotte=YT
mexico=MX
micronesia=FM
moldova=MD
moldova, republic of=MD
monaco=MC
mongolia=MN
montenegro=ME
montserrat=MS
morocco=MA
mozambique=MZ
myanmar=MM
myanmar (burma)=MM
namibia=NA
nauru=NR
nepal=NP
netherlands=NL
new caledonia=NC
new zealand=NZ
nicaragua=NI
niger=NE
nigeria=NG
niue=NU
norfolk island=NF
north korea=KP
north macedonia=MK
northern mariana islands=MP
norway=NO
oman=OM
pakistan=PK
palau=PW
palestine=PS
palestine, state of=PS
panama=PA
papua new guinea=PG
paraguay=PY
peru=PE
philippines=PH
pitcairn=PN
pitcairn islands=PN
poland=PL
portugal=PT
puerto rico=PR
qatar=QA
republic of korea=KR
republic of the congo=CG
reunion=RE
romania=RO
russia=RU
russian federation=RU
rwanda=RW
réunion=RE
saint barthelemy=BL
saint helena=SH
saint kitts and nevis=KN
saint lucia=LC
saint martin=MF
saint pierre and miquelon=PM
saint vincent and the grenadines=VC
samoa=WS
samoa (american)=AS
samoa (western)=WS
san marino=SM
sao tome & principe=ST
sao tome and principe=ST
saudi arabia=SA
senegal=SN
serbia=RS
seychelles=SC
sierra leone=SL
singapore=SG
sint maarten=SX
slovakia=SK
slovenia=SI
solomon islands=SB
somalia=SO
south africa=ZA
south georgia & the south sandwich islands=GS
south georgia and the south sandwich islands=GS
south korea=KR
south sudan=SS
spain=ES
sri lanka=LK
st barthelemy=BL
st helena=SH
st kitts & nevis=KN
st lucia=LC
st maarten=SX
st maarten (dutch)=SX
st martin=MF
st martin (french)=MF
st pierre & miquelon=PM
st vincent=VC
st. kitts and nevis=KN
sudan=SD
suriname=SR
svalbard & jan mayen=SJ
svalbard and jan mayen=SJ
swaziland=SZ
sweden=SE
switzerland=CH
syria=SY
syrian arab republic=SY
taiwan=TW
taiwan, province of china=TW
tajikistan=TJ
tanzania=TZ
tanzania, united republic of=TZ
thailand=TH
the netherlands=NL
timor-leste=TL
togo=TG
tokelau=TK
tonga=TO
trinidad & tobago=TT
tunisia=TN
turkey=TR
turkiye=TR
turkmenistan=TM
turks & caicos is=TC
turks and caicos islands=TC
tuvalu=TV
türkiye=TR
u.s. virgin islands=VI
uae=AE
uganda=UG
uk=GB
ukraine=UA
united arab emirates=AE
united kingdom=GB
united states=US
united states minor outlying islands=UM
united states of america=US
uruguay=UY
us minor outlying islands=UM
us virgin islands=VI
usa=US
uzbekistan=UZ
vanuatu=VU
vatican=VA
vatican city=VA
venezuela=VE
venezuela, bolivarian republic of=VE
viet nam=VN
vietnam=VN
virgin islands (uk)=VG
virgin islands (us)=VI
wallis & futuna=WF
wallis and futuna=WF
western sahara=EH
yemen=YE
zambia=ZM
zimbabwe=ZW
åland islands=AX
'@
    $key = $t.ToLowerInvariant()
    foreach ($line in ($table -split "`r?`n")) {
        $kv = $line.Split('=', 2)
        if ($kv.Count -eq 2 -and $kv[0] -eq $key) { return $kv[1] }
    }
    # Нераспознанное значение НЕ считаем страной.
    return ''
}

# ---------- опрос ----------
function Invoke-GeoProbe($svc, [string]$curlExe) {
    $res = @{ name = $svc.name; country = ''; ip = '' }
    $body = $null
    try {
        if ($curlExe) {
            # Форс IPv4 обязателен: без него Cloudflare ответил по IPv6, и IPv4-туннель был бы пропущен.
            # -f: HTTP >= 400 — ошибка (тело ответа ошибки не считается страной);
            # -q: не читать .curlrc; --noproxy '*': проверка без прокси.
            $body = & $curlExe -q -4 -s -S -f --noproxy '*' --max-time $ProbeTimeoutSec $svc.url
            if ($LASTEXITCODE -ne 0) { $body = $null }
        } else {
            # Без curl: Invoke-RestMethod уважает системный прокси — на время пробы отключаем,
            # иначе страна выхода считалась бы по прокси, а не по реальному маршруту.
            $oldProxy = [System.Net.WebRequest]::DefaultWebProxy
            try {
                [System.Net.WebRequest]::DefaultWebProxy = $null
                $body = Invoke-RestMethod -Uri $svc.url -TimeoutSec $ProbeTimeoutSec -UseBasicParsing
            } finally {
                [System.Net.WebRequest]::DefaultWebProxy = $oldProxy
            }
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
            # country_code (ISO) точнее полного имени; ipapi.is отдаёт только country.
            $cc = ''
            foreach ($pn in @('country_code', 'country')) {
                if ($obj.PSObject.Properties.Name -contains $pn -and $obj.$pn) { $cc = [string]$obj.$pn; break }
            }
            $res.country = Normalize-Country $cc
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
    $codes = @($answered | ForEach-Object { $_.country } | Select-Object -Unique)
    if ($codes.Count -eq 1) { return [string]$codes[0] }
    return 'mixed'
}
# ---------- проверка хоста ----------
# Три способа на выбор пользователя: TCP host:port, ping, HTTP-ответ 200.
function Test-TcpPort([string]$HostName, [int]$Port, [int]$TimeoutSec) {
    $client = $null
    try {
        $client = New-Object System.Net.Sockets.TcpClient
        $iar = $client.BeginConnect($HostName, $Port, $null, $null)
        if (-not $iar.AsyncWaitHandle.WaitOne($TimeoutSec * 1000, $false)) { return $false }
        $client.EndConnect($iar)
        return $true
    } catch { return $false }
    finally { if ($client) { try { $client.Close() } catch { Write-Verbose 'сокет не закрыт' } } }
}

function Test-IcmpHost([string]$HostName, [int]$TimeoutSec) {
    try {
        $ping = New-Object System.Net.NetworkInformation.Ping
        $reply = $ping.Send($HostName, $TimeoutSec * 1000)
        return ($reply.Status -eq [System.Net.NetworkInformation.IPStatus]::Success)
    } catch { return $false }
}

# HTTP-проба хоста (находка 15). Редиректы следуются (до 5 переходов; на macOS — curl -L).
# Доступен: код 2xx/3xx — URL отвечает. Для сторожа (ожидание «недоступен») доступным
# считается любой полученный HTTP-ответ, включая 4xx/5xx: корпоративный портал за SSO
# отвечает 302→403 или 401, и это признак включённого рабочего VPN, а не «хост недоступен»
# (раньше 403/500 давали down → сторож пропускал личный VPN при включённом рабочем).
function Test-HttpHost([string]$Url, [int]$TimeoutSec, [bool]$ExpectDown = $false) {
    $resp = $null
    try {
        $req = [System.Net.HttpWebRequest]::Create($Url)
        $req.Timeout = $TimeoutSec * 1000
        $req.Method = 'GET'
        $req.AllowAutoRedirect = $true
        # Системный/пользовательский прокси подменил бы результат проверки хоста.
        $req.Proxy = $null
        $req.MaximumAutomaticRedirections = 5
        $req.UserAgent = 'AppArbiterGate'
        $resp = $req.GetResponse()
        $code = [int]$resp.StatusCode
        return ($code -ge 200 -and $code -lt 400)
    } catch [System.Net.WebException] {
        $r = $_.Exception.Response
        if ($r) {
            try {
                $c = [int]$r.StatusCode
                if ($c -ge 200 -and $c -lt 400) { return $true }
                if ($ExpectDown -and $c -ge 400 -and $c -lt 600) { return $true }
                return $false
            } catch { return $false }
        }
        return $false
    } catch { return $false }
    finally { if ($resp) { try { $resp.Close() } catch { Write-Verbose 'ответ не закрыт' } } }
}

# Поле из Hashtable или PSCustomObject: записи launchers.json дают PSCustomObject,
# а основной поток собирает проверку хоста в хеш-таблицу. До 1.20.7 Test-HostCheck
# читал поля только через PSObject.Properties — у Hashtable там видны служебные имена
# (Count, Keys, Values…), поля не находились, и любая проверка хоста всегда давала
# «TCP :443:down»: сторож личного VPN считал рабочий VPN выключенным (fail-open),
# а ярлык с ожиданием «доступен» при onFail=block не запускался никогда.
function Get-EntryValue($obj, [string]$name) {
    if ($null -eq $obj) { return $null }
    if ($obj -is [System.Collections.IDictionary]) {
        if ($obj.Contains($name)) { return $obj[$name] }
        return $null
    }
    if ($obj.PSObject.Properties.Name -contains $name) { return $obj.$name }
    return $null
}

# Возвращает @{ Up = bool; Detail = 'метод хост:порт' }
function Test-HostCheck($h) {
    $method = 'tcp'
    $mv = Get-EntryValue $h 'method'
    if ($mv) { $method = ([string]$mv).ToLowerInvariant() }
    $timeout = 3
    $tv = Get-EntryValue $h 'timeoutSec'
    if ($tv) { $timeout = [int]$tv }
    $hostName = ''
    $hv = Get-EntryValue $h 'host'
    if ($hv) { $hostName = [string]$hv }
    $port = 443
    $pv = Get-EntryValue $h 'port'
    if ($pv) { $port = [int]$pv }
    $url = ''
    $uv = Get-EntryValue $h 'url'
    if ($uv) { $url = [string]$uv }
    switch ($method) {
        'ping' {
            $up = Test-IcmpHost $hostName $timeout
            return @{ Up = $up; Detail = ('ping ' + $hostName) }
        }
        'http' {
            if (-not $url) { $url = 'http://' + $hostName + ':' + $port + '/' }
            $expectDown = $false
            $ev = Get-EntryValue $h 'expect'
            if ([string]$ev -eq 'down') { $expectDown = $true }
            $up = Test-HttpHost $url $timeout $expectDown
            return @{ Up = $up; Detail = ('HTTP ' + $url) }
        }
        default {
            $up = Test-TcpPort $hostName $port $timeout
            return @{ Up = $up; Detail = ('TCP ' + $hostName + ':' + $port) }
        }
    }
}

# Аргументы командной строки записи ярлыка (находка 12): поле args сохраняется
# конструктором и установщиком, но при запуске программа должна получить его целиком
# одной строкой — кавычки пользователя не меняются, по пробелам не режем.
function Get-LaunchArguments($entry) {
    $a = Get-EntryValue $entry 'args'
    if ($null -eq $a) { return '' }
    return ([string]$a).Trim()
}

# ok / fail / unknown — решает, устраивает ли страну проверка.
function Get-CountryDecision([string]$verdict, [string]$mode, [string]$code) {
    if ($verdict -eq 'mixed' -or $verdict -eq 'noanswer') { return 'unknown' }
    if ($mode -eq 'deny') {
        if ($verdict -eq $code) { return 'fail' }
        return 'ok'
    }
    if ($verdict -eq $code) { return 'ok' }
    return 'fail'
}

# Отчёт перед запуском показывается ВСЕГДА: при onSuccess=launch — с автозакрытием через
# $ReportSeconds и запуском, при onSuccess=ask — с вопросом «Запустить X?»; в том числе
# когда включена только проверка хоста (сторож личного VPN) или когда проверок нет вовсе.
# Чистая функция: по результатам проверок строит строки отчёта
#   @{ g = 'ok' | 'fail' | 'info' | ''; t = 'текст' }
# знак и цвет: ok — «✔» зелёный, fail — «✘» красный, info/пусто — нейтральный серый.
function New-ReportLines([hashtable]$r) {
    $lines = @()
    if ($r.countryOn) {
        if ($r.countryDec -eq 'fail') {
            $lines += @{ g = 'fail'; t = ("Страна выхода: {0}. Ожидалось: {1}." -f $r.verdict, $r.want) }
        } elseif ($r.countryDec -eq 'unknown') {
            if ($r.mixed) { $lines += @{ g = 'info'; t = 'Сервисы проверки гео-IP вернули разные страны.' } }
            else { $lines += @{ g = 'info'; t = 'Нет ответа от сервисов проверки гео-IP.' } }
        } else {
            $lines += @{ g = 'ok'; t = ("Проверка страны пройдена: регион {0}." -f $r.verdict) }
        }
        if ($r.details) { $lines += @{ g = 'info'; t = [string]$r.details } }
    }
    if ($r.hostOn) {
        if ($r.hostFail) {
            $lines += @{ g = 'fail'; t = ("Проверка хоста {0}: {1}, ожидалось — {2}." -f $r.hostDetail, $r.gotRu, $r.expectRu) }
            if (-not $r.wantUp) {
                # ожидание «недоступен» — это сторож рабочего VPN перед запуском личного
                $lines += @{ g = ''; t = 'Похоже, рабочий VPN включён: хост, доступный только из-под него, отвечает. Закройте рабочий VPN перед запуском личного.' }
            }
        } else {
            $lines += @{ g = 'ok'; t = ("Проверка хоста {0}: {1} (ожидалось — {2}) — пройдена." -f $r.hostDetail, $r.gotRu, $r.expectRu) }
        }
    }
    if (-not $r.countryOn -and -not $r.hostOn) {
        $lines += @{ g = 'info'; t = 'Проверки не настроены: ни страна, ни хост не проверяются.' }
    }
    return @($lines)
}

# Слово «секунда» в родительном падеже: 1 секунду, 3 секунды, 5 секунд, 11 секунд, 21 секунду.
function Get-SecondsWord([int]$n) {
    $n = [Math]::Abs($n)
    $last = $n % 10
    $last2 = $n % 100
    if ($last -eq 1 -and $last2 -ne 11) { return 'секунду' }
    if ($last -ge 2 -and $last -le 4 -and ($last2 -lt 12 -or $last2 -gt 14)) { return 'секунды' }
    return 'секунд'
}

# Текст хвоста окна с автозапуском: {0} — оставшиеся секунды, {1} — слово «секунда».
function Format-ReportCountdown([string]$Template, [int]$Seconds) {
    if ($Seconds -lt 0) { $Seconds = 0 }
    return $Template.Replace('{0}', [string]$Seconds).Replace('{1}', (Get-SecondsWord $Seconds))
}

# Действие при успехе проверок: ask — спросить, всё остальное (в т.ч. пустое/чужое) — запустить.
function Get-SuccessAction([string]$onSuccess) {
    if (([string]$onSuccess).ToLowerInvariant() -eq 'ask') { return 'ask' }
    return 'launch'
}
# Матрица решений Gate (находка 13): определённый провал любой проверки решает по onFail;
# неопределённый вердикт страны (mixed/noanswer) спрашивает пользователя, только если нет
# определённого провала. Возвращает: launch | manual | override | warn | block.
function Get-GateAction([bool]$countryOn, [string]$countryVerdict, [string]$mode, [string]$code, [bool]$hostOn, [bool]$hostUp, [string]$hostExpect, [string]$onFail) {
    $definite = $false
    $unknown = $false
    if ($countryOn) {
        $cdec = Get-CountryDecision $countryVerdict $mode $code
        if ($cdec -eq 'fail') { $definite = $true }
        elseif ($cdec -eq 'unknown') { $unknown = $true }
    }
    if ($hostOn) {
        $wantUp = ($hostExpect -ne 'down')
        if ($wantUp -ne $hostUp) { $definite = $true }
    }
    if ($definite) {
        switch ($onFail) {
            'allow' { return 'override' }
            'warn'  { return 'warn' }
            default { return 'block' }
        }
    }
    if ($unknown) { return 'manual' }
    return 'launch'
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
    # WScript.Shell.Popup подмешивал в текст служебные числа (счётчик секунд и код
    # иконки: «... 3 AppArbiter — проверка VPN 64»), поэтому окна рисуем сами.
    Add-Type -AssemblyName System.Windows.Forms -ErrorAction SilentlyContinue
    $icon = [System.Windows.Forms.MessageBoxIcon]::Information
    if ($flags -band 16) { $icon = [System.Windows.Forms.MessageBoxIcon]::Error }
    elseif ($flags -band 48) { $icon = [System.Windows.Forms.MessageBoxIcon]::Warning }
    if ($seconds -le 0) {
        $btns = [System.Windows.Forms.MessageBoxButtons]::OK
        if ($flags -band 4) { $btns = [System.Windows.Forms.MessageBoxButtons]::YesNo }
        $r = [System.Windows.Forms.MessageBox]::Show($text, $title, $btns, $icon)
        if ($r -eq [System.Windows.Forms.DialogResult]::Yes) { return 6 }
        return 2
    }
    $dlg = New-Object System.Windows.Forms.Form
    $dlg.Text = $title
    $dlg.StartPosition = 'CenterScreen'
    $dlg.FormBorderStyle = 'FixedDialog'
    $dlg.MaximizeBox = $false
    $dlg.MinimizeBox = $false
    $dlg.TopMost = $true
    $lbl = New-Object System.Windows.Forms.Label
    $lbl.Text = $text
    $lbl.AutoSize = $true
    $lbl.Location = New-Object System.Drawing.Point 14, 14
    $dlg.Controls.Add($lbl)
    $sz = $lbl.PreferredSize
    $w = [Math]::Max($sz.Width + 28, 360)
    $h = $sz.Height + 76
    $dlg.ClientSize = New-Object System.Drawing.Size($w, $h)
    $ok = New-Object System.Windows.Forms.Button
    $ok.Text = 'OK'
    $ok.Size = New-Object System.Drawing.Size(84, 28)
    $ok.Location = New-Object System.Drawing.Point (($w - 98), ($h - 40))
    $ok.DialogResult = [System.Windows.Forms.DialogResult]::OK
    $dlg.Controls.Add($ok)
    $dlg.AcceptButton = $ok
    $timer = New-Object System.Windows.Forms.Timer
    $timer.Interval = [Math]::Max($seconds, 1) * 1000
    $timer.add_Tick({ $timer.Stop(); $dlg.Close() })
    $timer.Start()
    [void]$dlg.ShowDialog()
    $timer.Dispose()
    $dlg.Dispose()
    return 1
}

# Отчёт перед запуском: строки проверок со знаком и цветом (✔ — зелёный, ✘ — красный,
# значения сервисов — серый), хвост и либо автозакрытие (-AutoCloseSec) с кнопкой
# «Запустить» и обратным отсчётом, либо вопрос Да/Нет (-Question).
# Возвращает timeout | launch | yes | no | ok.
function Show-Report {
    param(
        [object[]]$Lines, [string]$Tail, [string]$Title,
        [int]$AutoCloseSec = 0, [switch]$Question, [string]$Icon = 'info'
    )
    Add-Type -AssemblyName System.Windows.Forms -ErrorAction SilentlyContinue
    Add-Type -AssemblyName System.Drawing -ErrorAction SilentlyContinue
    $dlg = New-Object System.Windows.Forms.Form
    $dlg.Text = $Title
    $dlg.StartPosition = 'CenterScreen'
    $dlg.FormBorderStyle = 'FixedDialog'
    $dlg.MaximizeBox = $false
    $dlg.MinimizeBox = $false
    $dlg.TopMost = $true
    $dlg.Icon = [System.Drawing.SystemIcons]::Information
    if ($Icon -eq 'warning') { $dlg.Icon = [System.Drawing.SystemIcons]::Warning }
    elseif ($Icon -eq 'error') { $dlg.Icon = [System.Drawing.SystemIcons]::Error }
    $neutral = [System.Drawing.Color]::FromArgb(96,96,96)
    $okColor = [System.Drawing.Color]::FromArgb(0,128,0)
    $failColor = [System.Drawing.Color]::FromArgb(192,0,0)
    $glyphFont = New-Object System.Drawing.Font('Segoe UI Symbol', 11, [System.Drawing.FontStyle]::Regular)
    $y = 12
    $maxW = 0
    foreach ($l in @($Lines)) {
        if ($null -eq $l) { continue }
        $g = [string]$l.g
        $t = [string]$l.t
        $glyph = ''
        $color = $neutral
        if ($g -eq 'ok') { $glyph = '✔'; $color = $okColor }
        elseif ($g -eq 'fail') { $glyph = '✘'; $color = $failColor }
        if ($glyph) {
            $gl = New-Object System.Windows.Forms.Label
            $gl.Text = $glyph
            $gl.Font = $glyphFont
            $gl.ForeColor = $color
            $gl.AutoSize = $true
            $gl.Location = New-Object System.Drawing.Point 14, $y
            $dlg.Controls.Add($gl)
        }
        $lbl = New-Object System.Windows.Forms.Label
        $lbl.Text = $t
        $lbl.AutoSize = $true
        $lbl.ForeColor = $color
        $lbl.Location = New-Object System.Drawing.Point 36, $y
        $dlg.Controls.Add($lbl)
        $sz = $lbl.PreferredSize
        $maxW = [Math]::Max($maxW, $sz.Width + 48)
        $y += $sz.Height + 4
    }
    $tl = $null
    if ($Tail) {
        $y += 6
        $tl = New-Object System.Windows.Forms.Label
        if ($AutoCloseSec -gt 0 -and -not $Question -and $Tail.Contains('{0}')) {
            $tl.Text = Format-ReportCountdown $Tail $AutoCloseSec
        } else {
            $tl.Text = $Tail
        }
        $tl.AutoSize = $true
        $tl.Location = New-Object System.Drawing.Point 14, $y
        $dlg.Controls.Add($tl)
        $tsz = $tl.PreferredSize
        $maxW = [Math]::Max($maxW, $tsz.Width + 28)
        $y += $tsz.Height + 4
    }
    $w = [Math]::Max($maxW, 420)
    $y += 10
    $by = $y + 4
    $script:ReportAnswer = 'ok'
    if ($Question) {
        $script:ReportAnswer = 'no'
        $yes = New-Object System.Windows.Forms.Button
        $yes.Text = 'Да'
        $yes.Size = New-Object System.Drawing.Size 84, 28
        $yes.Location = New-Object System.Drawing.Point ($w - 190), $by
        $dlg.Controls.Add($yes)
        $no = New-Object System.Windows.Forms.Button
        $no.Text = 'Нет'
        $no.Size = New-Object System.Drawing.Size 84, 28
        $no.Location = New-Object System.Drawing.Point ($w - 98), $by
        $dlg.Controls.Add($no)
        $dlg.AcceptButton = $yes
        $dlg.CancelButton = $no
        $yes.add_Click({ $script:ReportAnswer = 'yes'; $dlg.Close() })
        $no.add_Click({ $script:ReportAnswer = 'no'; $dlg.Close() })
        $y = $by + 32
    } elseif ($AutoCloseSec -gt 0) {
        # кнопка «Запустить» — немедленный запуск, не дожидаясь таймера
        $runBtn = New-Object System.Windows.Forms.Button
        $runBtn.Text = 'Запустить'
        $runBtn.Size = New-Object System.Drawing.Size 110, 28
        $runBtn.Location = New-Object System.Drawing.Point ($w - 124), $by
        $dlg.Controls.Add($runBtn)
        $dlg.AcceptButton = $runBtn
        $runBtn.add_Click({ $script:ReportAnswer = 'launch'; $dlg.Close() })
        $y = $by + 32
    } else {
        $okBtn = New-Object System.Windows.Forms.Button
        $okBtn.Text = 'OK'
        $okBtn.Size = New-Object System.Drawing.Size 84, 28
        $okBtn.Location = New-Object System.Drawing.Point ($w - 98), $by
        $okBtn.DialogResult = [System.Windows.Forms.DialogResult]::OK
        $dlg.Controls.Add($okBtn)
        $dlg.AcceptButton = $okBtn
        $y = $by + 32
    }
    $dlg.ClientSize = New-Object System.Drawing.Size($w, ($y + 8))
    $timer = $null
    if ($AutoCloseSec -gt 0 -and -not $Question) {
        $script:ReportAnswer = 'timeout'
        $script:ReportCountdownTpl = $Tail
        $script:ReportRemaining = $AutoCloseSec
        $script:ReportTailLabel = $tl
        $timer = New-Object System.Windows.Forms.Timer
        $timer.Interval = 1000
        $timer.add_Tick({
            $script:ReportRemaining = $script:ReportRemaining - 1
            if ($script:ReportRemaining -le 0) {
                $timer.Stop()
                $dlg.Close()
                return
            }
            if ($null -ne $script:ReportTailLabel -and ([string]$script:ReportCountdownTpl).Contains('{0}')) {
                $script:ReportTailLabel.Text = Format-ReportCountdown $script:ReportCountdownTpl $script:ReportRemaining
            }
        })
        $timer.Start()
    }
    [void]$dlg.ShowDialog()
    if ($null -ne $timer) { $timer.Stop(); $timer.Dispose() }
    $dlg.Dispose()
    return $script:ReportAnswer
}

# ---------- основной поток ----------
$cfgPath = $ConfigPath
if (-not $cfgPath) { $cfgPath = Join-Path $DataDir 'launchers.json' }

$label     = $App
$exePath   = ''
$launchArgs = ''
$checkCountry = @{ enabled = $true; mode = 'allow'; code = 'RU' }
$checkHost    = @{ enabled = $false; method = 'tcp'; host = ''; port = 443; url = ''; expect = 'up'; timeoutSec = 3 }
$onFail = 'block'
$onSuccess = 'launch'
try {
    if (-not (Test-Path $cfgPath)) { throw "Не найден конфиг лаунчеров: $cfgPath" }
    $cfg = Get-Content $cfgPath -Raw -Encoding UTF8 | ConvertFrom-Json
    $apps = @()
    if ($cfg.PSObject.Properties.Name -contains 'apps') { $apps = @($cfg.apps) }
    $entry = $apps | Where-Object { $_.id -eq $App } | Select-Object -First 1
    if ($null -eq $entry) { throw "Программа '$App' не найдена в launchers.json" }
    if ($entry.PSObject.Properties.Name -contains 'label') { $label = [string]$entry.label }
    $exePath = [string]$entry.exePath
    $launchArgs = Get-LaunchArguments $entry
    if ($entry.PSObject.Properties.Name -contains 'check' -and $entry.check) {
        $chk = $entry.check
        if ($chk.PSObject.Properties.Name -contains 'onFail' -and $chk.onFail) { $onFail = ([string]$chk.onFail).ToLowerInvariant() }
        if ($chk.PSObject.Properties.Name -contains 'onSuccess' -and $chk.onSuccess) { $onSuccess = ([string]$chk.onSuccess).ToLowerInvariant() }
        if ($chk.PSObject.Properties.Name -contains 'country' -and $chk.country) {
            # новый формат: check.country { enabled, mode: allow|deny, code }
            $cc = $chk.country
            if ($cc.PSObject.Properties.Name -contains 'enabled') { $checkCountry.enabled = [bool]$cc.enabled }
            if ($cc.PSObject.Properties.Name -contains 'mode' -and $cc.mode) { $checkCountry.mode = ([string]$cc.mode).ToLowerInvariant() }
            if ($cc.PSObject.Properties.Name -contains 'code' -and $cc.code) { $checkCountry.code = ([string]$cc.code).ToUpperInvariant() }
        } else {
            # старый формат 1.8–1.14: check.type = country|none, allow = [..]
            $type = 'country'
            if ($chk.PSObject.Properties.Name -contains 'type' -and $chk.type) { $type = ([string]$chk.type).ToLowerInvariant() }
            $checkCountry.enabled = ($type -ne 'none')
            if ($chk.PSObject.Properties.Name -contains 'allow') {
                $al = @($chk.allow | ForEach-Object { ([string]$_).ToUpperInvariant() } | Where-Object { $_ })
                if (@($al).Count -gt 0) { $checkCountry.code = $al[0] }
            }
        }
        if ($chk.PSObject.Properties.Name -contains 'host' -and $chk.host) {
            $hc = $chk.host
            if ($hc.PSObject.Properties.Name -contains 'enabled') { $checkHost.enabled = [bool]$hc.enabled }
            if ($hc.PSObject.Properties.Name -contains 'method' -and $hc.method) { $checkHost.method = ([string]$hc.method).ToLowerInvariant() }
            if ($hc.PSObject.Properties.Name -contains 'host' -and $hc.host) { $checkHost.host = [string]$hc.host }
            if ($hc.PSObject.Properties.Name -contains 'port' -and $hc.port) { $checkHost.port = [int]$hc.port }
            if ($hc.PSObject.Properties.Name -contains 'url' -and $hc.url) { $checkHost.url = [string]$hc.url }
            if ($hc.PSObject.Properties.Name -contains 'expect' -and $hc.expect) { $checkHost.expect = ([string]$hc.expect).ToLowerInvariant() }
            if ($hc.PSObject.Properties.Name -contains 'timeoutSec' -and $hc.timeoutSec) { $checkHost.timeoutSec = [int]$hc.timeoutSec }
        }
    }
} catch {
    $reason = Get-CleanReason $_.Exception.Message
    Write-Result $App 'error' '-' 'error' $reason
    [void](Show-Popup ("AppArbiter: не удалось прочитать настройки запуска.`r`n`r`n$($_.Exception.Message)") 0 'AppArbiter' 48)
    exit 1
}

if (-not $exePath -or -not (Test-Path $exePath)) {
    Write-Result $App 'noexe' '-' 'noexe'
    [void](Show-Popup ("AppArbiter: не найден исполняемый файл для '$label'.`r`n`r`nОжидался: $exePath`r`n`r`nПересоздайте ярлыки: AppArbiterSetup.ps1, шаг 3.") 0 'AppArbiter' 48)
    exit 1
}

$curlExe = $null
$curlCmd = Get-Command 'curl.exe' -ErrorAction SilentlyContinue
if ($null -ne $curlCmd) { $curlExe = $curlCmd.Source }
$extra = ''
if ($checkCountry.enabled -and $null -eq $curlExe) { $extra = 'ipv4=unavailable' }

$svcLog  = '-'
$details = ''
$hostDetail = ''
$hostUp = $false
$linesIn = @{
    countryOn = [bool]$checkCountry.enabled; countryDec = 'ok'; verdict = ''; want = ''; mixed = $false; details = ''
    hostOn = [bool]$checkHost.enabled; hostFail = $false; hostDetail = ''; gotRu = 'недоступен'; expectRu = 'доступен'; wantUp = $true
}
$verdict = 'skip'

if ($checkCountry.enabled) {
    $results = @()
    foreach ($svc in $GeoServices) { $results += (Invoke-GeoProbe $svc $curlExe) }
    $verdict = Get-Verdict $results
    $svcLog  = Format-Services $results
    $details = Format-ServiceDetails $results
    $dec = Get-CountryDecision $verdict $checkCountry.mode $checkCountry.code
    $linesIn.verdict = $verdict
    $linesIn.details = $details
    $linesIn.countryDec = $dec
    $linesIn.mixed = ($verdict -eq 'mixed')
    if ($dec -eq 'fail') {
        $want = 'должна быть ' + $checkCountry.code
        if ($checkCountry.mode -eq 'deny') { $want = 'НЕ должна быть ' + $checkCountry.code }
        $linesIn.want = $want
    }
}

if ($checkHost.enabled) {
    $h = Test-HostCheck $checkHost
    $hostDetail = [string]$h.Detail
    $hostUp = [bool]$h.Up
    $hostState = 'down'
    if ($h.Up) { $hostState = 'up' }
    $svcLog = $svcLog + '|host=' + $h.Detail + ':' + $hostState
    $wantUp = ($checkHost.expect -ne 'down')
    $expectRu = 'доступен'
    if (-not $wantUp) { $expectRu = 'недоступен' }
    $gotRu = 'недоступен'
    if ($h.Up) { $gotRu = 'доступен' }
    $linesIn.hostDetail = $h.Detail
    $linesIn.wantUp = $wantUp
    $linesIn.gotRu = $gotRu
    $linesIn.expectRu = $expectRu
    $linesIn.hostFail = ($wantUp -ne [bool]$h.Up)
}

# строки отчёта: каждая проверка — со знаком и цветом итога (New-ReportLines)
$reportLines = New-ReportLines $linesIn

$launch = $false
$action = 'cancel'
$gateAction = Get-GateAction $checkCountry.enabled $verdict $checkCountry.mode $checkCountry.code $checkHost.enabled $hostUp $checkHost.expect $onFail
$successAction = Get-SuccessAction $onSuccess
$title = 'AppArbiter — проверка VPN'

if ($gateAction -eq 'launch') {
    if ($successAction -eq 'ask') {
        # onSuccess = ask: отчёт без автозакрытия и вопрос; Нет — action=cancel
        $ans = Show-Report -Lines $reportLines -Tail "Запустить $label?" -Title $title -Question
        if ($ans -eq 'yes') { $launch = $true; $action = 'launch' }
    } else {
        $tail = "Запускаю $label. Окно закроется через {0} {1}."
        [void](Show-Report -Lines $reportLines -Tail $tail -Title $title -AutoCloseSec $ReportSeconds)
        $launch = $true
        $action = 'launch'
    }
} else {
    if ($gateAction -eq 'manual') {
        # неопределённый вердикт страны и нет определённого провала — решает пользователь
        $ans = Show-Report -Lines $reportLines -Tail "Проверьте вручную и решите: запустить $label?" -Title $title -Question -Icon warning
        if ($ans -eq 'yes') { $launch = $true; $action = 'manual' }
    } elseif ($gateAction -eq 'override') {
        $tail = "Проверка не пройдена, но для ярлыка разрешён запуск. Запускаю $label через {0} {1}."
        [void](Show-Report -Lines $reportLines -Tail $tail -Title $title -AutoCloseSec $ReportSeconds -Icon warning)
        $launch = $true
        $action = 'override'
    } elseif ($gateAction -eq 'warn') {
        $ans = Show-Report -Lines $reportLines -Tail "Всё равно запустить $label?" -Title $title -Question -Icon warning
        if ($ans -eq 'yes') { $launch = $true; $action = 'override' }
    } else {
        [void](Show-Report -Lines $reportLines -Tail "Запуск $label отменён: проверка не пройдена." -Title $title -Icon error)
    }
}
if ($launch) {
    try {
        if ($launchArgs) {
            Start-Process -FilePath $exePath -ArgumentList $launchArgs -WorkingDirectory (Split-Path $exePath -Parent)
        } else {
            Start-Process -FilePath $exePath -WorkingDirectory (Split-Path $exePath -Parent)
        }
    } catch {
        $action  = 'error'
        $failMsg = $_.Exception.Message
        $extra   = ((($extra + ' ' + (Get-CleanReason $failMsg)).Trim()))
    }
}

if ($launch -and $launchArgs) { $extra = (($extra + (' args=' + $launchArgs.Length)).Trim()) }

Write-Result $App $verdict $svcLog $action $extra

if ($failMsg) {
    [void](Show-Popup ("AppArbiter: не удалось запустить '$label'.`r`n`r`n$failMsg") 0 'AppArbiter' 48)
    exit 1
}
exit 0
