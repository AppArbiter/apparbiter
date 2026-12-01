## ADDED Requirements

### Requirement: Subscription resilience

The system SHALL восстанавливать WMI-подписку `Win32_ProcessStartTrace` после выхода системы из сна/гибернации и после неожиданной остановки подписки, не требуя перезапуска процесса монитора или перелогина пользователя. Восстановление SHALL пересоздавать `ManagementEventWatcher` из текущих активных имён клиентов, освобождая прежний вотчер. The system SHALL также периодически переподписываться как страховку от «тихой» смерти подписки, не сопровождающейся событием остановки.

#### Scenario: Resume from sleep

- **WHEN** система вышла из сна или гибернации (`PowerModeChanged` = `Resume`)
- **THEN** подписка пересоздаётся, пишется строка в `monitor.log`, выполняется `CheckInitialState`

#### Scenario: Subscription stopped unexpectedly

- **WHEN** WMI-подписка остановилась (событие `Stopped`, например после перезапуска WMI-сервиса)
- **THEN** подписка пересоздаётся автоматически, событие пишется в `monitor.log`

#### Scenario: Silent subscription death

- **WHEN** подписка перестала доставлять события без события `Stopped` и без `PowerModeChanged`
- **THEN** периодический watchdog (не реже раза в 60 секунд) пересоздаёт подписку

#### Scenario: Conflict window during outage

- **WHEN** пока подписка не работала, были запущены процессы обеих групп
- **THEN** после восстановления `CheckInitialState` завершает конфликтующий личный процесс, как при старте монитора

#### Scenario: No active clients

- **WHEN** активных клиентов нет и происходит `Resume` или срабатывание watchdog
- **THEN** подписка не создаётся, ошибки не возникает
