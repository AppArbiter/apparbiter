#!/bin/sh
# check-sh.sh — синтаксис и переносимость shell-скриптов macOS-версии.
# Запускается на Linux; macOS для проверки не нужен.
# Проверки: sh -n, bash -n, zsh -n (если есть), запрет bash 4+, закавыченные URL.

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
FAIL=0
COUNT=0

say() { printf '%s\n' "$1"; }

check_file() {
    f=$1
    COUNT=$((COUNT + 1))
    if sh -n "$f" 2>/tmp/check-sh.err; then
        say "  ok    sh -n   $(basename "$f")"
    else
        say "  FAIL  sh -n   $(basename "$f")"
        sed 's/^/        /' /tmp/check-sh.err
        FAIL=$((FAIL + 1))
    fi
    if command -v bash >/dev/null 2>&1; then
        if bash -n "$f" 2>/tmp/check-sh.err; then
            say "  ok    bash -n $(basename "$f")"
        else
            say "  FAIL  bash -n $(basename "$f")"
            sed 's/^/        /' /tmp/check-sh.err
            FAIL=$((FAIL + 1))
        fi
    fi
    if command -v zsh >/dev/null 2>&1; then
        if zsh -n "$f" 2>/tmp/check-sh.err; then
            say "  ok    zsh -n  $(basename "$f")"
        else
            say "  FAIL  zsh -n  $(basename "$f")"
            sed 's/^/        /' /tmp/check-sh.err
            FAIL=$((FAIL + 1))
        fi
    fi
}

say 'Синтаксис shell-скриптов:'
for f in "$ROOT"/macos/*.sh "$ROOT"/macos/tests/*.sh "$ROOT"/tools/check-sh.sh; do
    [ -f "$f" ] || continue
    check_file "$f"
done

say ''
say 'Переносимость (запрет bash 4+ и не закавыченных URL):'
for f in "$ROOT"/macos/*.sh; do
    [ -f "$f" ] || continue
    n=$(basename "$f")
    # ассоциативные массивы, mapfile, [[ ]], ${var,,}, ${var^^}
    if grep -nE 'declare -A|mapfile|readarray|\[\[[[:space:]!(]|\$\{[A-Za-z_][A-Za-z0-9_]*,,|\$\{[A-Za-z_][A-Za-z0-9_]*\^\^' "$f" > /tmp/check-sh.err; then
        say "  FAIL  bash4+    $n"
        sed 's/^/        /' /tmp/check-sh.err
        FAIL=$((FAIL + 1))
    else
        say "  ok    bash4+    $n"
    fi
    # URL с ? * [ должны быть в кавычках
    if grep -nE 'https?://[^"'"'"' ]*[?*[]' "$f" | grep -vE "'https?://|\"https?://" > /tmp/check-sh.err; then
        say "  FAIL  URL       $n"
        sed 's/^/        /' /tmp/check-sh.err
        FAIL=$((FAIL + 1))
    else
        say "  ok    URL       $n"
    fi
    # BOM недопустим: лог и скрипты macOS в UTF-8 без BOM
    if head -c 3 "$f" | od -An -tx1 | grep -q 'ef bb bf'; then
        say "  FAIL  BOM       $n"
        FAIL=$((FAIL + 1))
    else
        say "  ok    без BOM   $n"
    fi
done

say ''
if [ "$FAIL" -eq 0 ]; then
    say "ИТОГ: $COUNT файлов, находок нет"
    exit 0
fi
say "ИТОГ: $COUNT файлов, находок: $FAIL"
exit 1
