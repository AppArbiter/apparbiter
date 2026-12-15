## ADDED Requirements

### Requirement: Fallback catalog equals shipped catalog

Если `clients.catalog.json` недоступен, монитор SHALL использовать встроенную копию каталога в `AppArbiter.ps1` (here-string между маркерами `fallback-catalog`), синхронизированную с `clients.catalog.json` генератором `tools/sync-fallback.py`; совпадение SHALL проверяться `docs-test`. Встроенный каталог SHALL содержать все записи каталога, включая дефолтный набор и их уточнения/службы.

#### Scenario: Missing catalog still monitors default set

- **WHEN** `clients.catalog.json` отсутствует, а `activeClients` = `[v2rayn, incy]`
- **THEN** нет лога «неизвестный клиент», `v2rayn` (xray) и `incy` наблюдаются, в логе — «встроенный дефолтный набор»

#### Scenario: Refinements survive fallback

- **WHEN** каталог недоступен, активен `happ`
- **THEN** `MatcherSpecs` содержит `xray` с `parentName=Happ`

#### Scenario: Fallback is byte-equal to catalog

- **WHEN** проверяется `AppArbiter.ps1`
- **THEN** JSON между маркерами `fallback-catalog` совпадает с `clients.catalog.json`; дефолтный набор ⊆ id встроенного каталога
