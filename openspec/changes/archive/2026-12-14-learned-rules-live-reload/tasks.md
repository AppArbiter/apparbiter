# Задачи

- [x] 1.1 C#: `LoadLearned` (count, повтор при смене штампа, `lock (_learnedLock)`), `ReloadLearned`
- [x] 1.2 PS: `Test-LearnedFileChanged`, `Update-LearnedRules`, штамп после Start, вызов в watchdog
- [x] 1.3 `TrayIcon.ps1`: балун «(применится в течение 5 с)»
- [x] 1.4 `tools/monitor-guard-test.ps1` 18 → 31; `docs-test` 202 → 205
- [x] 1.5 ARCHITECTURE §3.2, USER_INSTRUCTIONS, AGENT-GUIDE; OpenSpec ADDED «Monitor reloads learned rules live»
- [ ] 1.6 Живая проверка на Windows: ответить на диалог → ≤5 с в `monitor.log`
      `learned rules reloaded: 1` → повторный запуск ядра без `pending-decision` и kill-first
