#!/bin/sh
# install-AppArbiterGate.sh — создание .app-обёрток для рабочего ПО (macOS).
# Запускать из Terminal: sh install-AppArbiterGate.sh
# Двойной клик по скрипту в Finder не использовать: этот путь вызывает Gatekeeper.
#
# Права администратора не нужны. Обёртки собираются ЛОКАЛЬНО, поэтому не получают
# com.apple.quarantine и не вызывают промпт Gatekeeper. Снимать quarantine
# с загруженных файлов запрещено — этот скрипт создаёт бандлы на месте.
#
# Каталог: рабочее ПО — CryptoPro NGate, IVA Connect, Onyx; личный VPN — Happ,
# INCY, Pepper VPN, HitVPN. Citrix исключён. Любую другую программу можно
# обернуть флагами --app или через диалог установщика.

G_VERSION='macos-1.104'
G_DATA_DIR="${APPARBITER_DATA_DIR:-$HOME/Library/Application Support/AppArbiter}"
G_LOG_DIR="${APPARBITER_LOG_DIR:-$HOME/Library/Logs/AppArbiter}"
G_CONF="${APPARBITER_CONF:-$G_DATA_DIR/launchers.conf}"
G_SELF_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
G_CORE="$G_SELF_DIR/AppArbiterGate.sh"
G_DESKTOP="${APPARBITER_DESKTOP:-$HOME/Desktop}"
G_USERAPPS="${APPARBITER_USERAPPS:-$HOME/Applications}"
G_SEARCH_DIRS="${APPARBITER_SEARCH_DIRS:-/Applications:$HOME/Applications}"

# Каталог установщика: id|шаблон имени|подпись|группа (work — рабочее ПО,
# personal — личный VPN). Один источник для списков в выводе и обхода.
G_CATALOG='ngate|ngate|CryptoPro NGate|work
iva|iva|IVA Connect|work
onyx|onyx|Onyx|work
happ|happ|Happ|personal
incy|incy|INCY|personal
pepper|pepper|Pepper VPN|personal
hitvpn|hitvpn|HitVPN|personal'

say()  { printf '%s\n' "$1"; }
warn() { printf 'Внимание: %s\n' "$1" >&2; }

if [ ! -f "$G_CORE" ]; then
    warn "не найден AppArbiterGate.sh рядом с установщиком ($G_CORE)"
    exit 1
fi

# ---------- каталог и поиск программ ----------
# Подписи каталога группы (work|personal) через запятую — для списков в выводе.
gate_catalog_names() {
    printf '%s\n' "$G_CATALOG" | awk -F'|' -v g="$1" '
        $4 == g { if (out != "") out = out ", "; out = out $3 }
        END { print out }'
}

# Все подходящие .app по шаблону имени бандла (без регистра), по одному в строке.
# Ненайденное даёт пустой вывод.
gate_find_apps() {
    _fa_pat=$1
    _fa_oldifs=$IFS
    IFS=':'
    for _fa_dir in $G_SEARCH_DIRS; do
        IFS=$_fa_oldifs
        [ -d "$_fa_dir" ] || continue
        for _fa_app in "$_fa_dir"/*.app; do
            [ -d "$_fa_app" ] || continue
            _fa_name=$(basename "$_fa_app" .app)
            _fa_lower=$(printf '%s' "$_fa_name" | tr '[:upper:]' '[:lower:]')
            case "$_fa_lower" in
                *"$_fa_pat"*)
                    printf '%s\n' "$_fa_app"
                    ;;
            esac
        done
        IFS=':'
    done
    IFS=$_fa_oldifs
}

# Все .app из каталогов поиска (для диалогового выбора произвольной программы).
gate_list_all_apps() {
    _la_oldifs=$IFS
    IFS=':'
    for _la_dir in $G_SEARCH_DIRS; do
        IFS=$_la_oldifs
        [ -d "$_la_dir" ] || continue
        for _la_app in "$_la_dir"/*.app; do
            [ -d "$_la_app" ] || continue
            printf '%s\n' "$_la_app"
        done
        IFS=':'
    done
    IFS=$_la_oldifs
}

# Значение ключа из Info.plist. plutil есть на stock macOS; awk-fallback нужен,
# если plutil недоступен или plist в XML-формате (и для прогонов на Linux).
gate_plist_value() {
    _pv_plist=$1
    _pv_key=$2
    [ -f "$_pv_plist" ] || return 1
    if command -v plutil >/dev/null 2>&1; then
        _pv_v=$(plutil -extract "$_pv_key" raw "$_pv_plist" 2>/dev/null)
        if [ -n "$_pv_v" ]; then
            printf '%s' "$_pv_v"
            return 0
        fi
    fi
    awk -v k="$_pv_key" '
        index($0, "<key>" k "</key>") {
            if (match($0, /<string>[^<]*<\/string>/)) {
                print substr($0, RSTART+8, RLENGTH-17); exit
            }
            found=1; next
        }
        found && match($0, /<string>[^<]*<\/string>/) {
            print substr($0, RSTART+8, RLENGTH-17); exit
        }
    ' "$_pv_plist"
}

gate_bundle_id() {
    gate_plist_value "$1/Contents/Info.plist" CFBundleIdentifier
}

# Экранирование текста для XML Info.plist (находка 57): имя «Tom & Jerry» с
# сырым & делает plist невалидным.
gate_xml_escape() {
    printf '%s' "$1" | sed "s/&/\&amp;/g; s/</\&lt;/g; s/>/\&gt;/g; s/\"/\&quot;/g; s/'/\&apos;/g"
}

# Поле launchers.conf не должно содержать | и переводы строки (находка 58):
# иначе строка из 15 полей превращается в 16+ и все колонки сдвигаются.
gate_bad_field() {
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

# Порт 1..65535 (находка 61: мусорный порт ломал nc и давал fail-open сторожа).
gate_valid_port() {
    case "$1" in
        ''|*[!0-9]*) return 1 ;;
    esac
    [ "${#1}" -le 5 ] || return 1
    [ "$1" -ge 1 ] && [ "$1" -le 65535 ]
}

gate_target_icon() {
    _ti_plist="$1/Contents/Info.plist"
    [ -f "$_ti_plist" ] || return 1
    _ti_name=$(gate_plist_value "$_ti_plist" CFBundleIconFile)
    [ -n "$_ti_name" ] || return 1
    case "$_ti_name" in
        *.icns) : ;;
        *) _ti_name="$_ti_name.icns" ;;
    esac
    _ti_path="$1/Contents/Resources/$_ti_name"
    [ -f "$_ti_path" ] || return 1
    printf '%s' "$_ti_path"
}

# ---------- проверка для обёртки ----------
# По умолчанию — страна RU (allow), хост выключен, onFail=block.
gate_check_defaults() {
    W_C_EN='1'; W_C_MODE='allow'; W_C_CODE='RU'
    W_H_EN='0'; W_H_METHOD='tcp'; W_H_HOST=''; W_H_PORT='443'
    W_H_URL=''; W_H_EXPECT='up'; W_H_TIMEOUT='3'; W_ONFAIL='block'
}

# Сторож рабочего VPN: страна не проверяется, рабочий хост должен быть НЕдоступен.
gate_check_guard() {
    W_C_EN='0'; W_C_MODE='allow'; W_C_CODE='RU'
    W_H_EN='1'; W_H_METHOD=$1; W_H_HOST=$2; W_H_PORT=$3
    W_H_URL=$4; W_H_EXPECT='down'; W_H_TIMEOUT='2'; W_ONFAIL='block'
}

gate_check_defaults
# id, для которых проверку задал пользователь прямо сейчас (--guard-* или ответ
# на вопрос): при слиянии их поля не перекрываются старой записью.
G_FORCE_IDS=''

# ---------- создание обёртки ----------
# gate_make_wrapper <id> <label> <target.app> <место размещения>
gate_make_wrapper() {
    _w_id=$1
    _w_label=$2
    _w_target=$3
    _w_dest=$4
    _w_name="AppArbiter Gate — $_w_label"
    _w_bundle="$_w_dest/$_w_name.app"

    if [ -e "$_w_bundle" ]; then
        if [ "$G_ASSUME_YES" = '1' ]; then
            say "  перезаписываю: $_w_bundle"
        else
            printf 'Уже существует: %s\n' "$_w_bundle"
            printf 'Перезаписать? [y/N] '
            read -r _w_ans
            case "$_w_ans" in
                y|Y|д|Д) : ;;
                *) say '  пропущено, существующий файл не тронут'; return 2 ;;
            esac
        fi
        rm -rf "$_w_bundle"
    fi

    mkdir -p "$_w_bundle/Contents/MacOS" "$_w_bundle/Contents/Resources" || return 1

    _w_bid=$(gate_bundle_id "$_w_target")
    [ -n "$_w_bid" ] || _w_bid=''
    for _w_f in "$_w_id" "$_w_label" "$_w_bid" "$_w_target" "$W_H_HOST" "$W_H_URL" "$W_H_PORT"; do
        if gate_bad_field "$_w_f"; then
            warn "недопустимое поле записи '$_w_label': символ | или перевод строки"
            return 2
        fi
    done
    _w_xml=$(gate_xml_escape "$_w_name")
    _w_bid_xml=$(gate_xml_escape "$_w_bid")

    cat > "$_w_bundle/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key>
    <string>$_w_xml</string>
    <key>CFBundleDisplayName</key>
    <string>$_w_xml</string>
    <key>CFBundleIdentifier</key>
    <string>com.apparbiter.gate.$_w_id</string>
    <key>CFBundleVersion</key>
    <string>$G_VERSION</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0</string>
    <key>CFBundleExecutable</key>
    <string>AppArbiterGate</string>
    <key>CFBundleIconFile</key>
    <string>app</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>LSUIElement</key>
    <true/>
    <key>LSMinimumSystemVersion</key>
    <string>13.0</string>
</dict>
</plist>
PLIST

    # Обёртка самодостаточна: ядро лежит внутри бандла, путь установки не важен.
    cp "$G_CORE" "$_w_bundle/Contents/Resources/AppArbiterGate.sh" || return 1
    printf '%s\n' "$G_VERSION" > "$_w_bundle/Contents/Resources/AppArbiterGate.marker"

    cat > "$_w_bundle/Contents/MacOS/AppArbiterGate" <<'RUNNER'
#!/bin/sh
HERE=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
exec /bin/sh "$HERE/../Resources/AppArbiterGate.sh" "$APPARBITER_GATE_ID"
RUNNER
    # Идентификатор зашивается в исполняемый файл обёртки.
    sed "s/\"\$APPARBITER_GATE_ID\"/'$_w_id'/" "$_w_bundle/Contents/MacOS/AppArbiterGate" > "$_w_bundle/Contents/MacOS/.tmp" && \
        mv "$_w_bundle/Contents/MacOS/.tmp" "$_w_bundle/Contents/MacOS/AppArbiterGate"
    chmod +x "$_w_bundle/Contents/MacOS/AppArbiterGate"

    _w_icon=$(gate_target_icon "$_w_target")
    if [ -n "$_w_icon" ]; then
        cp "$_w_icon" "$_w_bundle/Contents/Resources/app.icns" 2>/dev/null || \
            warn "не удалось скопировать иконку для $_w_label"
    fi

    printf '%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s\n' \
        "$_w_id" "$_w_label" "$_w_bid" "$_w_target" \
        "$W_C_EN" "$W_C_MODE" "$W_C_CODE" "$W_H_EN" "$W_H_METHOD" "$W_H_HOST" "$W_H_PORT" "$W_H_URL" "$W_H_EXPECT" "$W_H_TIMEOUT" "$W_ONFAIL" >> "$G_CONF.new"
    if [ "$W_H_EN" = '1' ] && [ "$W_H_EXPECT" = 'down' ]; then
        G_FORCE_IDS="$G_FORCE_IDS $_w_id"
    fi
    say "  создана: $_w_bundle"
    return 0
}

# ---------- сторож рабочего VPN ----------
# Вопросы способа/хоста/порта/URL; выставляют W_H_* и W_C_EN=0 (сторож).
# Код возврата 1 — хост не указан за три попытки: ярлык создавать нельзя.
ask_guard_questions() {
    gate_check_defaults
    printf 'Способ проверки: 1 — TCP host:port (надёжнее), 2 — ping, 3 — HTTP-ответ 2xx/3xx [1] '
    read -r _g_m
    _g_method='tcp'
    case "$_g_m" in
        2) _g_method='ping' ;;
        3) _g_method='http' ;;
    esac
    _g_host=''
    _g_try=0
    while [ -z "$_g_host" ] && [ "$_g_try" -lt 3 ]; do
        _g_try=$((_g_try + 1))
        printf 'Рабочий хост (имя или IP, например mob22.example.com): '
        read -r _g_host || _g_host=''
        if [ -z "$_g_host" ]; then
            warn 'хост обязателен для сторожа: введите имя или IP'
        fi
    done
    if [ -z "$_g_host" ]; then
        say 'Хост не указан — ярлык личного VPN не создаётся.'
        return 1
    fi
    if gate_bad_field "$_g_host"; then
        warn 'недопустимое имя хоста: символ | или перевод строки'
        exit 2
    fi
    _g_port=443
    if [ "$_g_method" != 'ping' ]; then
        printf 'Порт (Enter — 443): '
        read -r _g_p
        if [ -n "$_g_p" ]; then _g_port=$_g_p; fi
        if gate_bad_field "$_g_port"; then
            warn 'недопустимый порт: символ | или перевод строки'
            exit 2
        fi
        if ! gate_valid_port "$_g_port"; then
            warn "недопустимый порт: $_g_port (нужно 1..65535)"
            exit 2
        fi
    fi
    _g_url=''
    if [ "$_g_method" = 'http' ]; then
        printf 'URL (Enter — http://хост:порт/): '
        read -r _g_url
        if gate_bad_field "$_g_url"; then
            warn 'недопустимый URL: символ | или перевод строки'
            exit 2
        fi
    fi
    gate_check_guard "$_g_method" "$_g_host" "$_g_port" "$_g_url"
    printf '  проверка: %s %s:%s — хост должен быть недоступен\n' "$_g_method" "$_g_host" "$_g_port"
    return 0
}

# Спрашивает, включать ли сторож; при согласии — ask_guard_questions.
# Возвращает код ask_guard_questions: 1 — хост не указан, ярлык не создаётся.
ask_guard() {
    gate_check_defaults
    printf 'Не запускать %s, если рабочий VPN включён?\n' "$1"
    printf '  Рабочий хост доступен только из-под рабочего VPN — проверяем, что он НЕдоступен.\n'
    printf 'Создать ярлык с такой проверкой? (y/N) '
    read -r _g_ans
    case "$_g_ans" in
        y|Y|д|Д) ask_guard_questions ;;
        *) return 0 ;;
    esac
}

# ---------- слияние конфига ----------
# Новые записи (G_CONF.new) накладываются на существующий конфиг: поля проверок
# (5..15) берутся из старой записи того же id, а записи, которых нет в новом
# наборе (созданные вручную), сохраняются как есть.
gate_merge_conf() {
    if [ ! -s "$G_CONF.new" ]; then
        rm -f "$G_CONF.new"
        return 0
    fi
    _mg_tmp="$G_CONF.merged"
    # Обёртка могла быть создана в двух местах — запись о программе одна.
    awk -F'|' '!seen[$1]++' "$G_CONF.new" > "$G_CONF.new.uniq" || return 1
    mv "$G_CONF.new.uniq" "$G_CONF.new"
    if [ -f "$G_CONF" ] && [ -s "$G_CONF" ]; then
        awk -F'|' -v OFS='|' -v force="$G_FORCE_IDS" '
            NR == FNR {
                if ($0 ~ /^#/ || $0 == "") next
                old[$1] = $0
                next
            }
            {
                forced = index(" " force " ", " " $1 " ") > 0
                if (($1 in old) && !forced) {
                    n = split(old[$1], o, "|")
                    for (i = 5; i <= 15; i++) {
                        if (i <= n && o[i] != "") $i = o[i]
                    }
                }
                print
            }
        ' "$G_CONF" "$G_CONF.new" > "$_mg_tmp" || return 1
        while IFS= read -r _mg_line; do
            case "$_mg_line" in ''|'#'*) continue ;; esac
            _mg_id=${_mg_line%%|*}
            if ! awk -F'|' -v id="$_mg_id" '$1 == id { found = 1 } END { exit !found }' "$G_CONF.new"; then
                printf '%s\n' "$_mg_line" >> "$_mg_tmp"
            fi
        done < "$G_CONF"
    else
        cp "$G_CONF.new" "$_mg_tmp" || return 1
    fi
    {
        printf '# AppArbiter Gate %s — id|label|bundleid|path|country_enabled|country_mode|country_code|host_enabled|host_method|host_host|host_port|host_url|host_expect|host_timeout|onFail\n' "$G_VERSION"
        cat "$_mg_tmp"
    } > "$G_CONF"
    rm -f "$_mg_tmp" "$G_CONF.new"
    return 0
}

# Абсолютный путь без раскрытия симлинков: на macOS /var — ссылка на /private/var,
# и `cd … && pwd` подменял путь в launchers.conf физическим (сверка с заданным падала).
gate_abs_path() {
    case "$1" in
        /*) printf '%s' "$1" ;;
        *) printf '%s/%s' "${PWD:-$(pwd)}" "$1" ;;
    esac
}

# Идентификатор из имени приложения: нижний регистр, не буквы/цифры — в дефис.
gate_slug() {
    printf '%s' "$1" | tr '[:upper:]' '[:lower:]' | \
        sed 's/[^a-z0-9]/-/g; s/--*/-/g; s/^-//; s/-$//'
}

# 8 hex-символов md5 от строки: стабильный суффикс id для не-ASCII имён и коллизий
# (находка 14). В macOS есть md5 -q, в Linux-тестах — md5sum.
gate_hash8() {
    if command -v md5 >/dev/null 2>&1; then
        printf '%s' "$1" | md5 -q 2>/dev/null | cut -c1-8
    else
        printf '%s' "$1" | md5sum | awk '{print $1}' | cut -c1-8
    fi
}

# id записи для --app: ASCII-слаг; если слаг пуст (не-ASCII имя) — app-<md5(label)>.
gate_app_id() {
    _ga_slug=$(gate_slug "$1")
    if [ -n "$_ga_slug" ]; then
        printf '%s' "$_ga_slug"
    else
        printf 'app-%s' "$(gate_hash8 "$1")"
    fi
}

# Занят ли id другим приложением (иной путь) — в текущем запуске или в launchers.conf.
gate_id_taken() {
    _gt_id=$1
    _gt_path=$2
    if [ -f "$G_IDMAP" ]; then
        if awk -F'|' -v id="$_gt_id" -v p="$_gt_path" \
            '$1 == id && $2 != p { found = 1 } END { exit !found }' "$G_IDMAP"; then
            return 0
        fi
    fi
    if [ -f "$G_CONF" ]; then
        if awk -F'|' -v id="$_gt_id" -v p="$_gt_path" \
            '$1 == id && $4 != "" && $4 != p { found = 1 } END { exit !found }' "$G_CONF"; then
            return 0
        fi
    fi
    return 1
}

# Уникальный id для приложения вне каталога: ASCII-слаг, для не-ASCII —
# app-<md5>, при занятости другим путём — хеш-суффикс (находка 14).
gate_unique_app_id() {
    _ua_label=$1
    _ua_path=$2
    _ua_id=$(gate_app_id "$_ua_label")
    if gate_id_taken "$_ua_id" "$_ua_path"; then
        _ua_base=$_ua_id
        _ua_id="${_ua_base}-$(gate_hash8 "$_ua_label")"
        warn "id '$_ua_base' уже занят другим приложением — для '$_ua_label' назначен '$_ua_id'"
        if gate_id_taken "$_ua_id" "$_ua_path"; then
            _ua_id="${_ua_base}-$(gate_hash8 "$_ua_label|$_ua_path")"
            warn "id '$_ua_base' уже занят — для '$_ua_label' назначен '$_ua_id'"
            if gate_id_taken "$_ua_id" "$_ua_path"; then
                warn "не удалось подобрать уникальный id для '$_ua_label' ($_ua_path)"
                return 1
            fi
        fi
    fi
    printf '%s' "$_ua_id"
}

usage() {
    cat <<'USAGE'
AppArbiter Gate на macOS — обёртки с проверкой перед запуском.

  sh install-AppArbiterGate.sh                 диалоги: поиск ПО каталога и ярлык для любой другой программы
  sh install-AppArbiterGate.sh --app <путь>    обернуть произвольную программу (.app) без диалогов
       [--app <путь> ...] [--to desktop|userapps|both] [--yes]
       [--guard-host <хост> [--guard-method tcp|ping|http] [--guard-port 443] [--guard-url <url>]]

  --app   путь к .app; можно указать несколько раз
  --to    куда положить обёртку: рабочий стол (по умолчанию), ~/Applications или оба
  --yes   не спрашивать подтверждений (перезаписывать существующие обёртки)
  --guard-host    включить сторож рабочего VPN: хост должен быть НЕдоступен
  --guard-method  способ проверки сторожа: tcp (по умолчанию), ping, http
  --guard-port    порт для tcp/http (по умолчанию 443)
  --guard-url     URL для http (пусто — http://хост:порт/)

Каталог: рабочее ПО — CryptoPro NGate, IVA Connect, Onyx;
личный VPN — Happ, INCY, Pepper VPN, HitVPN. Citrix исключён.
USAGE
}

# ---------- произвольные программы ----------
# Неинтерактивный режим: обёртки для указанных .app, без поиска по каталогу.
install_custom_apps() {
    if [ -n "$G_GUARD_HOST" ]; then
        gate_check_guard "$G_GUARD_METHOD" "$G_GUARD_HOST" "$G_GUARD_PORT" "$G_GUARD_URL"
        say "  проверка: $G_GUARD_METHOD $G_GUARD_HOST:$G_GUARD_PORT — хост должен быть недоступен"
    fi
    G_IDMAP="$G_DATA_DIR/.idmap"
    : > "$G_IDMAP"
    _ic_count=0
    while IFS= read -r _ic_app; do
        [ -n "$_ic_app" ] || continue
        case "$_ic_app" in
            *.app) : ;;
            *) warn "пропускаю (не .app): $_ic_app"; continue ;;
        esac
        if [ ! -d "$_ic_app" ]; then
            warn "пропускаю (нет такого бандла): $_ic_app"
            continue
        fi
        _ic_abs=$(gate_abs_path "$_ic_app")
        _ic_label=$(basename -- "$_ic_app" .app)
        if gate_bad_field "$_ic_label" || gate_bad_field "$_ic_abs"; then
            warn "недопустимое имя приложения '$_ic_label': символ | или перевод строки"
            exit 2
        fi
        _ic_id=$(gate_unique_app_id "$_ic_label" "$_ic_abs") || {
            rm -f "$G_IDMAP"
            exit 2
        }
        printf '%s|%s\n' "$_ic_id" "$_ic_abs" >> "$G_IDMAP"
        say "  $_ic_label — $_ic_abs (id $_ic_id)"
        OLDIFS=$IFS
        IFS=':'
        for DEST in $DESTS; do
            IFS=$OLDIFS
            mkdir -p "$DEST" 2>/dev/null
            gate_make_wrapper "$_ic_id" "$_ic_label" "$_ic_abs" "$DEST"
            _ic_rc=$?
            if [ "$_ic_rc" -eq 0 ]; then
                _ic_count=$((_ic_count + 1))
            elif [ "$_ic_rc" -eq 2 ]; then
                exit 2
            fi
            IFS=':'
        done
        IFS=$OLDIFS
    done < "$G_APPS_LIST"
    rm -f "$G_APPS_LIST" "$G_IDMAP"
    INSTALLED=$_ic_count
    gate_merge_conf || exit 1
    say ''
    say "Готово. Обёрток создано: $INSTALLED"
    say "Конфиг: $G_CONF"
    say ''
    say 'Проверить и изменить проверки: sh set-AppArbiterGateCheck.sh'
    say "Удаление: sh $G_SELF_DIR/uninstall-AppArbiterGate.sh"
    exit 0
}

# ---------- диалоги для произвольной программы ----------
# Место размещения обёртки; результат — в DESTS (пути через двоеточие).
ask_destination() {
    say '  Куда положить обёртку?'
    say '    1) Рабочий стол (по умолчанию)'
    say '    2) Рабочий стол и ~/Applications'
    printf '  Выбор [1/2]: '
    read -r _ad_loc || _ad_loc=''
    case "$_ad_loc" in
        2) DESTS="$G_DESKTOP:$G_USERAPPS" ;;
        *) DESTS="$G_DESKTOP" ;;
    esac
}

# Путь из ручного ввода: кавычки, экранирование пробелов Finder'ом, хвостовой
# слеш; имя без существующего пути ищется в G_SEARCH_DIRS (с .app при необходимости).
gate_resolve_app_path() {
    _rp=$1
    case "$_rp" in
        \"*\") _rp=${_rp#\"}; _rp=${_rp%\"} ;;
    esac
    _rp=$(printf '%s' "$_rp" | sed "s/\\\\ / /g; s/^'//; s/'\$//")
    while :; do
        case "$_rp" in
            */) _rp=${_rp%/} ;;
            *) break ;;
        esac
    done
    [ -n "$_rp" ] || return 1
    if [ -d "$_rp" ]; then
        case "$_rp" in
            *.app) printf '%s' "$_rp"; return 0 ;;
            *) return 1 ;;
        esac
    fi
    _rp_base=$(basename -- "$_rp")
    case "$_rp_base" in
        *.app) : ;;
        *) _rp_base="$_rp_base.app" ;;
    esac
    _rp_oldifs=$IFS
    IFS=':'
    for _rp_dir in $G_SEARCH_DIRS; do
        IFS=$_rp_oldifs
        if [ -d "$_rp_dir/$_rp_base" ]; then
            printf '%s' "$_rp_dir/$_rp_base"
            return 0
        fi
        IFS=':'
    done
    IFS=$_rp_oldifs
    return 1
}

# Выбор приложения из каталогов поиска или ручной ввод пути.
# Результат — путь в G_PICKED_APP; код 1 — пользователь пропустил.
gate_pick_app() {
    G_PICKED_APP=''
    _pa_file="$G_DATA_DIR/.applist"
    gate_list_all_apps > "$_pa_file"
    _pa_n=$(awk 'END { print NR + 0 }' "$_pa_file")
    say "  Приложения в $G_SEARCH_DIRS: $_pa_n"
    if [ "$_pa_n" -gt 0 ]; then
        awk '{ printf "    %d) %s\n", NR, $0 }' "$_pa_file"
    fi
    say '    0) ввести путь вручную'
    while :; do
        printf '  Какое приложение обернуть? [номер, 0 — ввести путь, Enter — пропустить] '
        read -r _pa_sel || _pa_sel=''
        case "$_pa_sel" in
            '') return 1 ;;
            0)
                printf '  Путь к программе (.app): '
                read -r _pa_path || _pa_path=''
                if ! _pa_resolved=$(gate_resolve_app_path "$_pa_path"); then
                    say "  Не найдено приложение (.app): $_pa_path"
                    continue
                fi
                G_PICKED_APP=$_pa_resolved
                return 0
                ;;
            *[!0-9]*)
                say '  Введите номер из списка.'
                continue
                ;;
        esac
        if [ "$_pa_sel" -ge 1 ] && [ "$_pa_sel" -le "$_pa_n" ]; then
            G_PICKED_APP=$(sed -n "${_pa_sel}p" "$_pa_file")
            return 0
        fi
        say '  Нет такого номера.'
    done
}

# ---------- основной поток ----------
say "AppArbiter Gate $G_VERSION — установка обёрток"
say ''

mkdir -p "$G_DATA_DIR" "$(dirname "$G_CONF")" || exit 1
: > "$G_CONF.new"

G_ASSUME_YES=0
G_GUARD_HOST=''
G_GUARD_METHOD='tcp'
G_GUARD_PORT='443'
G_GUARD_URL=''
G_APPS_LIST="$G_DATA_DIR/.apps.list"
: > "$G_APPS_LIST"
APPS_GIVEN=0
DEST_MODE='desktop'
while [ $# -gt 0 ]; do
    case "$1" in
        --app)
            [ $# -ge 2 ] || { warn 'после --app нужен путь к .app'; exit 2; }
            if gate_bad_field "$2"; then warn "недопустимый --app: символ | или перевод строки"; exit 2; fi
            printf '%s\n' "$2" >> "$G_APPS_LIST"
            APPS_GIVEN=1
            shift 2
            ;;
        --to)
            [ $# -ge 2 ] || { warn 'после --to нужно desktop|userapps|both'; exit 2; }
            case "$2" in
                desktop|userapps|both) DEST_MODE=$2 ;;
                *) warn "недопустимое --to: $2 (desktop|userapps|both)"; exit 2 ;;
            esac
            shift 2
            ;;
        --guard-host)
            [ $# -ge 2 ] || { warn 'после --guard-host нужно имя хоста'; exit 2; }
            if gate_bad_field "$2"; then warn "недопустимый --guard-host: символ | или перевод строки"; exit 2; fi
            G_GUARD_HOST=$2
            shift 2
            ;;
        --guard-method)
            [ $# -ge 2 ] || { warn 'после --guard-method нужно tcp|ping|http'; exit 2; }
            case "$2" in
                tcp|ping|http) G_GUARD_METHOD=$2 ;;
                *) warn "недопустимое --guard-method: $2 (tcp|ping|http)"; exit 2 ;;
            esac
            shift 2
            ;;
        --guard-port)
            [ $# -ge 2 ] || { warn 'после --guard-port нужен номер порта'; exit 2; }
            if gate_bad_field "$2"; then warn "недопустимый --guard-port: символ | или перевод строки"; exit 2; fi
            if ! gate_valid_port "$2"; then warn "недопустимый --guard-port: $2 (нужно 1..65535)"; exit 2; fi
            G_GUARD_PORT=$2
            shift 2
            ;;
        --guard-url)
            [ $# -ge 2 ] || { warn 'после --guard-url нужен URL'; exit 2; }
            if gate_bad_field "$2"; then warn "недопустимый --guard-url: символ | или перевод строки"; exit 2; fi
            G_GUARD_URL=$2
            shift 2
            ;;
        --yes) G_ASSUME_YES=1; shift ;;
        -h|--help) usage; exit 0 ;;
        *) warn "неизвестный аргумент: $1"; usage >&2; exit 2 ;;
    esac
done
case "$DEST_MODE" in
    userapps) DESTS="$G_USERAPPS" ;;
    both) DESTS="$G_DESKTOP:$G_USERAPPS" ;;
    *) DESTS="$G_DESKTOP" ;;
esac

if [ "$APPS_GIVEN" = '1' ]; then
    install_custom_apps
fi

say 'Ищу программы в /Applications и ~/Applications:'
printf '  Рабочее ПО: %s\n' "$(gate_catalog_names work)"
printf '  Личный VPN: %s\n' "$(gate_catalog_names personal)"
FOUND=0
INSTALLED=0
MATCH_FILE="$G_DATA_DIR/.matches"

while IFS='|' read -r ID PAT LABEL GROUP <&3; do
    gate_check_defaults

    gate_find_apps "$PAT" > "$MATCH_FILE"
    _MATCH_N=$(awk 'END { print NR + 0 }' "$MATCH_FILE")
    if [ "$_MATCH_N" -eq 0 ]; then
        say "  $LABEL — не найдено, пропускаю"
        continue
    fi
    FOUND=$((FOUND + 1))
    if [ "$_MATCH_N" -eq 1 ]; then
        TARGET=$(sed -n '1p' "$MATCH_FILE")
        say "  $LABEL — найдено: $TARGET"
    else
        say "  $LABEL — найдено несколько:"
        awk '{ printf "    %d) %s\n", NR, $0 }' "$MATCH_FILE"
        TARGET=''
        while [ -z "$TARGET" ]; do
            printf '  Какое приложение обернуть? [1-%d, 0 — пропустить] [1]: ' "$_MATCH_N"
            read -r _SEL || _SEL=''
            case "$_SEL" in
                '') _SEL='1' ;;
                0) say '  пропущено по выбору'; break ;;
                *[!0-9]*) say '  Введите номер из списка.'; continue ;;
            esac
            if [ "$_SEL" -ge 1 ] && [ "$_SEL" -le "$_MATCH_N" ]; then
                TARGET=$(sed -n "${_SEL}p" "$MATCH_FILE")
            else
                say '  Нет такого номера.'
            fi
        done
        if [ -z "$TARGET" ]; then
            continue
        fi
        say "  выбрано: $TARGET"
    fi

    printf 'Создать обёртку для %s? [Y/n] ' "$LABEL"
    read -r ANS || ANS=''
    case "$ANS" in
        n|N|н|Н) say '  пропущено по выбору'; continue ;;
    esac

    if [ "$GROUP" = 'personal' ]; then
        if [ -n "$G_GUARD_HOST" ]; then
            gate_check_guard "$G_GUARD_METHOD" "$G_GUARD_HOST" "$G_GUARD_PORT" "$G_GUARD_URL"
            say "  проверка: $G_GUARD_METHOD $G_GUARD_HOST:$G_GUARD_PORT — хост должен быть недоступен"
        else
            if ! ask_guard "$LABEL"; then
                say '  пропущено: без рабочего хоста ярлык не создан'
                continue
            fi
        fi
        # Личный VPN без сторожа — без проверок вовсе: страна RU заблокировала бы его за
        # границей, а onFail=block нельзя переопределить (находка 65). Сторож (W_H_EN=1)
        # сам выставляет country off в gate_check_guard.
        if [ "$W_H_EN" != '1' ]; then
            W_C_EN='0'
        fi
    fi

    ask_destination

    OLDIFS=$IFS
    IFS=':'
    for DEST in $DESTS; do
        IFS=$OLDIFS
        mkdir -p "$DEST" 2>/dev/null
        gate_make_wrapper "$ID" "$LABEL" "$TARGET" "$DEST"
        _w_rc=$?
        if [ "$_w_rc" -eq 0 ]; then
            INSTALLED=$((INSTALLED + 1))
        elif [ "$_w_rc" -eq 2 ]; then
            exit 2
        fi
        IFS=':'
    done
    IFS=$OLDIFS
done 3<<EOF
$G_CATALOG
EOF
rm -f "$MATCH_FILE"

say ''
if [ "$FOUND" -eq 0 ]; then
    say 'Рабочее ПО не найдено. Установите NGate, IVA Connect или Onyx и запустите установщик снова.'
fi

# ---------- ярлык для любой программы через диалоги ----------
say ''
G_IDMAP="$G_DATA_DIR/.idmap"
while :; do
    printf 'Создать ярлык для другой программы? [y/N] '
    read -r _AR_ANS || _AR_ANS=''
    case "$_AR_ANS" in
        y|Y|д|Д) : ;;
        *) break ;;
    esac
    if ! gate_pick_app; then
        continue
    fi
    _AR_APP="$G_PICKED_APP"
    _AR_ABS=$(gate_abs_path "$_AR_APP")
    _AR_LABEL=$(basename -- "$_AR_ABS" .app)
    if gate_bad_field "$_AR_LABEL" || gate_bad_field "$_AR_ABS"; then
        warn "недопустимое имя приложения '$_AR_LABEL': символ | или перевод строки"
        rm -f "$G_IDMAP" "$G_DATA_DIR/.applist"
        exit 2
    fi

    # Меню типа проверки в цикле: без хоста сторож не создаётся — выбор типа заново.
    while :; do
        gate_check_defaults
        printf 'Проверка перед запуском для «%s»:\n' "$_AR_LABEL"
        printf '  1) Страна выхода — RU (обычная программа, по умолчанию)\n'
        printf '  2) Сторож рабочего VPN — не запускать, если рабочий VPN включён (личный VPN)\n'
        printf '  3) Без проверок\n'
        printf 'Выбор типа проверки [1]: '
        read -r _AR_CHK || _AR_CHK=''
        case "$_AR_CHK" in
            2)
                if ask_guard_questions; then
                    break
                fi
                continue
                ;;
            3)
                W_C_EN='0'
                say '  Проверки выключены: обёртка только запускает программу.'
                break
                ;;
            *)
                break
                ;;
        esac
    done

    ask_destination

    [ -f "$G_IDMAP" ] || : > "$G_IDMAP"
    _AR_ID=$(gate_unique_app_id "$_AR_LABEL" "$_AR_ABS") || {
        rm -f "$G_IDMAP" "$G_DATA_DIR/.applist"
        exit 2
    }
    printf '%s|%s\n' "$_AR_ID" "$_AR_ABS" >> "$G_IDMAP"
    say "  $_AR_LABEL — $_AR_ABS (id $_AR_ID)"

    OLDIFS=$IFS
    IFS=':'
    for DEST in $DESTS; do
        IFS=$OLDIFS
        mkdir -p "$DEST" 2>/dev/null
        gate_make_wrapper "$_AR_ID" "$_AR_LABEL" "$_AR_ABS" "$DEST"
        _w_rc=$?
        if [ "$_w_rc" -eq 0 ]; then
            INSTALLED=$((INSTALLED + 1))
        elif [ "$_w_rc" -eq 2 ]; then
            rm -f "$G_IDMAP" "$G_DATA_DIR/.applist"
            exit 2
        fi
        IFS=':'
    done
    IFS=$OLDIFS
done
rm -f "$G_IDMAP" "$G_DATA_DIR/.applist"

say ''
if [ "$FOUND" -eq 0 ] && [ "$INSTALLED" -eq 0 ]; then
    rm -f "$G_CONF.new"
    exit 0
fi

# Конфиг перезаписывается целиком; строки-дубликаты по id убираем (обёртка могла
# быть создана в двух местах — запись о целевом приложении одна).
gate_merge_conf || exit 1

say "Готово. Обёрток создано: $INSTALLED"
say "Конфиг: $G_CONF"
say ''
say 'Запускайте рабочее ПО через обёртку «AppArbiter Gate — …», а не напрямую.'
say 'Gate проверяет страну выходного IP и не даёт запустить программу при не-RU.'
say ''
say 'Чего это не закрывает:'
say '  — VPN, включённый во время работы программы;'
say '  — запуск в обход обёртки;'
say '  — VPN с российским выходом и split-routing на роутере.'
say ''
say "Удаление: sh $G_SELF_DIR/uninstall-AppArbiterGate.sh"
exit 0
