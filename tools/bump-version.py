#!/usr/bin/env python3
"""bump-version.py — единая смена версии AppArbiter.

Один вызов обновляет все места, где живёт номер версии, и вставляет заготовку
раздела в CHANGELOG. Проверки расхождений лежат в tools/docs-test.ps1 и в CI.

Использование:
    python3 tools/bump-version.py 1.20.0
    python3 tools/bump-version.py 1.20.0 --macos macos-1.7
    python3 tools/bump-version.py 1.20.0 --dry-run
    python3 tools/bump-version.py --self-test

Параметры:
    VERSION          новая версия Windows-линейки, X.Y.Z
    --macos VER      версия macOS, вид macos-N.M (по умолчанию minor +1)
    --date DATE      дата в CHANGELOG, YYYY-MM-DD (по умолчанию сегодня)
    --root PATH      корень репозитория (по умолчанию — на уровень выше tools/)
    --dry-run        показать изменения, ничего не писать
    --no-check       не запускать tools/docs-test.ps1 после правки
    --self-test      прогнать сценарий на временной копии файлов

Скрипт меняет: $AppVersion в PS-файлах, G_VERSION в macOS-скриптах,
README (текущая версия и macOS-версия), docs/ARCHITECTURE.md, заголовок
USER_INSTRUCTIONS.md, пример строки лога в docs/AGENT-GUIDE.md и CHANGELOG.md.
"""

from __future__ import annotations

import argparse
import datetime as dt
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

PS_FILES = [
    "AppArbiter.ps1",
    "TrayIcon.ps1",
    "AppArbiterSetup.ps1",
    "AppArbiterConfig.ps1",
    "AppArbiterShortcuts.ps1",
]
MACOS_FILES = [
    "macos/AppArbiterGate.sh",
    "macos/install-AppArbiterGate.sh",
    "macos/uninstall-AppArbiterGate.sh",
    "macos/set-AppArbiterGateCheck.sh",
]

RE_VERSION = re.compile(r"^\d+\.\d+\.\d+$")
RE_MACOS = re.compile(r"^macos-\d+\.\d+$")


class BumpError(RuntimeError):
    pass


def read_text(path: Path) -> tuple[str, bool, bool]:
    """Возвращает текст, наличие BOM и CRLF."""
    raw = path.read_bytes()
    bom = raw.startswith(b"\xef\xbb\xbf")
    text = raw.decode("utf-8-sig")
    return text, bom, "\r\n" in text


def write_text(path: Path, text: str, bom: bool, crlf: bool) -> None:
    if crlf:
        text = text.replace("\r\n", "\n").replace("\n", "\r\n")
    data = text.encode("utf-8")
    if bom:
        data = b"\xef\xbb\xbf" + data
    path.write_bytes(data)


def current_version(root: Path) -> str:
    text, _, _ = read_text(root / "AppArbiter.ps1")
    m = re.search(r"\$AppVersion\s*=\s*'([^']+)'", text)
    if not m:
        raise BumpError("не нашёл $AppVersion в AppArbiter.ps1")
    return m.group(1)


def current_macos(root: Path) -> str:
    text, _, _ = read_text(root / "macos/AppArbiterGate.sh")
    m = re.search(r"G_VERSION='(macos-\d+\.\d+)'", text)
    if not m:
        raise BumpError("не нашёл G_VERSION в macos/AppArbiterGate.sh")
    return m.group(1)


def bump_macos(version: str) -> str:
    major, minor = version.replace("macos-", "").split(".")
    return f"macos-{major}.{int(minor) + 1}"


def semver_tuple(v: str) -> tuple[int, int, int]:
    a, b, c = v.split(".")
    return int(a), int(b), int(c)


def replace_once(pattern: str, repl: str, text: str, what: str) -> str:
    new, n = re.subn(pattern, repl, text, count=1)
    if n != 1:
        raise BumpError(f"не найдено: {what}")
    return new


def plan(root: Path, version: str, macos: str, date: str) -> list[tuple[Path, str, bool, bool, str]]:
    """Считает новые тексты файлов. Ничего не пишет."""
    changes: list[tuple[Path, str, bool, bool, str]] = []

    for rel in PS_FILES:
        path = root / rel
        text, bom, crlf = read_text(path)
        new = replace_once(r"(\$AppVersion\s*=\s*')[^']+(')", rf"\g<1>{version}\g<2>", text,
                           f"$AppVersion в {rel}")
        changes.append((path, new, bom, crlf, rel))

    for rel in MACOS_FILES:
        path = root / rel
        if not path.exists():
            continue
        text, bom, crlf = read_text(path)
        if "G_VERSION='" not in text:
            continue
        new = replace_once(r"(G_VERSION=')[^']+(')", rf"\g<1>{macos}\g<2>", text,
                           f"G_VERSION в {rel}")
        changes.append((path, new, bom, crlf, rel))

    path = root / "README.md"
    text, bom, crlf = read_text(path)
    new = replace_once(r"\*\*Текущая версия:\*\* \d+\.\d+\.\d+", f"**Текущая версия:** {version}",
                       text, "строка текущей версии в README")
    new = replace_once(r"macos-\d+\.\d+ \(macOS", f"{macos} (macOS", new,
                       "macOS-версия в README")
    changes.append((path, new, bom, crlf, "README.md"))

    path = root / "docs/ARCHITECTURE.md"
    text, bom, crlf = read_text(path)
    new = replace_once(r"\*\*Версия:\*\* \d+\.\d+\.\d+", f"**Версия:** {version}", text,
                       "строка версии в docs/ARCHITECTURE.md")
    changes.append((path, new, bom, crlf, "docs/ARCHITECTURE.md"))

    path = root / "USER_INSTRUCTIONS.md"
    text, bom, crlf = read_text(path)
    new = replace_once(r"(?m)^# AppArbiter \d+\.\d+\.\d+", f"# AppArbiter {version}", text,
                       "заголовок USER_INSTRUCTIONS.md")
    changes.append((path, new, bom, crlf, "USER_INSTRUCTIONS.md"))

    path = root / "docs/AGENT-GUIDE.md"
    text, bom, crlf = read_text(path)
    new, n = re.subn(r"AppArbiter \d+\.\d+\.\d+ started", f"AppArbiter {version} started", text)
    if n:
        changes.append((path, new, bom, crlf, "docs/AGENT-GUIDE.md (пример лога)"))

    path = root / "CHANGELOG.md"
    text, bom, crlf = read_text(path)
    if re.search(rf"(?m)^## \[{re.escape(version)}\]", text):
        raise BumpError(f"раздел {version} в CHANGELOG уже есть")
    header = f"## [{version}] — {date}\n\n### Изменено\n- (опишите изменение)\n\n"
    new = replace_once(r"(?m)^## \[", header + "## [", text, "первый раздел CHANGELOG")
    changes.append((path, new, bom, crlf, "CHANGELOG.md"))

    return changes


def apply(root: Path, version: str, macos: str, date: str, dry_run: bool) -> list[str]:
    changes = plan(root, version, macos, date)
    if not dry_run:
        for path, text, bom, crlf, _ in changes:
            write_text(path, text, bom, crlf)
    return [c[4] for c in changes]


def run_check(root: Path) -> int:
    pwsh = shutil.which("pwsh") or str(Path.home() / ".local/bin/pwsh")
    script = root / "tools/docs-test.ps1"
    if not Path(pwsh).exists():
        print("  [!] pwsh не найден — проверка docs-test пропущена")
        return 0
    res = subprocess.run([pwsh, "-NoProfile", "-File", str(script)], cwd=root)
    return res.returncode


def self_test() -> int:
    """Сценарий на временной копии: bump меняет все якоря и не портит BOM/CRLF."""
    root = Path(__file__).resolve().parent.parent
    files = PS_FILES + MACOS_FILES + [
        "README.md", "docs/ARCHITECTURE.md", "USER_INSTRUCTIONS.md",
        "docs/AGENT-GUIDE.md", "CHANGELOG.md",
    ]
    with tempfile.TemporaryDirectory() as tmp:
        dst = Path(tmp)
        for rel in files:
            src = root / rel
            if not src.exists():
                continue
            (dst / rel).parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(src, dst / rel)
        old = current_version(dst)
        old_mac = current_macos(dst)
        target = "9.9.9"
        macos = bump_macos(old_mac)
        changed = apply(dst, target, macos, "2030-01-01", dry_run=False)

        problems = []
        if current_version(dst) != target:
            problems.append("$AppVersion не обновился")
        if current_macos(dst) != macos:
            problems.append("G_VERSION не обновился")
        readme, _, _ = read_text(dst / "README.md")
        if f"**Текущая версия:** {target}" not in readme or f"{macos} (macOS" not in readme:
            problems.append("README не обновился")
        arch, _, _ = read_text(dst / "docs/ARCHITECTURE.md")
        if f"**Версия:** {target}" not in arch:
            problems.append("ARCHITECTURE не обновился")
        ui, _, _ = read_text(dst / "USER_INSTRUCTIONS.md")
        if not ui.startswith(f"# AppArbiter {target}"):
            problems.append("USER_INSTRUCTIONS не обновился")
        ch, _, _ = read_text(dst / "CHANGELOG.md")
        if f"## [{target}] — 2030-01-01" not in ch:
            problems.append("CHANGELOG: раздел не вставлен")
        ps_text, bom, crlf = read_text(dst / "AppArbiter.ps1")
        if not bom or not crlf:
            problems.append("AppArbiter.ps1 потерял BOM или CRLF")
        try:
            plan(dst, target, macos, "2030-01-01")
            problems.append("повторный bump той же версии не отклонён")
        except BumpError:
            pass

        if problems:
            print("  FAIL " + "; ".join(problems))
            return 1
        print(f"  ok   bump {old} -> {target}, {old_mac} -> {macos}, файлов: {len(changed)}")
        print("  ok   повторный bump отклонён, BOM и CRLF сохранены")
        return 0


def main(argv: list[str]) -> int:
    ap = argparse.ArgumentParser(add_help=True)
    ap.add_argument("version", nargs="?")
    ap.add_argument("--macos")
    ap.add_argument("--date")
    ap.add_argument("--root")
    ap.add_argument("--dry-run", action="store_true")
    ap.add_argument("--no-check", action="store_true")
    ap.add_argument("--self-test", action="store_true")
    args = ap.parse_args(argv)

    if args.self_test:
        return self_test()

    if not args.version:
        ap.print_usage()
        return 2
    if not RE_VERSION.match(args.version):
        print(f"Ошибка: версия должна быть вида X.Y.Z, получено '{args.version}'", file=sys.stderr)
        return 2

    root = Path(args.root).resolve() if args.root else Path(__file__).resolve().parent.parent
    old = current_version(root)
    if semver_tuple(args.version) <= semver_tuple(old):
        print(f"Ошибка: новая версия {args.version} не больше текущей {old}", file=sys.stderr)
        return 2

    old_mac = current_macos(root)
    macos = args.macos or bump_macos(old_mac)
    if not RE_MACOS.match(macos):
        print(f"Ошибка: macOS-версия должна быть вида macos-N.M, получено '{macos}'", file=sys.stderr)
        return 2
    if semver_tuple(macos.replace("macos-", "") + ".0") <= semver_tuple(old_mac.replace("macos-", "") + ".0"):
        print(f"Ошибка: новая macOS-версия {macos} не больше текущей {old_mac}", file=sys.stderr)
        return 2

    date = args.date or dt.date.today().isoformat()
    try:
        changed = apply(root, args.version, macos, date, args.dry_run)
    except BumpError as e:
        print(f"Ошибка: {e}", file=sys.stderr)
        return 1

    prefix = "(dry-run) " if args.dry_run else ""
    print(f"{prefix}версия {old} -> {args.version}, macOS {old_mac} -> {macos}")
    for name in changed:
        print(f"  {name}")

    if args.dry_run:
        return 0
    if not args.no_check:
        print("\nПроверка:")
        code = run_check(root)
        if code != 0:
            print("  [!] docs-test нашёл расхождения — исправьте до коммита", file=sys.stderr)
            return code
    print("\nДальше: заполнить раздел в CHANGELOG.md, собрать поставку, закоммитить.")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))