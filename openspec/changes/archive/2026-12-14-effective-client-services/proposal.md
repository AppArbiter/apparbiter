# Почему

Находка 31 аудита (средняя). `Get-ClientServices` установщика брала службы только из записи
каталога, тогда как монитор (`Resolve-AppConfig`) применяет `clientOverrides.<id>.services`
(заменяют список) и `customClients[].service`. В результате окно согласия показывало и
переводило в «Вручную» не ту службу; исходный тип реальной службы не запоминался
(`serviceStartupOriginal`), но монитор по политике `manual` её переводил — при удалении тип
не возвращался. `Status` и `Status -Json` тоже видели только каталог.

# Что меняется

- `Get-ClientServices($cat, $active, $cfg, -IncludeMissing)` повторяет логику
  `Resolve-AppConfig`: каталог (`service`/`services`) → `customClients` из конфига
  (id, совпадающий с каталожным, игнорируется — как в мониторе) → `clientOverrides.<id>`
  (`services`/`service` заменяют список; пустое значение — служб нет); `$cfg` по умолчанию
  читается `Get-ExistingConfig`; `-IncludeMissing` добавляет неустановленные службы
  (`start = $null`, `installed = $false`).
- Install (окно согласия + `Apply-ServiceStartup` → `serviceStartupOriginal`) и Update
  (передаёт `$cfg0`) получают эффективный список.
- `Get-StatusReport` и `Invoke-Status` переведены на `Get-ClientServices ... -IncludeMissing`
  (формат отчёта и строк «служба X: статус, запуск: тип» сохранён).
- ARCHITECTURE §6.1 — абзац про эффективные службы.

# Тесты

`tools/service-policy-test.ps1` 78 → 97: regressions без override; override.services,
override.service (строка) и пустой; customClients (служба, подпись, `gui`); customClients с
каталожным id игнорируется; равенство множеств `Get-ClientServices` и
`Resolve-AppConfig().ServiceNames` на четырёх конфигах; статические проверки Install/Update/
Status/Get-StatusReport; формат строки Status сохранён.
