#!/usr/bin/env python3
"""Сборка дистрибутива AppArbiter: чистая папка, zip для Windows и tar.gz для macOS.

Раскладка репозитория и дистрибутива различается:
  репозиторий: USER_INSTRUCTIONS.md в корне, QUICKSTART.md в docs/
  дистрибутив: QUICKSTART.md в корне, USER_INSTRUCTIONS.md в docs/

После переноса относительные ссылки в копиях чинятся (репозиторий не трогается).
Файлы копируются побайтово, UTF-8 BOM у .ps1 сохраняется.

Запуск:
  python3 tools/build-dist.py --out /tmp/apparbiter-dist --zip /tmp/AppArbiter-<ver>-win.zip
"""
import argparse
import hashlib
import os
import re
import shutil
import sys
import tarfile
import zipfile
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent

# (путь в репозитории, путь в дистрибутиве)
LAYOUT = [
    ("AppArbiter.ps1", "AppArbiter.ps1"),
    ("AppArbiter.Acl.ps1", "AppArbiter.Acl.ps1"),
    ("AppArbiterSetup.ps1", "AppArbiterSetup.ps1"),
    ("TrayIcon.ps1", "TrayIcon.ps1"),
    ("AppArbiterConfig.ps1", "AppArbiterConfig.ps1"),
    ("AppArbiterShortcuts.ps1", "AppArbiterShortcuts.ps1"),
    ("Install-AppArbiter.ps1", "Install-AppArbiter.ps1"),
    ("Install-Tray.ps1", "Install-Tray.ps1"),
    ("Start-WorkApp.ps1", "Start-WorkApp.ps1"),
    ("clients.catalog.json", "clients.catalog.json"),
    ("INSTALL.cmd", "INSTALL.cmd"),
    ("docs/QUICKSTART.md", "QUICKSTART.md"),
    ("LICENSE", "LICENSE"),
    ("USER_INSTRUCTIONS.md", "docs/USER_INSTRUCTIONS.md"),
    ("docs/ARCHITECTURE.md", "docs/ARCHITECTURE.md"),
    ("docs/VPN_CLIENT_CATALOG.md", "docs/VPN_CLIENT_CATALOG.md"),
    ("docs/AGENT-GUIDE.md", "docs/AGENT-GUIDE.md"),
    ("docs/agent-manifest.json", "docs/agent-manifest.json"),
]

# macOS: только поставочные файлы Gate, без tests/ и служебных папок репозитория
MACOS_LAYOUT = [
    ("macos/AppArbiterGate.sh", "AppArbiterGate.sh"),
    ("macos/install-AppArbiterGate.sh", "install-AppArbiterGate.sh"),
    ("macos/uninstall-AppArbiterGate.sh", "uninstall-AppArbiterGate.sh"),
    ("macos/set-AppArbiterGateCheck.sh", "set-AppArbiterGateCheck.sh"),
    ("macos/QUICKSTART.md", "QUICKSTART.md"),
    ("macos/USER_INSTRUCTIONS.md", "USER_INSTRUCTIONS.md"),
    ("macos/AGENT-GUIDE.md", "AGENT-GUIDE.md"),
    ("docs/agent-manifest.json", "agent-manifest.json"),
    ("docs/TESTING-macOS.md", "TESTING.md"),
    ("LICENSE", "LICENSE"),
]

LINK_RE = re.compile(r"\]\(([^)\s]+)\)")


def read_version() -> str:
    text = (REPO / "AppArbiter.ps1").read_bytes().decode("utf-8-sig")
    m = re.search(r"\$AppVersion\s*=\s*'([^']+)'", text)
    if not m:
        sys.exit("не нашёл $AppVersion в AppArbiter.ps1")
    return m.group(1)


def resolves_inside(out: Path, md: Path, target: str) -> bool:
    """Ссылка живая только если файл существует ВНУТРИ дистрибутива.

    Без этой границы `../USER_INSTRUCTIONS.md` из корневого QUICKSTART.md
    разрешается в файл репозитория при сборке в чекауте CI и остаётся битым
    в готовом архиве.
    """
    resolved = (md.parent / target).resolve()
    return resolved.is_relative_to(out) and resolved.exists()


def fix_links(out: Path) -> list[str]:
    """Чинит относительные ссылки в .md после переноса файлов."""
    by_name: dict[str, list[Path]] = {}
    for p in out.rglob("*"):
        if p.is_file():
            by_name.setdefault(p.name, []).append(p)

    changed = []
    for md in sorted(out.rglob("*.md")):
        raw = md.read_bytes()
        bom = raw.startswith(b"\xef\xbb\xbf")
        text = raw.decode("utf-8-sig")
        original = text

        def repl(m: re.Match) -> str:
            target = m.group(1)
            if target.startswith(("http://", "https://", "#", "mailto:")):
                return m.group(0)
            path_part, _, anchor = target.partition("#")
            if not path_part:
                return m.group(0)
            if resolves_inside(out, md, path_part):
                return m.group(0)
            candidates = by_name.get(Path(path_part).name, [])
            if len(candidates) != 1:
                return m.group(0)
            new = Path(
                os.path.relpath(candidates[0], md.parent)
            ).as_posix()
            return "](" + new + ("#" + anchor if anchor else "") + ")"

        text = LINK_RE.sub(repl, text)
        if text != original:
            data = text.encode("utf-8")
            md.write_bytes(b"\xef\xbb\xbf" + data if bom else data)
            changed.append(md.relative_to(out).as_posix())
    return changed


def check_links(out: Path) -> list[str]:
    broken = []
    for md in sorted(out.rglob("*.md")):
        text = md.read_bytes().decode("utf-8-sig")
        for target in LINK_RE.findall(text):
            if target.startswith(("http://", "https://", "#", "mailto:")):
                continue
            path_part = target.partition("#")[0]
            if path_part and not resolves_inside(out, md, path_part):
                broken.append(f"{md.relative_to(out)} -> {target}")
    return broken


def check_bom(out: Path) -> list[str]:
    bad = []
    for ps1 in sorted(out.rglob("*.ps1")):
        if not ps1.read_bytes().startswith(b"\xef\xbb\xbf"):
            bad.append(ps1.relative_to(out).as_posix())
    return bad


def build_tree(layout, out: Path, executable: bool = False) -> list[str]:
    if out.exists():
        shutil.rmtree(out)
    out.mkdir(parents=True)
    for src, dst in layout:
        s = REPO / src
        if not s.is_file():
            sys.exit(f"нет файла: {src}")
        d = out / dst
        d.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(s, d)  # побайтово, BOM сохраняется
        if executable and d.suffix == ".sh":
            d.chmod(0o755)
    return sorted(p.relative_to(out).as_posix() for p in out.rglob("*") if p.is_file())


def write_sha256(path: Path) -> str:
    digest = hashlib.sha256(path.read_bytes()).hexdigest()
    path.with_suffix(path.suffix + ".sha256").write_text(
        f"{digest}  {path.name}\n", encoding="utf-8"
    )
    return digest


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", required=True, help="папка дистрибутива (пересоздаётся)")
    ap.add_argument("--zip", help="куда положить zip (имя обычно AppArbiter-<ver>-win.zip)")
    ap.add_argument("--macos-out", help="папка дистрибутива macOS (пересоздаётся)")
    ap.add_argument("--macos-tar", help="куда положить tar.gz (AppArbiter-<ver>-macos.tar.gz)")
    args = ap.parse_args()
    if args.macos_tar and not args.macos_out:
        sys.exit("--macos-tar требует --macos-out")

    version = read_version()
    out = Path(args.out).resolve()
    files = build_tree(LAYOUT, out)

    changed = fix_links(out)
    broken = check_links(out)
    no_bom = check_bom(out)

    print(f"версия: {version}")
    print(f"файлов: {len(files)}")
    print("ссылки починены в:", changed or "—")
    print("broken links:", broken or "NONE")
    print(".ps1 без BOM:", no_bom or "NONE")
    if broken or no_bom:
        sys.exit(1)

    if args.zip:
        zpath = Path(args.zip).resolve()
        zpath.parent.mkdir(parents=True, exist_ok=True)
        with zipfile.ZipFile(zpath, "w", zipfile.ZIP_DEFLATED) as z:
            for rel in files:
                z.write(out / rel, rel)
        digest = write_sha256(zpath)
        print(f"zip: {zpath} ({zpath.stat().st_size} байт)")
        print(f"sha256: {digest}")

    if args.macos_tar:
        mout = Path(args.macos_out).resolve()
        mfiles = build_tree(MACOS_LAYOUT, mout, executable=True)
        mchanged = fix_links(mout)
        mbroken = check_links(mout)
        print(f"macOS файлов: {len(mfiles)}")
        print("macOS ссылки починены в:", mchanged or "—")
        print("macOS broken links:", mbroken or "NONE")
        if mbroken:
            sys.exit(1)
        tpath = Path(args.macos_tar).resolve()
        tpath.parent.mkdir(parents=True, exist_ok=True)
        with tarfile.open(tpath, "w:gz") as tar:
            for rel in mfiles:
                info = tar.gettarinfo(str(mout / rel), arcname=rel)
                info.uid = info.gid = 0
                info.uname = info.gname = "root"
                with open(mout / rel, "rb") as fh:
                    tar.addfile(info, fh)
        # проверка: права на выполнение дошли до архива
        with tarfile.open(tpath, "r:gz") as tar:
            members = tar.getmembers()
            noexec = [m.name for m in members if m.name.endswith(".sh") and not (m.mode & 0o111)]
            names = {m.name for m in members}
        required = {dst for _, dst in MACOS_LAYOUT}
        missing = required - names
        print(f"tar.gz: {tpath} ({tpath.stat().st_size} байт)")
        print("macOS .sh без +x:", noexec or "NONE")
        if noexec or missing:
            sys.exit(f"macOS архив неполон: нет {missing}, без +x {noexec}")
        print(f"macOS sha256: {write_sha256(tpath)}")


if __name__ == "__main__":
    main()