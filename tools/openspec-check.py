#!/usr/bin/env python3
"""openspec-check.py — структурные проверки OpenSpec без запуска CLI.

`openspec validate` проверяет схему, но часть правил проекта он либо принимает
молча, либо проверяет только при archive. Этот скрипт закрывает их офлайн:

- у требования в дельте есть SHALL/MUST и хотя бы один сценарий;
- у сценария есть WHEN и THEN;
- Purpose живой спеки заполнен (не TBD);
- дельта не пустая, у витка есть proposal.md и tasks.md;
- `superseded_by` в proposal ссылается на существующий виток;
- требование длиннее 500 символов — предупреждение (как у CLI).

Использование:
    python3 tools/openspec-check.py
    python3 tools/openspec-check.py --json
    python3 tools/openspec-check.py --root <путь к репозиторию>
"""

from __future__ import annotations

import argparse
import json
import re
import sys
from pathlib import Path

SECTION_RE = re.compile(r"^## (ADDED|MODIFIED|REMOVED|RENAMED) Requirements\s*$")
REQ_RE = re.compile(r"^### Requirement:\s*(.+?)\s*$")
SCEN_RE = re.compile(r"^#### Scenario:\s*(.+?)\s*$")
PURPOSE_RE = re.compile(r"(?ms)^## Purpose\s*\n(.*?)(?=^## |\Z)")
SUPERSEDED_RE = re.compile(r"(?im)^\s*(?:\*\*)?superseded_by(?:\*\*)?\s*:\s*([a-z0-9][a-z0-9-]*)")
SHALL_RE = re.compile(r"\b(SHALL|MUST)\b")
MAX_REQ = 500


def read(path: Path) -> str:
    return path.read_bytes().decode("utf-8-sig", errors="replace")


def parse_delta(text: str) -> tuple[list[dict], list[str]]:
    """Разбирает дельту на требования: секция, заголовок, тело (без сценариев), сценарии."""
    items: list[dict] = []
    sections: list[str] = []
    cur_sec: str | None = None
    cur_req: str | None = None
    cur_line = 0
    buf: list[str] = []
    scen: list[list] = []

    def flush() -> None:
        nonlocal cur_req, buf, scen
        if cur_req is not None:
            items.append({
                "section": cur_sec,
                "requirement": cur_req,
                "line": cur_line,
                "body": "\n".join(buf).strip(),
                "scenarios": [{"title": s[0], "body": "\n".join(s[1])} for s in scen],
            })
        cur_req = None
        buf = []
        scen = []

    for no, line in enumerate(text.splitlines(), 1):
        m = SECTION_RE.match(line)
        if m:
            flush()
            cur_sec = m.group(1)
            sections.append(cur_sec)
            continue
        m = REQ_RE.match(line)
        if m:
            flush()
            cur_req = m.group(1)
            cur_line = no
            continue
        if line.startswith("## "):
            flush()
            cur_sec = None
            continue
        m = SCEN_RE.match(line)
        if m:
            scen.append([m.group(1), []])
            continue
        if cur_req is not None:
            (scen[-1][1] if scen else buf).append(line)
    flush()
    return items, sections


def check_delta(path: Path, add) -> None:
    text = read(path)
    items, sections = parse_delta(text)
    if not sections:
        add("error", path, 1, "дельта без секции ADDED/MODIFIED/REMOVED/RENAMED Requirements")
        return
    if len(set(sections)) != len(sections):
        add("warning", path, 1, "повторяющаяся секция ADDED/MODIFIED/REMOVED/RENAMED Requirements")
    if not items:
        add("error", path, 1, "дельта не содержит ни одного требования")
    for it in items:
        if it["section"] in ("ADDED", "MODIFIED"):
            if not SHALL_RE.search(it["body"]):
                add("error", path, it["line"], f"«{it['requirement']}»: нет SHALL/MUST в тексте требования")
            if not it["scenarios"]:
                add("error", path, it["line"], f"«{it['requirement']}»: нет ни одного сценария")
            if len(it["body"]) > MAX_REQ:
                add("warning", path, it["line"],
                    f"«{it['requirement']}»: текст требования длиннее {MAX_REQ} символов ({len(it['body'])})")
            for sc in it["scenarios"]:
                if "WHEN" not in sc["body"] or "THEN" not in sc["body"]:
                    add("warning", path, it["line"],
                        f"«{it['requirement']}» / «{sc['title']}»: в сценарии нет WHEN и/или THEN")


def check_change(change: Path, all_ids: set[str], add) -> None:
    proposal = change / "proposal.md"
    tasks = change / "tasks.md"
    specs = sorted(change.glob("specs/*/spec.md"))
    if not proposal.is_file():
        add("error", change, 0, "нет proposal.md")
    if not tasks.is_file():
        add("error", change, 0, "нет tasks.md")
    if not specs:
        add("error", change, 0, "нет ни одной дельты specs/<capability>/spec.md")
    for sp in specs:
        check_delta(sp, add)
    if proposal.is_file():
        m = SUPERSEDED_RE.search(read(proposal))
        if m and m.group(1) not in all_ids:
            add("error", proposal, 0, f"superseded_by ссылается на несуществующий виток «{m.group(1)}»")


def main(argv: list[str]) -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--json", action="store_true")
    ap.add_argument("--root")
    args = ap.parse_args(argv)

    root = Path(args.root).resolve() if args.root else Path(__file__).resolve().parent.parent
    ospec = root / "openspec"
    issues: list[dict] = []

    def add(level: str, path: Path, line: int, message: str) -> None:
        try:
            rel = path.resolve().relative_to(root).as_posix()
        except Exception:
            rel = str(path)
        issues.append({"level": level, "file": rel, "line": line, "message": message})

    specs = sorted((ospec / "specs").glob("*/spec.md"))
    for sp in specs:
        text = read(sp)
        purpose = PURPOSE_RE.search(text)
        if not purpose or not purpose.group(1).strip():
            add("error", sp, 0, "нет заполненного ## Purpose")
        elif "TBD" in purpose.group(1):
            add("error", sp, 0, "## Purpose содержит TBD")

    changes_dir = ospec / "changes"
    changes = sorted(p for p in changes_dir.iterdir()
                     if p.is_dir() and p.name != "archive" and not p.name.startswith(".")) if changes_dir.is_dir() else []
    archive = changes_dir / "archive"
    all_ids = {p.name for p in changes}
    if archive.is_dir():
        for p in archive.iterdir():
            if p.is_dir():
                all_ids.add(p.name)
                if re.match(r"^\d{4}-\d{2}-\d{2}-", p.name):
                    all_ids.add(p.name[11:])
    for ch in changes:
        check_change(ch, all_ids, add)

    errors = sum(1 for i in issues if i["level"] == "error")
    warnings = len(issues) - errors
    ok = errors == 0

    if args.json:
        print(json.dumps({"ok": ok, "errors": errors, "warnings": warnings,
                          "specs": len(specs), "changes": len(changes), "issues": issues},
                         ensure_ascii=False, indent=1))
    else:
        print(f"спецификаций: {len(specs)}, витков: {len(changes)}")
        for i in issues:
            loc = f"{i['file']}:{i['line']}" if i["line"] else i["file"]
            print(f"  {i['level'].upper():7} {loc} — {i['message']}")
        print(f"итог: ошибок {errors}, предупреждений {warnings}")
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))