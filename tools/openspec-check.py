#!/usr/bin/env python3
"""openspec-check.py — структурные и механические проверки OpenSpec без запуска CLI.

`openspec validate` проверяет схему, но часть правил проекта он либо принимает
молча, либо проверяет только при archive. Этот скрипт закрывает их офлайн:

- у требования в дельте есть SHALL/MUST и хотя бы один сценарий;
- у сценария есть WHEN и THEN;
- Purpose живой спеки заполнен (не TBD);
- дельта не пустая, у витка есть proposal.md и tasks.md;
- `superseded_by` в proposal ссылается на существующий виток;
- требование длиннее 500 символов — предупреждение (как у CLI);
- два незаархивированных витка не трогают одно и то же требование одной
  способности (иначе после архива первого второй становится невалидным);
- упомянутые в proposal/design/tasks/дельтах файлы существуют в репозитории
  (кроме известных runtime-файлов, создаваемых установщиком) — предупреждение,
  потому что новый файл может быть запланирован;
- маркеры нерешённых решений/заглушек (TBD, TODO, «нужно подтвердить» и т.п.)
  в артефактах витка — предупреждение для этапа верификации спецификации.

Использование:
    python3 tools/openspec-check.py
    python3 tools/openspec-check.py --json
    python3 tools/openspec-check.py --root <путь к репозиторию>
    python3 tools/openspec-check.py --self-test
"""

from __future__ import annotations

import argparse
import json
import re
import subprocess
import sys
import tempfile
from pathlib import Path

SECTION_RE = re.compile(r"^## (ADDED|MODIFIED|REMOVED|RENAMED) Requirements\s*$")
REQ_RE = re.compile(r"^### Requirement:\s*(.+?)\s*$")
SCEN_RE = re.compile(r"^#### Scenario:\s*(.+?)\s*$")
PURPOSE_RE = re.compile(r"(?ms)^## Purpose\s*\n(.*?)(?=^## |\Z)")
SUPERSEDED_RE = re.compile(r"(?im)^\s*(?:\*\*)?superseded_by(?:\*\*)?\s*:\s*([a-z0-9][a-z0-9-]*)\s*$")
SHALL_RE = re.compile(r"\b(SHALL|MUST)\b")
MARKER_RE = re.compile(
    r"\b(?:TBD|TODO|FIXME)\b|\?\?\?|"
    r"решения?,?\s+которые\s+нужно\s+подтвердить|"
    r"нужно\s+подтвердить|требует\s+подтверждения|"
    r"открытый\s+вопрос|open\s+question",
    re.IGNORECASE,
)
BACKTICK_RE = re.compile(r"`([^`\n]+)`")
LINK_RE = re.compile(r"\[[^\]]+\]\(([^)\s]+)\)")
FILE_TOKEN_RE = re.compile(
    r"^[A-Za-z0-9_.\-/]+\.(?:ps1|sh|md|json|py|yml|yaml|cmd|txt|toml)$",
    re.IGNORECASE,
)
# Файлы, которых в репозитории нет by design: их создаёт установщик/программа.
RUNTIME_FILES = {
    "config.json",
    "launchers.json",
    "launcher.log",
    "monitor.log",
    "stats.log",
    "tray.log",
    "editor.log",
    "install.log",
    "shortcuts.log",
    "learned-rules.txt",
    "pending-decision.json",
}
MAX_REQ = 500
SKIP_DIRS = {".git", "dist", "dist-macos", "__pycache__", ".pytest_cache"}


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


def build_file_index(root: Path) -> set[str]:
    names: set[str] = set()
    for p in root.rglob("*"):
        if not p.is_file():
            continue
        if any(part in SKIP_DIRS for part in p.parts):
            continue
        names.add(p.name)
    return names


def check_file_refs(path: Path, root: Path, file_names: set[str], add) -> None:
    """Предупреждает об упомянутых в артефакте файлах, которых нет в репозитории."""
    text = read(path)
    seen: set[str] = set()
    tokens: list[str] = [m.group(1).strip() for m in BACKTICK_RE.finditer(text)]
    for m in LINK_RE.finditer(text):
        target = m.group(1).split("#", 1)[0].strip()
        if target:
            tokens.append(target)
    for tok in tokens:
        if tok in seen:
            continue
        seen.add(tok)
        if not FILE_TOKEN_RE.match(tok):
            continue
        if tok.startswith(("/", "~", "\\")) or ".." in tok or "\\" in tok:
            continue
        if tok in RUNTIME_FILES:
            continue
        if (path.parent / tok).exists() or (root / tok).exists():
            continue
        if "/" not in tok and tok in file_names:
            continue
        add("warning", path, 0,
            f"упомянутый файл «{tok}» не найден в репозитории (новый файл? проверьте на этапе верификации)")


def check_markers(path: Path, add) -> None:
    """Предупреждает о маркерах нерешённых решений/заглушках в артефактах витка."""
    in_fence = False
    for no, line in enumerate(read(path).splitlines(), 1):
        if line.strip().startswith("```"):
            in_fence = not in_fence
            continue
        if in_fence:
            continue
        m = MARKER_RE.search(line)
        if m:
            add("warning", path, no,
                f"маркер нерешённого решения/заглушки «{m.group(0)}» — "
                f"подтвердите решение или уберите маркер до реализации")


def check_change(change: Path, all_ids: set[str], add) -> list[dict]:
    proposal = change / "proposal.md"
    tasks = change / "tasks.md"
    specs = sorted(change.glob("specs/*/spec.md"))
    touched: list[dict] = []
    if not proposal.is_file():
        add("error", change, 0, "нет proposal.md")
    if not tasks.is_file():
        add("error", change, 0, "нет tasks.md")
    if not specs:
        add("error", change, 0, "нет ни одной дельты specs/<capability>/spec.md")
    for sp in specs:
        check_delta(sp, add)
        items, _ = parse_delta(read(sp))
        for it in items:
            if it["section"] in ("ADDED", "MODIFIED", "REMOVED", "RENAMED"):
                touched.append({
                    "change": change.name,
                    "capability": sp.parent.name,
                    "requirement": it["requirement"],
                    "section": it["section"],
                    "path": sp,
                    "line": it["line"],
                })
    if proposal.is_file():
        m = SUPERSEDED_RE.search(read(proposal))
        if m and m.group(1) not in all_ids:
            add("error", proposal, 0, f"superseded_by ссылается на несуществующий виток «{m.group(1)}»")
    return touched


def run_check(root: Path, emit) -> dict:
    """Запускает все проверки репозитория; emit(level, path, line, message)."""
    ospec = root / "openspec"
    specs = sorted((ospec / "specs").glob("*/spec.md"))
    for sp in specs:
        text = read(sp)
        purpose = PURPOSE_RE.search(text)
        if not purpose or not purpose.group(1).strip():
            emit("error", sp, 0, "нет заполненного ## Purpose")
        elif "TBD" in purpose.group(1):
            emit("error", sp, 0, "## Purpose содержит TBD")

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

    file_names = build_file_index(root)
    touched: list[dict] = []
    for ch in changes:
        touched.extend(check_change(ch, all_ids, emit))
        for art in (ch / "proposal.md", ch / "design.md", ch / "tasks.md"):
            if art.is_file():
                check_markers(art, emit)
                check_file_refs(art, root, file_names, emit)
        for sp in sorted(ch.glob("specs/*/spec.md")):
            check_markers(sp, emit)
            check_file_refs(sp, root, file_names, emit)

    by_target: dict[tuple[str, str], list[dict]] = {}
    for t in touched:
        by_target.setdefault((t["capability"], t["requirement"]), []).append(t)
    for (cap, req), items in sorted(by_target.items()):
        change_names = sorted({t["change"] for t in items})
        if len(change_names) > 1:
            detail = ", ".join(f"{t['change']} ({t['section']})" for t in items)
            emit("error", items[0]["path"], items[0]["line"],
                 f"требование «{req}» ({cap}) затрагивают несколько незаархивированных витков: "
                 f"{detail}; архивируйте завершённый виток или перепишите дельту поверх него")
    return {"specs": specs, "changes": changes}


def report(root: Path, issues: list[dict], meta: dict, as_json: bool) -> int:
    errors = sum(1 for i in issues if i["level"] == "error")
    warnings = len(issues) - errors
    ok = errors == 0
    if as_json:
        print(json.dumps({"ok": ok, "errors": errors, "warnings": warnings,
                          "specs": len(meta["specs"]), "changes": len(meta["changes"]),
                          "issues": issues}, ensure_ascii=False, indent=1))
    else:
        print(f"спецификаций: {len(meta['specs'])}, витков: {len(meta['changes'])}")
        for i in issues:
            loc = f"{i['file']}:{i['line']}" if i["line"] else i["file"]
            print(f"  {i['level'].upper():7} {loc} — {i['message']}")
        print(f"итог: ошибок {errors}, предупреждений {warnings}")
    return 0 if ok else 1


def self_test() -> int:
    py = sys.executable
    script = str(Path(__file__).resolve())

    def run(root: Path) -> tuple[int, str]:
        r = subprocess.run([py, script, "--root", str(root)],
                           capture_output=True, text=True, encoding="utf-8")
        return r.returncode, (r.stdout or "") + (r.stderr or "")

    def make_root() -> Path:
        td = tempfile.mkdtemp(prefix="openspec-check-")
        root = Path(td)
        (root / "README.md").write_text("ok\n", encoding="utf-8")
        spec = root / "openspec/specs/demo/spec.md"
        spec.parent.mkdir(parents=True)
        spec.write_text(
            "# Demo\n\n## Purpose\n\nДемо.\n\n## Requirements\n\n"
            "### Requirement: Base\n\nThe system SHALL work.\n\n"
            "#### Scenario: Base scenario\n- **WHEN** x\n- **THEN** y\n",
            encoding="utf-8")
        return root

    def add_change(root: Path, name: str, req: str, section: str = "ADDED",
                   extra: str = "", delta_title: str | None = None) -> None:
        ch = root / "openspec/changes" / name
        (ch / "specs/demo").mkdir(parents=True, exist_ok=True)
        (ch / "proposal.md").write_text(
            f"## Why\n\nЗачем.\n\n## What Changes\n\n- {req}\n{extra}\n", encoding="utf-8")
        (ch / "tasks.md").write_text("- [ ] сделать\n", encoding="utf-8")
        title = delta_title or req
        (ch / "specs/demo/spec.md").write_text(
            f"## {section} Requirements\n\n### Requirement: {title}\n\n"
            "The system SHALL do it.\n\n"
            "#### Scenario: Work\n- **WHEN** x\n- **THEN** y\n", encoding="utf-8")

    checks = 0
    import shutil

    # 1. Чистый виток: ссылка на существующий файл, без маркеров, 0 ошибок/предупреждений.
    root = make_root()
    try:
        add_change(root, "clean-one", "Clean", extra="Файл `README.md`.")
        rc, out = run(root)
        if not (rc == 0 and "ошибок 0, предупреждений 0" in out):
            print("self-test FAIL clean:", rc, out)
            return 1
        checks += 1
    finally:
        shutil.rmtree(root, ignore_errors=True)

    # 2. Пересечение двух незаархивированных витков по одному требованию — ошибка.
    root = make_root()
    try:
        add_change(root, "one", "Same")
        add_change(root, "two", "Same")
        rc, out = run(root)
        if not (rc == 1 and "несколько незаархивированных витков" in out):
            print("self-test FAIL overlap:", rc, out)
            return 1
        checks += 1
    finally:
        shutil.rmtree(root, ignore_errors=True)

    # 3. Маркер нерешённого решения и ссылка на несуществующий файл — предупреждения.
    root = make_root()
    try:
        add_change(root, "warn-one", "Warn", extra="TODO: решить. Файл `missing.ps1`.")
        rc, out = run(root)
        if not (rc == 0 and "маркер нерешённого решения" in out and "не найден в репозитории" in out):
            print("self-test FAIL warnings:", rc, out)
            return 1
        checks += 1
    finally:
        shutil.rmtree(root, ignore_errors=True)

    # 4. Runtime-файл config.json не считается отсутствующим.
    root = make_root()
    try:
        add_change(root, "runtime-one", "Runtime", extra="Файл `config.json`.")
        rc, out = run(root)
        if not (rc == 0 and "предупреждений 0" in out):
            print("self-test FAIL runtime:", rc, out)
            return 1
        checks += 1
    finally:
        shutil.rmtree(root, ignore_errors=True)

    print(f"self-test: ok ({checks} проверок)")
    return 0


def main(argv: list[str]) -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--json", action="store_true")
    ap.add_argument("--root")
    ap.add_argument("--self-test", action="store_true")
    args = ap.parse_args(argv)

    if args.self_test:
        return self_test()

    root = Path(args.root).resolve() if args.root else Path(__file__).resolve().parent.parent
    issues: list[dict] = []

    def add(level: str, path: Path, line: int, message: str) -> None:
        try:
            rel = path.resolve().relative_to(root).as_posix()
        except Exception:
            rel = str(path)
        issues.append({"level": level, "file": rel, "line": line, "message": message})

    meta = run_check(root, add)
    return report(root, issues, meta, args.json)


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
