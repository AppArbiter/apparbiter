# Задачи

- [x] 1.1 `Get-LaunchArguments` (Get-EntryValue: args), main читает `$launchArgs`
- [x] 1.2 Запуск: `Start-Process -ArgumentList $launchArgs` при непустых аргументах
- [x] 1.3 `launcher.log`: `args=<длина>` при запуске с аргументами
- [x] 1.4 `Test-LaunchersFile`: предупреждение «args без exePath»
- [x] 1.5 Тесты: `gate-test.ps1` 131 → 140; `docs-test.ps1` 157 → 158
- [x] 1.6 Спека ADDED, `docs/ARCHITECTURE.md` §7.5 (формат лога)
- [ ] 1.7 Живая проверка: ярлык с exePath=powershell.exe и args=-NoProfile -Command "Set-Content … 1"
