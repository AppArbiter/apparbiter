## MODIFIED Requirements

### Requirement: Startup grace period

Монитор SHALL в первые `StartupGraceSec` секунд после старта монитора (из `config.json`, default 10, диапазон 0–600) только наблюдать за службами и не запускать/не останавливать их: переходы состояния фиксируются, отложенные действия выполняются после окончания grace. Grace SHALL NOT задерживать остановку службы при закрытии приложения после окончания grace: при переходе «остановилось» служба останавливается через `StopDelay` (2 с) без дополнительного ожидания.

#### Scenario: Grace active

- **WHEN** монитор перезапускается с `grace=10`
- **THEN** службы не затрагиваются 10 секунд (Wi-Fi не мигает)

#### Scenario: Grace zero

- **WHEN** `grace=0`
- **THEN** службы управляются сразу (Wi-Fi может мигать)

#### Scenario: App close after grace

- **WHEN** после окончания grace приложение закрывается (`Happ` завершён)
- **THEN** через `StopDelay` (2 с) вызывается `ServiceController.Stop()` для `HappService`, без grace-задержки; процесс службы `happd` завершается
