# Почему

Находка 35 аудита (средняя). При слиянии с прежним `launchers.json` `$prev.check`
переносился безусловно. Если клиент раньше был ярлыком-сторожем (`guard: true`,
`host.enabled`, `expect='down'`, страна выключена), а теперь выбран обычным ярлыком,
новый обычный ярлык получал инвертированную проверку хоста вместо проверки страны.

# Что меняется

- `AppArbiterSetup.ps1`: `New-DefaultLauncherCheck` (сборка обычного check) и чистая
  `Get-MergedLauncherCheck($PrevCheck, $PrevIsGuard, $NewIsGuard, $NewGuardCheck)`;
  `Install-Launchers` определяет `$prevIsGuard` (`guard: true` или legacy `host.enabled`
  + `expect=down`) и использует `Get-MergedLauncherCheck` вместо безусловного
  `$check = $prev.check`.
- ARCHITECTURE §11 (launchers.json), USER_INSTRUCTIONS (ярлык личного VPN).

# Тесты

`tools/launcher-guard-test.ps1` 68 → 85: unit-таблица `Get-MergedLauncherCheck`
(guard→обычный, обычный→обычный, обычный→сторож, новый без прежней, legacy guard,
guard→guard с страной/таймаутом) и интеграция через `Install-Launchers` в temp
(guard→обычный: страна вкл, хост выкл, onFail warn, без guard-флага; обычный→сторож:
host-check + onFail, страна выключена). `docs-test` 225 → 227.
