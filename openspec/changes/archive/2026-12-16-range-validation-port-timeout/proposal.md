# Why

`Read-Launchers` преобразовывал `port`/`timeoutSec` через `[int]` без проверки
диапазона: порт 70000 читался и затем ронял `Show-EntryCard` присвоением
`NumericUpDown.Value` при `Maximum = 65535`, нечисловой порт ронял чтение целиком;
`Test-LaunchersFile` установщика диапазоны не проверял (находка 51 / M30, M31).
Сохранение `timeoutSec` существующей записи уже исправлено в 1.20.20 (находка 56),
но диапазоны не проверялись.

# What Changes

- `AppArbiterShortcuts.ps1`: `ConvertTo-RangeInt($Value, $Default, $Min, $Max, $What,
  $Id)` — нечисловое/вне диапазона значение заменяется дефолтом с записью в
  `shortcuts.log`; `Read-Launchers` применяет его к `port` (1..65535 → 443) и
  `timeoutSec` (1..30 → 3). `Show-EntryCard` ограничивает порт перед присвоением
  `NumericUpDown.Value`.
- `AppArbiterSetup.ps1` `Test-LaunchersFile`: `host.port` вне 1..65535 и
  `host.timeoutSec` вне 1..30 — ошибка (`ok = false`).
- Документация и харнессы.

# Risks

- Старые файлы с осмысленно иным таймаутом >30 с начнут валидироваться с ошибкой;
  диапазон 1..30 задан находкой и достаточен для проб хоста.
