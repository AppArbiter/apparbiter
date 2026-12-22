#!/bin/sh
# gate-test.sh — харнесс логики AppArbiterGate. Запускается на Linux и на macOS.
# curl/osascript/open подменяются заглушками, поэтому сеть и GUI не нужны.
# Реальные osascript-диалоги, JXA и open проверяются только на macOS-раннере.

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
PASS=0
FAIL=0

ok()   { PASS=$((PASS + 1)); printf '  ok   %s\n' "$1"; }
bad()  { FAIL=$((FAIL + 1)); printf '  FAIL %s\n' "$1"; }
assert_eq() {
    if [ "$2" = "$3" ]; then ok "$1"; else bad "$1 — ожидалось [$3], получено [$2]"; fi
}
assert_true() {
    if [ "$2" = "1" ]; then ok "$1"; else bad "$1"; fi
}

WORK=$(mktemp -d "${TMPDIR:-/tmp}/apparbiter-gate.XXXXXX") || {
    printf 'не удалось создать временный каталог\n' >&2
    exit 1
}
trap 'rm -rf "$WORK"' EXIT INT TERM
STUB="$WORK/bin"
mkdir -p "$STUB" "$WORK/data" "$WORK/logs"

# ---------- заглушки ----------
cat > "$STUB/curl" <<'EOF'
[ -n "${FAKE_CURL_LOG-}" ] && printf '%s\n' "$*" >> "$FAKE_CURL_LOG"
url=''
for a in "$@"; do url=$a; done
case "$url" in
    *cdn-cgi/trace*) v=${FAKE_CF-} ;;
    *ipapi.is*)      v=${FAKE_IPAPI-} ;;
    *ipinfo.io*)     v=${FAKE_IPINFO-} ;;
    *) v='' ;;
esac
[ "$v" = 'FAIL' ] && exit 7
printf '%s' "$v"
EOF

cat > "$STUB/osascript" <<'EOF'
#!/bin/sh
if [ "$1" = '-l' ] && [ "$2" = 'JavaScript' ]; then
    body=''
    for a in "$@"; do body=$a; done
    case "$body" in
        '{'*) ;;
        *) exit 0 ;;
    esac
    c=$(printf '%s' "$body" | sed -n 's/.*"country"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' | sed -n '1p')
    i=$(printf '%s' "$body" | sed -n 's/.*"ip"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' | sed -n '1p')
    printf '%s\n%s\n' "$c" "$i"
    exit 0
fi
script=''
for a in "$@"; do script=$a; done
printf '%s\n' "$script" >> "$STUB_LOG"
printf 'button returned:%s, gave up:false\n' "${FAKE_BUTTON-Отмена}"
EOF

cat > "$STUB/open" <<'EOF'
#!/bin/sh
printf '%s\n' "$*" >> "$STUB_LOG"
[ "${FAKE_OPEN_FAIL-}" = '1' ] && exit 1
if [ "${FAKE_OPEN_FAIL_B-}" = '1' ] && [ "$1" = '-b' ]; then exit 1; fi
if [ "${FAKE_OPEN_FAIL_PATH-}" = '1' ] && [ "$1" != '-b' ] && [ "$1" != '-a' ]; then exit 1; fi
exit 0
EOF
chmod +x "$STUB/curl" "$STUB/osascript" "$STUB/open"

export APPARBITER_GATE_SOURCED=1
export APPARBITER_DATA_DIR="$WORK/data"
export APPARBITER_LOG_DIR="$WORK/logs"
export APPARBITER_CONF="$WORK/data/launchers.conf"
export APPARBITER_CURL="$STUB/curl"
export APPARBITER_OSASCRIPT="$STUB/osascript"
export APPARBITER_OPEN="$STUB/open"
export STUB_LOG="$WORK/calls.log"
export FAKE_CURL_LOG="$WORK/curl-args.log"

. "$ROOT/macos/AppArbiterGate.sh"

printf 'Нормализация страны:\n'
assert_eq 'пусто'            "$(gate_normalize '')" ''
assert_eq 'ISO RU'           "$(gate_normalize 'RU')" 'RU'
assert_eq 'строчные ru'      "$(gate_normalize 'ru')" 'RU'
assert_eq 'Russia'           "$(gate_normalize 'Russia')" 'RU'
assert_eq 'Russian Federation' "$(gate_normalize 'Russian Federation')" 'RU'
assert_eq 'пробелы'          "$(gate_normalize '  ru  ')" 'RU'
assert_eq 'DE не RU'         "$(gate_normalize 'de')" 'DE'
assert_eq 'Poland'           "$(gate_normalize 'Poland')" 'PL'
assert_eq 'Germany'          "$(gate_normalize 'Germany')" 'DE'
assert_eq 'United States'    "$(gate_normalize 'United States')" 'US'
assert_eq 'United Kingdom'   "$(gate_normalize 'United Kingdom')" 'GB'
assert_eq 'South Korea'      "$(gate_normalize 'South Korea')" 'KR'
assert_eq 'пробелы в имени'  "$(gate_normalize '  Costa   Rica  ')" 'CR'
assert_eq 'нераспознанное'   "$(gate_normalize 'Somewhere')" ''
assert_eq 'JSON 429'         "$(gate_normalize '{"status":429,"error":{"title":"Rate limit hit"}}')" ''
assert_eq 'Rate limit'       "$(gate_normalize 'Rate limit exceeded')" ''
assert_eq 'HTML'             "$(gate_normalize '<!DOCTYPE html><html>')" ''
assert_eq 'CRLF срезан'      "$(gate_normalize "$(printf 'RU\r\n')")" 'RU'

printf '\nМатрица вердиктов (gate_verdict_code — её вызывает gate_main):\n'
assert_eq 'все RU'          "$(gate_verdict_code RU RU RU)" 'RU'
assert_eq 'все DE'          "$(gate_verdict_code DE DE DE)" 'DE'
assert_eq 'разнобой'        "$(gate_verdict_code RU DE RU)" 'mixed'
assert_eq 'нет ответов'     "$(gate_verdict_code '' '' '')" 'noanswer'
assert_eq 'один ответ RU'   "$(gate_verdict_code RU '' '')" 'RU'
assert_eq 'один ответ DE'   "$(gate_verdict_code '' DE '')" 'DE'
assert_eq 'RU и DE'         "$(gate_verdict_code RU '' DE)" 'mixed'
assert_eq 'DE и PL'         "$(gate_verdict_code DE PL '')" 'mixed'
assert_true 'gate_main использует gate_verdict_code' "$(grep -q '_m_verdict=$(gate_verdict_code' "$ROOT/macos/AppArbiterGate.sh" && echo 1 || echo 0)"
assert_true 'мёртвая gate_verdict удалена' "$(grep -q '^gate_verdict()' "$ROOT/macos/AppArbiterGate.sh" && echo 0 || echo 1)"

printf '\nФормат строки сервисов:\n'
assert_eq 'все ответили'  "$(gate_format_services RU RU RU)" 'cf:RU|ipapi:RU|ipinfo:RU'
assert_eq 'нет ответов'   "$(gate_format_services '' '' '')" 'cf:none|ipapi:none|ipinfo:none'
assert_eq 'частично'      "$(gate_format_services RU '' DE)" 'cf:RU|ipapi:none|ipinfo:DE'

printf '\nДетали для диалога:\n'
D=$(gate_service_details RU RU RU 1.2.3.4 5.6.7.8 9.9.9.9)
case $D in *'cf: RU (IP 1.2.3.4)'*) ok 'IP подставлен' ;; *) bad 'IP подставлен' ;; esac
D=$(gate_service_details '' '' '' '' '' '')
case $D in *'cf: нет ответа'*'ipapi: нет ответа'*'ipinfo: нет ответа'*) ok 'нет ответа x3' ;; *) bad 'нет ответа x3' ;; esac

printf '\nКонфиг launchers.conf:\n'
cat > "$APPARBITER_CONF" <<'EOF'
# комментарий
ngate|CryptoPro NGate|ru.cryptopro.ngate|/Applications/NGate.app

iva|IVA Connect|com.iva.connect|/Applications/IVA Connect.app
EOF
gate_config_lookup 'ngate'
assert_eq 'label'    "$G_LABEL" 'CryptoPro NGate'
assert_eq 'bundleid' "$G_BUNDLEID" 'ru.cryptopro.ngate'
assert_eq 'path'     "$G_PATH" '/Applications/NGate.app'
gate_config_lookup 'iva'
assert_eq 'пробел в пути' "$G_PATH" '/Applications/IVA Connect.app'
if gate_config_lookup 'citrix'; then bad 'citrix не должен находиться'; else ok 'citrix отсутствует'; fi
if gate_config_lookup 'ngate'; then ok 'комментарий и пустая строка пропущены'; else bad 'чтение конфига'; fi

printf '\nЭкранирование AppleScript:\n'
assert_eq 'кавычка'      "$(gate_as_escape 'скажи "да"')" 'скажи \"да\"'
assert_eq 'слэш'         "$(gate_as_escape 'a\b')" 'a\\b'
assert_eq 'перевод строки' "$(gate_as_escape "$(printf 'a\nb')")" 'a" & return & "b'

printf '\nРазбор ответа кнопки:\n'
assert_eq 'кнопка'    "$(gate_dialog_button 'button returned:Запустить, gave up:false')" 'Запустить'
assert_eq 'пусто'     "$(gate_dialog_button '')" ''

printf '\nОпрос сервисов (заглушка curl):\n'
FAKE_CF='fl=1
ip=1.2.3.4
loc=RU
colo=DME'
FAKE_IPAPI='{"ip":"1.2.3.4","country":"Russia"}'
FAKE_IPINFO='RU'
export FAKE_CF FAKE_IPAPI FAKE_IPINFO
gate_probe 'cf'
assert_eq 'cf loc'  "$G_COUNTRY" 'RU'
assert_eq 'cf ip'   "$G_IP" '1.2.3.4'
gate_probe 'ipapi'
assert_eq 'ipapi country' "$G_COUNTRY" 'RU'
gate_probe 'ipinfo'
assert_eq 'ipinfo text'   "$G_COUNTRY" 'RU'

FAKE_CF='loc=DE
ip=5.175.248.115'
FAKE_IPAPI='{"country":"Germany"}'
FAKE_IPINFO='DE'
export FAKE_CF FAKE_IPAPI FAKE_IPINFO
gate_probe 'cf';     C1=$G_COUNTRY
gate_probe 'ipapi';  C2=$G_COUNTRY
gate_probe 'ipinfo'; C3=$G_COUNTRY
assert_eq 'имя страны -> ISO'   "$C2" 'DE'
assert_eq 'не-RU вердикт (код)' "$(gate_verdict_code "$C1" "$C2" "$C3")" 'DE'
case "$(sed -n '1p' "$FAKE_CURL_LOG")" in
    *' -f '*) ok 'curl: -f (HTTP-ошибка — ошибка)' ;; *) bad 'curl: -f' ;;
esac
case "$(sed -n '1p' "$FAKE_CURL_LOG")" in
    '-q '*|*' -q '*) ok 'curl: -q (игнор .curlrc)' ;; *) bad 'curl: -q' ;;
esac
case "$(sed -n '1p' "$FAKE_CURL_LOG")" in
    *'--noproxy'*) ok 'curl: --noproxy' ;; *) bad 'curl: --noproxy' ;;
esac

FAKE_CF='FAIL'; FAKE_IPAPI='FAIL'; FAKE_IPINFO='FAIL'
export FAKE_CF FAKE_IPAPI FAKE_IPINFO
gate_probe 'cf';     C1=$G_COUNTRY
gate_probe 'ipapi';  C2=$G_COUNTRY
gate_probe 'ipinfo'; C3=$G_COUNTRY
assert_eq 'таймаут → noanswer' "$(gate_verdict_code "$C1" "$C2" "$C3")" 'noanswer'

FAKE_CF='FAIL'; FAKE_IPAPI='FAIL'
FAKE_IPINFO='{"status":429,"error":{"title":"Rate limit hit"}}'
export FAKE_CF FAKE_IPAPI FAKE_IPINFO
gate_probe 'ipinfo'
assert_eq 'тело 429 (ipinfo) — не страна' "$G_COUNTRY" ''

printf '\nЛог: формат и отсутствие BOM:\n'
rm -f "$APPARBITER_LOG_DIR/launcher.log"
gate_log 'ngate' 'ru' 'cf:RU|ipapi:RU|ipinfo:RU' 'launch' ''
LINE=$(sed -n '1p' "$APPARBITER_LOG_DIR/launcher.log")
case $LINE in '[launcher] '*) ok 'префикс [launcher]' ;; *) bad 'префикс [launcher]' ;; esac
case $LINE in *' app=ngate verdict=ru services=cf:RU|ipapi:RU|ipinfo:RU action=launch') ok 'поля по порядку' ;; *) bad 'поля по порядку' ;; esac
assert_true 'дата YYYY-MM-DD HH:MM:SS' "$(printf '%s' "$LINE" | grep -qE '^\[launcher\] [0-9]{4}-[0-9]{2}-[0-9]{2} [0-9]{2}:[0-9]{2}:[0-9]{2} ' && echo 1 || echo 0)"
assert_true 'без BOM' "$(head -c 3 "$APPARBITER_LOG_DIR/launcher.log" | od -An -tx1 | grep -q 'ef bb bf' && echo 0 || echo 1)"
assert_true 'monitor.log не создан' "$([ -f "$APPARBITER_LOG_DIR/monitor.log" ] && echo 0 || echo 1)"
assert_true 'stats.log не создан'   "$([ -f "$APPARBITER_LOG_DIR/stats.log" ] && echo 0 || echo 1)"
gate_log 'ngate' 'nonru' 'cf:DE|ipapi:DE|ipinfo:DE' 'override' 'reason="тест"'
assert_true 'extra дописан' "$(sed -n '2p' "$APPARBITER_LOG_DIR/launcher.log" | grep -q 'reason="тест"$' && echo 1 || echo 0)"

printf '\nСквозной поток gate_main:\n'
mkdir -p "$WORK/Applications/NGate.app"
cat > "$APPARBITER_CONF" <<EOF
ngate|CryptoPro NGate|ru.cryptopro.ngate|$WORK/Applications/NGate.app
EOF
FAKE_CF='loc=RU
ip=1.2.3.4'
FAKE_IPAPI='{"country":"Russia","ip":"1.2.3.4"}'
FAKE_IPINFO='RU'
FAKE_BUTTON='Запустить'
export FAKE_CF FAKE_IPAPI FAKE_IPINFO FAKE_BUTTON
rm -f "$APPARBITER_LOG_DIR/launcher.log" "$STUB_LOG"
gate_main 'ngate'
assert_eq 'ru → launch' "$(sed -n 's/.*action=\([a-z]*\).*/\1/p' "$APPARBITER_LOG_DIR/launcher.log")" 'launch'
assert_true 'open -b вызван' "$(grep -q -- '-b ru.cryptopro.ngate' "$STUB_LOG" && echo 1 || echo 0)"
assert_true 'диалог с 5 с'  "$(grep -q 'giving up after 5' "$STUB_LOG" && echo 1 || echo 0)"
assert_true 'успех: кнопка «Запустить» и она по умолчанию' "$(grep -q 'buttons {"Запустить"} default button "Запустить"' "$STUB_LOG" && echo 1 || echo 0)"
assert_true 'успех: кнопки OK в окне успеха нет' "$(grep -q 'buttons {"OK"}' "$STUB_LOG" && echo 0 || echo 1)"

FAKE_CF='loc=DE'; FAKE_IPAPI='{"country":"DE"}'; FAKE_IPINFO='DE'
FAKE_BUTTON='Отмена'
export FAKE_CF FAKE_IPAPI FAKE_IPINFO FAKE_BUTTON
rm -f "$APPARBITER_LOG_DIR/launcher.log" "$STUB_LOG"
gate_main 'ngate'
assert_eq 'nonru + отмена → cancel' "$(sed -n 's/.*action=\([a-z]*\).*/\1/p' "$APPARBITER_LOG_DIR/launcher.log")" 'cancel'
assert_true 'при отмене open не вызван' "$([ -f "$STUB_LOG" ] && grep -q -- '-b ' "$STUB_LOG" && echo 0 || echo 1)"

FAKE_BUTTON='Всё равно запустить'
export FAKE_BUTTON
rm -f "$APPARBITER_LOG_DIR/launcher.log" "$STUB_LOG"
gate_main 'ngate'
assert_eq 'nonru + согласие → override' "$(sed -n 's/.*action=\([a-z]*\).*/\1/p' "$APPARBITER_LOG_DIR/launcher.log")" 'override'

FAKE_CF='FAIL'; FAKE_IPAPI='FAIL'; FAKE_IPINFO='FAIL'
FAKE_BUTTON='Всё равно запустить'
export FAKE_CF FAKE_IPAPI FAKE_IPINFO FAKE_BUTTON
rm -f "$APPARBITER_LOG_DIR/launcher.log" "$STUB_LOG"
gate_main 'ngate'
assert_eq 'noanswer + согласие → manual' "$(sed -n 's/.*action=\([a-z]*\).*/\1/p' "$APPARBITER_LOG_DIR/launcher.log")" 'manual'
assert_true 'текст ручной проверки' "$(grep -q 'Нет ответа от сервисов проверки гео-IP' "$STUB_LOG" && echo 1 || echo 0)"

FAKE_CF='loc=RU'; FAKE_IPAPI='{"country":"DE"}'; FAKE_IPINFO='RU'
FAKE_BUTTON='Всё равно запустить'
export FAKE_CF FAKE_IPAPI FAKE_IPINFO FAKE_BUTTON
rm -f "$APPARBITER_LOG_DIR/launcher.log" "$STUB_LOG"
gate_main 'ngate'
assert_eq 'mixed + согласие → manual' "$(sed -n 's/.*action=\([a-z]*\).*/\1/p' "$APPARBITER_LOG_DIR/launcher.log")" 'manual'
assert_true 'текст разнобоя' "$(grep -q 'вернули разные страны' "$STUB_LOG" && echo 1 || echo 0)"

FAKE_CF='loc=RU'; FAKE_IPAPI='{"country":"Russia"}'; FAKE_IPINFO='RU'
FAKE_OPEN_FAIL=1
export FAKE_CF FAKE_IPAPI FAKE_IPINFO FAKE_OPEN_FAIL
rm -f "$APPARBITER_LOG_DIR/launcher.log" "$STUB_LOG"
gate_main 'ngate'
assert_eq 'сбой запуска → error' "$(sed -n 's/.*action=\([a-z]*\).*/\1/p' "$APPARBITER_LOG_DIR/launcher.log")" 'error'
unset FAKE_OPEN_FAIL

rm -f "$APPARBITER_LOG_DIR/launcher.log"
gate_main 'nosuchapp'
assert_eq 'нет записи → error' "$(sed -n 's/.*action=\([a-z]*\).*/\1/p' "$APPARBITER_LOG_DIR/launcher.log")" 'error'

cat > "$APPARBITER_CONF" <<EOF
ngate|CryptoPro NGate|ru.cryptopro.ngate|$WORK/Applications/НетТакого.app
EOF
rm -f "$APPARBITER_LOG_DIR/launcher.log"
gate_main 'ngate'
assert_eq 'нет приложения → noexe' "$(sed -n 's/.*action=\([a-z]*\).*/\1/p' "$APPARBITER_LOG_DIR/launcher.log")" 'noexe'

printf '\nПроверки страны и хоста (1.15.0):\n'
assert_eq 'вердикт: одна страна'      "$(gate_verdict_code 'RU' 'RU' '')" 'RU'
assert_eq 'вердикт: разные страны'    "$(gate_verdict_code 'RU' 'NL' '')" 'mixed'
assert_eq 'вердикт: ни одного ответа' "$(gate_verdict_code '' '' '')" 'noanswer'
assert_eq 'вердикт: два из трёх'      "$(gate_verdict_code 'NL' 'NL' '')" 'NL'

assert_eq 'allow: страна совпала'        "$(gate_country_decision 'RU' 'allow' 'RU')" 'ok'
assert_eq 'allow: страна другая'         "$(gate_country_decision 'NL' 'allow' 'RU')" 'fail'
assert_eq 'deny: страна совпала'         "$(gate_country_decision 'RU' 'deny' 'RU')" 'fail'
assert_eq 'deny: страна другая'          "$(gate_country_decision 'NL' 'deny' 'RU')" 'ok'
assert_eq 'mixed всегда unknown'         "$(gate_country_decision 'mixed' 'allow' 'RU')" 'unknown'
assert_eq 'noanswer всегда unknown'      "$(gate_country_decision 'noanswer' 'deny' 'RU')" 'unknown'

assert_eq 'хост: up при ожидании up'     "$(gate_host_decision 'up' 'up')" 'ok'
assert_eq 'хост: up при ожидании down'   "$(gate_host_decision 'up' 'down')" 'fail'
assert_eq 'хост: down при ожидании down' "$(gate_host_decision 'down' 'down')" 'ok'
assert_eq 'хост: down при ожидании up'   "$(gate_host_decision 'down' 'up')" 'fail'

# конфиг: полные 15 полей
G_CONF="$WORK/data/full.conf"
printf 'corp|Корп||/Applications/Corp.app|1|deny|NL|1|http|corp.local|8443|https://corp.local/health|down|4|warn\n' > "$G_CONF"
gate_config_lookup 'corp' >/dev/null
assert_eq 'конфиг: страна включена'    "$G_C_EN" '1'
assert_eq 'конфиг: направление deny'   "$G_C_MODE" 'deny'
assert_eq 'конфиг: код NL'             "$G_C_CODE" 'NL'
assert_eq 'конфиг: хост включён'       "$G_H_EN" '1'
assert_eq 'конфиг: способ http'        "$G_H_METHOD" 'http'
assert_eq 'конфиг: хост и порт'        "$G_H_HOST:$G_H_PORT" 'corp.local:8443'
assert_eq 'конфиг: url'                "$G_H_URL" 'https://corp.local/health'
assert_eq 'конфиг: ожидание down'      "$G_H_EXPECT" 'down'
assert_eq 'конфиг: таймаут 4'          "$G_H_TIMEOUT" '4'
assert_eq 'конфиг: onFail warn'        "$G_ONFAIL" 'warn'

# конфиг: старый формат из 4 полей — значения по умолчанию
G_CONF="$WORK/data/legacy.conf"
printf 'old|Старая||/Applications/Old.app\n' > "$G_CONF"
gate_config_lookup 'old' >/dev/null
assert_eq 'старый формат: страна RU'   "$G_C_CODE" 'RU'
assert_eq 'старый формат: allow'       "$G_C_MODE" 'allow'
assert_eq 'старый формат: хост выкл'   "$G_H_EN" '0'
assert_eq 'старый формат: onFail warn (как раньше)' "$G_ONFAIL" 'warn'

# конфиг: мусор в полях не ломает проверки
G_CONF="$WORK/data/junk.conf"
printf 'j|J||/Applications/J.app|1|what|RU|1|dig|h|1||?|x|??|???\n' > "$G_CONF"
gate_config_lookup 'j' >/dev/null
assert_eq 'мусор: режим откатился к allow' "$G_C_MODE" 'allow'
assert_eq 'мусор: способ откатился к tcp'  "$G_H_METHOD" 'tcp'
assert_eq 'мусор: ожидание откатилось к up' "$G_H_EXPECT" 'up'
assert_eq 'мусор: onFail откатился к warn' "$G_ONFAIL" 'warn'
assert_eq 'мусор: таймаут откатился к 3' "$G_H_TIMEOUT" '3'
G_CONF="$WORK/data/junkport.conf"
printf 'jp|JP||/Applications/JP.app|1|allow|RU|1|tcp|h|abc||up|0|warn\n' > "$G_CONF"
gate_config_lookup 'jp' >/dev/null
assert_eq 'мусор: порт откатился к 443' "$G_H_PORT" '443'
assert_eq 'мусор: таймаут 0 откатился к 3' "$G_H_TIMEOUT" '3'

# конфиг: повреждённая запись из 16 полей пропускается с предупреждением (находка 58)
G_CONF="$WORK/data/badnf.conf"
printf 'bad|Bad||/Applications/Bad.app|1|allow|RU|0|tcp||443||up|3|block|extra\n' > "$G_CONF"
LOGF58="$APPARBITER_LOG_DIR/launcher.log"
: > "$LOGF58"
if gate_config_lookup 'bad' >/dev/null 2>&1; then RC58='0'; else RC58='1'; fi
assert_eq 'NF=16: запись пропущена' "$RC58" '1'
assert_true 'NF=16: предупреждение в launcher.log' "$(grep -q 'пропущена' "$LOGF58" && echo 1 || echo 0)"

printf '\nОтчёт об успехе показывается всегда (5 с, строки со знаком):\n'
T=$(gate_success_text 'NGate' '1' 'RU' '  cf: RU (IP 1.2.3.4)' '0' '' '' 'up')
case "$T" in *'✔ Проверка страны пройдена: регион RU.'*) ok 'страна: строка со знаком ✔' ;; *) bad 'страна: строка со знаком ✔' ;; esac
case "$T" in *'cf: RU (IP 1.2.3.4)'*) ok 'страна: сервисы' ;; *) bad 'страна: сервисы' ;; esac
case "$T" in *'Запускаю NGate. Окно закроется через 5 секунд.'*) ok 'страна: запуск через 5 с' ;; *) bad 'страна: запуск через 5 с' ;; esac
T=$(gate_success_text 'Happ' '0' '' '' '1' 'ping vpn.example.com' 'down' 'down')
case "$T" in *'✔ Проверка хоста ping vpn.example.com: недоступен (ожидалось — недоступен) — пройдена.'*) ok 'только хост: строка' ;; *) bad "только хост: строка [$T]" ;; esac
case "$T" in *'Запускаю Happ. Окно закроется через 5 секунд.'*) ok 'только хост: запуск' ;; *) bad 'только хост: запуск' ;; esac
T=$(gate_success_text 'NGate' '0' '' '' '1' 'tcp corp.local:443' 'up' 'up')
case "$T" in *'доступен (ожидалось — доступен)'*) ok 'хост: ожидание up' ;; *) bad 'хост: ожидание up' ;; esac
T=$(gate_success_text 'X' '1' 'RU' '  cf: RU' '1' 'tcp c:443' 'up' 'up')
case "$T" in *'✔ Проверка страны пройдена'*'✔ Проверка хоста'*) ok 'обе проверки: обе строки со знаком' ;; *) bad 'обе проверки: обе строки со знаком' ;; esac
T=$(gate_success_text 'X' '0' '' '' '0' '' '' 'up')
case "$T" in *'Проверки не настроены: ни страна, ни хост не проверяются.'*) ok 'без проверок: явно' ;; *) bad 'без проверок: явно' ;; esac
case "$T" in *'Запускаю X. Окно закроется через 5 секунд.'*) ok 'без проверок: запуск' ;; *) bad 'без проверок: запуск' ;; esac

# сквозной: включена только проверка хоста (сторож личного VPN) -> отчёт + 5 с -> запуск
cat > "$STUB/ping" <<'EOF'
#!/bin/sh
exit 0
EOF
chmod +x "$STUB/ping"
G_PING="$STUB/ping"
G_CONF="$WORK/data/guard-only.conf"
printf 'happ|Happ||%s|0|allow|RU|1|ping|corp.local|443||up|1|block\n' "$WORK/Applications/NGate.app" > "$G_CONF"
rm -f "$APPARBITER_LOG_DIR/launcher.log" "$STUB_LOG"
gate_main 'happ'
assert_eq 'только хост: launch' "$(sed -n 's/.*action=\([a-z]*\).*/\1/p' "$APPARBITER_LOG_DIR/launcher.log")" 'launch'
assert_true 'только хост: отчёт показан' "$(grep -q 'Проверка хоста' "$STUB_LOG" && echo 1 || echo 0)"
assert_true 'только хост: окно 5 с' "$(grep -q 'giving up after 5' "$STUB_LOG" && echo 1 || echo 0)"

# сквозной: onFail=allow при провале -> отчёт 5 с со знаком ✘ -> override
FAKE_CF='loc=DE'; FAKE_IPAPI='{"country":"DE"}'; FAKE_IPINFO='DE'
export FAKE_CF FAKE_IPAPI FAKE_IPINFO
G_CONF="$WORK/data/allow-fail.conf"
printf 'ngate|NGate||%s|1|allow|RU|0|tcp||443||up|3|allow\n' "$WORK/Applications/NGate.app" > "$G_CONF"
rm -f "$APPARBITER_LOG_DIR/launcher.log" "$STUB_LOG"
gate_main 'ngate'
assert_eq 'onFail=allow: override' "$(sed -n 's/.*action=\([a-z]*\).*/\1/p' "$APPARBITER_LOG_DIR/launcher.log")" 'override'
assert_true 'onFail=allow: отчёт о провале показан' "$(grep -q 'Проверка не пройдена' "$STUB_LOG" && echo 1 || echo 0)"
assert_true 'onFail=allow: строка провала со знаком ✘' "$(grep -q '✘ Страна выхода: DE' "$STUB_LOG" && echo 1 || echo 0)"
assert_true 'onFail=allow: окно 5 с' "$(grep -q 'giving up after 5' "$STUB_LOG" && echo 1 || echo 0)"
assert_true 'onFail=allow: кнопка «Запустить»' "$(grep -q 'buttons {"Запустить"} default button "Запустить"' "$STUB_LOG" && echo 1 || echo 0)"
assert_true 'onFail=allow: нет «через 3 секунды»' "$(grep -q 'через 3 секунды' "$STUB_LOG" && echo 0 || echo 1)"

# успех страны: отчёт содержит новую строку и 5 с
FAKE_CF='loc=RU'; FAKE_IPAPI='{"country":"Russia"}'; FAKE_IPINFO='RU'
G_CONF="$WORK/data/ok.conf"
printf 'ngate|NGate||%s|1|allow|RU|0|tcp||443||up|3|block\n' "$WORK/Applications/NGate.app" > "$G_CONF"
rm -f "$APPARBITER_LOG_DIR/launcher.log" "$STUB_LOG"
gate_main 'ngate'
assert_eq 'страна ok: launch' "$(sed -n 's/.*action=\([a-z]*\).*/\1/p' "$APPARBITER_LOG_DIR/launcher.log")" 'launch'
assert_true 'страна ok: строка отчёта' "$(grep -q '✔ Проверка страны пройдена' "$STUB_LOG" && echo 1 || echo 0)"
assert_true 'страна ok: окно 5 с' "$(grep -q 'giving up after 5' "$STUB_LOG" && echo 1 || echo 0)"

printf '\nМатрица решений Gate (находка 13):\n'
assert_eq 'обе ok → launch' "$(gate_decide 1 RU allow RU 1 up up block)" 'launch'
assert_eq 'DE + allow RU → block' "$(gate_decide 1 DE allow RU 0 '' up block)" 'block'
assert_eq 'noanswer + хост ok → manual' "$(gate_decide 1 noanswer allow RU 1 up up block)" 'manual'
assert_eq 'noanswer + хост провал → block' "$(gate_decide 1 noanswer allow RU 1 down up block)" 'block'
assert_eq 'сторож: noanswer + хост отвечает (ждём down) → block' "$(gate_decide 1 noanswer deny RU 1 up down block)" 'block'
assert_eq 'сторож: noanswer + хост недоступен (ждём down) → manual' "$(gate_decide 1 noanswer deny RU 1 down down block)" 'manual'
assert_eq 'mixed + хост ok → manual' "$(gate_decide 1 mixed allow RU 1 up up block)" 'manual'
assert_eq 'noanswer + хост провал + warn → warn' "$(gate_decide 1 noanswer allow RU 1 down up warn)" 'warn'
assert_eq 'noanswer + хост провал + allow → override' "$(gate_decide 1 noanswer allow RU 1 down up allow)" 'override'
assert_eq 'обе провалены + allow → override' "$(gate_decide 1 DE allow RU 1 down up allow)" 'override'
assert_eq 'только хост, провал + block → block' "$(gate_decide 0 '' allow RU 1 down up block)" 'block'
assert_eq 'только хост, ok → launch' "$(gate_decide 0 '' allow RU 1 up up block)" 'launch'
assert_eq 'проверок нет → launch' "$(gate_decide 0 '' allow RU 0 '' up block)" 'launch'

# сквозной: noanswer + определённый провал хоста + block -> cancel, без вопроса «Всё равно запустить»
cat > "$STUB/ping_down" <<'EOF'
#!/bin/sh
exit 1
EOF
chmod +x "$STUB/ping_down"
G_PING="$STUB/ping_down"
FAKE_CF='FAIL'; FAKE_IPAPI='FAIL'; FAKE_IPINFO='FAIL'
FAKE_BUTTON='Всё равно запустить'
export FAKE_CF FAKE_IPAPI FAKE_IPINFO FAKE_BUTTON
G_CONF="$WORK/data/unknown-hostfail.conf"
printf 'ngate|NGate||%s|1|allow|RU|1|ping|corp.local|443||up|1|block\n' "$WORK/Applications/NGate.app" > "$G_CONF"
rm -f "$APPARBITER_LOG_DIR/launcher.log" "$STUB_LOG"
gate_main 'ngate'
assert_eq 'noanswer + хост провал + block → cancel' "$(sed -n 's/.*action=\([a-z]*\).*/\1/p' "$APPARBITER_LOG_DIR/launcher.log")" 'cancel'
assert_true 'показан блок, а не вопрос («отменён: проверка не пройдена», без «заблокирован»)' "$(grep -q 'Запуск NGate отменён: проверка не пройдена' "$STUB_LOG" && ! grep -q 'заблокирован' "$STUB_LOG" && echo 1 || echo 0)"
assert_true 'нет вопроса «Всё равно запустить»' "$([ -f "$STUB_LOG" ] && grep -q 'Всё равно запустить' "$STUB_LOG" && echo 0 || echo 1)"

printf '\nОтчёт при провале: обе включённые проверки:\n'
FAKE_CF='loc=RU'; FAKE_IPAPI='{"country":"RU"}'; FAKE_IPINFO='RU'
FAKE_BUTTON='OK'
export FAKE_CF FAKE_IPAPI FAKE_IPINFO FAKE_BUTTON
G_CONF="$WORK/data/both-report.conf"
printf 'ngate|NGate||%s|1|allow|RU|1|ping|corp.local|443||up|1|block\n' "$WORK/Applications/NGate.app" > "$G_CONF"
rm -f "$APPARBITER_LOG_DIR/launcher.log" "$STUB_LOG"
gate_main 'ngate'
assert_eq 'страна ok + хост провал + block → cancel' "$(sed -n 's/.*action=\([a-z]*\).*/\1/p' "$APPARBITER_LOG_DIR/launcher.log")" 'cancel'
assert_true 'в отчёте строка о пройденной стране' "$(grep -q 'Проверка страны пройдена: регион RU.' "$STUB_LOG" && echo 1 || echo 0)"
assert_true 'в отчёте строка о провале хоста' "$(grep -q 'Проверка хоста ping corp.local:443: недоступен, ожидалось — доступен.' "$STUB_LOG" && echo 1 || echo 0)"
assert_true 'в отчёте обе строки в одном окне' "$(grep -q 'Проверка страны пройдена' "$STUB_LOG" && grep -q 'Проверка хоста' "$STUB_LOG" && echo 1 || echo 0)"

printf '\nHTTP-проверка хоста (находка 15):\n'
cat > "$STUB/curl_http" <<'EOF'
#!/bin/sh
[ -n "${FAKE_HTTP_LOG-}" ] && printf '%s\n' "$*" >> "$FAKE_HTTP_LOG"
printf '%s' "${FAKE_HTTP_CODE-000}"
exit 0
EOF
chmod +x "$STUB/curl_http"
G_CURL="$STUB/curl_http"
FAKE_HTTP_LOG="$WORK/http-args.log"
export FAKE_HTTP_LOG
export FAKE_HTTP_CODE
FAKE_HTTP_CODE='200'
assert_eq 'http 200, ожидание up → up' "$(gate_host_probe http corp.local 443 https://corp.local/ 2 up)" 'up'
assert_true 'curl с -L (редирект)' "$(grep -q -- ' -L ' "$FAKE_HTTP_LOG" && echo 1 || echo 0)"
assert_true 'curl с --max-redirs 5' "$(grep -q -- '--max-redirs 5' "$FAKE_HTTP_LOG" && echo 1 || echo 0)"
assert_true 'curl с -4' "$(grep -q -- ' -4 ' "$FAKE_HTTP_LOG" && echo 1 || echo 0)"
assert_true 'http-проба: -q первым аргументом (не читать .curlrc)' "$(grep -q -- '^-q ' "$FAKE_HTTP_LOG" && echo 1 || echo 0)"
assert_true 'http-проба: --noproxy (без прокси)' "$(grep -q -- '--noproxy' "$FAKE_HTTP_LOG" && echo 1 || echo 0)"
FAKE_HTTP_CODE='302'
assert_eq 'http 302 (после -L), ожидание up → up' "$(gate_host_probe http corp.local 443 https://corp.local/ 2 up)" 'up'
FAKE_HTTP_CODE='204'
assert_eq 'http 204, ожидание up → up' "$(gate_host_probe http corp.local 443 https://corp.local/ 2 up)" 'up'
FAKE_HTTP_CODE='000'
assert_eq 'http 000, ожидание up → down' "$(gate_host_probe http corp.local 443 https://corp.local/ 2 up)" 'down'
assert_eq 'http 000, ожидание down → down' "$(gate_host_probe http corp.local 443 https://corp.local/ 2 down)" 'down'
FAKE_HTTP_CODE='403'
assert_eq 'http 403, ожидание up → down' "$(gate_host_probe http corp.local 443 https://corp.local/ 2 up)" 'down'
assert_eq 'сторож: http 403, ожидание down → up' "$(gate_host_probe http corp.local 443 https://corp.local/ 2 down)" 'up'
FAKE_HTTP_CODE='401'
assert_eq 'http 401, ожидание up → down' "$(gate_host_probe http corp.local 443 https://corp.local/ 2 up)" 'down'
FAKE_HTTP_CODE='500'
assert_eq 'сторож: http 500, ожидание down → up' "$(gate_host_probe http corp.local 443 https://corp.local/ 2 down)" 'up'

# сквозной: сторож по HTTP — портал отвечает 403 → хост жив → блок (рабочий VPN включён)
FAKE_HTTP_CODE='403'
FAKE_BUTTON='OK'
export FAKE_BUTTON
G_CONF="$WORK/data/http-guard.conf"
printf 'happ2|Happ2||%s|0|allow|RU|1|http|corp.local|443|https://corp.local/health|down|3|block\n' "$WORK/Applications/NGate.app" > "$G_CONF"
rm -f "$APPARBITER_LOG_DIR/launcher.log" "$STUB_LOG"
gate_main 'happ2'
assert_eq 'сторож HTTP: 403 → cancel' "$(sed -n 's/.*action=\([a-z]*\).*/\1/p' "$APPARBITER_LOG_DIR/launcher.log")" 'cancel'
assert_true 'сторож HTTP: окно блокировки («отменён: проверка не пройдена»)' "$(grep -q 'Запуск Happ2 отменён: проверка не пройдена' "$STUB_LOG" && echo 1 || echo 0)"

printf '\nЗапасной запуск по пути из конфига (находка 62):\n'
: > "$STUB_LOG"
FAKE_OPEN_FAIL_B=1
export FAKE_OPEN_FAIL_B
gate_launch 'com.example.app' '/Applications/Corp.app'
unset FAKE_OPEN_FAIL_B
LOG62=$(cat "$STUB_LOG")
assert_true 'запасной запуск: сначала open -b' "$(printf '%s' "$LOG62" | sed -n '1p' | grep -q '^-b ' && echo 1 || echo 0)"
assert_true 'запасной запуск: затем путь из конфига' "$(printf '%s' "$LOG62" | sed -n '2p' | grep -q '^/Applications/Corp.app$' && echo 1 || echo 0)"
assert_true 'запасной запуск: нет open -a по имени' "$(printf '%s' "$LOG62" | grep -q '^-a ' && echo 0 || echo 1)"
: > "$STUB_LOG"
FAKE_OPEN_FAIL_PATH=1
export FAKE_OPEN_FAIL_PATH
gate_launch '' '/Applications/Corp.app'
unset FAKE_OPEN_FAIL_PATH
assert_true 'запасной запуск: имя — только третий уровень' "$(grep -q '^-a Corp$' "$STUB_LOG" && echo 1 || echo 0)"

printf '\nИТОГ: %s PASS, %s FAIL\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ] || exit 1
exit 0
