#!/usr/bin/env python3
"""build-dist-test.py — защита путей, маркер и атомарность сборки (находка 06)."""
import importlib.util
import json
import re
import shutil
import subprocess
import tarfile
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

        spec = importlib.util.spec_from_file_location("build_dist_mod", script)
        mod = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(mod)

        dist = tmp / "dist-x"
        mac_dist = tmp / "dist-mac-x"
        zpath = tmp / "out.zip"
        tpath = tmp / "out.tar.gz"
        r = run("--out", str(dist), "--zip", str(zpath), "--macos-out", str(mac_dist), "--macos-tar", str(tpath))
        check("сборка в новый --out", r.returncode == 0, r.stderr + r.stdout)
        check("сборка: broken links NONE", "broken links: NONE" in r.stdout and "macOS broken links: NONE" in r.stdout, r.stdout[-500:])
        check("сборка: .ps1 без BOM NONE", ".ps1 без BOM: NONE" in r.stdout)
        check("сборка: macOS .sh без +x NONE", "macOS .sh без +x: NONE" in r.stdout)
        check("маркер сборки создан", (dist / ".apparbiter-dist").is_file() and (mac_dist / ".apparbiter-dist").is_file())
        check("файлы поставки на месте", (dist / "AppArbiter.ps1").is_file() and (dist / "docs" / "agent-manifest.json").is_file())
        with zipfile.ZipFile(zpath) as z:
            names = set(z.namelist())
            win_manifest = json.loads(z.read("docs/agent-manifest.json").decode("utf-8"))
        check("маркер не входит в zip", ".apparbiter-dist" not in names and "AppArbiter.ps1" in names)
        check("состав Windows-архива совпадает с LAYOUT", names == {d for _, d in mod.LAYOUT}, f"{len(names)} vs {len(mod.LAYOUT)}")
        check("пути манифеста Windows существуют в архиве", all(v in names for v in win_manifest["docs"].values()), str(win_manifest.get("docs")))
        with tarfile.open(tpath, "r:gz") as tar:
            mnames = {m.name for m in tar.getmembers()}
            mac_manifest = json.loads(tar.extractfile("agent-manifest.json").read().decode("utf-8"))
        check("состав macOS-архива совпадает с MACOS_LAYOUT", mnames == {d for _, d in mod.MACOS_LAYOUT}, f"{len(mnames)} vs {len(mod.MACOS_LAYOUT)}")
        check("пути манифеста macOS существуют в архиве", all(v in mnames for v in mac_manifest["docs"].values()), str(mac_manifest.get("docs")))
        check("манифест Windows: user и quickstartWindows", win_manifest["docs"].get("user") == "docs/USER_INSTRUCTIONS.md" and win_manifest["docs"].get("quickstartWindows") == "QUICKSTART.md", str(win_manifest.get("docs")))
        check("манифест macOS: agent и quickstartMacos", mac_manifest["docs"].get("agent") == "AGENT-GUIDE.md" and mac_manifest["docs"].get("quickstartMacos") == "QUICKSTART.md", str(mac_manifest.get("docs")))
        # находка 22: в архиве нет markdown-ссылок, которые после переноса ведут на тот же файл
        self_links = []
        link_re = re.compile(r"\[([^\]]+)\]\(([^)\s]+)\)")
        for md in sorted(dist.rglob("*.md")):
            text = md.read_text(encoding="utf-8-sig")
            for label, target in link_re.findall(text):
                if target.startswith(("http://", "https://", "#", "mailto:")):
                    continue
                tp = (md.parent / target.split("#")[0]).resolve()
                if tp == md.resolve():
                    self_links.append(f"{md.relative_to(dist)} -> {target}")
        check("сборка Windows: нет ссылок на самих себя", not self_links, "; ".join(self_links))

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
