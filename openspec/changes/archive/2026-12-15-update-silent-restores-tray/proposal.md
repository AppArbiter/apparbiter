# Why

`Invoke-Update` всегда останавливает процессы трея (`Stop-TrayProcesses`), но
`Start-TrayNow` вызывает только при `-not $Silent`. Агент по манифесту обновляется
командой `-Action Update -Silent` — после неё значок трея исчезает до следующего
входа, пользователь теряет меню, статистику и окно запросов pending-decision
(находка 39).

# What Changes

- `AppArbiterSetup.ps1`: `Get-TrayProcesses` / `Test-TrayRunning` находят процессы
  `*TrayIcon.ps1*`; `Stop-TrayProcesses` использует ту же выборку.
- `Invoke-Update` запоминает `$trayWasRunning` до остановки трея и запускает трей,
  если он работал или если режим не тихий: `if ($trayWasRunning -or -not $Silent)`.
- `tools/install-flow-test.ps1`: сценарии с заглушками `Get-CimInstance` / `Start-TrayNow`
  (трей был/не был, `-Silent` да/нет).

# Risks

- Тихий `Update` при уже запущенном трее поднимает новый процесс — это и требуется;
  при отсутствии трея `-Silent` его не создаёт (как раньше).
