# Почему

Находка 20 аудита (высокая). `Get-RawConfig` при ошибке разбора возвращал ту же заглушку
`{ StartupGraceSec = 10 }`, что и при отсутствии файла. Следующее сохранение из трея
(ответ на pending-decision, смена grace) писало заглушку поверх `config.json` —
`customClients`, `groups`, `clientOverrides`, `serviceStartupOriginal` удалялись безвозвратно,
а трей рапортовал «Настройка сохранена». Запись была неатомарной.

# Что меняется

- `TrayIcon.ps1`: `Get-RawConfig` при ошибке разбора → `$null` (+ `tray.log`);
  отсутствие файла → прежний объект.
- Новый `Save-RawConfig($Raw)`: `$null` → `$false` без записи; иначе `.tmp` → `File.Replace(tmp,
  config, config.bak)` (или `Move-Item`, если файла нет); при ошибке — лог, `.tmp` удаляется.
- `Set-ConfigGrace`: при `$null` — MessageBox «config.json не разобран…», без записи; запись
  через `Save-RawConfig`. `Resolve-PendingDecision`: при `$null` — `throw` (правило не
  сохранено, pending восстановлен, пауза 30 с), запись через `Save-RawConfig`.
  `Get-Config` и `Get-ActiveProcessNames` — guard на `$null`.
- ARCHITECTURE §3.4, USER_INSTRUCTIONS (трей/UAC).

# Тесты

`tools/tray-test.ps1` 32 → 50: AST-вырезка `Get-RawConfig`/`Save-RawConfig` на временном
файле (нет файла → объект; битый → `$null` + лог; `Save $null` → false, байты файла те же;
валидный save сохраняет все ключи и создаёт `.bak`, `.tmp` не остаётся; создание файла с
нуля), статика `Set-ConfigGrace`/`Resolve-PendingDecision` (null-guard, `Save-RawConfig`,
нет прямого `Set-Content -Path $ConfigPath`). `docs-test` 218 → 220.
