# Почему

Находка 26 аудита (средняя). Watchdog каждые 60 с и обработчик `Stopped` пересоздавали
WMI-подписку, но `CheckInitialState()` при этом не вызывался. Если подписка была мертва,
процесс, стартовавший в этом окне, не проверялся до следующего события — личный VPN,
запущенный при работающей рабочей программе, выживал неопределённо долго.

# Что меняется

- `ProcessGuard.RestartWatcher`: после успешного `w.Start(); _watcher = w;` вызывается
  `CheckInitialState()`; для `reason != "watchdog"` — строка
  `watchdog: resubscribed (<reason>), initial check done`.
- `Start()` и `OnPowerModeChanged` больше не вызывают `CheckInitialState` отдельно
  (он внутри `RestartWatcher`; без дублей).
- `docs/ARCHITECTURE.md` §3.2 (устойчивость подписки).

# Тесты

`tools/monitor-guard-test.ps1` 31 → 40: `RestartWatcher` содержит `CheckInitialState()`
после `_watcher = w`, строку лога и условие `reason != "watchdog"`; `Start` и
`OnPowerModeChanged` без отдельного `CheckInitialState`; `stopped-event` и watchdog PS
вызывают `RestartWatcher` (проверка внутри).
