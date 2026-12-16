# logging-and-stats Specification

## Purpose

Потокобезопасное логирование и статистика срабатываний в UTF-8 BOM, пригодные для парсинга треем и чтения PowerShell 5.1 без кракозябр.

**Термины и акторы.**

- **Монитор** (`AppArbiter.ps1`) пишет `monitor.log` и `stats.log`; **трей** (`TrayIcon.ps1`) пишет `tray.log` и считает статистику по `stats.log`.
- **UTF-8 BOM** — три байта `EF BB BF` в начале файла; без них PowerShell 5.1 читает текст как ANSI и ломает кириллицу.
- **Самый часто закрывавшийся процесс** — процесс с наибольшим числом завершений в `stats.log`; в окне статистики показывается строкой «Чаще всего закрывалось: …».

## Requirements

### Requirement: monitor.log format

Монитор SHALL писать строки `monitor.log` в формате `YYYY-MM-DD HH:mm:ss.fff  [arb]  <message>`, потокобезопасно (`lock`), создавая UTF-8 BOM при первом создании файла.

#### Scenario: Log line

- **WHEN** логируется событие
- **THEN** строка соответствует формату, файл читается без `-Encoding`, русский текст не искажается

### Requirement: monitor.log rotation

Монитор SHALL ротировать `monitor.log` при превышении 1 MB в `monitor-<yyyyMMdd-HHmmss>.log`.

#### Scenario: Rotation

- **WHEN** `monitor.log` превышает 1 MB
- **THEN** создаётся `monitor-<stamp>.log`, запись продолжается в новом `monitor.log`

### Requirement: stats.log format

Монитор SHALL добавлять строки конфликтов в `stats.log` в формате `YYYY-MM-DD HH:mm:ss.fff  <victim>  <conflict>`; файл append-only и не ротируется.

#### Scenario: Conflict recorded

- **WHEN** `Happ` убит против `ngateclient`
- **THEN** добавляется строка `<timestamp>  Happ  ngateclient`

### Requirement: Statistics aggregation

Трей SHALL считать статистику по `stats.log` (сегодня / 7 дней / 30 дней / всего и самый часто закрывавшийся процесс); строки без совпадения с `^\d{4}-\d{2}-\d{2}` игнорируются; удаление `stats.log` обнуляет статистику.

#### Scenario: Parse stats

- **WHEN** `stats.log` содержит валидные и невалидные строки
- **THEN** учитываются только строки с датой в начале

### Requirement: tray.log format

Трей SHALL писать ошибки трея в `tray.log` в формате `YYYY-MM-DD HH:mm:ss.fff  [tray]  <message>` через `Write-TrayLog` (UTF-8 BOM); файл не ротируется, а сбой записи лога SHALL NOT ронять трей.

#### Scenario: Tray error

- **WHEN** не удалось прочитать `config.json`
- **THEN** пишется строка `[tray]`, трей откатывается на `StartupGraceSec=10`

### Requirement: editor.log

Редактор конфигурации SHALL писать в `%ProgramData%\AppArbiter\editor.log` строки формата `YYYY-MM-DD HH:mm:ss | <message>`: запуск GUI, закрытие окна и сбой запуска с текстом исключения и позицией в скрипте. Файл SHALL входить в список файлов данных, которым монитор выдаёт `Users Modify`. Ротация не требуется.

#### Scenario: Startup logged
- **WHEN** редактор запущен из трея или вручную
- **THEN** в `editor.log` появляется строка запуска с версией и каталогом скрипта

#### Scenario: Startup checkpoints logged
- **WHEN** редактор запускается
- **THEN** в `editor.log` пишутся контрольные точки: каталог загружен, конфиг прочитан, окно построено, показ окна начат, окно закрыто — по ним видно, на каком шаге запуск остановился

#### Scenario: Startup failure logged
- **WHEN** запуск GUI завершился исключением до показа окна
- **THEN** в `editor.log` пишется текст ошибки и позиция в скрипте, пользователю показывается окно с ошибкой
