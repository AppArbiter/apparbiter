#!/usr/bin/env python3
"""release-check.py — сверка версии в коде с последним опубликованным релизом.

Ссылка «последняя версия» ведёт на GitHub Releases. Если релизы не публиковались,
она открывает старый тег — это незаметно, пока кто-то не нажмёт. Скрипт показывает
расхождение и в CI печатает предупреждение-аннотацию.

Использование:
    python3 tools/release-check.py
    python3 tools/release-check.py --strict     # код 1 при расхождении
    python3 tools/release-check.py --json       # машиночитаемо
    python3 tools/release-check.py --fail-on-pending   # код 1 при незаархивированных витках OpenSpec
"""

from __future__ import annotations

import argparse
import json
import os
import re
import sys
import urllib.error
import urllib.request
from pathlib import Path

REPO = "AppArbiter/apparbiter"
API = f"https://api.github.com/repos/{REPO}/releases?per_page=30"
API_LATEST = f"https://api.github.com/repos/{REPO}/releases/latest"


def read_code_version(root: Path) -> tuple[str, str]:
    ps = (root / "AppArbiter.ps1").read_bytes().decode("utf-8-sig")
    m = re.search(r"\$AppVersion\s*=\s*'([^']+)'", ps)
    win = m.group(1) if m else "?"
    sh = (root / "macos/AppArbiterGate.sh").read_text(encoding="utf-8")
    mm = re.search(r"G_VERSION='([^']+)'", sh)
    mac = mm.group(1) if mm else "?"
    return win, mac


def pending_changes(root: Path) -> list[str]:
    """Витки OpenSpec, которые ещё не заархивированы (каталог openspec/changes/<id>)."""
    d = root / "openspec" / "changes"
    if not d.is_dir():
        return []
    return sorted(p.name for p in d.iterdir()
                  if p.is_dir() and p.name != "archive" and not p.name.startswith("."))


def print_pending(pending: list[str]) -> None:
    if not pending:
        print("Незаархивированных витков OpenSpec: нет.")
        return
    shown = ", ".join(pending[:5]) + (" …" if len(pending) > 5 else "")
    print(f"Незаархивированных витков OpenSpec: {len(pending)} — {shown}")
    print(f"::warning::Незаархивированные витки OpenSpec: {len(pending)}. "
          f"Архив — в том же коммите, что bump и CHANGELOG (AGENTS.md); перед тегом `openspec list` пуст.")


def fetch(url: str) -> tuple[int, object]:
    req = urllib.request.Request(url, headers={"Accept": "application/vnd.github+json",
                                               "User-Agent": "apparbiter-release-check"})
    try:
        with urllib.request.urlopen(req, timeout=20) as r:
            return r.status, json.loads(r.read().decode("utf-8"))
    except urllib.error.HTTPError as e:
        return e.code, None
    except Exception as e:  # сеть, прокси, таймаут
        return 0, {"error": str(e)}


def main(argv: list[str]) -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--strict", action="store_true")
    ap.add_argument("--json", action="store_true")
    ap.add_argument("--root")
    ap.add_argument("--fail-on-pending", action="store_true",
                    help="код 1, если есть незаархивированные витки OpenSpec (гейт перед тегом)")
    args = ap.parse_args(argv)

    root = Path(args.root).resolve() if args.root else Path(__file__).resolve().parent.parent
    win, mac = read_code_version(root)
    pending = pending_changes(root)

    status, data = fetch(API_LATEST)
    if status != 200 or not isinstance(data, dict) or "tag_name" not in data:
        msg = f"не удалось получить релизы GitHub (статус {status})"
        if status == 404:
            msg = "опубликованных релизов нет"
        if args.json:
            print(json.dumps({"ok": False, "warning": msg, "version": win, "macos": mac,
                              "pendingChanges": pending, "pendingCount": len(pending)},
                             ensure_ascii=False))
        else:
            print(f"Предупреждение: {msg}. Версия в коде: {win} ({mac}).")
            print_pending(pending)
        # нет сети/релизов — это не ошибка сборки, но и не «всё хорошо»
        if args.fail_on_pending and pending:
            return 1
        return 0 if not args.strict else 1

    tag = str(data.get("tag_name", ""))
    published = tag.lstrip("v")
    ok = (published == win)

    status_all, all_rel = fetch(API)
    tags = []
    if status_all == 200 and isinstance(all_rel, list):
        tags = [str(r.get("tag_name", "")).lstrip("v") for r in all_rel]

    if args.json:
        print(json.dumps({
            "ok": ok,
            "version": win,
            "macos": mac,
            "latestRelease": published,
            "latestTag": tag,
            "releases": tags,
            "pendingChanges": pending,
            "pendingCount": len(pending),
        }, ensure_ascii=False))
    else:
        print(f"Версия в коде:      {win} ({mac})")
        print(f"Последний релиз:    {tag}" + (f" (опубликован {data.get('published_at', '')[:10]})" if data.get("published_at") else ""))
        if tags:
            print(f"Всего релизов:      {len(tags)} — {', '.join('v' + t for t in tags[:5])}")
        print_pending(pending)
        if ok:
            print("Версии совпадают: ссылка «последняя версия» ведёт на актуальный релиз.")
        else:
            print(f"РАСХОЖДЕНИЕ: ссылка releases/latest открывает {tag}, а в коде {win}.")
            print(f"Действие: git tag v{win} && git push origin v{win} — workflow release соберёт ассеты.")
            # GitHub-аннотация: попадёт в «Annotations» задания
            print(f"::warning::Последний опубликованный релиз {tag}, в коде {win}. "
                  f"Ссылка «последняя версия» ведёт на старую сборку.")

    if args.fail_on_pending and pending:
        return 1
    if not ok and args.strict:
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))