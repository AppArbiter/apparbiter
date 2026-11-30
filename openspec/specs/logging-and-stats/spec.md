# logging-and-stats Specification

## Purpose

Потокобезопасное логирование и статистика срабатываний в UTF-8 BOM, пригодные для парсинга треем и чтения PowerShell 5.1 без кракозябр.

## Requirements

### Requirement: monitor.log format

The system SHALL писать строки `monitor.log` в формате `YYYY-MM-DD HH:mm:ss.fff  [arb]  <message>`, потокобезопасно (`lock`), создавая UTF-8 BOM при первом создании файла.

#### Scenario: Log line

- **WHEN** логируется событие
- **THEN** строка соответствует формату, файл читается без `-Encoding`, русский текст не искажается

### Requirement: monitor.log rotation

The system SHALL ротировать `monitor.log` при превышении 1 MB в `monitor-<yyyyMMdd-HHmmss>.log`.

#### Scenario: Rotation

- **WHEN** `monitor.log` превышает 1 MB
- **THEN** создаётся `monitor-<stamp>.log`, запись продолжается в новом `monitor.log`

### Requirement: stats.log format

The system SHALL добавлять строки конфликтов в `stats.log` в формате `YYYY-MM-DD HH:mm:ss.fff  <victim>  <conflict>`; файл append-only и не ротируется.

#### Scenario: Conflict recorded

- **WHEN** `Happ` убит против `ngateclient`
- **THEN** добавляется строка `<timestamp>  Happ  ngateclient`

### Requirement: Statistics aggregation

The system SHALL считать статистику по `stats.log` (сегодня / 7 дней / 30 дней / всего, top victim); строки без совпадения с `^\d{4}-\d{2}-\d{2}` игнорируются; удаление `stats.log` обнуляет статистику.

#### Scenario: Parse stats

- **WHEN** `stats.log` содержит валидные и невалидные строки
- **THEN** учитываются только строки с датой в начале

### Requirement: tray.log format

The system SHALL писать ошибки трея в `tray.log` в формате `YYYY-MM-DD HH:mm:ss.fff  [tray]  <message>` через `Write-TrayLog` (UTF-8 BOM); файл не ротируется, а сбой записи лога SHALL NOT ронять трей.

#### Scenario: Tray error

- **WHEN** не удалось прочитать `config.json`
- **THEN** пишется строка `[tray]`, трей откатывается на `StartupGraceSec=10`
