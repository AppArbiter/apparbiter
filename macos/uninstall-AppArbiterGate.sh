#!/bin/sh
# uninstall-AppArbiterGate.sh — удаление обёрток, конфига и лога Gate (macOS).
# Запускать из Terminal: sh uninstall-AppArbiterGate.sh
#
# Удаляются только артефакты AppArbiter Gate:
#   — .app-обёртки с нашим маркером или bundle id com.apparbiter.gate.*;
#   — launchers.conf;
#   — launcher.log.
# Исходные приложения NGate / IVA Connect и их данные не трогаются.

G_DATA_DIR="${APPARBITER_DATA_DIR:-$HOME/Library/Application Support/AppArbiter}"
G_LOG_DIR="${APPARBITER_LOG_DIR:-$HOME/Library/Logs/AppArbiter}"
G_CONF="${APPARBITER_CONF:-$G_DATA_DIR/launchers.conf}"
G_DESKTOP="${APPARBITER_DESKTOP:-$HOME/Desktop}"
G_USERAPPS="${APPARBITER_USERAPPS:-$HOME/Applications}"
# Каталоги обёрток отделены от каталогов поиска целевого ПО (APPARBITER_SEARCH_DIRS).
G_SCAN_DIRS="${APPARBITER_WRAPPER_DIRS:-$G_DESKTOP:$G_USERAPPS}"

say() { printf '%s\n' "$1"; }

gate_is_ours() {
    _o_bundle=$1
    [ -d "$_o_bundle" ] || return 1
    if [ -f "$_o_bundle/Contents/Resources/AppArbiterGate.marker" ]; then
        return 0
    fi
    _o_plist="$_o_bundle/Contents/Info.plist"
    [ -f "$_o_plist" ] || return 1
    _o_bid=$(awk -v k=CFBundleIdentifier '
        index($0, "<key>" k "</key>") {
            if (match($0, /<string>[^<]*<\/string>/)) {
                print substr($0, RSTART+8, RLENGTH-17); exit
            }
            found=1; next
        }
        found && match($0, /<string>[^<]*<\/string>/) {
            print substr($0, RSTART+8, RLENGTH-17); exit
        }
    ' "$_o_plist")
    case "$_o_bid" in
        com.apparbiter.gate.*) return 0 ;;
    esac
    return 1
}

say 'AppArbiter Gate — удаление'
say ''
say 'Будут удалены только обёртки AppArbiter Gate, их конфиг и лог.'
say 'Исходные приложения NGate / IVA Connect останутся нетронутыми.'
printf 'Продолжить? [y/N] '
read -r ANS
case "$ANS" in
    y|Y|д|Д) : ;;
    *) say 'Отменено.'; exit 0 ;;
esac

REMOVED=0
OLDIFS=$IFS
IFS=':'
for DIR in $G_SCAN_DIRS; do
    IFS=$OLDIFS
    [ -d "$DIR" ] || continue
    for BUNDLE in "$DIR"/*.app; do
        [ -d "$BUNDLE" ] || continue
        if gate_is_ours "$BUNDLE"; then
            rm -rf "$BUNDLE" && { say "  удалена обёртка: $BUNDLE"; REMOVED=$((REMOVED + 1)); }
        fi
    done
    IFS=':'
done
IFS=$OLDIFS

if [ -f "$G_CONF" ]; then
    rm -f "$G_CONF" && say "  удалён конфиг: $G_CONF"
fi
if [ -f "$G_LOG_DIR/launcher.log" ]; then
    rm -f "$G_LOG_DIR/launcher.log" && say "  удалён лог: $G_LOG_DIR/launcher.log"
fi

# Пустые каталоги AppArbiter убираем; чужие файлы внутри не удаляем.
rmdir "$G_DATA_DIR" 2>/dev/null
rmdir "$G_LOG_DIR" 2>/dev/null

say ''
say "Удалено обёрток: $REMOVED"
exit 0
