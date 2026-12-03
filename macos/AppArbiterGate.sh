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

G_VERSION='macos-1.0'
G_DATA_DIR="${APPARBITER_DATA_DIR:-$HOME/Library/Application Support/AppArbiter}"
G_LOG_DIR="${APPARBITER_LOG_DIR:-$HOME/Library/Logs/AppArbiter}"
G_CONF="${APPARBITER_CONF:-$G_DATA_DIR/launchers.conf}"
G_CURL="${APPARBITER_CURL:-/usr/bin/curl}"
G_OSASCRIPT="${APPARBITER_OSASCRIPT:-/usr/bin/osascript}"
G_OPEN="${APPARBITER_OPEN:-open}"
G_TIMEOUT=2

# Три независимых сервиса, замеренные из RU. Остальные кандидаты (ip-api, ifconfig.co,
# ipwho.is, freeipapi, api.country.is) из RU не отвечали — см. docs/plans/2026-12-01-geo-launcher-design.md.

# ---------- страна ----------
# Нераспознанное значение НЕ считаем Россией.
gate_normalize() {
    _n_v=$(printf '%s' "$1" | tr -d '\r\n' | sed 's/^[[:space:]]*//; s/[[:space:]]*$//')
    if [ -z "$_n_v" ]; then
        printf ''
        return 0
    fi
    _n_lower=$(printf '%s' "$_n_v" | tr '[:upper:]' '[:lower:]')
    case "$_n_lower" in
        russia|'russian federation')
            printf 'RU'
            return 0
            ;;
    esac
    printf '%s' "$_n_v" | tr '[:lower:]' '[:upper:]'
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

    _p_body=$("$G_CURL" -4 -s --max-time "$G_TIMEOUT" "$_p_url" 2>/dev/null) || _p_body=''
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
            _p_parsed=$("$G_OSASCRIPT" -l JavaScript -e 'function run(argv){try{var o=JSON.parse(argv[0]);return String(o.country||"")+"\n"+String(o.ip||"");}catch(e){return "";}}' "$_p_body" 2>/dev/null) || _p_parsed=''
            if [ -n "$_p_parsed" ]; then
                G_COUNTRY=$(gate_normalize "$(printf '%s\n' "$_p_parsed" | sed -n '1p')")
                G_IP=$(printf '%s\n' "$_p_parsed" | sed -n '2p')
            else
                # Текстовый fallback, если JXA недоступен или не разобрал ответ.
                G_COUNTRY=$(gate_normalize "$(printf '%s' "$_p_body" | sed -n 's/.*"country"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' | sed -n '1p')")
                G_IP=$(printf '%s' "$_p_body" | sed -n 's/.*"ip"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' | sed -n '1p')
            fi
            ;;
        text)
            G_COUNTRY=$(gate_normalize "$_p_body")
            ;;
    esac
    return 0
}

# ---------- матрица вердиктов (семантика как в geo-launcher) ----------
gate_verdict() {
    _v_n=0
    _v_ru=0
    for _v_c in "$1" "$2" "$3"; do
        if [ -n "$_v_c" ]; then
            _v_n=$((_v_n + 1))
            if [ "$_v_c" = 'RU' ]; then
                _v_ru=$((_v_ru + 1))
            fi
        fi
    done
    if [ "$_v_n" -eq 0 ]; then
        printf 'noanswer'
    elif [ "$_v_ru" -eq "$_v_n" ]; then
        printf 'ru'
    elif [ "$_v_ru" -eq 0 ]; then
        printf 'nonru'
    else
        printf 'mixed'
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
# Плоский построчный формат: id|label|bundleid|path. Пустые строки и '#' игнорируются.
gate_config_lookup() {
    G_LABEL="$1"
    G_BUNDLEID=''
    G_PATH=''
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
        _c_rest=${_c_line#*|}
        G_LABEL=${_c_rest%%|*}
        _c_rest=${_c_rest#*|}
        G_BUNDLEID=${_c_rest%%|*}
        G_PATH=${_c_rest#*|}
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
    _l_name=$(basename "$2" .app)
    "$G_OPEN" -a "$_l_name" 2>/dev/null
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

    gate_probe 'cf';     _m_cf=$G_COUNTRY;     _m_cf_ip=$G_IP
    gate_probe 'ipapi';  _m_ipapi=$G_COUNTRY;  _m_ipapi_ip=$G_IP
    gate_probe 'ipinfo'; _m_ipinfo=$G_COUNTRY; _m_ipinfo_ip=$G_IP

    _m_verdict=$(gate_verdict "$_m_cf" "$_m_ipapi" "$_m_ipinfo")
    _m_svc=$(gate_format_services "$_m_cf" "$_m_ipapi" "$_m_ipinfo")
    _m_details=$(gate_service_details "$_m_cf" "$_m_ipapi" "$_m_ipinfo" "$_m_cf_ip" "$_m_ipapi_ip" "$_m_ipinfo_ip")

    _m_launch=0
    _m_action='cancel'
    _m_extra=''
    _m_fail=''

    case "$_m_verdict" in
        ru)
            gate_dialog "Регион RU — запускаю $G_LABEL.

$_m_details

Окно закроется через 3 секунды." 'Запустить' 'Запустить' 3 note >/dev/null
            _m_launch=1
            _m_action='launch'
            ;;
        nonru)
            _m_ans=$(gate_dialog "Выходной IP НЕ в России — вероятно, VPN на роутере включён.

$_m_details

Запуск '$G_LABEL' заблокирован.
Выключите VPN на роутере и попробуйте снова.

Всё равно запустить $G_LABEL?" 'Отмена|Всё равно запустить' 'Отмена' 0 stop)
            if [ "$(gate_dialog_button "$_m_ans")" = 'Всё равно запустить' ]; then
                _m_launch=1
                _m_action='override'
            fi
            ;;
        mixed)
            _m_ans=$(gate_dialog "Сервисы проверки гео-IP вернули разные страны.

$_m_details

Перед запуском '$G_LABEL' проверьте вручную, что VPN на роутере выключен.

Проверено: VPN выключен — запустить $G_LABEL?" 'Отмена|Запустить' 'Отмена' 0 caution)
            if [ "$(gate_dialog_button "$_m_ans")" = 'Запустить' ]; then
                _m_launch=1
                _m_action='manual'
            fi
            ;;
        noanswer)
            _m_ans=$(gate_dialog "Нет ответа от сервисов проверки гео-IP.

$_m_details

Перед запуском '$G_LABEL' проверьте вручную, что VPN на роутере выключен.

Проверено: VPN выключен — запустить $G_LABEL?" 'Отмена|Запустить' 'Отмена' 0 caution)
            if [ "$(gate_dialog_button "$_m_ans")" = 'Запустить' ]; then
                _m_launch=1
                _m_action='manual'
            fi
            ;;
    esac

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
