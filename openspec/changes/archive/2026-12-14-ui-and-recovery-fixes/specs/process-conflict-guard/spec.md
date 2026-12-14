## MODIFIED Requirements

### Requirement: Subscription resilience

Монитор SHALL восстанавливать WMI-подписку `Win32_ProcessStartTrace` после сна/гибернации и после неожиданной остановки без перезапуска процесса и перелогина: пересоздавать `ManagementEventWatcher` из активных имён, освобождая прежний вотчер, и периодически переподписываться (watchdog). Остановка вотчера самим монитором SHALL NOT считаться неожиданной и SHALL NOT запускать повторное восстановление.

#### Scenario: Resume from sleep

- **WHEN** система вышла из сна или гибернации (`PowerModeChanged` = `Resume`)
- **THEN** подписка пересоздаётся, пишется строка в `monitor.log`, выполняется `CheckInitialState`

#### Scenario: Subscription stopped unexpectedly

- **WHEN** WMI-подписка остановилась (событие `Stopped`, например после перезапуска WMI-сервиса)
- **THEN** подписка пересоздаётся автоматически, событие пишется в `monitor.log`

#### Scenario: Silent subscription death

- **WHEN** подписка перестала доставлять события без события `Stopped` и без `PowerModeChanged`
- **THEN** периодический watchdog (не реже раза в 60 секунд) пересоздаёт подписку

#### Scenario: Intentional restart is not a failure

- **WHEN** монитор сам пересоздаёт подписку (watchdog, `Resume`, смена активных клиентов)
- **THEN** строка «stopped unexpectedly» не пишется, повторное восстановление не запускается, в памяти остаётся один вотчер

#### Scenario: Conflict window during outage

- **WHEN** пока подписка не работала, были запущены процессы обеих групп
- **THEN** после восстановления `CheckInitialState` завершает конфликтующий личный процесс, как при старте монитора

#### Scenario: No active clients

- **WHEN** активных клиентов нет и происходит `Resume` или срабатывание watchdog
- **THEN** подписка не создаётся, ошибки не возникает
