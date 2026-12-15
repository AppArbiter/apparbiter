# Задачи

- [x] 1.1 `New-DefaultLauncherCheck`, `Get-MergedLauncherCheck`; `$prevIsGuard` (guard или legacy host down)
- [x] 1.2 `Install-Launchers` использует слияние по типу проверки
- [x] 1.3 `launcher-guard-test.ps1` 68 → 85; `docs-test` 225 → 227
- [x] 1.4 ARCHITECTURE (launchers.json), USER_INSTRUCTIONS; OpenSpec ADDED «Installer merge respects check type chosen»
- [ ] 1.5 Живая проверка на Windows: Happ сторожем → переустановка без галочки личного VPN →
      в `launchers.json` у Happ страна включена, хост выключен, `onFail` прежний; обратный переход работает
