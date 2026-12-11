#!/bin/sh
# macos-smoke.sh — проверки, которые возможны ТОЛЬКО на macOS.
# На Linux не запускается: JXA, plutil, open, zsh и реальные бандлы отсутствуют.
# Диалоги display dialog здесь не вызываются: они требуют пользовательского
# подтверждения и заблокировали бы раннер.

PASS=0
FAIL=0
ok()  { PASS=$((PASS + 1)); printf '  ok   %s\n' "$1"; }
bad() { FAIL=$((FAIL + 1)); printf '  FAIL %s\n' "$1"; }

if [ "$(uname -s)" != 'Darwin' ]; then
    echo 'macos-smoke: не macOS, пропуск'
    exit 0
fi

printf 'Системные инструменты:\n'
for T in /bin/sh /usr/bin/curl /usr/bin/osascript /usr/bin/plutil /usr/bin/open /bin/zsh /bin/bash; do
    if [ -x "$T" ]; then ok "$T"; else bad "$T отсутствует"; fi
done

printf '\nВерсии shell (bash 3.2 и zsh — целевые):\n'
/bin/bash --version 2>&1 | sed -n '1p'
/bin/zsh --version 2>&1 | sed -n '1p'

printf '\nСинтаксис под zsh и bash 3.2:\n'
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
for F in "$ROOT"/macos/*.sh; do
    N=$(basename "$F")
    if /bin/zsh -n "$F" 2>/dev/null; then ok "zsh -n $N"; else bad "zsh -n $N"; fi
    if /bin/bash -n "$F" 2>/dev/null; then ok "bash -n $N"; else bad "bash -n $N"; fi
done

printf '\nJXA: разбор JSON без jq и python3:\n'
JXA_OUT=$(/usr/bin/osascript -l JavaScript -e 'function run(argv){try{var o=JSON.parse(argv[0]);return String(o.country||"")+"\n"+String(o.ip||"");}catch(e){return "";}}' '{"ip":"1.2.3.4","country":"Russia"}' 2>/dev/null)
JXA_C=$(printf '%s\n' "$JXA_OUT" | sed -n '1p')
JXA_I=$(printf '%s\n' "$JXA_OUT" | sed -n '2p')
if [ "$JXA_C" = 'Russia' ] && [ "$JXA_I" = '1.2.3.4' ]; then
    ok 'JXA вернул country и ip'
else
    bad "JXA: country=[$JXA_C] ip=[$JXA_I]"
fi
JXA_BAD=$(/usr/bin/osascript -l JavaScript -e 'function run(argv){try{var o=JSON.parse(argv[0]);return String(o.country||"");}catch(e){return "";}}' 'не json' 2>/dev/null)
if [ -z "$JXA_BAD" ]; then ok 'JXA на битом JSON вернул пусто'; else bad "JXA на битом JSON: [$JXA_BAD]"; fi

printf '\nplutil: чтение ключа из сгенерированного plist:\n'
TMP=$(mktemp -d "${TMPDIR:-/tmp}/apparbiter-smoke.XXXXXX") || {
    printf 'не удалось создать временный каталог\n' >&2
    exit 1
}
trap 'rm -rf "$TMP"' EXIT INT TERM
cat > "$TMP/Info.plist" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleIdentifier</key>
    <string>com.apparbiter.smoke</string>
    <key>LSUIElement</key>
    <true/>
</dict>
</plist>
EOF
PL=$(/usr/bin/plutil -extract CFBundleIdentifier raw "$TMP/Info.plist" 2>/dev/null)
if [ "$PL" = 'com.apparbiter.smoke' ]; then ok 'plutil прочитал CFBundleIdentifier'; else bad "plutil: [$PL]"; fi
if /usr/bin/plutil -lint "$TMP/Info.plist" >/dev/null 2>&1; then ok 'plutil -lint'; else bad 'plutil -lint'; fi

printf '\nГео-проба с раннера (IP не российский, ожидаем не-RU):\n'
CF=$(/usr/bin/curl -4 -s --max-time 5 'https://cloudflare.com/cdn-cgi/trace' 2>/dev/null | sed -n 's/^loc=\([A-Za-z][A-Za-z]\).*/\1/p')
II=$(/usr/bin/curl -4 -s --max-time 5 'https://ipinfo.io/country' 2>/dev/null | tr -d '\r\n')
printf '  cloudflare loc=%s, ipinfo=%s\n' "${CF:-нет ответа}" "${II:-нет ответа}"
if [ -n "$CF" ] || [ -n "$II" ]; then ok 'хотя бы один сервис ответил'; else bad 'оба сервиса не ответили'; fi
if [ "$CF" = 'RU' ] || [ "$II" = 'RU' ]; then
    printf '  ВНИМАНИЕ: раннер дал RU — матрицу nonru этим прогоном не подтвердить\n'
fi

printf '\nЛокальный .app без quarantine:\n'
mkdir -p "$TMP/Smoke.app/Contents/MacOS"
cp "$TMP/Info.plist" "$TMP/Smoke.app/Contents/Info.plist"
printf '#!/bin/sh\nexit 0\n' > "$TMP/Smoke.app/Contents/MacOS/Smoke"
chmod +x "$TMP/Smoke.app/Contents/MacOS/Smoke"
Q=$(/usr/bin/xattr -p com.apple.quarantine "$TMP/Smoke.app" 2>/dev/null)
if [ -z "$Q" ]; then ok 'у локально созданного бандла нет com.apple.quarantine'; else bad "quarantine присутствует: $Q"; fi

printf '\nПроверки ярлыка на живой macOS (без сети и без диалогов):\n'
APPARBITER_GATE_SOURCED=1
. "$ROOT/macos/AppArbiterGate.sh"
if [ "$(gate_host_probe 'ping' '127.0.0.1' '' '' 2)" = 'up' ]; then
    ok 'ping 127.0.0.1 -> up'
else
    bad 'ping 127.0.0.1 -> up'
fi
if [ "$(gate_host_probe 'tcp' '127.0.0.1' '1' '' 1)" = 'down' ]; then
    ok 'tcp 127.0.0.1:1 -> down'
else
    bad 'tcp 127.0.0.1:1 -> down'
fi
if [ "$(gate_host_decision 'up' 'down')" = 'fail' ] && [ "$(gate_host_decision 'down' 'down')" = 'ok' ]; then
    ok 'решение по ожиданию down'
else
    bad 'решение по ожиданию down'
fi
if [ "$(gate_country_decision 'RU' 'deny' 'RU')" = 'fail' ] && [ "$(gate_country_decision 'NL' 'deny' 'RU')" = 'ok' ]; then
    ok 'решение deny'
else
    bad 'решение deny'
fi

printf '\nИТОГ: %s PASS, %s FAIL\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ] || exit 1
exit 0
