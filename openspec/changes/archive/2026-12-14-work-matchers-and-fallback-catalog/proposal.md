# Почему

Находка 30 аудита (низкая).

1. При отсутствии `clients.catalog.json` монитор брал ручной список из 6 клиентов, отставший
   от каталога: `$DefaultPersonalActive` содержит `v2rayn`, которого в списке не было →
   «неизвестный клиент 'v2rayn' пропущен»; не было `incy` и остальных 33 записей.
2. Уточнения `pathContains`/`parentName`/`cmdlineContains` учитывались только для personal;
   для work процесс считался рабочим по любому совпадению имени — своя рабочая программа с
   уточнением (customClients/override) молча теряла уточнение.

# Что меняется

- `tools/sync-fallback.py`: генерирует блок между маркерами `# >>> fallback-catalog` и
  `# <<< fallback-catalog` в `AppArbiter.ps1` из `clients.catalog.json` (полная копия
  40 записей); `--check` — проверка синхрона.
- `AppArbiter.ps1`: встроенный каталог читается из here-string JSON (`$fallbackJson |
  ConvertFrom-Json`); лог «использую встроенный дефолтный набор (копия clients.catalog.json)».
- `Resolve-AppConfig`: `MatcherSpecs` содержит матчеры обеих групп (колонка группы).
- C# `ProcessGuard`: `Matcher.Group`; `GroupMatchersMatch`/`WorkProcessMatches`;
  `WorkRunning()` учитывает уточнения; `Attribute()` пропускает work-матчеры;
  `OnProcessStart` для work проверяет уточнения (не совпал и не личный → лог «не совпал с
  уточнениями рабочего матчера»), общее с personal имя уходит в личную ветку; `Start()`
  синтезирует голые work-матчеры для старых `matcherSpecs`.
- ARCHITECTURE §3.1/§3.2/§9.2.1а, USER_INSTRUCTIONS («Общие ядра VPN»).

# Тесты

`monitor-guard-test` 54 → 63 (Group/парсинг p[1], синтез голых матчеров, Attribute
пропускает work, WorkRunning/WorkProcessMatches, ветки OnProcessStart);
`service-policy-test` 157 → 164 (fallback без каталога: v2rayn/incy наблюдаются, лог
встроенного набора, уточнение Happ xray parentName; work-матчеры в MatcherSpecs с
группой work для custom/каталога); `docs-test` 210 → 214 (fallback JSON == каталог,
дефолтный набор ⊆, доки).
