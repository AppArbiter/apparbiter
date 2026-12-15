#!/usr/bin/env python3
"""sync-fallback.py — синхронизация встроенного fallback-каталога монитора
(AppArbiter.ps1, блок между маркерами `# >>> fallback-catalog` и `# <<< fallback-catalog`)
с clients.catalog.json (находка 30).

Использование:
  python3 tools/sync-fallback.py           — переписать блок из clients.catalog.json
  python3 tools/sync-fallback.py --check   — проверить, что блок совпадает (exit 1 если нет)

Блок нужен, когда clients.catalog.json отсутствует рядом с монитором: раньше там был
ручной список из 6 клиентов, отставший от каталога (не было v2rayn из дефолтного набора,
incy и др.). Теперь в монитор встраивается полная копия clients.catalog.json.
"""
import io
import json
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CATALOG = os.path.join(ROOT, 'clients.catalog.json')
TARGET = os.path.join(ROOT, 'AppArbiter.ps1')
OPEN_MARK = '# >>> fallback-catalog'
CLOSE_MARK = '# <<< fallback-catalog'


def render(clients):
    body = json.dumps(clients, ensure_ascii=False, indent=1).replace('\n', '\r\n')
    return "$fallbackJson = @'\r\n" + body + "\r\n'@\r\n"


def main():
    check = '--check' in sys.argv
    cat = json.load(io.open(CATALOG, encoding='utf-8'))
    if 'clients' not in cat or not isinstance(cat['clients'], list):
        print('sync-fallback: в clients.catalog.json нет массива clients', file=sys.stderr)
        return 2
    src = io.open(TARGET, encoding='utf-8-sig', newline='').read()
    o = src.find(OPEN_MARK)
    c = src.find(CLOSE_MARK)
    if o < 0 or c < 0 or c < o:
        print('sync-fallback: маркеры fallback-catalog не найдены в AppArbiter.ps1', file=sys.stderr)
        return 2
    # начало содержимого — следующая строка после строки с маркером открытия
    start = src.find('\r\n', o)
    if start < 0:
        return 2
    start += 2
    end = src.rfind('\r\n', 0, c) + 2  # начало строки с маркером закрытия
    if end < start:
        end = start
    current = src[start:end]
    desired = render(cat['clients'])
    if check:
        if current != desired:
            print('sync-fallback: встроенный fallback-каталог отстал от clients.catalog.json — запустите python3 tools/sync-fallback.py', file=sys.stderr)
            return 1
        print('sync-fallback: fallback-каталог в синхроне с clients.catalog.json (%d клиентов)' % len(cat['clients']))
        return 0
    if current == desired:
        print('sync-fallback: изменений нет')
        return 0
    out = src[:start] + desired + src[end:]
    io.open(TARGET, 'w', encoding='utf-8-sig', newline='').write(out)
    print('sync-fallback: встроенный fallback-каталог обновлён (%d клиентов)' % len(cat['clients']))
    return 0


if __name__ == '__main__':
    sys.exit(main())
