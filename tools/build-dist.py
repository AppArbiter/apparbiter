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
import json
import os
import re
import shutil
import sys
import tarfile
import tempfile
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

LINK_RE = re.compile(r"\[([^\]]+)\]\(([^)\s]+)\)")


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
            label, target = m.group(1), m.group(2)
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
            if candidates[0].resolve() == md.resolve():
                # ссылка ведёт на сам файл после переноса — оставляем текст, не само-ссылку
                return label
            new = Path(
                os.path.relpath(candidates[0], md.parent)
            ).as_posix()
            return "[" + label + "](" + new + ("#" + anchor if anchor else "") + ")"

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
        for _, target in LINK_RE.findall(text):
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


DIST_MARKER = ".apparbiter-dist"


def localize_manifest(out: Path, layout) -> dict:
    """Приводит пути docs в agent-manifest.json к раскладке архива (находка 64)."""
    src2dst = {s: d for s, d in layout}
    dsts = {d for _, d in layout}
    dst_by_name: dict[str, list[str]] = {}
    for _, d in layout:
        dst_by_name.setdefault(Path(d).name, []).append(d)
    manifest_dst = src2dst.get("docs/agent-manifest.json")
    if not manifest_dst:
        return {}
    path = out / manifest_dst
    if not path.is_file():
        return {}
    data = json.loads(path.read_text(encoding="utf-8"))
    docs = data.get("docs")
    changed = {}
    if isinstance(docs, dict):
        new_docs = {}
        for key, val in docs.items():
            target = None
            if key == "quickstartWindows":
                target = src2dst.get("docs/QUICKSTART.md")
            elif key == "quickstartMacos":
                target = src2dst.get("macos/QUICKSTART.md")
            elif isinstance(val, str):
                if val in src2dst:
                    target = src2dst[val]
                elif val in dsts:
                    target = val
                else:
                    cands = dst_by_name.get(Path(val).name, [])
                    if len(cands) == 1:
                        target = cands[0]
            if target:
                new_docs[key] = target
                if target != val:
                    changed[key] = target
            else:
                changed[key] = None
        data["docs"] = new_docs
    if changed:
        path.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    return changed


def check_out_path(out: Path, what: str = "--out", force: bool = False) -> None:
    """Защита от опасных целей сборки: удаление этих каталогов необратимо (находка 06)."""
    home = Path.home().resolve()
    reasons = []
    if out == Path(out.anchor):
        reasons.append("корень файловой системы")
    if out == REPO:
        reasons.append("каталог репозитория")
    if out in REPO.parents:
        reasons.append("родительский каталог репозитория")
    if REPO in out.parents:
        reasons.append("путь внутри репозитория")
    if out == home or out in home.parents:
        reasons.append("домашний каталог или его предок")
    try:
        if out.is_mount():
            reasons.append("точка монтирования")
    except OSError:
        pass
    if reasons:
        sys.exit(f"отказ: {what} {out} — {', '.join(reasons)}; удаление каталога небезопасно")
    if out.exists():
        if not out.is_dir():
            sys.exit(f"отказ: {what} {out} существует и не является каталогом")
        if not (out / DIST_MARKER).is_file() and not force:
            sys.exit(
                f"отказ: {what} {out} существует, но не является сборкой AppArbiter "
                f"(нет маркера {DIST_MARKER}); укажите другой путь или --force"
            )


def build_tree(layout, out: Path, executable: bool = False, force: bool = False,
               what: str = "--out") -> list[str]:
    check_out_path(out, what, force)
    out.parent.mkdir(parents=True, exist_ok=True)
    tmp = Path(tempfile.mkdtemp(prefix=out.name + ".tmp-", dir=str(out.parent)))
    backup = None
    try:
        for src, dst in layout:
            s = REPO / src
            if not s.is_file():
                sys.exit(f"нет файла: {src}")
            d = tmp / dst
            d.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(s, d)  # побайтово, BOM сохраняется
            if executable and d.suffix == ".sh":
                d.chmod(0o755)
        localize_manifest(tmp, layout)
        marker = tmp / DIST_MARKER
        marker.write_text("apparbiter-dist\n", encoding="utf-8")
        files = sorted(
            p.relative_to(tmp).as_posix()
            for p in tmp.rglob("*")
            if p.is_file() and p != marker
        )
        # Атомарная замена: прежний каталог уводим в сторону, новый ставим на место.
        if out.exists():
            backup = out.parent / (out.name + ".old-" + str(os.getpid()))
            n = 1
            while backup.exists():
                backup = out.parent / (out.name + ".old-" + str(os.getpid()) + "-" + str(n))
                n += 1
            os.replace(out, backup)
        try:
            os.replace(tmp, out)
        except BaseException:
            if backup is not None and backup.exists() and not out.exists():
                os.replace(backup, out)
            raise
        if backup is not None:
            shutil.rmtree(backup)
        return files
    finally:
        if tmp.exists():
            shutil.rmtree(tmp, ignore_errors=True)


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
    ap.add_argument("--force", action="store_true",
                    help="перезаписать существующий --out/--macos-out без маркера сборки")
    args = ap.parse_args()
    if args.macos_tar and not args.macos_out:
        sys.exit("--macos-tar требует --macos-out")

    version = read_version()
    out = Path(args.out).resolve()
    mout = Path(args.macos_out).resolve() if args.macos_out else None
    check_out_path(out, "--out", args.force)
    if mout is not None:
        check_out_path(mout, "--macos-out", args.force)
        if mout == out:
            sys.exit("--out и --macos-out не могут совпадать")
    files = build_tree(LAYOUT, out, force=args.force)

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
        mfiles = build_tree(MACOS_LAYOUT, mout, executable=True, force=args.force, what="--macos-out")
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