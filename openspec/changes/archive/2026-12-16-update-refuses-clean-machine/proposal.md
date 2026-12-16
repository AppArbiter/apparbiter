# Why

Когда не установлено ничего, `Get-InstalledComponents` возвращал `'all'`, и
`Invoke-Update` на чистой машине вёл себя как частичная установка: копировал
файлы, регистрировал задачу и запускал монитор с дефолтным `config.json`, а строка
`Show-Ok 'Файлы обновлены; config.json сохранён'` была ложной (находка 43 / M20).

# What Changes

- `AppArbiterSetup.ps1`: `Get-InstalledComponents` возвращает `'none'`, если нет
  ни задачи `AppArbiterMonitor`, ни папки `launchers`.
- `Invoke-Update`: на `'none'` бросает `AppArbiter не установлен — выполните
  -Action Install.` (верхний `catch` печатает ошибку и выходит с кодом 1) до
  `Show-Title`, `Assert-Admin` и любых изменений.
- `tools/install-flow-test.ps1`: 7 проверок (4 состояния + отказ без прав и без
  ложной строки). `docs/AGENT-GUIDE.md`, `docs/agent-manifest.json`.

# Risks

- Сценарий «чистая машина, но админ не запрошен» теперь завершается ошибкой до
  UAC — это ожидаемое поведение: обновлять нечего.
- Состояния `guard`, `launcher`, `all` обновляются как раньше.
