## ADDED Requirements

### Requirement: Elevated monitor helper excludes itself

Повышенный помощник трея (`Invoke-Elevated` → `Get-ElevatedCommand`) SHALL строить `stop`/`restart` так, чтобы не убить сам себя: фильтр `Win32_Process` SHALL исключать `$_.ProcessId -ne $PID` и матчить только процесс задачи планировщика (`-like '*-File*AppArbiter.ps1*'`). После остановки `restart` SHALL ждать освобождения мьютекса `Global\AppArbiterMonitor_v1` (до 15 с, шаг 0,5 с) и затем вызывать `Start-ScheduledTask`. Отказ UAC/ошибка запуска SHALL показываться MessageBox, а не глотаться.

#### Scenario: Restart does not kill the helper

- **WHEN** трей запускает повышенный помощник для `restart`
- **THEN** его командная строка содержит `$_.ProcessId -ne $PID` и `-File*AppArbiter.ps1*`, сам помощник под фильтр не попадает, `Start-ScheduledTask` выполняется

#### Scenario: Stop leaves scheduling alone

- **WHEN** `Get-ElevatedCommand 'stop'`
- **THEN** строка содержит `Stop-ScheduledTask`, `-ne $PID`, матч `-File`, ожидание мьютекса; `Start-ScheduledTask` нет

#### Scenario: Start is just the task start

- **WHEN** `Get-ElevatedCommand 'start'`
- **THEN** строка равна `Start-ScheduledTask -TaskName 'AppArbiterMonitor'`

#### Scenario: UAC denial is reported

- **WHEN** `Start-Process -Verb RunAs` бросает ошибку (отказ UAC)
- **THEN** трей показывает MessageBox с текстом про права администратора/UAC
