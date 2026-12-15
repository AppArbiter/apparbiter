## ADDED Requirements

### Requirement: Watcher resubscription checks current state

После каждой (пере)подписки WMI `ProcessGuard.RestartWatcher` SHALL вызывать `CheckInitialState()`: старты процессов, случившиеся в «мёртвом» окне подписки (до 60 с до watchdog-переподписки), SHALL быть проверены. Для причин, кроме штатного `watchdog`, SHALL писаться строка `watchdog: resubscribed (<reason>), initial check done`; `Start` и `OnPowerModeChanged` SHALL NOT вызывать `CheckInitialState` повторно.

#### Scenario: Watchdog resubscribe checks state

- **WHEN** подписка пересоздана по `watchdog` (или `stopped-event`, `resume`)
- **THEN** после `_watcher = w` вызывается `CheckInitialState()`; конфликт, возникший в «мёртвом» окне, закрывается и пишется `conflict:`

#### Scenario: No duplicate checks

- **WHEN** `Start` или `OnPowerModeChanged` вызывают `RestartWatcher`
- **THEN** отдельного вызова `CheckInitialState` в них нет

#### Scenario: Watchdog tick stays quiet in log

- **WHEN** переподписка вызвана штатным `watchdog`
- **THEN** строка `resubscribed … initial check done` не пишется (чтобы не вытеснять `conflict`-строки)
