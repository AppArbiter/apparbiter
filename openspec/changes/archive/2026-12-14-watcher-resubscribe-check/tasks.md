# Задачи

- [x] 1.1 `RestartWatcher`: `CheckInitialState()` после переподписки; лог для не-watchdog причин
- [x] 1.2 `Start`/`OnPowerModeChanged`: убраны дублирующие `CheckInitialState`
- [x] 1.3 `tools/monitor-guard-test.ps1` 31 → 40; `docs-test` 205 → 206
- [x] 1.4 ARCHITECTURE §3.2; OpenSpec ADDED «Watcher resubscription checks current state»
- [ ] 1.5 Живая проверка на Windows: перезапустить `Winmgmt` при работающей рабочей программе,
      запустить личный VPN → в течение ≤ 60 с (переподписка) он закрывается, в `monitor.log`
      `watchdog: resubscribed (stopped-event), initial check done` и `conflict:`
