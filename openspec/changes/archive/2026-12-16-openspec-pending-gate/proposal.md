# Why

Находка 66: «архив в том же коммите» ничем не проверялся — 13 витков 1.10–1.20
оставались незаархивированными, жилые спеки отстали. Гейт `release-check --fail-on-pending`
и `openspec-check.py` добавлены; этот виток фиксирует правило и результат восстановления.

# What Changes

- Восстановлены (архив `2026-12-16-*`, слияние дельт): `custom-clients`, `config-editor`
  (superseded_by `configurator-redesign`), `configurator-redesign`, `launcher-check-methods`,
  `macos-gate` (новая спека), `shortcut-builder`.
- Исправлены дельты под код: ACL/15 полей/слияние по id/force `--guard-*`/полные имена
  стран; `version 3`; сценарий unknown+host fail+block; MODIFIED «Config editor process».
- `docs/ARCHITECTURE.md`: запись о заморозке и восстановлении.
- `CHANGELOG.md`: раздел «Документация» со списком восстановленных витков.

# Risks

- Нормативные спеки теперь соответствуют коду 1.20.x; ручные проверки на Windows/macOS
  остаются в regression checklist.
