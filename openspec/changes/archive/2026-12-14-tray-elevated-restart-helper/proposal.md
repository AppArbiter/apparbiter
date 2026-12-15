# Почему

Находка 09 аудита (высокая). Пункты «Остановить/Перезапустить монитор» запускали повышенный
`powershell -Command "… Where-Object { $_.CommandLine -like '*AppArbiter.ps1*' } | ForEach-Object
{ Stop-Process -Id $_.ProcessId -Force } … Start-Sleep 5; Start-ScheduledTask …"`.
Командная строка самого помощника содержит `AppArbiter.ps1` — он убивал свой процесс до
`Start-ScheduledTask`: монитор останавливался и не запускался, «Перезапустить сейчас?» после
смены grace не работал; `stop` при неблагоприятном порядке WMI мог не убить монитор; отказ
UAC глотался `SilentlyContinue`.

# Что меняется

- `TrayIcon.ps1`: чистая `Get-ElevatedCommand($action)` — `start` только стартует задачу;
  `stop`/`restart` исключают себя (`$_.ProcessId -ne $PID`), матчат только процесс задачи
  (`*-File*AppArbiter.ps1*`), ждут освобождения мьютекса `Global\AppArbiterMonitor_v1`
  (до 30×0,5 с), затем `Start-ScheduledTask`.
- `Invoke-Elevated`: берёт команду из `Get-ElevatedCommand`, `Start-Process … -ErrorAction Stop`
  в try/catch с MessageBox при отказе UAC.
- `tools/tray-test.ps1` (16 проверок: AST-вырезка `Get-ElevatedCommand` + статика
  `Invoke-Elevated`), шаг в `docs.yml`; ARCHITECTURE §4 (трей), USER_INSTRUCTIONS (UAC).

# Тесты

`tools/tray-test.ps1`: start/stop/restart — состав команд, `$PID`, `-File`, мьютекс и его
порядок до `Start-ScheduledTask`, лимит попыток, пустое действие; `Invoke-Elevated` —
`Get-ElevatedCommand`, `RunAs`, `-ErrorAction Stop`, MessageBox. `docs-test` 214 → 216.
