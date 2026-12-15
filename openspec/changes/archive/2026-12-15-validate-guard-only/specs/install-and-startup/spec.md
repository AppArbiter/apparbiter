## MODIFIED Requirements

### Requirement: Single validation command

Установщик SHALL проверять `config.json` и `launchers.json` одной командой `-Action Validate` и SHALL возвращать код 0 при отсутствии ошибок и 1 при ошибках. Отсутствие `launchers.json` (установка «только Watch») SHALL NOT считаться ошибкой: `ok = true`, `launchers.present = false`, код выхода 0.

#### Scenario: Broken launcher entry

- **WHEN** в `launchers.json` указан `host.method = "dig"`
- **THEN** `-Action Validate -Json` возвращает `ok = false` и ошибку с именем записи, код выхода 1

#### Scenario: Guard-only install without launchers file

- **WHEN** установка «только Watch»: `launchers.json` отсутствует, `config.json` корректен
- **THEN** `-Action Validate -Json` возвращает `ok = true`, `launchers.present = false`, ошибок в `launchers.issues` нет, код выхода 0
