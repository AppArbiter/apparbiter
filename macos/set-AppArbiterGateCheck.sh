#!/bin/sh
# set-AppArbiterGateCheck.sh — настройка проверок ярлыка Gate на macOS.
# POSIX sh, UTF-8 без BOM: тот же движок, что у AppArbiterGate.sh.
#
# Использование:
#   sh set-AppArbiterGateCheck.sh                 # список id и их проверок
#   sh set-AppArbiterGateCheck.sh <id>            # показать проверки записи
#   sh set-AppArbiterGateCheck.sh <id> [опции]    # изменить проверки
#
# Опции:
#   --country allow|deny|off   направление проверки страны (off — не проверять)
#   --code RU                  код страны ISO 3166-1 alpha-2
#   --host off|tcp|ping|http   способ проверки хоста (off — не проверять)
#   --host-name <имя|IP>       хост для проверки
#   --host-port 443            порт (tcp и http по умолчанию)
#   --host-url <url>           URL для http (пусто — http://host:port/)
#   --host-expect up|down      ожидаемое состояние хоста
#   --host-timeout 3           таймаут проверки, секунды
#   --on-fail block|warn|allow что делать при провале
#
# Пример: VPN на роутере даёт NL, хотим пускать только при NL:
#   sh set-AppArbiterGateCheck.sh 1c --country deny --code RU
#   sh set-AppArbiterGateCheck.sh corp --host tcp --host-name corp.local --host-port 443 --host-expect up

G_DATA_DIR="${APPARBITER_DATA_DIR:-$HOME/Library/Application Support/AppArbiter}"
G_CONF="${APPARBITER_CONF:-$G_DATA_DIR/launchers.conf}"

usage() {
    awk 'NR > 1 { if ($0 !~ /^#/) exit; print }' "$0" | sed 's/^# \{0,1\}//'
}

fail() {
    printf '%s\n' "$1" >&2
    exit 1
}

# Недопустимый символ в текстовом поле launchers.conf (находка 58): | или перевод строки.
bad_field() {
    case "$1" in
        *'|'*) return 0 ;;
    esac
    _bf_nl='
'
    case "$1" in
        *"$_bf_nl"*) return 0 ;;
    esac
    _bf_cr=$(printf '\r')
    case "$1" in
        *"$_bf_cr"*) return 0 ;;
    esac
    return 1
}

fail_field() {
    printf 'Недопустимое значение поля (символ | или перевод строки): %s\n' "$1" >&2
    exit 2
}

fail_value() {
    printf 'Недопустимое значение: %s\n' "$1" >&2
    exit 2
}

# Целое в диапазоне [min, max] (находка 61: мусорный порт ломал nc и давал fail-open).
int_in_range() {
    case "$1" in
        ''|*[!0-9]*) return 1 ;;
    esac
    [ "${#1}" -le 5 ] || return 1
    [ "$1" -ge "$2" ] && [ "$1" -le "$3" ]
}

conf_read_all() {
    if [ ! -f "$G_CONF" ]; then
        fail "Не найден конфиг лаунчеров: $G_CONF
Сначала создайте обёртки: sh install-AppArbiterGate.sh"
    fi
}

# describe_checks <country_en> <mode> <code> <host_en> <method> <host> <port> <expect> <onfail>
describe_checks() {
    if [ "$1" = '1' ]; then
        _d_c="страна = $3"
        if [ "$2" = 'deny' ]; then _d_c="страна ≠ $3"; fi
    else
        _d_c='страна не проверяется'
    fi
    if [ "$4" = '1' ]; then
        _d_h="хост $5 $6:$7 — ожидается $8"
        _d_body="$_d_c; $_d_h"
    else
        _d_body="$_d_c; хост не проверяется"
    fi
    printf '%s; onFail=%s' "$_d_body" "$9"
}

show_one() {
    _s_found=0
    while IFS= read -r _s_line || [ -n "$_s_line" ]; do
        case "$_s_line" in ''|'#'*) continue ;; esac
        _s_id=${_s_line%%|*}
        [ "$_s_id" = "$1" ] || continue
        IFS='|' read -r _i_id _i_label _i_bid _i_path _i_cen _i_cmode _i_ccode _i_hen _i_hm _i_hh _i_hp _i_hu _i_he _i_ht _i_of <<EOF
$_s_line
EOF
        [ -n "$_i_cen" ] || _i_cen=1
        [ -n "$_i_cmode" ] || _i_cmode=allow
        [ -n "$_i_ccode" ] || _i_ccode=RU
        [ -n "$_i_hen" ] || _i_hen=0
        [ -n "$_i_hm" ] || _i_hm=tcp
        [ -n "$_i_hp" ] || _i_hp=443
        [ -n "$_i_he" ] || _i_he=up
        [ -n "$_i_ht" ] || _i_ht=3
        [ -n "$_i_of" ] || _i_of=warn
        printf '%s (%s, %s)\n  %s\n' "$_i_label" "$_i_id" "$_i_path" "$(describe_checks "$_i_cen" "$_i_cmode" "$_i_ccode" "$_i_hen" "$_i_hm" "$_i_hh" "$_i_hp" "$_i_he" "$_i_of")"
        _s_found=1
        break
    done < "$G_CONF"
    [ "$_s_found" = '1' ] || fail "Запись '$1' не найдена в $G_CONF"
}

list_all() {
    printf 'Конфиг: %s\n' "$G_CONF"
    while IFS= read -r _l_line || [ -n "$_l_line" ]; do
        case "$_l_line" in ''|'#'*) continue ;; esac
        _l_id=${_l_line%%|*}
        printf '  %s\n' "$_l_id"
    done < "$G_CONF"
    printf '\nПодробнее: sh %s <id>\n' "$0"
}

apply_one() {
    _a_id=$1
    shift
    _a_found=0
    : > "$G_CONF.tmp"
    while IFS= read -r _a_line || [ -n "$_a_line" ]; do
        case "$_a_line" in
            ''|'#'*)
                printf '%s\n' "$_a_line" >> "$G_CONF.tmp"
                continue
                ;;
        esac
        _a_lid=${_a_line%%|*}
        if [ "$_a_lid" != "$_a_id" ]; then
            printf '%s\n' "$_a_line" >> "$G_CONF.tmp"
            continue
        fi
        IFS='|' read -r _b_id _b_label _b_bid _b_path _b_cen _b_cmode _b_ccode _b_hen _b_hm _b_hh _b_hp _b_hu _b_he _b_ht _b_of <<EOF
$_a_line
EOF
        [ -n "$_b_cen" ] || _b_cen=1
        [ -n "$_b_cmode" ] || _b_cmode=allow
        [ -n "$_b_ccode" ] || _b_ccode=RU
        [ -n "$_b_hen" ] || _b_hen=0
        [ -n "$_b_hm" ] || _b_hm=tcp
        [ -n "$_b_hp" ] || _b_hp=443
        [ -n "$_b_he" ] || _b_he=up
        [ -n "$_b_ht" ] || _b_ht=3
        [ -n "$_b_of" ] || _b_of=warn

        while [ $# -gt 0 ]; do
            case "$1" in
                --country)
                    case "$2" in
                        allow) _b_cen=1; _b_cmode=allow ;;
                        deny)  _b_cen=1; _b_cmode=deny ;;
                        off)   _b_cen=0 ;;
                        *) fail "Недопустимое значение --country: $2 (allow|deny|off)" ;;
                    esac
                    shift 2
                    ;;
                --code)
                    printf '%s' "$2" | grep -Eq '^[A-Za-z]{2}$' || fail "Код страны — две буквы ISO 3166-1 alpha-2: $2"
                    _b_ccode=$(printf '%s' "$2" | tr '[:lower:]' '[:upper:]')
                    shift 2
                    ;;
                --host)
                    case "$2" in
                        off)   _b_hen=0 ;;
                        tcp|ping|http) _b_hen=1; _b_hm=$2 ;;
                        *) fail "Недопустимое значение --host: $2 (off|tcp|ping|http)" ;;
                    esac
                    shift 2
                    ;;
                --host-name)
                    if bad_field "$2"; then fail_field "--host-name"; fi
                    _b_hh=$2; shift 2 ;;
                --host-port)
                    if bad_field "$2"; then fail_field "--host-port"; fi
                    int_in_range "$2" 1 65535 || fail_value "--host-port: $2 (нужно 1..65535)"
                    _b_hp=$2; shift 2 ;;
                --host-url)
                    if bad_field "$2"; then fail_field "--host-url"; fi
                    _b_hu=$2; shift 2 ;;
                --host-expect)
                    case "$2" in up|down) _b_he=$2 ;; *) fail "Недопустимое значение --host-expect: $2 (up|down)" ;; esac
                    shift 2
                    ;;
                --host-timeout)
                    if bad_field "$2"; then fail_field "--host-timeout"; fi
                    int_in_range "$2" 1 30 || fail_value "--host-timeout: $2 (нужно 1..30)"
                    _b_ht=$2; shift 2 ;;
                --on-fail)
                    case "$2" in block|warn|allow) _b_of=$2 ;; *) fail "Недопустимое значение --on-fail: $2 (block|warn|allow)" ;; esac
                    shift 2
                    ;;
                *) fail "Неизвестная опция: $1" ;;
            esac
        done

        if [ "$_b_cen" = '1' ] && [ -z "$_b_ccode" ]; then fail 'Для проверки страны нужен --code'; fi
        if [ "$_b_hen" = '1' ] && [ -z "$_b_hh" ]; then fail 'Для проверки хоста нужен --host-name'; fi

        printf '%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s\n' \
            "$_b_id" "$_b_label" "$_b_bid" "$_b_path" \
            "$_b_cen" "$_b_cmode" "$_b_ccode" "$_b_hen" "$_b_hm" "$_b_hh" "$_b_hp" "$_b_hu" "$_b_he" "$_b_ht" "$_b_of" >> "$G_CONF.tmp"
        _a_found=1
    done < "$G_CONF"

    if [ "$_a_found" != '1' ]; then
        rm -f "$G_CONF.tmp"
        fail "Запись '$_a_id' не найдена в $G_CONF"
    fi
    mv "$G_CONF.tmp" "$G_CONF"
    printf 'Сохранено.\n'
    show_one "$_a_id"
}

case "${1:-}" in
    '-h'|'--help') usage; exit 0 ;;
esac
conf_read_all
case "${1:-}" in
    '') list_all; exit 0 ;;
esac

_id=$1
shift
if [ $# -eq 0 ]; then
    show_one "$_id"
    exit 0
fi
apply_one "$_id" "$@"