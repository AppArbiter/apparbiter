#!/bin/sh
# check-cli-test.sh — харнесс set-AppArbiterGateCheck.sh (настройка проверок ярлыка).
# Запускается на Linux и macOS: файлы и переменные окружения, без GUI и сети.

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
CLI="$ROOT/macos/set-AppArbiterGateCheck.sh"
PASS=0
FAIL=0

ok()  { PASS=$((PASS + 1)); printf '  ok   %s\n' "$1"; }
bad() { FAIL=$((FAIL + 1)); printf '  FAIL %s\n' "$1"; }
assert_eq() {
    if [ "$2" = "$3" ]; then ok "$1"; else bad "$1 — ожидалось [$3], получено [$2]"; fi
}
assert_contains() {
    case "$2" in *"$3"*) ok "$1" ;; *) bad "$1 — нет [$3] в [$2]" ;; esac
}

WORK=$(mktemp -d "${TMPDIR:-/tmp}/apparbiter-check.XXXXXX") || {
    printf 'не удалось создать временный каталог\n' >&2
    exit 1
}
trap 'rm -rf "$WORK"' EXIT INT TERM
CONF="$WORK/launchers.conf"

printf 'ngate|CryptoPro NGate|ru.cryptopro.ngate|/Applications/NGate.app\n' > "$CONF"
printf 'corp|Корп||/Applications/Corp.app|1|allow|RU|0|tcp||443||up|3|block\n' >> "$CONF"

run() { APPARBITER_CONF="$CONF" APPARBITER_DATA_DIR="$WORK" sh "$CLI" "$@"; }

printf 'Список записей:\n'
out=$(run)
assert_contains 'список содержит ngate' "$out" 'ngate'
assert_contains 'список содержит corp'  "$out" 'corp'

printf '\nПоказ записи:\n'
out=$(run corp)
assert_contains 'показ: название'      "$out" 'Корп'
assert_contains 'показ: страна = RU'   "$out" 'страна = RU'
assert_contains 'показ: хост не проверяется' "$out" 'хост не проверяется'
assert_contains 'показ: onFail'        "$out" 'onFail=block'

printf '\nПоказ старой записи (находка 60):\n'
out=$(run ngate)
assert_contains 'старая запись: onFail=warn в показе' "$out" 'onFail=warn'
case "$out" in *'onFail=block'*) bad 'старая запись: показ не пишет block' ;; *) ok 'старая запись: показ не пишет block' ;; esac

printf '\nСтрана: направление и код:\n'
out=$(run corp --country deny --code nl)
assert_contains 'deny показывает ≠'    "$out" 'страна ≠ NL'
line=$(grep '^corp|' "$CONF")
assert_eq 'в файле mode=deny'          "$(printf '%s' "$line" | cut -d'|' -f6)" 'deny'
assert_eq 'в файле код NL (в верхнем)' "$(printf '%s' "$line" | cut -d'|' -f7)" 'NL'

printf '\nХост: способ и ожидание:\n'
out=$(run corp --host http --host-name corp.local --host-port 8443 --host-url 'https://corp.local/health' --host-expect down)
assert_contains 'хост в описании'      "$out" 'хост http corp.local:8443'
assert_contains 'ожидание down'        "$out" 'ожидается down'
line=$(grep '^corp|' "$CONF")
assert_eq 'в файле method=http'        "$(printf '%s' "$line" | cut -d'|' -f9)" 'http'
assert_eq 'в файле host'               "$(printf '%s' "$line" | cut -d'|' -f10)" 'corp.local'
assert_eq 'в файле port'               "$(printf '%s' "$line" | cut -d'|' -f11)" '8443'
assert_eq 'в файле expect=down'        "$(printf '%s' "$line" | cut -d'|' -f13)" 'down'

printf '\nonFail и выключение проверок:\n'
run corp --on-fail allow >/dev/null
assert_eq 'onFail=allow в файле'       "$(grep '^corp|' "$CONF" | cut -d'|' -f15)" 'allow'
out=$(run corp --country off --host off)
assert_contains 'страна выключена'     "$out" 'страна не проверяется'
assert_contains 'хост выключен'        "$out" 'хост не проверяется'
assert_eq 'country_en=0'               "$(grep '^corp|' "$CONF" | cut -d'|' -f5)" '0'
assert_eq 'host_en=0'                  "$(grep '^corp|' "$CONF" | cut -d'|' -f8)" '0'

printf '\nСтарая запись из 4 полей:\n'
out=$(run ngate --country allow --code RU)
assert_contains 'старая запись дополнена' "$out" 'страна = RU'
line=$(grep '^ngate|' "$CONF")
assert_eq 'старая запись: 15 полей'    "$(printf '%s' "$line" | awk -F'|' '{print NF}')" '15'
assert_eq 'старая запись: хост выкл'   "$(printf '%s' "$line" | cut -d'|' -f8)" '0'
assert_eq 'старая запись: onFail warn' "$(printf '%s' "$line" | cut -d'|' -f15)" 'warn'

printf '\nОтказы:\n'
before=$(cat "$CONF")
APPA_ERR=$(run corp --code XYZ 2>&1); RC=$?
assert_eq 'код из трёх букв → ошибка' "$RC" '1'
assert_contains 'понятное сообщение'   "$APPA_ERR" 'ISO 3166-1'
assert_eq 'конфиг не изменён'          "$(cat "$CONF")" "$before"
APPA_ERR=$(run nosuch --country deny 2>&1); RC=$?
assert_eq 'неизвестный id → ошибка'    "$RC" '1'
APPA_ERR=$(run ngate --host tcp 2>&1); RC=$?
assert_eq 'tcp без имени хоста → ошибка' "$RC" '1'
APPA_ERR=$(run corp --on-fail maybe 2>&1); RC=$?
assert_eq 'недопустимый onFail → ошибка' "$RC" '1'

printf '\n| и перевод строки в полях (находка 58):\n'
before=$(cat "$CONF")
APPA_ERR=$(run corp --host-url 'http://x|y' 2>&1); RC=$?
assert_eq 'host-url с | → код 2' "$RC" '2'
assert_contains 'понятное сообщение про |' "$APPA_ERR" 'символ |'
assert_eq 'конфиг не изменён (url |)' "$(cat "$CONF")" "$before"
APPA_ERR=$(run corp --host-name 'a|b' 2>&1); RC=$?
assert_eq 'host-name с | → код 2' "$RC" '2'
assert_eq 'конфиг не изменён (name |)' "$(cat "$CONF")" "$before"
APPA_ERR=$(run corp --host-timeout "$(printf '3\n4')" 2>&1); RC=$?
assert_eq 'host-timeout с переводом строки → код 2' "$RC" '2'
assert_eq 'конфиг не изменён (timeout nl)' "$(cat "$CONF")" "$before"

printf '\nСправка до установки и без строк кода (находка 59):\n'
NOCONF="$WORK/no-such.conf"
OUT59=$(APPARBITER_CONF="$NOCONF" APPARBITER_DATA_DIR="$WORK" sh "$CLI" --help 2>&1); RC59=$?
assert_eq '--help без конфига → код 0' "$RC59" '0'
assert_contains 'справка содержит «Использование»' "$OUT59" 'Использование:'
case "$OUT59" in *'G_DATA_DIR='*) bad 'справка без строк кода (G_DATA_DIR=)' ;; *) ok 'справка без строк кода (G_DATA_DIR=)' ;; esac
case "$OUT59" in *'G_CONF='*) bad 'справка без строк кода (G_CONF=)' ;; *) ok 'справка без строк кода (G_CONF=)' ;; esac
OUT59=$(run --help 2>&1); RC59=$?
assert_eq '--help с конфигом → код 0' "$RC59" '0'
assert_contains 'справка с конфигом: «Использование»' "$OUT59" 'Использование:'
case "$OUT59" in *'G_DATA_DIR='*) bad 'справка с конфигом без строк кода' ;; *) ok 'справка с конфигом без строк кода' ;; esac
OUT59=$(APPARBITER_CONF="$NOCONF" APPARBITER_DATA_DIR="$WORK" sh "$CLI" -h 2>&1); RC59=$?
assert_eq '-h без конфига → код 0' "$RC59" '0'

printf '\nПорт и таймаут: диапазоны (находка 61):\n'
before=$(cat "$CONF")
for bad in 'abc' '70000' '0' '-1' '443x'; do
    APPA_ERR=$(run corp --host-port "$bad" 2>&1); RC=$?
    assert_eq "port $bad → код 2" "$RC" '2'
done
assert_eq 'конфиг не изменён (port)' "$(cat "$CONF")" "$before"
for bad in '0' '31' 'abc' '3.5'; do
    APPA_ERR=$(run corp --host-timeout "$bad" 2>&1); RC=$?
    assert_eq "timeout $bad → код 2" "$RC" '2'
done
assert_eq 'конфиг не изменён (timeout)' "$(cat "$CONF")" "$before"
APPA_ERR=$(run corp --host-port 65535 --host-timeout 30 2>&1); RC=$?
assert_eq 'port 65535, timeout 30 → ок' "$RC" '0'
assert_eq 'в файле порт 65535' "$(grep '^corp|' "$CONF" | cut -d'|' -f11)" '65535'
assert_eq 'в файле timeout 30' "$(grep '^corp|' "$CONF" | cut -d'|' -f14)" '30'

printf '\nИТОГ: %s PASS, %s FAIL\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ] || exit 1
exit 0