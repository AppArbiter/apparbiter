#!/usr/bin/env python3
"""repo-meta.py — описание, сайт и темы репозитория GitHub.

Главная страница GitHub показывает заголовок и подзаголовок из метаданных
репозитория, а не из README. Этот скрипт сверяет их с `.github/repo-meta.json`
и, если дан токен, записывает.

Использование:
    python3 tools/repo-meta.py                 # проверка (по умолчанию)
    python3 tools/repo-meta.py --check         # то же, код 1 при расхождении
    python3 tools/repo-meta.py --apply         # записать (нужен GITHUB_TOKEN)
    python3 tools/repo-meta.py --apply --dry-run

Токен: переменная окружения GITHUB_TOKEN или GH_TOKEN.
Права: fine-grained token на репозиторий AppArbiter/apparbiter,
Repository permissions → Administration: Read and write.
"""

from __future__ import annotations

import argparse
import json
import os
import sys
import urllib.error
import urllib.request
from pathlib import Path

REPO = "AppArbiter/apparbiter"
API = f"https://api.github.com/repos/{REPO}"


def token() -> str | None:
    return os.environ.get("GITHUB_TOKEN") or os.environ.get("GH_TOKEN")


def request(url: str, method: str = "GET", body: dict | None = None,
            tok: str | None = None) -> tuple[int, object]:
    data = json.dumps(body).encode("utf-8") if body is not None else None
    headers = {"Accept": "application/vnd.github+json",
               "User-Agent": "apparbiter-repo-meta"}
    if tok:
        headers["Authorization"] = f"Bearer {tok}"
    if data:
        headers["Content-Type"] = "application/json"
    req = urllib.request.Request(url, data=data, headers=headers, method=method)
    try:
        with urllib.request.urlopen(req, timeout=20) as r:
            return r.status, json.loads(r.read().decode("utf-8"))
    except urllib.error.HTTPError as e:
        try:
            payload = json.loads(e.read().decode("utf-8"))
        except Exception:
            payload = {"error": e.reason}
        return e.code, payload
    except Exception as e:
        return 0, {"error": str(e)}


def load_desired(root: Path) -> dict:
    path = root / ".github/repo-meta.json"
    if not path.exists():
        raise SystemExit(f"нет файла {path}")
    d = json.loads(path.read_text(encoding="utf-8"))
    desc = str(d.get("description", "")).strip()
    if len(desc) > 350:
        raise SystemExit(f"описание длиннее 350 символов: {len(desc)}")
    topics = [str(t).strip().lower() for t in d.get("topics", []) if str(t).strip()]
    if len(topics) > 20:
        raise SystemExit(f"тем больше 20: {len(topics)}")
    return {"description": desc, "homepage": str(d.get("homepage", "")).strip(),
            "topics": sorted(set(topics))}


def show_diff(current: dict, desired: dict) -> list[str]:
    out = []
    cur_desc = (current.get("description") or "").strip()
    if cur_desc != desired["description"]:
        out.append(f"описание: сейчас {cur_desc!r}")
    cur_home = (current.get("homepage") or "").strip()
    if cur_home != desired["homepage"]:
        out.append(f"сайт: сейчас {cur_home!r}")
    cur_topics = sorted(current.get("topics") or [])
    if cur_topics != desired["topics"]:
        out.append(f"темы: сейчас {cur_topics}")
    return out


def main(argv: list[str]) -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--apply", action="store_true")
    ap.add_argument("--check", action="store_true")
    ap.add_argument("--dry-run", action="store_true")
    ap.add_argument("--root")
    args = ap.parse_args(argv)

    root = Path(args.root).resolve() if args.root else Path(__file__).resolve().parent.parent
    desired = load_desired(root)

    status, current = request(API)
    if status != 200 or not isinstance(current, dict):
        print(f"Не удалось прочитать репозиторий (статус {status}): {current}")
        return 0 if not args.check else 1

    diff = show_diff(current, desired)
    if not diff:
        print("Метаданные репозитория совпадают с .github/repo-meta.json.")
        return 0

    print("Расхождения с .github/repo-meta.json:")
    for line in diff:
        print("  -", line)
    print("  будет записано: описание %d символов, сайт %s, тем %d"
          % (len(desired["description"]), desired["homepage"] or "—", len(desired["topics"])))

    if not args.apply:
        if args.check:
            print("::warning::Метаданные репозитория GitHub расходятся с .github/repo-meta.json.")
            return 1
        print("Запустите с --apply и токеном GITHUB_TOKEN, чтобы записать.")
        return 0

    if args.dry_run:
        print("(dry-run) запрос не отправлен.")
        return 0

    tok = token()
    if not tok:
        print("Ошибка: нужен GITHUB_TOKEN (Administration: Read and write).", file=sys.stderr)
        return 2

    code, resp = request(API, method="PATCH", body=desired, tok=tok)
    if code != 200:
        print(f"Ошибка записи (статус {code}): {resp}", file=sys.stderr)
        return 1

    print("Записано. Проверка после записи:")
    status2, after = request(API)
    if status2 == 200 and isinstance(after, dict):
        left = show_diff(after, desired)
        print("  ok" if not left else "  всё ещё расходится: " + "; ".join(left))
        return 0 if not left else 1
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))