#!/usr/bin/env python3
"""leak-check.py — защита публичного репозитория от внутренних данных.

Проверяет отслеживаемые файлы, staged-изменения или историю на:
  - слова из локального/секретного словаря (подстрока, без учёта регистра);
  - домены вне публичного allowlist (включая приватные TLD .local/.internal/...);
  - приватные IP-адреса;
  - токены и приватные ключи.

Словарь запрещённых слов в репозитории НЕ хранится:
  - локально: ~/.config/apparbiter/leak-words.txt (одно слово в строке);
  - в CI: переменная окружения LEAK_WORDS (GitHub Actions Secret).
Совпадения не печатаются — только файл, строка и правило: логи CI публичны.

Использование:
    python3 tools/leak-check.py --tracked      # все отслеживаемые файлы (CI)
    python3 tools/leak-check.py --staged       # staged-изменения (pre-commit)
    python3 tools/leak-check.py --history      # все коммиты/теги/блобы
    python3 tools/leak-check.py --self-test
"""

from __future__ import annotations

import argparse
import os
import re
import subprocess
import sys
import tempfile
import unicodedata
from pathlib import Path
from urllib.parse import urlsplit

_LINE_CACHE: dict[str, list[str]] = {}

ALLOWLIST_PATH = Path(__file__).with_name("leak-allowlist.txt")
DEFAULT_WORDS_PATH = Path("~/.config/apparbiter/leak-words.txt")

URL_RE = re.compile(r"https?://[^\s<>\"'()\[\]{}`]+", re.I)
EMAIL_RE = re.compile(r"[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}")
HOST_RE = re.compile(
    r"(?i)(?<![.\w-])"
    r"(?:[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]{2,63}"
    r"(?![.\w-])"
)
PRIVATE_IP_RE = re.compile(
    r"(?<![\d.])(?:10\.\d{1,3}\.\d{1,3}\.\d{1,3}"
    r"|192\.168\.\d{1,3}\.\d{1,3}"
    r"|172\.(?:1[6-9]|2\d|3[01])\.\d{1,3}\.\d{1,3})(?![\d.])"
)
PRIVATE_SUFFIXES = (".local", ".lan", ".internal", ".corp", ".intranet", ".home.arpa")
HOST_TLDS = {
    "com", "net", "org", "ru", "su", "ua", "by", "kz", "io", "co", "me",
    "dev", "info", "pro", "xyz", "online", "site", "is",
}
CAP_LABEL_RE = re.compile(r"^[A-Z][a-z]")
PRIVATE_ROOTS = frozenset(s[1:] for s in PRIVATE_SUFFIXES)

_WORD_RE_CACHE: dict[tuple[str, ...], re.Pattern[str]] = {}


def _word_regex(words: list[str]) -> re.Pattern[str]:
    key = tuple(words)
    rx = _WORD_RE_CACHE.get(key)
    if rx is None:
        rx = re.compile("|".join(re.escape(w) for w in words)) if words else re.compile(r"(?!x)x")
        _WORD_RE_CACHE[key] = rx
    return rx


def _add_rule(rules: list[str], rule: str) -> None:
    if rule not in rules:
        rules.append(rule)
TOKEN_RULES = (
    ("github-token", re.compile(r"\b(?:ghp|gho|ghu|ghs|ghr)_[A-Za-z0-9]{20,}\b")),
    ("github-pat", re.compile(r"\bgithub_pat_[A-Za-z0-9_]{20,}\b")),
    ("aws-key", re.compile(r"\bAKIA[0-9A-Z]{16}\b")),
    ("private-key", re.compile(r"-----BEGIN [A-Z0-9 ]*PRIVATE KEY-----")),
    ("bearer-token", re.compile(r"(?i)\bBearer\s+[A-Za-z0-9._~+/-]{20,}=*")),
    ("api-key", re.compile(r"\bsk-(?:proj-)?[A-Za-z0-9_-]{20,}\b")),
)


def normalize(text: str) -> str:
    # ASCII-строки — быстрый путь без дорогой нормализации Unicode.
    if text.isascii():
        return text.lower()
    return unicodedata.normalize("NFC", text).casefold().replace("ё", "е")


def load_words(path: Path, inline: str | None) -> list[str]:
    words: list[str] = []
    seen: set[str] = set()
    sources: list[str] = []
    if path.exists():
        sources.append(path.read_text(encoding="utf-8", errors="replace"))
    if inline:
        sources.append(inline)
    for src in sources:
        for raw in src.splitlines():
            line = raw.split("#", 1)[0].strip()
            if not line:
                continue
            word = normalize(line)
            if word and word not in seen:
                seen.add(word)
                words.append(word)
    return words


def load_allowlist(path: Path) -> tuple[set[str], set[str]]:
    domains: set[str] = set()
    emails: set[str] = set()
    if not path.exists():
        return domains, emails
    for raw in path.read_text(encoding="utf-8").splitlines():
        line = raw.split("#", 1)[0].strip().lower()
        if not line:
            continue
        if "@" in line:
            emails.add(line)
        else:
            domains.add(line.rstrip("."))
    return domains, emails


def host_allowed(host: str, domains: set[str]) -> bool:
    host = host.lower().strip("[]").rstrip(".")
    if host in domains:
        return True
    # Проверяем родительские суффиксы хоста, а не перебираем весь allowlist.
    idx = host.find(".")
    while idx != -1:
        host = host[idx + 1:]
        if host in domains:
            return True
        idx = host.find(".")
    return False


def host_is_private(host: str) -> bool:
    h = host.lower().rstrip(".")
    return h.endswith(PRIVATE_SUFFIXES) or h in PRIVATE_ROOTS


def check_line(
    line: str,
    words: list[str],
    domains: set[str],
    emails: set[str],
) -> list[str]:
    rules: list[str] = []

    norm_line = normalize(line)
    if words and _word_regex(words).search(norm_line):
        for idx, word in enumerate(words, 1):
            if word in norm_line:
                _add_rule(rules, f"слово из локального словаря #{idx}")

    # Быстрый путь: URL/email/домены/IP без точки невозможны; проверка токенов —
    # только по характерным маркерам.
    if "." in line:
        spans: list[tuple[int, int]] = []

        if "://" in line:
            for m in URL_RE.finditer(line):
                spans.append(m.span())
                raw = m.group(0).rstrip(".,;:)")
                try:
                    host = (urlsplit(raw).hostname or "").lower()
                except ValueError:
                    continue
                if not host or "." not in host:
                    continue
                if not host_allowed(host, domains):
                    _add_rule(rules, "URL вне allowlist")

        if "@" in line:
            for m in EMAIL_RE.finditer(line):
                spans.append(m.span())
                email = m.group(0).lower()
                domain = email.rsplit("@", 1)[-1]
                if email not in emails and not host_allowed(domain, domains):
                    _add_rule(rules, "email вне allowlist")

        for m in HOST_RE.finditer(line):
            if spans:
                start, end = m.span()
                inside = False
                for a, b in spans:
                    if a <= start and end <= b:
                        inside = True
                        break
                if inside:
                    continue
            raw_host = m.group(0).rstrip(".")
            # System.IO / System.Net и подобные .NET-пространства имён — не домены
            if raw_host != raw_host.lower():
                labels = raw_host.split(".")
                if any(CAP_LABEL_RE.match(label) for label in labels[:-1]):
                    continue
            host = raw_host.lower()
            tld = host.rsplit(".", 1)[-1]
            if host_is_private(host):
                if not host_allowed(host, domains):
                    _add_rule(rules, "внутренний домен")
            elif tld in HOST_TLDS:
                if not host_allowed(host, domains):
                    _add_rule(rules, "домен вне allowlist")

        if "10." in line or "192.168." in line or "172." in line:
            for m in PRIVATE_IP_RE.finditer(line):
                ip = m.group(0)
                if not host_allowed(ip, domains):
                    _add_rule(rules, "приватный IP")

    if (("gh" in norm_line and "_" in norm_line)
            or "github_pat_" in norm_line
            or "akia" in norm_line
            or "private key" in norm_line
            or "bearer" in norm_line
            or "sk-" in norm_line):
        for name, rx in TOKEN_RULES:
            if rx.search(line):
                _add_rule(rules, f"похоже на секрет: {name}")

    return rules

def scan_text(
    text: str,
    prefix: str,
    words: list[str],
    domains: set[str],
    emails: set[str],
    findings: list[str],
) -> None:
    cache = _LINE_CACHE
    for lineno, line in enumerate(text.splitlines(), 1):
        rules = cache.get(line)
        if rules is None:
            rules = check_line(line, words, domains, emails)
            cache[line] = rules
        if rules:
            for rule in rules:
                findings.append(f"FAIL  {prefix}:{lineno}  {rule}")


def scan_bytes(
    data: bytes,
    prefix: str,
    words: list[str],
    domains: set[str],
    emails: set[str],
    findings: list[str],
) -> None:
    if b"\x00" in data[:8192]:
        return
    text = data.decode("utf-8-sig", errors="replace")
    scan_text(text, prefix, words, domains, emails, findings)


def git(*args: str, binary: bool = False):
    out = subprocess.check_output(["git", *args])
    return out if binary else out.decode("utf-8", errors="replace")


def repo_root() -> Path:
    return Path(git("rev-parse", "--show-toplevel").strip())


def run_staged(root: Path, words, domains, emails, findings) -> None:
    names = git("diff", "--cached", "--name-only", "-z", "--diff-filter=ACMR").split("\0")
    for name in names:
        if not name:
            continue
        try:
            data = git("show", f":{name}", binary=True)
        except subprocess.CalledProcessError:
            continue
        scan_bytes(data, name, words, domains, emails, findings)


def run_tracked(root: Path, words, domains, emails, findings) -> None:
    names = git("ls-files", "-z").split("\0")
    for name in names:
        if not name:
            continue
        path = root / name
        if not path.is_file():
            continue
        scan_bytes(path.read_bytes(), name, words, domains, emails, findings)


def run_history(root: Path, words, domains, emails, findings) -> None:
    # 1) Сообщения коммитов
    log = git("log", "--all", "--format=%x1e%H%x1f%B")
    for chunk in log.split("\x1e"):
        if not chunk.strip():
            continue
        sha, _, message = chunk.partition("\x1f")
        scan_text(message, f"commit {sha[:10]} message", words, domains, emails, findings)

    # 2) Теги (аннотированные: сообщение тега)
    refs = git("for-each-ref", "--format=%(refname:short) %(objectname)", "refs/tags")
    for line in refs.splitlines():
        if not line.strip():
            continue
        name, _, obj = line.partition(" ")
        try:
            typ = git("cat-file", "-t", obj).strip()
            if typ == "tag":
                body = git("cat-file", "-p", obj)
                scan_text(body, f"tag {name}", words, domains, emails, findings)
        except subprocess.CalledProcessError:
            continue

    # 3) Уникальные blob'ы из достижимой истории
    objects = git("rev-list", "--objects", "--all").splitlines()
    paths: dict[str, str] = {}
    shas: list[str] = []
    for line in objects:
        line = line.rstrip("\n")
        if not line:
            continue
        sha, _, path = line.partition(" ")
        if sha not in paths:
            paths[sha] = path or sha
            shas.append(sha)
    if not shas:
        return
    batch = "".join(f"{s}\n" for s in shas).encode()
    # Один git cat-file --batch вместо отдельного процесса на каждый blob.
    out = subprocess.check_output(["git", "cat-file", "--batch"], input=batch)
    pos = 0
    total = len(out)
    while pos < total:
        nl = out.find(b"\n", pos)
        if nl < 0:
            break
        header = out[pos:nl].decode("utf-8", errors="replace").split()
        pos = nl + 1
        if len(header) != 3:
            continue
        sha, typ, size_s = header
        try:
            size = int(size_s)
        except ValueError:
            continue
        data = out[pos:pos + size]
        pos += size + 1  # data + завершающий перевод строки
        if typ != "blob":
            continue
        scan_bytes(
            data,
            f"history {sha[:10]} {paths.get(sha, sha)}",
            words,
            domains,
            emails,
            findings,
        )


def self_test() -> int:
    # Тестовые значения собираются из частей, чтобы сканер не нашёл их в своём же коде.
    word = "example" + "corp"
    words = [normalize(word), normalize("пример" + "корп")]
    domains = {"example.com", "example.org", "example.net", "example", "10.0.0.1", "127.0.0.1"}
    good_mail = "app" + "arbiterwg@" + "gmail" + ".com"
    bad_mail = "user@" + "corp" + ".ru"
    emails = {good_mail}
    good_url = "https://" + "example" + ".com/path"
    bad_url = "https://" + "intra" + "net." + "acme" + ".ru/x"
    cases = [
        ("Обсуждение " + word + "VPN", True),
        ("фраза " + "ПРИМЕР" + "КОРП-тест", True),
        ("host printer." + "lo" + "cal", True),
        ("url " + good_url, False),
        ("url " + bad_url, True),
        ("bare foo." + "bar" + ".ru", True),
        ("mail " + good_mail, False),
        ("mail " + bad_mail, True),
        ("ip 10.0.0.1", False),
        ("ip 10." + "1.2.3", True),
        ("http://127.0.0.1:3000/", False),
        ("token " + "ghp" + "_" + "A" * 30, True),
        ("обычная строка", False),
    ]
    bad = 0
    for line, expect in cases:
        got = check_line(line, words, domains, emails)
        if bool(got) != expect:
            print(f"SELF-TEST FAIL: ожидалось {expect}, получено {got}")
            bad += 1
        for rule in got:
            if word in rule or "gmail" in rule:
                print("SELF-TEST FAIL: правило раскрывает совпадение")
                bad += 1
    if bad:
        return 1
    print("self-test: ok")
    return 0


def main() -> int:
    ap = argparse.ArgumentParser(description="Проверка публичного репозитория на внутренние данные")
    mode = ap.add_mutually_exclusive_group()
    mode.add_argument("--staged", action="store_true", help="проверить staged-изменения")
    mode.add_argument("--tracked", action="store_true", help="проверить все отслеживаемые файлы")
    mode.add_argument("--history", action="store_true", help="проверить коммиты, теги и blob'ы истории")
    mode.add_argument("--self-test", action="store_true", help="самопроверка сканера")
    ap.add_argument("--words-file", type=Path, default=DEFAULT_WORDS_PATH,
                    help="локальный словарь слов (по умолчанию ~/.config/apparbiter/leak-words.txt)")
    ap.add_argument("--allowlist", type=Path, default=ALLOWLIST_PATH,
                    help="файл allowlist доменов/email")
    args = ap.parse_args()

    if args.self_test:
        return self_test()

    if not any((args.staged, args.tracked, args.history)):
        args.tracked = True

    root = repo_root()
    words_path = args.words_file.expanduser()
    words = load_words(words_path, os.environ.get("LEAK_WORDS"))
    domains, emails = load_allowlist(args.allowlist)
    if not domains:
        print(f"ошибка: не удалось прочитать allowlist {args.allowlist}", file=sys.stderr)
        return 2

    findings: list[str] = []
    _LINE_CACHE.clear()
    if args.staged:
        run_staged(root, words, domains, emails, findings)
    elif args.history:
        run_history(root, words, domains, emails, findings)
    else:
        run_tracked(root, words, domains, emails, findings)

    if findings:
        print("\n".join(findings))
        print(f"НАЙДЕНО: {len(findings)} — очистите файлы или добавьте публичное исключение в allowlist")
        return 1
    print(f"leak-check: чисто (слов в словаре: {len(words)}, разрешённых доменов: {len(domains)})")
    return 0


if __name__ == "__main__":
    sys.exit(main())
