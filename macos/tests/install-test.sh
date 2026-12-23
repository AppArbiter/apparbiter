#!/bin/sh
# install-test.sh — проверка install/uninstall на фейковых .app-бандлах.
# Запускается на Linux и macOS. plutil на Linux отсутствует — bundle id будет
# пустым, это допустимо: Gate тогда использует fallback open -a.

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
PASS=0
FAIL=0
ok()  { PASS=$((PASS + 1)); printf '  ok   %s\n' "$1"; }
bad() { FAIL=$((FAIL + 1)); printf '  FAIL %s\n' "$1"; }
assert_eq() { if [ "$2" = "$3" ]; then ok "$1"; else bad "$1 — ожидалось [$3], получено [$2]"; fi; }
assert_true() { if [ "$2" = "1" ]; then ok "$1"; else bad "$1"; fi; }

WORK=$(mktemp -d "${TMPDIR:-/tmp}/apparbiter-install.XXXXXX") || {
    printf 'не удалось создать временный каталог\n' >&2
    exit 1
}
trap 'rm -rf "$WORK"' EXIT INT TERM
APPS="$WORK/Applications"
DESK="$WORK/Desktop"
UAPPS="$WORK/UserApplications"
mkdir -p "$APPS/NGate.app/Contents/Resources" "$APPS/IVA Connect.app/Contents/Resources" \
         "$APPS/Citrix Workspace.app/Contents" "$DESK" "$UAPPS"

# Фейковые Info.plist целевых приложений
for N in 'NGate' 'IVA Connect'; do
    cat > "$APPS/$N.app/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>test.$N</string>
<key>CFBundleIconFile</key><string>app</string>
</dict></plist>
EOF
    printf 'fake-icns' > "$APPS/$N.app/Contents/Resources/app.icns"
done

export APPARBITER_DATA_DIR="$WORK/data"
export APPARBITER_LOG_DIR="$WORK/logs"
export APPARBITER_DESKTOP="$DESK"
export APPARBITER_USERAPPS="$UAPPS"
export APPARBITER_SEARCH_DIRS="$APPS"

printf 'Установка: найдено NGate и IVA Connect, Citrix игнорируется:\n'
OUT=$(printf '\n1\n\n1\n' | sh "$ROOT/macos/install-AppArbiterGate.sh" 2>&1)
assert_true 'NGate найдено'      "$(printf '%s' "$OUT" | grep -q 'CryptoPro NGate — найдено' && echo 1 || echo 0)"
assert_true 'IVA найдено'        "$(printf '%s' "$OUT" | grep -q 'IVA Connect — найдено' && echo 1 || echo 0)"
assert_true 'Citrix не создан'   "$([ -d "$DESK/AppArbiter Gate — Citrix Workspace.app" ] && echo 0 || echo 1)"
assert_true 'вывод: поиск в двух папках' "$(printf '%s' "$OUT" | grep -q 'Ищу программы в /Applications и ~/Applications:' && echo 1 || echo 0)"
assert_true 'вывод: список рабочего ПО' "$(printf '%s' "$OUT" | grep -q 'Рабочее ПО: CryptoPro NGate, IVA Connect, Onyx' && echo 1 || echo 0)"
assert_true 'вывод: список личного VPN' "$(printf '%s' "$OUT" | grep -q 'Личный VPN: Happ, INCY, Pepper VPN, HitVPN' && echo 1 || echo 0)"
W1="$DESK/AppArbiter Gate — CryptoPro NGate.app"
W2="$DESK/AppArbiter Gate — IVA Connect.app"
assert_true 'обёртка NGate'      "$([ -d "$W1" ] && echo 1 || echo 0)"
assert_true 'обёртка IVA'        "$([ -d "$W2" ] && echo 1 || echo 0)"

printf '\nСтруктура бандла:\n'
assert_true 'Info.plist'         "$([ -f "$W1/Contents/Info.plist" ] && echo 1 || echo 0)"
assert_true 'исполняемый'        "$([ -x "$W1/Contents/MacOS/AppArbiterGate" ] && echo 1 || echo 0)"
assert_true 'ядро внутри'        "$([ -f "$W1/Contents/Resources/AppArbiterGate.sh" ] && echo 1 || echo 0)"
assert_true 'маркер'             "$([ -f "$W1/Contents/Resources/AppArbiterGate.marker" ] && echo 1 || echo 0)"
assert_true 'иконка цели'        "$([ -f "$W1/Contents/Resources/app.icns" ] && echo 1 || echo 0)"
assert_true 'LSUIElement'        "$(grep -q '<key>LSUIElement</key>' "$W1/Contents/Info.plist" && echo 1 || echo 0)"
assert_true 'bundle id наш'      "$(grep -q 'com.apparbiter.gate.ngate' "$W1/Contents/Info.plist" && echo 1 || echo 0)"
assert_true 'id зашит в runner'  "$(grep -q "'ngate'" "$W1/Contents/MacOS/AppArbiterGate" && echo 1 || echo 0)"
assert_true 'runner синтаксис'   "$(sh -n "$W1/Contents/MacOS/AppArbiterGate" 2>/dev/null && echo 1 || echo 0)"
assert_true 'ядро синтаксис'     "$(sh -n "$W1/Contents/Resources/AppArbiterGate.sh" 2>/dev/null && echo 1 || echo 0)"

printf '\nКонфиг:\n'
CONF="$APPARBITER_DATA_DIR/launchers.conf"
assert_true 'конфиг создан'      "$([ -f "$CONF" ] && echo 1 || echo 0)"
assert_eq 'строк данных'         "$(grep -vc '^#' "$CONF")" '2'
assert_true 'путь NGate'         "$(grep -q "^ngate|CryptoPro NGate|[^|]*|$APPS/NGate.app|" "$CONF" && echo 1 || echo 0)"
assert_true 'пробел в пути IVA'  "$(grep -q "^iva|IVA Connect|[^|]*|$APPS/IVA Connect.app|" "$CONF" && echo 1 || echo 0)"
assert_true 'проверки по умолчанию в записи' "$(grep -q "^ngate|CryptoPro NGate|[^|]*|[^|]*|1|allow|RU|0|tcp||443||up|3|block$" "$CONF" && echo 1 || echo 0)"
assert_true 'ярлык умеет проверку хоста' "$(grep -q 'gate_host_probe' "$W1/Contents/Resources/AppArbiterGate.sh" && echo 1 || echo 0)"
assert_true 'Citrix нет в конфиге' "$(grep -qi citrix "$CONF" && echo 0 || echo 1)"

printf '\nПовторная установка: существующее не перезаписывается без согласия:\n'
BEFORE=$(ls "$W1/Contents/MacOS/AppArbiterGate")
OUT2=$(printf '\n1\nn\n\n1\nn\n' | sh "$ROOT/macos/install-AppArbiterGate.sh" 2>&1)
assert_true 'предупреждение'     "$(printf '%s' "$OUT2" | grep -q 'Уже существует' && echo 1 || echo 0)"
assert_true 'пропущено'          "$(printf '%s' "$OUT2" | grep -q 'существующий файл не тронут' && echo 1 || echo 0)"
assert_true 'обёртка на месте'   "$([ -d "$W1" ] && echo 1 || echo 0)"

printf '\nВариант «Рабочий стол и ~/Applications»:\n'
rm -rf "$DESK" "$UAPPS"; mkdir -p "$DESK" "$UAPPS"
OUT3=$(printf '\n2\n\n2\n' | sh "$ROOT/macos/install-AppArbiterGate.sh" 2>&1)
assert_true 'NGate на столе'     "$([ -d "$DESK/AppArbiter Gate — CryptoPro NGate.app" ] && echo 1 || echo 0)"
assert_true 'NGate в ~/Applications' "$([ -d "$UAPPS/AppArbiter Gate — CryptoPro NGate.app" ] && echo 1 || echo 0)"
assert_eq 'в конфиге одна запись на id' "$(grep -c '^ngate|' "$CONF")" '1'

printf '\nНенайденное ПО пропускается:\n'
rm -rf "$APPS" "$DESK" "$UAPPS" "$APPARBITER_DATA_DIR"
mkdir -p "$APPS" "$DESK" "$UAPPS"
OUT4=$(printf '' | sh "$ROOT/macos/install-AppArbiterGate.sh" 2>&1)
assert_true 'сообщение о ненайденном' "$(printf '%s' "$OUT4" | grep -q 'Рабочее ПО не найдено' && echo 1 || echo 0)"
assert_true 'конфиг не создан'   "$([ -f "$CONF" ] && echo 0 || echo 1)"

printf '\nУдаление: только своё:\n'
mkdir -p "$APPS/NGate.app/Contents/Resources"
cat > "$APPS/NGate.app/Contents/Info.plist" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict><key>CFBundleIdentifier</key><string>test.ngate</string></dict></plist>
EOF
printf '\n1\n' | sh "$ROOT/macos/install-AppArbiterGate.sh" >/dev/null 2>&1
mkdir -p "$APPARBITER_LOG_DIR"
printf '[launcher] test\n' > "$APPARBITER_LOG_DIR/launcher.log"
# чужой .app рядом — трогать нельзя
mkdir -p "$DESK/Чужое приложение.app/Contents"
OUT5=$(printf 'y\n' | sh "$ROOT/macos/uninstall-AppArbiterGate.sh" 2>&1)
assert_true 'обёртка удалена'    "$([ -d "$DESK/AppArbiter Gate — CryptoPro NGate.app" ] && echo 0 || echo 1)"
assert_true 'чужое приложение цело' "$([ -d "$DESK/Чужое приложение.app" ] && echo 1 || echo 0)"
assert_true 'исходный NGate цел' "$([ -d "$APPS/NGate.app" ] && echo 1 || echo 0)"
assert_true 'конфиг удалён'      "$([ -f "$CONF" ] && echo 0 || echo 1)"
assert_true 'лог удалён'         "$([ -f "$APPARBITER_LOG_DIR/launcher.log" ] && echo 0 || echo 1)"

printf '\nОтмена удаления:\n'
mkdir -p "$DESK/AppArbiter Gate — CryptoPro NGate.app/Contents/Resources"
printf 'macos-1.0\n' > "$DESK/AppArbiter Gate — CryptoPro NGate.app/Contents/Resources/AppArbiterGate.marker"
OUT6=$(printf 'n\n' | sh "$ROOT/macos/uninstall-AppArbiterGate.sh" 2>&1)
assert_true 'отменено'           "$(printf '%s' "$OUT6" | grep -q 'Отменено' && echo 1 || echo 0)"
assert_true 'обёртка осталась'   "$([ -d "$DESK/AppArbiter Gate — CryptoPro NGate.app" ] && echo 1 || echo 0)"

printf '\nОбёртка произвольной программы (--app):\n'
mkdir -p "$APPS/Notes.app/Contents" "$APPS/Big App.app/Contents"
cat > "$APPS/Notes.app/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>com.example.notes</string>
</dict></plist>
EOF
cp "$APPS/Notes.app/Contents/Info.plist" "$APPS/Big App.app/Contents/Info.plist"
OUT=$(sh "$ROOT/macos/install-AppArbiterGate.sh" --app "$APPS/Notes.app" --app "$APPS/Big App.app" --to desktop --yes 2>&1)
assert_true '--app: обёртка Notes'      "$([ -d "$DESK/AppArbiter Gate — Notes.app" ] && echo 1 || echo 0)"
assert_true '--app: пробел в имени'     "$([ -d "$DESK/AppArbiter Gate — Big App.app" ] && echo 1 || echo 0)"
assert_true '--app: id из имени'        "$(grep -q '^notes|Notes|com.example.notes|' "$APPARBITER_DATA_DIR/launchers.conf" && echo 1 || echo 0)"
assert_true '--app: id с дефисом'       "$(grep -q '^big-app|Big App|' "$APPARBITER_DATA_DIR/launchers.conf" && echo 1 || echo 0)"
assert_true '--app: проверки по умолчанию' "$(grep -q '^notes|Notes|[^|]*|[^|]*|1|allow|RU|0|tcp||443||up|3|block$' "$APPARBITER_DATA_DIR/launchers.conf" && echo 1 || echo 0)"

printf '\nПерезапуск сохраняет проверки и чужие записи:\n'
APPARBITER_CONF="$APPARBITER_DATA_DIR/launchers.conf" \
    sh "$ROOT/macos/set-AppArbiterGateCheck.sh" notes --country deny --code NL --on-fail block >/dev/null 2>&1
sh "$ROOT/macos/install-AppArbiterGate.sh" --app "$APPS/Notes.app" --yes >/dev/null 2>&1
assert_true 'проверки сохранены'        "$(grep -q '^notes|Notes|[^|]*|[^|]*|1|deny|NL|0|tcp||443||up|3|block$' "$APPARBITER_DATA_DIR/launchers.conf" && echo 1 || echo 0)"
assert_true 'запись big-app не потеряна' "$(grep -q '^big-app|' "$APPARBITER_DATA_DIR/launchers.conf" && echo 1 || echo 0)"
assert_true 'обёртки NGate на месте'    "$([ -d "$W1" ] && echo 1 || echo 0)"

printf '\nОтказы --app:\n'
OUT=$(sh "$ROOT/macos/install-AppArbiterGate.sh" --app "$APPS/Notes.txt" --yes 2>&1)
assert_true 'не .app — пропуск с предупреждением' "$(printf '%s' "$OUT" | grep -q 'не .app' && echo 1 || echo 0)"
OUT=$(sh "$ROOT/macos/install-AppArbiterGate.sh" --app 2>&1); RC=$?
assert_true '--app без пути → код 2'    "$([ "$RC" -eq 2 ] && echo 1 || echo 0)"
OUT=$(sh "$ROOT/macos/install-AppArbiterGate.sh" --to nowhere 2>&1); RC=$?
assert_true '--to с мусором → код 2'    "$([ "$RC" -eq 2 ] && echo 1 || echo 0)"

printf '\nНе-ASCII имена и коллизии id (находка 14):\n'
mkdir -p "$APPS/Заметки.app/Contents" "$APPS/Сбербанк.app/Contents" "$APPS/A B.app/Contents" "$APPS/A-B.app/Contents"
for N in 'Заметки' 'Сбербанк' 'A B' 'A-B'; do
    cp "$APPS/Notes.app/Contents/Info.plist" "$APPS/$N.app/Contents/Info.plist"
done
OUTU=$(sh "$ROOT/macos/install-AppArbiterGate.sh" \
    --app "$APPS/Заметки.app" --app "$APPS/Сбербанк.app" \
    --app "$APPS/A B.app" --app "$APPS/A-B.app" --to desktop --yes 2>&1)
CONFU="$APPARBITER_DATA_DIR/launchers.conf"
ZID=$(awk -F'|' '$2 == "Заметки" { print $1; exit }' "$CONFU")
SID=$(awk -F'|' '$2 == "Сбербанк" { print $1; exit }' "$CONFU")
AB1=$(awk -F'|' '$2 == "A B" { print $1; exit }' "$CONFU")
AB2=$(awk -F'|' '$2 == "A-B" { print $1; exit }' "$CONFU")
assert_true 'не-ASCII: id Заметки app-xxxxxxxx' "$(printf '%s' "$ZID" | grep -Eq '^app-[0-9a-f]{8}$' && echo 1 || echo 0)"
assert_true 'не-ASCII: id Сбербанк app-xxxxxxxx' "$(printf '%s' "$SID" | grep -Eq '^app-[0-9a-f]{8}$' && echo 1 || echo 0)"
assert_true 'не-ASCII: id разные' "$([ -n "$ZID" ] && [ -n "$SID" ] && [ "$ZID" != "$SID" ] && echo 1 || echo 0)"
assert_true 'не-ASCII: две записи в конфиге' "$([ "$(grep -c '^app-[0-9a-f][0-9a-f]*|' "$CONFU")" -ge 2 ] && echo 1 || echo 0)"
assert_true 'не-ASCII: путь Заметок свой' "$(grep -q "^$ZID|Заметки|[^|]*|$APPS/Заметки.app|" "$CONFU" && echo 1 || echo 0)"
assert_true 'не-ASCII: путь Сбербанка свой' "$(grep -q "^$SID|Сбербанк|[^|]*|$APPS/Сбербанк.app|" "$CONFU" && echo 1 || echo 0)"
assert_true 'не-ASCII: id в выводе' "$(printf '%s' "$OUTU" | grep -q "(id $ZID)" && echo 1 || echo 0)"
assert_true 'не-ASCII: обёртка Заметки' "$([ -d "$DESK/AppArbiter Gate — Заметки.app" ] && echo 1 || echo 0)"
assert_true 'не-ASCII: обёртка Сбербанк' "$([ -d "$DESK/AppArbiter Gate — Сбербанк.app" ] && echo 1 || echo 0)"
assert_true 'не-ASCII: runner Заметок со своим id' "$(grep -q "'$ZID'" "$DESK/AppArbiter Gate — Заметки.app/Contents/MacOS/AppArbiterGate" && echo 1 || echo 0)"
assert_true 'не-ASCII: runner Сбербанка со своим id' "$(grep -q "'$SID'" "$DESK/AppArbiter Gate — Сбербанк.app/Contents/MacOS/AppArbiterGate" && echo 1 || echo 0)"
assert_true 'коллизия слаг: A B и A-B — разные id' "$([ -n "$AB1" ] && [ -n "$AB2" ] && [ "$AB1" != "$AB2" ] && echo 1 || echo 0)"
assert_true 'коллизия слаг: у A-B id с хеш-суффиксом' "$(printf '%s' "$AB2" | grep -Eq '^a-b-[0-9a-f]{8}$' && echo 1 || echo 0)"
assert_true 'коллизия слаг: предупреждение в выводе' "$(printf '%s' "$OUTU" | grep -q 'уже занят' && echo 1 || echo 0)"
assert_true 'коллизия слаг: пути в конфиге различаются' "$(grep -q "^$AB1|A B|[^|]*|$APPS/A B.app|" "$CONFU" && grep -q "^$AB2|A-B|[^|]*|$APPS/A-B.app|" "$CONFU" && echo 1 || echo 0)"

printf '\nЛичный VPN: сторож рабочего хоста:\n'
APPS2="$WORK/apps2"
DESK2="$WORK/desk2"
DATA2="$WORK/data2"
mkdir -p "$APPS2/Happ.app/Contents" "$APPS2/INCY.app/Contents" "$DESK2"
for N in Happ INCY; do
    printf '<?xml version="1.0" encoding="UTF-8"?>\n<plist version="1.0"><dict><key>CFBundleIdentifier</key><string>test.%s</string></dict></plist>\n' "$N" > "$APPS2/$N.app/Contents/Info.plist"
done
OUTG=$(printf 'y\ny\n1\ncorp.local\n\n1\ny\nn\n1\n' | \
    APPARBITER_DATA_DIR="$DATA2" APPARBITER_LOG_DIR="$WORK/logs2" APPARBITER_DESKTOP="$DESK2" \
    APPARBITER_USERAPPS="$WORK/ua2" APPARBITER_SEARCH_DIRS="$APPS2" \
    sh "$ROOT/macos/install-AppArbiterGate.sh" 2>&1)
CONF2="$DATA2/launchers.conf"
assert_true 'Happ найден в каталоге'     "$(printf '%s' "$OUTG" | grep -q 'Happ — найдено' && echo 1 || echo 0)"
assert_true 'INCY найден в каталоге'     "$(printf '%s' "$OUTG" | grep -q 'INCY — найдено' && echo 1 || echo 0)"
assert_true 'вопрос про сторож'          "$(printf '%s' "$OUTG" | grep -q 'Не запускать Happ, если рабочий VPN включён' && echo 1 || echo 0)"
assert_true 'сторож: country off'        "$(grep -q '^happ|Happ|[^|]*|[^|]*|0|allow|RU|1|tcp|corp.local|443||down|2|block$' "$CONF2" && echo 1 || echo 0)"
assert_true 'вопрос про хост: пример mob22.example.com' "$(printf '%s' "$OUTG" | grep -q 'Рабочий хост (имя или IP, например mob22.example.com): ' && echo 1 || echo 0)"
assert_true 'вопрос про порт: подсказка Enter — 443' "$(printf '%s' "$OUTG" | grep -q 'Порт (Enter — 443): ' && echo 1 || echo 0)"
assert_true 'личный VPN без сторожа: проверок нет (страна выкл, хост выкл)'  "$(grep -q '^incy|INCY|[^|]*|[^|]*|0|allow|RU|0|tcp||443||up|3|block$' "$CONF2" && echo 1 || echo 0)"
assert_true 'обёртка Happ создана'       "$([ -d "$DESK2/AppArbiter Gate — Happ.app" ] && echo 1 || echo 0)"

printf '\nСторож: пустой хост не создаёт обёртку (вариант А):\n'
APPS3="$WORK/apps3"
DESK3="$WORK/desk3"
DATA3="$WORK/data3"
mkdir -p "$APPS3/Happ.app/Contents" "$DESK3"
cp "$APPS2/Happ.app/Contents/Info.plist" "$APPS3/Happ.app/Contents/Info.plist"
OUTE=$(printf 'y\ny\n\n\n\n\n' | \
    APPARBITER_DATA_DIR="$DATA3" APPARBITER_LOG_DIR="$WORK/logs3" APPARBITER_DESKTOP="$DESK3" \
    APPARBITER_USERAPPS="$WORK/ua3" APPARBITER_SEARCH_DIRS="$APPS3" \
    sh "$ROOT/macos/install-AppArbiterGate.sh" 2>&1)
assert_true 'пустой хост: предупреждение' "$(printf '%s' "$OUTE" | grep -q 'хост обязателен для сторожа: введите имя или IP' && echo 1 || echo 0)"
assert_true 'пустой хост: сообщение об отказе' "$(printf '%s' "$OUTE" | grep -q 'Хост не указан — ярлык личного VPN не создаётся.' && echo 1 || echo 0)"
assert_true 'пустой хост: обёртка не создана' "$([ ! -d "$DESK3/AppArbiter Gate — Happ.app" ] && echo 1 || echo 0)"
assert_true 'пустой хост: записи в launchers.conf нет' "$(grep -qs '^happ|' "$DATA3/launchers.conf" && echo 0 || echo 1)"

DESK4="$WORK/desk4"
DATA4="$WORK/data4"
mkdir -p "$DESK4"
OUTE2=$(printf 'n\ny\n1\n2\n\n\ncorp.local\n\n1\n' | \
    APPARBITER_DATA_DIR="$DATA4" APPARBITER_LOG_DIR="$WORK/logs4" APPARBITER_DESKTOP="$DESK4" \
    APPARBITER_USERAPPS="$WORK/ua4" APPARBITER_SEARCH_DIRS="$APPS3" \
    sh "$ROOT/macos/install-AppArbiterGate.sh" 2>&1)
CONF4="$DATA4/launchers.conf"
assert_true 'пустой хост: переспрос и приём со второй попытки' "$(printf '%s' "$OUTE2" | grep -q 'хост обязателен для сторожа' && [ -d "$DESK4/AppArbiter Gate — Happ.app" ] && grep -q '^happ|Happ|[^|]*|[^|]*|0|allow|RU|1|tcp|corp.local|443||down|2|block$' "$CONF4" && echo 1 || echo 0)"

DESK5="$WORK/desk5"
DATA5="$WORK/data5"
mkdir -p "$DESK5"
OUTE3=$(printf 'n\ny\n1\n2\n\n\n\n\n3\n1\n' | \
    APPARBITER_DATA_DIR="$DATA5" APPARBITER_LOG_DIR="$WORK/logs5" APPARBITER_DESKTOP="$DESK5" \
    APPARBITER_USERAPPS="$WORK/ua5" APPARBITER_SEARCH_DIRS="$APPS3" \
    sh "$ROOT/macos/install-AppArbiterGate.sh" 2>&1)
CONF5="$DATA5/launchers.conf"
NTYPES=$(printf '%s' "$OUTE3" | grep -o 'Выбор типа проверки' | wc -l | tr -d ' ')
assert_true 'три пустых хоста: меню типа проверки заново' "$([ "$NTYPES" = '2' ] && echo 1 || echo 0)"
assert_true 'после отказа — тип 3: обёртка без проверок' "$(grep -q '^happ|Happ|[^|]*|[^|]*|0|allow|RU|0|tcp||443||up|3|block$' "$CONF5" && echo 1 || echo 0)"
assert_true 'после отказа — сообщение «Проверки выключены»' "$(printf '%s' "$OUTE3" | grep -q 'Проверки выключены' && echo 1 || echo 0)"

printf '\n--app со сторожем и выбором способа:\n'
OUTG2=$(sh "$ROOT/macos/install-AppArbiterGate.sh" --app "$APPS/Notes.app" --guard-host 10.1.2.3 --guard-method ping --yes 2>&1)
assert_true '--guard-host: сообщение'    "$(printf '%s' "$OUTG2" | grep -q 'ping 10.1.2.3' && echo 1 || echo 0)"
assert_true '--guard: ping, ожидание down' "$(grep -q '^notes|Notes|[^|]*|[^|]*|0|allow|RU|1|ping|10.1.2.3|443||down|2|block$' "$APPARBITER_DATA_DIR/launchers.conf" && echo 1 || echo 0)"
OUTG3=$(sh "$ROOT/macos/install-AppArbiterGate.sh" --app "$APPS/Notes.app" --guard-method dig 2>&1); RCG=$?
assert_true '--guard-method мусор → код 2' "$([ "$RCG" -eq 2 ] && echo 1 || echo 0)"

printf '\nЭкранирование Info.plist (находка 57):\n'
mkdir -p "$APPS/Tom & Jerry.app/Contents" "$APPS/A <B> & C.app/Contents"
cp "$APPS/Notes.app/Contents/Info.plist" "$APPS/Tom & Jerry.app/Contents/Info.plist"
cp "$APPS/Notes.app/Contents/Info.plist" "$APPS/A <B> & C.app/Contents/Info.plist"
sh "$ROOT/macos/install-AppArbiterGate.sh" --app "$APPS/Tom & Jerry.app" --app "$APPS/A <B> & C.app" --to desktop --yes >/dev/null 2>&1
P1="$DESK/AppArbiter Gate — Tom & Jerry.app/Contents/Info.plist"
P2="$DESK/AppArbiter Gate — A <B> & C.app/Contents/Info.plist"
assert_true 'xml: обёртка Tom & Jerry создана' "$([ -f "$P1" ] && echo 1 || echo 0)"
assert_true 'xml: обёртка A <B> & C создана' "$([ -f "$P2" ] && echo 1 || echo 0)"
assert_true 'xml: & экранирован в plist' "$(grep -q 'Tom &amp; Jerry' "$P1" && echo 1 || echo 0)"
assert_true 'xml: < и > экранированы в plist' "$(grep -q 'A &lt;B&gt; &amp; C' "$P2" && echo 1 || echo 0)"
assert_true 'xml: plist Tom & Jerry валиден (plistlib)' "$(python3 -c 'import plistlib,sys; d=plistlib.load(open(sys.argv[1],"rb")); raise SystemExit(0 if d.get("CFBundleName")=="AppArbiter Gate — Tom & Jerry" and d.get("CFBundleDisplayName")=="AppArbiter Gate — Tom & Jerry" else 1)' "$P1" && echo 1 || echo 0)"
assert_true 'xml: plist A <B> & C валиден (plistlib)' "$(python3 -c 'import plistlib,sys; d=plistlib.load(open(sys.argv[1],"rb")); raise SystemExit(0 if d.get("CFBundleName")=="AppArbiter Gate — A <B> & C" else 1)' "$P2" && echo 1 || echo 0)"

assert_true 'путь приложения без cd/pwd (симлинки macOS)' "$(grep -q 'gate_abs_path()' "$ROOT/macos/install-AppArbiterGate.sh" && ! grep -q '_ic_abs=$(CDPATH= cd' "$ROOT/macos/install-AppArbiterGate.sh" && ! grep -q '_AR_ABS=$(CDPATH= cd' "$ROOT/macos/install-AppArbiterGate.sh" && echo 1 || echo 0)"

printf '\nПоля с | и переводом строки (находка 58):\n'
CONFB="$APPARBITER_DATA_DIR/launchers.conf"
BEFORE58=$(cat "$CONFB")
OUT58=$(sh "$ROOT/macos/install-AppArbiterGate.sh" --app "$APPS/Notes.app" --guard-host 'a|b' --yes 2>&1); RC58=$?
assert_true 'guard-host с | → код 2' "$([ "$RC58" -eq 2 ] && echo 1 || echo 0)"
assert_true 'guard-host с |: сообщение' "$(printf '%s' "$OUT58" | grep -q 'символ |' && echo 1 || echo 0)"
assert_eq 'конфиг не изменён (host |)' "$(cat "$CONFB")" "$BEFORE58"
mkdir -p "$APPS/Bad|Label.app/Contents"
cp "$APPS/Notes.app/Contents/Info.plist" "$APPS/Bad|Label.app/Contents/Info.plist"
OUT58=$(sh "$ROOT/macos/install-AppArbiterGate.sh" --app "$APPS/Bad|Label.app" --yes 2>&1); RC58=$?
assert_true 'label с | → код 2' "$([ "$RC58" -eq 2 ] && echo 1 || echo 0)"
assert_eq 'конфиг не изменён (label |)' "$(cat "$CONFB")" "$BEFORE58"
OUT58=$(sh "$ROOT/macos/install-AppArbiterGate.sh" --app "$APPS/Notes.app" --guard-host "$(printf 'a\nb')" --yes 2>&1); RC58=$?
assert_true 'host с переводом строки → код 2' "$([ "$RC58" -eq 2 ] && echo 1 || echo 0)"
assert_eq 'конфиг не изменён (host nl)' "$(cat "$CONFB")" "$BEFORE58"
assert_eq 'все строки конфига — 15 полей' "$(awk -F'|' '!/^#/ && NF != 15 { c++ } END { print c + 0 }' "$CONFB")" '0'

printf '\nПорт сторожа: диапазон (находка 61):\n'
CONFB61="$APPARBITER_DATA_DIR/launchers.conf"
BEFORE61=$(cat "$CONFB61")
for bad in 'abc' '70000' '0'; do
    OUT61=$(sh "$ROOT/macos/install-AppArbiterGate.sh" --app "$APPS/Notes.app" --guard-host corp.local --guard-port "$bad" --yes 2>&1); RC61=$?
    assert_true "guard-port $bad → код 2" "$([ "$RC61" -eq 2 ] && echo 1 || echo 0)"
    assert_eq "конфиг не изменён (port $bad)" "$(cat "$CONFB61")" "$BEFORE61"
done
OUT61=$(sh "$ROOT/macos/install-AppArbiterGate.sh" --app "$APPS/Notes.app" --guard-host corp.local --guard-port 443 --yes 2>&1); RC61=$?
assert_eq 'guard-port 443 → ок' "$RC61" '0'
assert_eq 'в конфиге порт 443' "$(grep '^notes|' "$CONFB61" | cut -d'|' -f11)" '443'

printf '\nAPPARBITER_CONF учитывается установщиком (находка 63):\n'
CUSTOM63="$WORK/custom63/x.conf"
mkdir -p "$WORK/custom63"
APPARBITER_CONF="$CUSTOM63" sh "$ROOT/macos/install-AppArbiterGate.sh" --app "$APPS/Notes.app" --to desktop --yes >/dev/null 2>&1
assert_true 'APPARBITER_CONF: конфиг создан по пути' "$([ -f "$CUSTOM63" ] && echo 1 || echo 0)"
assert_true 'APPARBITER_CONF: запись Notes в нём' "$(grep -q '^notes|Notes|' "$CUSTOM63" && echo 1 || echo 0)"
assert_eq 'APPARBITER_CONF: 15 полей у записи' "$(awk -F'|' '$1 == "notes" { print NF; exit }' "$CUSTOM63")" '15'
U63="$WORK/u63"
mkdir -p "$U63/desk/AppArbiter Gate — Fake.app/Contents/Resources" "$U63/ua" "$U63/logs" "$U63/data"
printf 'macos-1.0\n' > "$U63/desk/AppArbiter Gate — Fake.app/Contents/Resources/AppArbiterGate.marker"
printf 'fake|Fake||/Applications/Fake.app\n' > "$U63/custom.conf"
MAIN63=$(cat "$CONFB61")
OUTU63=$(printf 'y\n' | APPARBITER_CONF="$U63/custom.conf" APPARBITER_DATA_DIR="$U63/data" \
    APPARBITER_DESKTOP="$U63/desk" APPARBITER_USERAPPS="$U63/ua" APPARBITER_LOG_DIR="$U63/logs" \
    APPARBITER_WRAPPER_DIRS="$U63/desk:$U63/ua" sh "$ROOT/macos/uninstall-AppArbiterGate.sh" 2>&1)
assert_true 'uninstall APPARBITER_CONF: кастомный конфиг удалён' "$([ ! -f "$U63/custom.conf" ] && echo 1 || echo 0)"
assert_eq 'uninstall APPARBITER_CONF: основной конфиг цел' "$(cat "$CONFB61")" "$MAIN63"

printf '\nКаталог: Onyx, Pepper VPN, HitVPN и выбор из нескольких совпадений:\n'
APPSM="$WORK/apps-m"
APPSM2="$WORK/apps-m2"
DESKM="$WORK/desk-m"
DATAM="$WORK/data-m"
mkdir -p "$APPSM/Happ.app/Contents" "$APPSM/Onyx.app/Contents" "$APPSM/Pepper VPN.app/Contents" \
         "$APPSM/HitVPN.app/Contents" "$APPSM2/Happ Pro.app/Contents" "$DESKM"
for N in Happ Onyx 'Pepper VPN' HitVPN; do
    printf '<?xml version="1.0" encoding="UTF-8"?>\n<plist version="1.0"><dict><key>CFBundleIdentifier</key><string>test.%s</string></dict></plist>\n' "$N" > "$APPSM/$N.app/Contents/Info.plist"
done
printf '<?xml version="1.0" encoding="UTF-8"?>\n<plist version="1.0"><dict><key>CFBundleIdentifier</key><string>test.HappPro</string></dict></plist>\n' > "$APPSM2/Happ Pro.app/Contents/Info.plist"
OUTM=$(printf 'y\n1\n2\ny\nn\n1\ny\nn\n1\ny\ny\n1\ncorp.local\n\n1\nn\n' | \
    APPARBITER_DATA_DIR="$DATAM" APPARBITER_LOG_DIR="$WORK/logs-m" APPARBITER_DESKTOP="$DESKM" \
    APPARBITER_USERAPPS="$WORK/ua-m" APPARBITER_SEARCH_DIRS="$APPSM:$APPSM2" \
    sh "$ROOT/macos/install-AppArbiterGate.sh" 2>&1)
CONFM="$DATAM/launchers.conf"
assert_true 'Onyx найден как рабочее ПО' "$(printf '%s' "$OUTM" | grep -q 'Onyx — найдено' && echo 1 || echo 0)"
assert_true 'Onyx: обёртка создана' "$([ -d "$DESKM/AppArbiter Gate — Onyx.app" ] && echo 1 || echo 0)"
assert_true 'Onyx: проверка страны RU' "$(grep -q "^onyx|Onyx|[^|]*|$APPSM/Onyx.app|1|allow|RU|0|tcp||443||up|3|block$" "$CONFM" && echo 1 || echo 0)"
assert_true 'Onyx: вопрос про сторож не задан' "$(printf '%s' "$OUTM" | grep -q 'Не запускать Onyx' && echo 0 || echo 1)"
assert_true 'Happ: показаны оба совпадения' "$(printf '%s' "$OUTM" | grep -q 'Happ — найдено несколько' && printf '%s' "$OUTM" | grep -q 'Happ Pro.app' && echo 1 || echo 0)"
assert_true 'Happ: выбран второй вариант' "$(printf '%s' "$OUTM" | grep -q 'выбрано: .*Happ Pro.app' && echo 1 || echo 0)"
assert_true 'Happ: путь выбранного приложения в конфиге' "$(grep -q "^happ|Happ|[^|]*|$APPSM2/Happ Pro.app|" "$CONFM" && echo 1 || echo 0)"
assert_true 'Happ: обёртка из выбранного приложения' "$([ -d "$DESKM/AppArbiter Gate — Happ.app" ] && echo 1 || echo 0)"
assert_true 'Pepper VPN найден'   "$(printf '%s' "$OUTM" | grep -q 'Pepper VPN — найдено' && echo 1 || echo 0)"
assert_true 'Pepper VPN: запись в конфиге' "$(grep -q "^pepper|Pepper VPN|[^|]*|$APPSM/Pepper VPN.app|0|allow|RU|0|tcp||443||up|3|block$" "$CONFM" && echo 1 || echo 0)"
assert_true 'Pepper VPN: обёртка' "$([ -d "$DESKM/AppArbiter Gate — Pepper VPN.app" ] && echo 1 || echo 0)"
assert_true 'HitVPN найден'       "$(printf '%s' "$OUTM" | grep -q 'HitVPN — найдено' && echo 1 || echo 0)"
assert_true 'HitVPN: вопрос про сторож' "$(printf '%s' "$OUTM" | grep -q 'Не запускать HitVPN, если рабочий VPN включён' && echo 1 || echo 0)"
assert_true 'HitVPN: сторож в конфиге' "$(grep -q "^hitvpn|HitVPN|[^|]*|$APPSM/HitVPN.app|0|allow|RU|1|tcp|corp.local|443||down|2|block$" "$CONFM" && echo 1 || echo 0)"
assert_true 'HitVPN: обёртка' "$([ -d "$DESKM/AppArbiter Gate — HitVPN.app" ] && echo 1 || echo 0)"

printf '\nДиалог: ярлык для любой программы:\n'
APPSD="$WORK/apps-d"
DESKD="$WORK/desk-d"
UAPPSD="$WORK/ua-d"
DATAD="$WORK/data-d"
mkdir -p "$APPSD/Notes.app/Contents" "$APPSD/Big App.app/Contents" "$DESKD" "$UAPPSD"
for N in Notes 'Big App'; do
    printf '<?xml version="1.0" encoding="UTF-8"?>\n<plist version="1.0"><dict><key>CFBundleIdentifier</key><string>test.%s</string></dict></plist>\n' "$N" > "$APPSD/$N.app/Contents/Info.plist"
done
ESC_BIG=$(printf '%s' "$APPSD/Big App.app" | sed 's/ /\\ /g')
ESC_NOTES=$(printf '%s' "$APPSD/Notes.app" | sed 's/ /\\ /g')
OUTD=$(printf 'y\n0\n%s\n3\n2\ny\n0\n%s\n2\n1\ncorp.local\n\n1\ny\n9\n\nn\n' "$ESC_BIG" "$ESC_NOTES" | \
    APPARBITER_DATA_DIR="$DATAD" APPARBITER_LOG_DIR="$WORK/logs-d" APPARBITER_DESKTOP="$DESKD" \
    APPARBITER_USERAPPS="$UAPPSD" APPARBITER_SEARCH_DIRS="$APPSD" \
    sh "$ROOT/macos/install-AppArbiterGate.sh" 2>&1)
CONFD="$DATAD/launchers.conf"
assert_true 'диалог: предложен после каталога' "$(printf '%s' "$OUTD" | grep -q 'Создать ярлык для другой программы? \[y/N\]' && echo 1 || echo 0)"
assert_true 'диалог: список приложений'       "$(printf '%s' "$OUTD" | grep -q "Приложения в $APPSD: 2" && echo 1 || echo 0)"
assert_true 'диалог: ручной путь с пробелом'  "$(grep -q "^big-app|Big App|[^|]*|$APPSD/Big App.app|0|allow|RU|0|tcp||443||up|3|block$" "$CONFD" && echo 1 || echo 0)"
assert_true 'диалог: Big App на столе'        "$([ -d "$DESKD/AppArbiter Gate — Big App.app" ] && echo 1 || echo 0)"
assert_true 'диалог: Big App в ~/Applications' "$([ -d "$UAPPSD/AppArbiter Gate — Big App.app" ] && echo 1 || echo 0)"
assert_true 'диалог: Сообщение о выключенных проверках' "$(printf '%s' "$OUTD" | grep -q 'Проверки выключены' && echo 1 || echo 0)"
assert_true 'диалог: сторож через меню (Notes)' "$(grep -q "^notes|Notes|[^|]*|$APPSD/Notes.app|0|allow|RU|1|tcp|corp.local|443||down|2|block$" "$CONFD" && echo 1 || echo 0)"
assert_true 'диалог: Notes обёртка на столе'  "$([ -d "$DESKD/AppArbiter Gate — Notes.app" ] && echo 1 || echo 0)"
assert_true 'диалог: неверный номер переспрошен' "$(printf '%s' "$OUTD" | grep -q 'Нет такого номера' && echo 1 || echo 0)"
assert_true 'диалог: конфиг создан даже без каталога' "$([ -f "$CONFD" ] && echo 1 || echo 0)"

printf '\nДиалог: выбор приложения по номеру:\n'
APPSD2="$WORK/apps-d2"
DESKD2="$WORK/desk-d2"
DATAD2="$WORK/data-d2"
mkdir -p "$APPSD2/Alpha.app/Contents" "$DESKD2"
printf '<?xml version="1.0" encoding="UTF-8"?>\n<plist version="1.0"><dict><key>CFBundleIdentifier</key><string>test.alpha</string></dict></plist>\n' > "$APPSD2/Alpha.app/Contents/Info.plist"
OUTD2=$(printf 'y\n1\n\n1\nn\n' | \
    APPARBITER_DATA_DIR="$DATAD2" APPARBITER_LOG_DIR="$WORK/logs-d2" APPARBITER_DESKTOP="$DESKD2" \
    APPARBITER_USERAPPS="$WORK/ua-d2" APPARBITER_SEARCH_DIRS="$APPSD2" \
    sh "$ROOT/macos/install-AppArbiterGate.sh" 2>&1)
assert_true 'диалог: выбор по номеру — обёртка' "$([ -d "$DESKD2/AppArbiter Gate — Alpha.app" ] && echo 1 || echo 0)"
assert_true 'диалог: выбор по номеру — страна RU по умолчанию' "$(grep -q "^alpha|Alpha|[^|]*|$APPSD2/Alpha.app|1|allow|RU|0|tcp||443||up|3|block$" "$DATAD2/launchers.conf" && echo 1 || echo 0)"
assert_true 'диалог: строка выбора показана' "$(printf '%s' "$OUTD2" | grep -q "$APPSD2/Alpha.app" && echo 1 || echo 0)"

printf '\nИТОГ: %s PASS, %s FAIL\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ] || exit 1
exit 0
