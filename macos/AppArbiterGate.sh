#!/bin/sh
# AppArbiterGate.sh — запуск рабочего ПО с проверкой страны выходного IP (macOS).
# POSIX sh, UTF-8 без BOM. Вызывается .app-обёрткой: AppArbiterGate.sh <id>.
#
# Костыль против VPN на роутере: на Mac нет ни процесса, ни адаптера, ни маршрута,
# поэтому сторож такой VPN не видит. Gate спрашивает три внешних сервиса,
# в какой стране выходной IP, и не даёт запустить программу при не-RU.
#
# Границы: защищает ТОЛЬКО от запуска при уже включённом VPN на роутере.
# Не защищает от включения VPN во время работы, от запуска в обход обёртки,
# от VPN с российским выходом и от split-routing на роутере.
#
# Сторожа процессов (Watch) на macOS нет: monitor.log и stats.log не создаются.
#
# Переопределения для харнесса (на macOS не нужны):
#   APPARBITER_GATE_SOURCED=1  — только определить функции, не запускать main
#   APPARBITER_DATA_DIR, APPARBITER_LOG_DIR, APPARBITER_CONF
#   APPARBITER_CURL, APPARBITER_OSASCRIPT, APPARBITER_OPEN

G_VERSION='macos-1.105'
G_DATA_DIR="${APPARBITER_DATA_DIR:-$HOME/Library/Application Support/AppArbiter}"
G_LOG_DIR="${APPARBITER_LOG_DIR:-$HOME/Library/Logs/AppArbiter}"
G_CONF="${APPARBITER_CONF:-$G_DATA_DIR/launchers.conf}"
G_CURL="${APPARBITER_CURL:-/usr/bin/curl}"
G_OSASCRIPT="${APPARBITER_OSASCRIPT:-/usr/bin/osascript}"
G_OPEN="${APPARBITER_OPEN:-open}"
# Для проверки хоста: ping и nc есть в macOS всегда, но пути настраиваемые — тесты
# подменяют их заглушками.
G_PING="${APPARBITER_PING:-/sbin/ping}"
G_NC="${APPARBITER_NC:-/usr/bin/nc}"
if [ ! -x "$G_PING" ]; then G_PING=$(command -v ping 2>/dev/null); fi
if [ ! -x "$G_NC" ]; then G_NC=$(command -v nc 2>/dev/null); fi
G_TIMEOUT=2
# Окно-отчёт перед запуском (успех, allow при провале) закрывается само через столько секунд.
G_REPORT_SEC=5

# Три независимых сервиса, замеренные из RU. Остальные кандидаты (ip-api, ifconfig.co,
# ipwho.is, freeipapi, api.country.is) из RU не отвечали.

# ---------- страна ----------
# Таблица «полное английское имя -> ISO 3166-1 alpha-2»: api.ipapi.is отдаёт полное
# имя страны («Poland», «Russian Federation»), а не код (находка 02).
G_COUNTRY_NAMES='afghanistan=AF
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
'
# Значение страны из ответа сервиса: ISO-код (2 буквы) или полное английское имя.
# Нераспознанное (JSON HTTP-ошибки, HTML, произвольный текст) — пустая строка,
# то есть «нет ответа»; страной такое значение не считается.
gate_normalize() {
    _n_v=$(printf '%s' "$1" | tr -d '\r\n' | sed 's/^[[:space:]]*//; s/[[:space:]]*$//')
    if [ -z "$_n_v" ]; then
        printf ''
        return 0
    fi
    # ISO 3166-1 alpha-2: ровно две латинские буквы
    case "$_n_v" in
        [A-Za-z][A-Za-z])
            printf '%s' "$_n_v" | tr '[:lower:]' '[:upper:]'
            return 0
            ;;
    esac
    # Полное английское имя («Poland», «Russian Federation») -> ISO по таблице выше.
    _n_lower=$(printf '%s' "$_n_v" | sed 's/[[:space:]][[:space:]]*/ /g' | tr '[:upper:]' '[:lower:]')
    _n_code=$(printf '%s\n' "$G_COUNTRY_NAMES" | awk -F'=' -v k="$_n_lower" '$1==k {print $2; exit}')
    if [ -n "$_n_code" ]; then
        printf '%s' "$_n_code"
        return 0
    fi
    # Нераспознанное значение НЕ считаем страной.
    printf ''
}

# ---------- опрос ----------
# gate_probe <cf|ipapi|ipinfo> — выставляет G_COUNTRY и G_IP.
# Форс IPv4 обязателен: без него Cloudflare отвечает по IPv6, и IPv4-туннель был бы пропущен.
gate_probe() {
    G_COUNTRY=''
    G_IP=''
    case "$1" in
        cf)     _p_url='https://cloudflare.com/cdn-cgi/trace'; _p_kind='trace' ;;
        ipapi)  _p_url='https://api.ipapi.is/';                _p_kind='json'  ;;
        ipinfo) _p_url='https://ipinfo.io/country';            _p_kind='text'  ;;
        *) return 1 ;;
    esac

    # -f: HTTP >= 400 — ошибка (тело ответа ошибки не считается страной);
    # -q: не читать .curlrc; --noproxy '*': проверка без прокси.
    _p_body=$("$G_CURL" -q -4 -s -S -f --noproxy '*' --max-time "$G_TIMEOUT" "$_p_url" 2>/dev/null) || _p_body=''
    if [ -z "$_p_body" ]; then
        return 0
    fi

    case "$_p_kind" in
        trace)
            G_COUNTRY=$(gate_normalize "$(printf '%s\n' "$_p_body" | sed -n 's/^loc=\([A-Za-z][A-Za-z]\).*/\1/p' | sed -n '1p')")
            G_IP=$(printf '%s\n' "$_p_body" | sed -n 's/^ip=\([^[:space:]]*\).*/\1/p' | sed -n '1p')
            ;;
        json)
            # JSON разбираем встроенным JXA: jq и python3 на stock macOS могут отсутствовать.
            _p_parsed=$("$G_OSASCRIPT" -l JavaScript -e 'function run(argv){try{var o=JSON.parse(argv[0]);return String(o.country_code||o.country||"")+"\n"+String(o.ip||"");}catch(e){return "";}}' "$_p_body" 2>/dev/null) || _p_parsed=''
            if [ -n "$_p_parsed" ]; then
                G_COUNTRY=$(gate_normalize "$(printf '%s\n' "$_p_parsed" | sed -n '1p')")
                G_IP=$(printf '%s\n' "$_p_parsed" | sed -n '2p')
            else
                # Текстовый fallback, если JXA недоступен или не разобрал ответ.
                _cce=$(printf '%s' "$_p_body" | sed -n 's/.*"country_code"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' | sed -n '1p')
                if [ -z "$_cce" ]; then
                    _cce=$(printf '%s' "$_p_body" | sed -n 's/.*"country"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' | sed -n '1p')
                fi
                G_COUNTRY=$(gate_normalize "$_cce")
                G_IP=$(printf '%s' "$_p_body" | sed -n 's/.*"ip"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' | sed -n '1p')
            fi
            ;;
        text)
            G_COUNTRY=$(gate_normalize "$_p_body")
            ;;
    esac
    return 0
}

# Код страны по трём ответам: 'RU' / 'mixed' / 'noanswer'.
gate_verdict_code() {
    _w_n=0
    _w_code=''
    _w_mixed=0
    for _w_c in "$1" "$2" "$3"; do
        if [ -z "$_w_c" ]; then continue; fi
        _w_n=$((_w_n + 1))
        if [ -z "$_w_code" ]; then
            _w_code=$_w_c
        elif [ "$_w_c" != "$_w_code" ]; then
            _w_mixed=1
        fi
    done
    if [ "$_w_n" -eq 0 ]; then printf 'noanswer'; return 0; fi
    if [ "$_w_mixed" -eq 1 ]; then printf 'mixed'; return 0; fi
    printf '%s' "$_w_code"
}

# ok | fail | unknown — устраивает ли страну проверка (allow/deny).
gate_country_decision() {
    _k_verdict=$1; _k_mode=$2; _k_code=$3
    case "$_k_verdict" in
        mixed|noanswer) printf 'unknown'; return 0 ;;
    esac
    if [ "$_k_mode" = 'deny' ]; then
        if [ "$_k_verdict" = "$_k_code" ]; then printf 'fail'; else printf 'ok'; fi
    else
        if [ "$_k_verdict" = "$_k_code" ]; then printf 'ok'; else printf 'fail'; fi
    fi
}

# Матрица решений Gate (находка 13): определённый провал любой проверки решает по onFail;
# неопределённый вердикт страны (mixed/noanswer) — вопрос, только если нет определённого провала.
# gate_decide <c_en 0|1> <verdict> <mode> <code> <h_en 0|1> <h_state up|down> <h_expect up|down> <onFail>
# -> launch | manual | override | warn | block
gate_decide() {
    _gd_def=0
    _gd_unk=0
    if [ "$1" = '1' ]; then
        _gd_dec=$(gate_country_decision "$2" "$3" "$4")
        if [ "$_gd_dec" = 'fail' ]; then
            _gd_def=1
        elif [ "$_gd_dec" = 'unknown' ]; then
            _gd_unk=1
        fi
    fi
    if [ "$5" = '1' ]; then
        _gd_want='up'
        if [ "$7" = 'down' ]; then _gd_want='down'; fi
        if [ "$_gd_want" != "$6" ]; then _gd_def=1; fi
    fi
    if [ "$_gd_def" = '1' ]; then
        case "$8" in
            allow) printf 'override' ;;
            warn) printf 'warn' ;;
            *) printf 'block' ;;
        esac
        return 0
    fi
    if [ "$_gd_unk" = '1' ]; then
        printf 'manual'
        return 0
    fi
    printf 'launch'
}

# up | down. Способы: tcp (nc -z), ping, http (curl -> код 2xx/3xx после редиректов).
gate_host_probe() {
    _q_method=$1; _q_host=$2; _q_port=$3; _q_url=$4; _q_timeout=$5; _q_expect=$6
    case "$_q_method" in
        ping)
            if [ -n "$G_PING" ] && "$G_PING" -c 1 -t "$_q_timeout" "$_q_host" >/dev/null 2>&1; then
                printf 'up'
            else
                printf 'down'
            fi
            ;;
        http)
            if [ -z "$_q_url" ]; then _q_url="http://$_q_host:$_q_port/"; fi
            _q_code=''
            if [ -n "$G_CURL" ]; then
                # -q (первым аргументом): не читать .curlrc; --noproxy '*': проверка без прокси,
                # иначе прокси подменил бы результат. -L: идти по редиректам (302 → 200),
                # --max-redirs 5: без циклов, -4: IPv4. 2xx/3xx — URL отвечает. Сторожу
                # (ожидание down) любой HTTP-ответ (4xx/5xx тоже) означает «хост жив»: портал
                # за SSO отвечает 302→403/401 при включённом рабочем VPN — иначе был бы fail-open.
                _q_code=$("$G_CURL" -q -L --max-redirs 5 -4 --noproxy '*' -s -o /dev/null -w '%{http_code}' --max-time "$_q_timeout" "$_q_url" 2>/dev/null)
            fi
            case "$_q_code" in
                2[0-9][0-9]|3[0-9][0-9]) printf 'up' ;;
                4[0-9][0-9]|5[0-9][0-9])
                    if [ "$_q_expect" = 'down' ]; then printf 'up'; else printf 'down'; fi
                    ;;
                *) printf 'down' ;;
            esac
            ;;
        *)
            if [ -n "$G_NC" ] && "$G_NC" -z -G "$_q_timeout" "$_q_host" "$_q_port" >/dev/null 2>&1; then
                printf 'up'
            else
                printf 'down'
            fi
            ;;
    esac
}

# ok | fail — совпало ли фактическое состояние с ожиданием.
gate_host_decision() {
    if [ "$2" = 'down' ]; then
        if [ "$1" = 'down' ]; then printf 'ok'; else printf 'fail'; fi
    else
        if [ "$1" = 'up' ]; then printf 'ok'; else printf 'fail'; fi
    fi
}

# Текст отчёта об успешных проверках: показывается ВСЕГДА перед запуском (G_REPORT_SEC,
# автозакрытие), в том числе когда включена только проверка хоста (сторож личного VPN)
# или когда проверок нет вовсе — тихого запуска без отчёта быть не должно. Пройденные
# проверки отмечены знаком «✔» (osascript не красит текст — паритет с Windows по знаку).
# gate_success_text <label> <c_en 0|1> <verdict> <details> <h_en 0|1> <h_detail> <h_state up|down> <h_expect up|down>
gate_success_text() {
    _s_label=$1; _s_cen=$2; _s_verdict=$3; _s_details=$4
    _s_hen=$5; _s_hdetail=$6; _s_hgot=$7; _s_hexp=$8
    _s_out=''
    if [ "$_s_cen" = '1' ]; then
        _s_block="✔ Проверка страны пройдена: регион $_s_verdict."
        if [ -n "$_s_details" ]; then
            _s_block="$_s_block
$_s_details"
        fi
        _s_out="$_s_block"
    fi
    if [ "$_s_hen" = '1' ]; then
        _s_got='недоступен'
        if [ "$_s_hgot" = 'up' ]; then _s_got='доступен'; fi
        _s_exp='доступен'
        if [ "$_s_hexp" = 'down' ]; then _s_exp='недоступен'; fi
        _s_h="✔ Проверка хоста $_s_hdetail: $_s_got (ожидалось — $_s_exp) — пройдена."
        if [ -n "$_s_out" ]; then
            _s_out="$_s_out

$_s_h"
        else
            _s_out="$_s_h"
        fi
    fi
    if [ "$_s_cen" != '1' ] && [ "$_s_hen" != '1' ]; then
        _s_out='Проверки не настроены: ни страна, ни хост не проверяются.'
    fi
    _s_tail="Запускаю $_s_label. Окно закроется через $G_REPORT_SEC секунд."
    if [ -n "$_s_out" ]; then
        printf '%s\n\n%s' "$_s_out" "$_s_tail"
    else
        printf '%s' "$_s_tail"
    fi
}

gate_format_services() {
    _f_out=''
    for _f_pair in "cf:$1" "ipapi:$2" "ipinfo:$3"; do
        _f_name=${_f_pair%%:*}
        _f_val=${_f_pair#*:}
        if [ -z "$_f_val" ]; then
            _f_val='none'
        fi
        if [ -z "$_f_out" ]; then
            _f_out="$_f_name:$_f_val"
        else
            _f_out="$_f_out|$_f_name:$_f_val"
        fi
    done
    printf '%s' "$_f_out"
}

gate_service_details() {
    _d_out=''
    for _d_pair in "cf:$1:$4" "ipapi:$2:$5" "ipinfo:$3:$6"; do
        _d_name=${_d_pair%%:*}
        _d_rest=${_d_pair#*:}
        _d_c=${_d_rest%%:*}
        _d_ip=${_d_rest#*:}
        if [ -n "$_d_c" ]; then
            if [ -n "$_d_ip" ]; then
                _d_line="  $_d_name: $_d_c (IP $_d_ip)"
            else
                _d_line="  $_d_name: $_d_c"
            fi
        else
            _d_line="  $_d_name: нет ответа"
        fi
        if [ -z "$_d_out" ]; then
            _d_out="$_d_line"
        else
            _d_out="$_d_out
$_d_line"
        fi
    done
    printf '%s' "$_d_out"
}

# ---------- лог ----------
# Отдельный файл: monitor.log на macOS не создаётся вовсе.
# Формат строк совпадает с Windows-версией (Start-WorkApp.ps1), UTF-8 без BOM.
gate_log() {
    mkdir -p "$G_LOG_DIR" 2>/dev/null
    _l_ts=$(date '+%Y-%m-%d %H:%M:%S')
    _l_line="[launcher] $_l_ts app=$1 verdict=$2 services=$3 action=$4"
    if [ -n "$5" ]; then
        _l_line="$_l_line $5"
    fi
    printf '%s\n' "$_l_line" >> "$G_LOG_DIR/launcher.log" 2>/dev/null || \
        printf 'Не удалось записать launcher.log\n' >&2
}

gate_clean_reason() {
    _r_t=$(printf '%s' "$1" | tr '\r\n' '  ' | sed 's/"/'"'"'/g; s/^[[:space:]]*//; s/[[:space:]]*$//')
    printf 'reason="%s"' "$_r_t"
}

# ---------- конфиг ----------
# Формат строки (поля после пути необязательны, пустые — значения по умолчанию):
# id|label|bundleid|path|country_enabled|country_mode|country_code|host_enabled|
# host_method|host_host|host_port|host_url|host_expect|host_timeout|onFail
# country_mode: allow|deny; host_method: tcp|ping|http; host_expect: up|down;
# onFail: block|warn|allow.
gate_config_defaults() {
    G_C_EN='1'; G_C_MODE='allow'; G_C_CODE='RU'
    G_H_EN='0'; G_H_METHOD='tcp'; G_H_HOST=''; G_H_PORT='443'
    G_H_URL=''; G_H_EXPECT='up'; G_H_TIMEOUT='3'
    # по умолчанию спрашиваем (как вели себя записи старого формата);
    # block задаётся явно установщиком или set-AppArbiterGateCheck.sh
    G_ONFAIL='warn'
}

gate_config_lookup() {
    G_LABEL="$1"
    G_BUNDLEID=''
    G_PATH=''
    gate_config_defaults
    if [ ! -f "$G_CONF" ]; then
        return 1
    fi
    while IFS= read -r _c_line || [ -n "$_c_line" ]; do
        case "$_c_line" in
            ''|'#'*) continue ;;
        esac
        _c_id=${_c_line%%|*}
        if [ "$_c_id" != "$1" ]; then
            continue
        fi
        _c_nf=$(printf '%s\n' "$_c_line" | awk -F'|' '{ print NF }')
        if [ "$_c_nf" -gt 15 ] || [ "$_c_nf" -lt 4 ]; then
            gate_log "$1" 'error' '-' 'error' "$(gate_clean_reason "Запись '$_c_id' пропущена: полей $_c_nf вместо 15")"
            continue
        fi
        IFS='|' read -r _f_id _f_label _f_bid _f_path _f_cen _f_cmode _f_ccode _f_hen _f_hm _f_hh _f_hp _f_hu _f_he _f_ht _f_of <<EOF
$_c_line
EOF
        G_LABEL=$_f_label
        G_BUNDLEID=$_f_bid
        G_PATH=$_f_path
        if [ -n "$_f_cen" ]; then G_C_EN=$_f_cen; fi
        if [ -n "$_f_cmode" ]; then G_C_MODE=$_f_cmode; fi
        if [ -n "$_f_ccode" ]; then G_C_CODE=$(printf '%s' "$_f_ccode" | tr '[:lower:]' '[:upper:]'); fi
        if [ -n "$_f_hen" ]; then G_H_EN=$_f_hen; fi
        if [ -n "$_f_hm" ]; then G_H_METHOD=$_f_hm; fi
        if [ -n "$_f_hh" ]; then G_H_HOST=$_f_hh; fi
        if [ -n "$_f_hp" ]; then G_H_PORT=$_f_hp; fi
        if [ -n "$_f_hu" ]; then G_H_URL=$_f_hu; fi
        if [ -n "$_f_he" ]; then G_H_EXPECT=$_f_he; fi
        if [ -n "$_f_ht" ]; then G_H_TIMEOUT=$_f_ht; fi
        if [ -n "$_f_of" ]; then G_ONFAIL=$_f_of; fi
        case "$G_C_MODE" in allow|deny) : ;; *) G_C_MODE='allow' ;; esac
        case "$G_H_METHOD" in tcp|ping|http) : ;; *) G_H_METHOD='tcp' ;; esac
        case "$G_H_EXPECT" in up|down) : ;; *) G_H_EXPECT='up' ;; esac
        case "$G_ONFAIL" in block|warn|allow) : ;; *) G_ONFAIL='warn' ;; esac
        case "$G_H_PORT" in ''|*[!0-9]*) G_H_PORT='443' ;; *)
            if [ "${#G_H_PORT}" -gt 5 ] || [ "$G_H_PORT" -lt 1 ] || [ "$G_H_PORT" -gt 65535 ]; then G_H_PORT='443'; fi ;;
        esac
        case "$G_H_TIMEOUT" in ''|*[!0-9]*) G_H_TIMEOUT='3' ;; *)
            if [ "${#G_H_TIMEOUT}" -gt 2 ] || [ "$G_H_TIMEOUT" -lt 1 ] || [ "$G_H_TIMEOUT" -gt 30 ]; then G_H_TIMEOUT='3'; fi ;;
        esac
        return 0
    done < "$G_CONF"
    return 1
}

# ---------- диалоги ----------
# Экранирование текста в строковый литерал AppleScript:
# обратный слэш и кавычка — с префиксом, перевод строки — конкатенацией с return.
gate_as_escape() {
    _e_t=$(printf '%s' "$1" | tr '\n' '\001')
    _e_t=$(printf '%s' "$_e_t" | sed 's/\\/\\\\/g; s/"/\\"/g')
    printf '%s' "$_e_t" | sed "s/$(printf '\001')/\" \& return \& \"/g"
}

# gate_dialog <текст> <кнопки через |> <кнопка по умолчанию> <автозакрытие, 0=нет> <note|stop|caution>
# Печатает результат osascript: «button returned:…, gave up:…».
gate_dialog() {
    _g_text=$(gate_as_escape "$1")
    _g_btns=''
    _g_ifs=$IFS
    IFS='|'
    for _g_b in $2; do
        _g_be=$(gate_as_escape "$_g_b")
        if [ -z "$_g_btns" ]; then
            _g_btns="\"$_g_be\""
        else
            _g_btns="$_g_btns, \"$_g_be\""
        fi
    done
    IFS=$_g_ifs
    _g_def=$(gate_as_escape "$3")
    _g_script="display dialog \"$_g_text\" buttons {$_g_btns} default button \"$_g_def\" with icon $5 with title \"AppArbiter — проверка VPN\""
    if [ "$4" -gt 0 ] 2>/dev/null; then
        _g_script="$_g_script giving up after $4"
    fi
    "$G_OSASCRIPT" -e "$_g_script" 2>/dev/null
}

# Из результата osascript достаёт имя нажатой кнопки; при автозакрытии — пустую строку.
gate_dialog_button() {
    printf '%s' "$1" | sed -n 's/^button returned:\([^,]*\).*/\1/p'
}

# ---------- запуск ----------
gate_launch() {
    if [ -n "$1" ]; then
        if "$G_OPEN" -b "$1" 2>/dev/null; then
            return 0
        fi
    fi
    # Запасной вариант — путь из конфига, а не поиск по имени в LaunchServices
    # (находка 62: open -a <имя> мог запустить другую копию приложения).
    if [ -n "$2" ]; then
        if "$G_OPEN" "$2" 2>/dev/null; then
            return 0
        fi
        _l_name=$(basename "$2" .app)
        "$G_OPEN" -a "$_l_name" 2>/dev/null
        return $?
    fi
    return 1
}

# ---------- основной поток ----------
gate_main() {
    _m_app=$1
    if [ -z "$_m_app" ]; then
        printf 'Использование: AppArbiterGate.sh <id>\n' >&2
        return 2
    fi

    if ! gate_config_lookup "$_m_app"; then
        gate_log "$_m_app" 'error' '-' 'error' "$(gate_clean_reason "Не найден конфиг лаунчеров или запись '$_m_app': $G_CONF")"
        gate_dialog "AppArbiter: не удалось прочитать настройки запуска.

Не найдена запись '$_m_app' в launchers.conf.

Пересоздайте обёртки: sh install-AppArbiterGate.sh" 'OK' 'OK' 0 stop >/dev/null
        return 1
    fi

    if [ -z "$G_PATH" ] || [ ! -e "$G_PATH" ]; then
        gate_log "$_m_app" 'noexe' '-' 'noexe'
        gate_dialog "AppArbiter: не найдено приложение для '$G_LABEL'.

Ожидалось: $G_PATH

Пересоздайте обёртки: sh install-AppArbiterGate.sh" 'OK' 'OK' 0 stop >/dev/null
        return 1
    fi

    _m_verdict='skip'
    _m_svc='-'
    _m_details=''
    _m_launch=0
    _m_action='cancel'
    _m_extra=''
    _m_fail=''
    _m_fail_lines=''
    _m_unknown=0
    _m_hdetail=''
    _m_hup=''

    if [ "$G_C_EN" = '1' ]; then
        gate_probe 'cf';     _m_cf=$G_COUNTRY;     _m_cf_ip=$G_IP
        gate_probe 'ipapi';  _m_ipapi=$G_COUNTRY;  _m_ipapi_ip=$G_IP
        gate_probe 'ipinfo'; _m_ipinfo=$G_COUNTRY; _m_ipinfo_ip=$G_IP
        _m_verdict=$(gate_verdict_code "$_m_cf" "$_m_ipapi" "$_m_ipinfo")
        _m_svc=$(gate_format_services "$_m_cf" "$_m_ipapi" "$_m_ipinfo")
        _m_details=$(gate_service_details "$_m_cf" "$_m_ipapi" "$_m_ipinfo" "$_m_cf_ip" "$_m_ipapi_ip" "$_m_ipinfo_ip")
        _m_dec=$(gate_country_decision "$_m_verdict" "$G_C_MODE" "$G_C_CODE")
        if [ "$_m_dec" = 'fail' ]; then
            _m_want="должна быть $G_C_CODE"
            if [ "$G_C_MODE" = 'deny' ]; then _m_want="НЕ должна быть $G_C_CODE"; fi
            _m_fail_lines="✘ Страна выхода: $_m_verdict. Ожидалось: $_m_want.
$_m_details"
        elif [ "$_m_dec" = 'unknown' ]; then
            _m_unknown=1
            if [ "$_m_verdict" = 'mixed' ]; then
                _m_fail_lines="Сервисы проверки гео-IP вернули разные страны.
$_m_details"
            else
                _m_fail_lines="Нет ответа от сервисов проверки гео-IP.
$_m_details"
            fi
        else
            # отчёт содержит результат каждой включённой проверки — и пройденной тоже
            if [ -n "$_m_details" ]; then
                _m_fail_lines="✔ Проверка страны пройдена: регион $_m_verdict.
$_m_details"
            else
                _m_fail_lines="✔ Проверка страны пройдена: регион $_m_verdict."
            fi
        fi
    fi

    if [ "$G_H_EN" = '1' ]; then
        _m_up=$(gate_host_probe "$G_H_METHOD" "$G_H_HOST" "$G_H_PORT" "$G_H_URL" "$G_H_TIMEOUT" "$G_H_EXPECT")
        _m_hdetail="$G_H_METHOD $G_H_HOST:$G_H_PORT"
        _m_hup=$_m_up
        _m_svc="$_m_svc|host=$G_H_METHOD:$G_H_HOST:$G_H_PORT:$_m_up"
        _m_hd=$(gate_host_decision "$_m_up" "$G_H_EXPECT")
        _m_exp='доступен'
        if [ "$G_H_EXPECT" = 'down' ]; then _m_exp='недоступен'; fi
        _m_got='недоступен'
        if [ "$_m_up" = 'up' ]; then _m_got='доступен'; fi
        if [ "$_m_hd" = 'fail' ]; then
            _m_hint=''
            if [ "$G_H_EXPECT" = 'down' ]; then
                _m_hint=' Похоже, рабочий VPN включён: хост, доступный только из-под него, отвечает. Закройте рабочий VPN перед запуском личного.'
            fi
            _m_line="✘ Проверка хоста $G_H_METHOD $G_H_HOST:$G_H_PORT: $_m_got, ожидалось — $_m_exp.$_m_hint"
        else
            _m_line="✔ Проверка хоста $G_H_METHOD $G_H_HOST:$G_H_PORT: $_m_got (ожидалось — $_m_exp) — пройдена."
        fi
        if [ -n "$_m_fail_lines" ]; then
            _m_fail_lines="$_m_fail_lines

$_m_line"
        else
            _m_fail_lines="$_m_line"
        fi
    fi

    _m_gact=$(gate_decide "$G_C_EN" "$_m_verdict" "$G_C_MODE" "$G_C_CODE" "$G_H_EN" "$_m_hup" "$G_H_EXPECT" "$G_ONFAIL")
    if [ "$_m_gact" = 'launch' ]; then
        gate_dialog "$(gate_success_text "$G_LABEL" "$G_C_EN" "$_m_verdict" "$_m_details" "$G_H_EN" "$_m_hdetail" "$_m_hup" "$G_H_EXPECT")" 'Запустить' 'Запустить' "$G_REPORT_SEC" note >/dev/null
        _m_launch=1
        _m_action='launch'
    elif [ "$_m_gact" = 'manual' ]; then
        # вердикт страны не определён, определённого провала нет — решает пользователь
        _m_ans=$(gate_dialog "$_m_fail_lines

Всё равно запустить $G_LABEL?" 'Отмена|Всё равно запустить' 'Отмена' 0 caution)
        _m_btn=$(gate_dialog_button "$_m_ans")
        if [ "$_m_btn" = 'Всё равно запустить' ]; then
            _m_launch=1
            _m_action='manual'
        fi
    elif [ "$_m_gact" = 'override' ]; then
        gate_dialog "$_m_fail_lines

Проверка не пройдена, но для ярлыка разрешён запуск. Запускаю $G_LABEL через $G_REPORT_SEC секунд." 'Запустить' 'Запустить' "$G_REPORT_SEC" caution >/dev/null
        _m_launch=1
        _m_action='override'
    elif [ "$_m_gact" = 'warn' ]; then
        _m_ans=$(gate_dialog "$_m_fail_lines

Всё равно запустить $G_LABEL?" 'Отмена|Всё равно запустить' 'Отмена' 0 stop)
        if [ "$(gate_dialog_button "$_m_ans")" = 'Всё равно запустить' ]; then
            _m_launch=1
            _m_action='override'
        fi
    else
        gate_dialog "$_m_fail_lines

Запуск $G_LABEL отменён: проверка не пройдена." 'OK' 'OK' 0 stop >/dev/null
    fi

    if [ "$_m_launch" -eq 1 ]; then
        if ! gate_launch "$G_BUNDLEID" "$G_PATH"; then
            _m_action='error'
            _m_fail="не удалось запустить '$G_LABEL'"
            _m_extra=$(gate_clean_reason "$_m_fail")
        fi
    fi

    gate_log "$_m_app" "$_m_verdict" "$_m_svc" "$_m_action" "$_m_extra"

    if [ -n "$_m_fail" ]; then
        gate_dialog "AppArbiter: не удалось запустить '$G_LABEL'.

$_m_fail" 'OK' 'OK' 0 stop >/dev/null
        return 1
    fi
    return 0
}

# При source в харнессе только определяем функции; main не запускаем.
case "${APPARBITER_GATE_SOURCED:-}" in
    1) : ;;
    *) gate_main "$@"; exit $? ;;
esac
