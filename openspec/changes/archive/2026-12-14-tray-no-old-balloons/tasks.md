# Задачи

- [x] 1.1 `Get-NewLogEvents` + `$script:seenLogEvents` + `$script:firstLogPass`
- [x] 1.2 Балун конфликта: жертва, PID, время; прунинг до хвоста вместо Clear()
- [x] 1.3 `Get-LogTail` — 64 КБ с конца; `Get-MonitorTaskState` — кэш 15 с
- [x] 1.4 `tools/tray-test.ps1` 66 → 80; `docs-test` 222 → 223; ARCHITECTURE §4.4
- [x] 1.5 OpenSpec ADDED «Tray announces only fresh log events»
- [ ] 1.6 Живая проверка на Windows: в `monitor.log` есть старые `conflict:` → перезапустить
      трей → балунов о старых строках нет; новый конфликт → балун «Имя (PID N) — время»
