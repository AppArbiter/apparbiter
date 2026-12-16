## ADDED Requirements

### Requirement: Unique ids for custom macOS app wrappers

Установщик macOS (`install-AppArbiterGate.sh --app`) SHALL назначать уникальный `id` каждой записи: ASCII-слаг имени (как раньше), при пустом слаге (не-ASCII имя) — `app-<8 hex md5(label)>`; при коллизии с другим приложением в этом запуске или `launchers.conf` — суффикс `-<8 hex md5>` с предупреждением; неустранимая коллизия — отказ с кодом 2. Установщик SHALL печатать `id` в выводе.

#### Scenario: Non-ASCII app names get hashed ids

- **WHEN** установщик запускается с `--app "/Applications/Заметки.app"` и `--app "/Applications/Сбербанк.app"`
- **THEN** в `launchers.conf` две записи с разными id вида `app-<8 hex>`, каждая со своим путём

#### Scenario: ASCII slugs unchanged

- **WHEN** устанавливаются `Notes.app` и `Big App.app` без коллизий
- **THEN** id остаются `notes` и `big-app`

#### Scenario: Slug collision gets hash suffix

- **WHEN** устанавливаются `A B.app` и `A-B.app` (оба дают слаг `a-b`)
- **THEN** второй получает id `a-b-<8 hex>`, в выводе предупреждение, записи не сливаются

#### Scenario: Unresolvable collision fails

- **WHEN** уникальный id подобрать невозможно
- **THEN** установщик отказывает с кодом выхода 2
