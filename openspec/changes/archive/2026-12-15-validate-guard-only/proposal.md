# Why

`-Action Validate` считает отсутствие `launchers.json` ошибкой: `Test-LaunchersFile`
возвращает `ok = false`, и `Invoke-Validate` складывает это в общий `ok`. Установка
«только Watch» (`-Components guard`) по определению не создаёт `launchers.json`,
поэтому валидация всегда выходит с кодом 1 и `ok = false`, хотя вывод показывает
предупреждение «ярлыки не настроены». Манифест агента требует после любой установки
`ok = true` — для такой установки требование невыполнимо, агент делает ложный вывод
об ошибке и переустанавливает (находка 38).

# What Changes

- `AppArbiterSetup.ps1`: чистая `Get-ValidateOk($ConfigOk, $Launchers)` — итог
  `configOk -and ((-not present) -or launchers.ok)`; `Invoke-Validate` использует её.
- `Test-LaunchersFile` для отсутствующего файла возвращает `present = false` без
  записи `level = "error"` в `issues` (отсутствие сообщается полем `present` и
  предупреждением в человекочитаемом выводе).
- `docs/agent-manifest.json`: в критериях проверки и кодах выхода пояснено, что
  отсутствие `launchers.json` при установке только Watch — не ошибка.
- `docs/AGENT-GUIDE.md`: `launchers.present = false` — не ошибка, `ok` остаётся `true`.

# Risks

- `launchers.ok` для отсутствующего файла остаётся `false` (файл не проверен), но
  итог `ok` учитывает его только при `present = true`; манифест и руководство явно
  описывают это сочетание.
