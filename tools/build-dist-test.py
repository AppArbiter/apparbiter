#!/usr/bin/env python3
"""build-dist-test.py — защита путей, маркер и атомарность сборки (находка 06)."""
import shutil
import subprocess
import sys
import tempfile
import zipfile
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent
PASS = 0
FAIL = 0


def check(name, cond, extra=""):
    global PASS, FAIL
    if cond:
        PASS += 1
        print("  ok  ", name)
    else:
        FAIL += 1
        print("  FAIL", name, extra)


def snapshot(root: Path):
    return sorted(p.relative_to(root).as_posix() for p in root.rglob("*") if p.is_file())


def main() -> int:
    with tempfile.TemporaryDirectory(prefix="arb-builddist-") as td:
        tmp = Path(td)
        copy = tmp / "repo"
        shutil.copytree(REPO, copy, ignore=shutil.ignore_patterns(".git", "__pycache__", "*.pyc"))
        script = copy / "tools" / "build-dist.py"

        def run(*args):
            return subprocess.run(
                [sys.executable, str(script), *args],
                cwd=str(copy), capture_output=True, text=True
            )

        before = snapshot(copy)
        r = run("--out", ".")
        check("--out . отказано", r.returncode != 0, r.stderr)
        check("--out . файлы не тронуты", snapshot(copy) == before)

        r = run("--out", str(copy / "sub"))
        check("--out внутри репозитория отказано", r.returncode != 0, r.stderr)
        check("--out внутри файлы не тронуты", snapshot(copy) == before)

        r = run("--out", str(tmp))
        check("--out предок репозитория отказано", r.returncode != 0, r.stderr)
        check("--out предок файлы не тронуты", snapshot(copy) == before)

        foreign = tmp / "foreign"
        foreign.mkdir()
        (foreign / "keep.txt").write_text("keep", encoding="utf-8")
        r = run("--out", str(foreign))
        check("чужой существующий каталог отказано", r.returncode != 0 and "маркера" in r.stderr, r.stderr)
        check("чужой каталог не тронут", (foreign / "keep.txt").read_text(encoding="utf-8") == "keep")

        dist = tmp / "dist-x"
        zpath = tmp / "out.zip"
        r = run("--out", str(dist), "--zip", str(zpath))
        check("сборка в новый --out", r.returncode == 0, r.stderr + r.stdout)
        check("маркер сборки создан", (dist / ".apparbiter-dist").is_file())
        check("файлы поставки на месте", (dist / "AppArbiter.ps1").is_file() and (dist / "docs" / "agent-manifest.json").is_file())
        with zipfile.ZipFile(zpath) as z:
            names = set(z.namelist())
        check("маркер не входит в zip", ".apparbiter-dist" not in names and "AppArbiter.ps1" in names)

        (dist / "extra.txt").write_text("stale", encoding="utf-8")
        r = run("--out", str(dist))
        check("повторная сборка с маркером", r.returncode == 0, r.stderr)
        check("лишний файл удалён пересборкой", not (dist / "extra.txt").exists())

        r = run("--out", str(foreign), "--force")
        check("--force перезаписывает чужой каталог", r.returncode == 0 and (foreign / ".apparbiter-dist").is_file(), r.stderr)

        foreign2 = tmp / "foreign2"
        foreign2.mkdir()
        (foreign2 / "keep.txt").write_text("keep", encoding="utf-8")
        out2 = tmp / "dist-win2"
        r = run("--out", str(out2), "--macos-out", str(foreign2), "--macos-tar", str(tmp / "mac.tar.gz"))
        check("--macos-out чужой каталог отказано", r.returncode != 0 and "маркера" in r.stderr, r.stderr)
        check("при отказе --macos-out --out не создан", not out2.exists())

        lic = copy / "LICENSE"
        saved = lic.read_bytes()
        lic.unlink()
        try:
            r = run("--out", str(dist))
            check("сбой сборки (нет файла) — ненулевой код", r.returncode != 0, r.stderr)
            check("прежняя сборка цела при сбое", (dist / "AppArbiter.ps1").is_file() and (dist / ".apparbiter-dist").is_file())
            temps = list(dist.parent.glob(dist.name + ".tmp-*"))
            check("временный каталог удалён после сбоя", not temps, str(temps))
        finally:
            lic.write_bytes(saved)

    print(f"ИТОГ: {PASS} ok, {FAIL} FAIL")
    return 1 if FAIL else 0


if __name__ == "__main__":
    sys.exit(main())
