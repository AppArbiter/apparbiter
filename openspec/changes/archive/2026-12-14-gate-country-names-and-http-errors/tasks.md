# Задачи

- [x] 1.1 Windows: `Normalize-Country` — таблица имён ISO 3166-1 (~335), мусор → `''`
- [x] 1.2 macOS: `gate_normalize` + таблица `G_COUNTRY_NAMES`, мусор → `''`
- [x] 1.3 curl: `-q -4 -s -S -f --noproxy '*'` в обеих гео-пробах
- [x] 1.4 JSON: предпочитать `country_code` (Windows и macOS JXA/sed-fallback)
- [x] 1.5 `tools/gate-test.ps1`: имена, мусор, вердикты, стаб curl (флаги, 429, имена) — 80/80
- [x] 1.6 `macos/tests/gate-test.sh`: те же случаи и флаги curl — 105 PASS
- [x] 1.7 Спека `geo-launcher` + ARCHITECTURE §12.3 + USER_INSTRUCTIONS
- [ ] 1.8 Живая проверка: ярлык `allow RU` + `block` при выходе не из РФ → блок без вопроса; в логе `services=cf:DE|ipapi:DE|ipinfo:DE verdict=DE`
