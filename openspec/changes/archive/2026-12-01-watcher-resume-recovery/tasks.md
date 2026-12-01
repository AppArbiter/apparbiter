## 1. Реализация
- [x] 1.1 `ProcessGuard.RestartWatcher()` — пересоздание вотчера из текущих активных имён с освобождением прежнего.
- [x] 1.2 Обработчик `_watcher.Stopped` → лог + `RestartWatcher()`.
- [x] 1.3 `SystemEvents.PowerModeChanged` → `Resume`: `RestartWatcher()` + `CheckInitialState()`.
- [x] 1.4 Watchdog: переподписка каждые 60 с из главного цикла.
- [x] 1.5 Bump 1.7 (код + README/USER_INSTRUCTIONS/ARCHITECTURE) + CHANGELOG.

## 2. Проверка
- [x] 2.1 `tools/check-ps.ps1` + `openspec validate`; архивировать change.
- [ ] 2.2 Windows-regression: сон/гибернация → конфликт после resume пресекается; трей/логи — на хосте пользователя.

## 3. Дистрибутив
- [ ] 3.1 Пересобрать `apparbiter-dist` в новой раскладке (QUICKSTART в корне, USER_INSTRUCTIONS в docs/).
