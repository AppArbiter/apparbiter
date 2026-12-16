## ADDED Requirements

### Requirement: Shortcut builder validates launchers.json

Режим `AppArbiterShortcuts.ps1 -Validate` SHALL проверять `launchers.json` (`Test-LaunchersIssues`) и выходить с кодом 0 только при отсутствии ошибок, 1 — при ошибках, отсутствии файла или нечитаемом/битом JSON. Проверяются дубли и пустые `id`/`label`/`exePath`, `check.type`, `country.mode`/`code`, `host.method`/`host`/`expect`, порт 1..65535, `timeoutSec` 1..30, `onFail`, `locations` ⊆ {desktop,startmenu}; отсутствующий exe — предупреждение.

#### Scenario: Valid config exits zero

- **WHEN** `-Validate` запущен на валидном `launchers.json` версии 3
- **THEN** замечаний нет, код выхода 0

#### Scenario: Invalid fields exit one

- **WHEN** в файле дубль `id`, пустой `exePath`, `method = ftp`, `code = RUS`, порт 70000, `timeoutSec = 99`, `onFail = maybe` или `locations = downloads`
- **THEN** ошибка с именем записи и полем, код выхода 1, строка в `shortcuts.log` и stderr

#### Scenario: Missing or broken file exits one

- **WHEN** файл отсутствует, пуст или JSON не разбирается
- **THEN** ошибка, код выхода 1

#### Scenario: Missing exe is a warning

- **WHEN** `exePath` не существует на диске
- **THEN** предупреждение, ошибок нет, код выхода 0

#### Scenario: Manifest describes the flag

- **WHEN** агент читает `docs/agent-manifest.json`
- **THEN** там есть команда `AppArbiterShortcuts.ps1 -Validate` с кодами 0/1
