# Задачи

- [x] 1.1 `PollLoop`: решения под lock, `ControlService` вне lock
- [x] 1.2 `ReconcileIdle`: кандидаты под lock, остановка вне lock + повторная проверка
- [x] 1.3 `ReconcileIdle`: стартовый grace от `_startedAt`, окно `_stopDelaySec`
- [x] 1.4 `tools/monitor-guard-test.ps1` 40 → 54; `docs-test` 206 → 208
- [x] 1.5 ARCHITECTURE §3.3; OpenSpec MODIFIED «Idle service stop» + ADDED «Service operations run outside state lock»
- [ ] 1.6 Живая проверка на Windows: `startupGraceSec = 120`, закрыть GUI → служба остановлена
      через ~2 с (а не 120), в `monitor.log` в это время идут watchdog-строки, ACL обновляется
