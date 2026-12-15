# Задачи

- [x] 1.1 `Get-RawConfig`: нет файла → объект; битый → `$null` + лог
- [x] 1.2 `Save-RawConfig`: отказ при `$null`; `.tmp` → `File.Replace` с `.bak`
- [x] 1.3 `Set-ConfigGrace` / `Resolve-PendingDecision` / `Get-Config` / `Get-ActiveProcessNames` — null-guard
- [x] 1.4 `tools/tray-test.ps1` 32 → 50; `docs-test` 218 → 220; ARCHITECTURE, USER_INSTRUCTIONS
- [x] 1.5 OpenSpec ADDED «Corrupt config is never overwritten by tray»
- [ ] 1.6 Живая проверка на Windows: испортить запятую в `config.json` → сменить grace в трее →
      сообщение «config.json не разобран», файл не изменился; после починки сохранение
      проходит, `config.json.bak` создан
