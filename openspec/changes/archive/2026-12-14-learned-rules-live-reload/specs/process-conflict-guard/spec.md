## ADDED Requirements

### Requirement: Monitor reloads learned rules live

Монитор SHALL перечитывать `learned-rules.txt`, когда файл изменился, без перезапуска: watchdog-цикл каждые 5 с вызывает `Update-LearnedRules` (`Test-LearnedFileChanged` по штампу `LastWriteTimeUtc` → `[ProcessGuard]::ReloadLearned()`), при изменении пишет `learned rules reloaded: N` в `monitor.log`. Замена списка правил SHALL быть потокобезопасной (`_learnedLock`), читатели WMI видят старый или новый список целиком.

#### Scenario: Rule written by tray takes effect live

- **WHEN** трей дописал `learned-rules.txt` после ответа пользователя
- **THEN** в течение 5 с watchdog перечитывает файл, в `monitor.log` — `learned rules reloaded: N`, повторный запуск ядра не даёт `pending-decision`

#### Scenario: Unchanged file is not re-read

- **WHEN** штамп файла совпадает с сохранённым
- **THEN** `Test-LearnedFileChanged` возвращает false, перечитывания нет

#### Scenario: Missing file or empty path

- **WHEN** файла нет или путь пуст
- **THEN** `Test-LearnedFileChanged` возвращает false

#### Scenario: Reload is thread-safe

- **WHEN** `ReloadLearned` заменяет правила во время обработки событий WMI
- **THEN** ссылка `_learned` заменяется под `lock (_learnedLock)` новым неизменяемым списком

#### Scenario: Tray balloon says when it applies

- **WHEN** трей сохранил правило
- **THEN** балун содержит «(применится в течение 5 с)»
