## ADDED Requirements

### Requirement: Shortcut builder preserves unknown fields and writes atomically

Конструктор ярлыков (`Read-Launchers`/`Save-Launchers`) SHALL сохранять неизвестные поля записей, вложенных `check`/`country`/`host` и верхнего уровня, а также `version` (не ниже 3). Записи без `id` SHALL сохраняться с предупреждением в `shortcuts.log`, а не отбрасываться. Запись `launchers.json` SHALL быть атомарной: копия в `.bak`, запись в `.tmp`, `Move-Item -Force`; при сбое исходный файл SHALL оставаться неизменным.

#### Scenario: Unknown fields survive read and save

- **WHEN** запись содержит `note`, `workDir`, `check.customFlag`, неизвестные поля `country`/`host` и верхнее поле
- **THEN** после `Read-Launchers` и `Save-Launchers` все они на месте, а `version` не понижается ниже 3

#### Scenario: Record without id is preserved

- **WHEN** в `launchers.json` есть запись без `id`
- **THEN** `Read-Launchers` не отбрасывает её, пишет предупреждение в `shortcuts.log`, а `Save-Launchers` сохраняет запись

#### Scenario: Atomic save keeps backup

- **WHEN** `Save-Launchers` сохраняет существующий файл
- **THEN** создаётся `.bak`, запись идёт через `.tmp` и `Move-Item -Force`

#### Scenario: Failed write leaves original untouched

- **WHEN** запись во временный файл падает с исключением
- **THEN** исходный `launchers.json` не изменился, `.tmp` удалён, ошибка записана в `shortcuts.log`

#### Scenario: Edit by id preserves unknown fields

- **WHEN** запись правится карточкой (новый объект без `_raw`) и сохраняется с тем же `id`
- **THEN** неизвестные поля из прежней версии записи сохраняются
