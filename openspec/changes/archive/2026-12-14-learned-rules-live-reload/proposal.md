# Почему

Находка 10 аудита (высокая). Комментарий в мониторе обещал живое перечитывание
обученных правил, но `LoadLearned()` вызывался только в `Start()`: ответ пользователя на
диалог «неоднозначное ядро» сохранялся в файл, трей писал «Правило сохранено», а монитор
продолжал считать ядро ambiguous — kill-first и новый вопрос до перезапуска монитора.

# Что меняется

- C# `ProcessGuard`: `LoadLearned()` возвращает число правил, перечитывает с повтором при
  смене штампа (файл дописывают во время чтения), заменяет `_learned` под
  `lock (_learnedLock)`; новый публичный `ReloadLearned()`.
- PowerShell: `Test-LearnedFileChanged($Path, $CachedStamp)` (чистая, по `LastWriteTimeUtc`),
  `Update-LearnedRules` (штамп → `ReloadLearned` → `learned rules reloaded: N`), штамп
  снимается после `[ProcessGuard]::Start`, watchdog-цикл (5-секундные шаги) зовёт
  `Update-LearnedRules`.
- `TrayIcon.ps1`: балун «Правило сохранено: … (применится в течение 5 с)».
- ARCHITECTURE §3.2, USER_INSTRUCTIONS «Общие ядра VPN», AGENT-GUIDE.

# Тесты

`tools/monitor-guard-test.ps1` 18 → 31: `Test-LearnedFileChanged` на реальном временном
файле (не менялся → false; переписан → true; штамп обновлён → false; нет файла/пустой
путь → false); статика — `lock (_learnedLock)`, повтор чтения, `ReloadLearned`,
`_learnedLock`, `Update-LearnedRules` в watchdog-цикле, штамп после Start, строка лога,
балун трея.
