# Why

Группа мелочей `AppArbiterSetup.ps1` (находка 44 / M21): неиспользуемый `-Gui`,
документированный в AGENT-GUIDE; `-Action Install -Components launcher` без
`-Silent`/`-Clients` переходил в интерактивный выбор состава и перезаписывал
заданный `-Components`; `$DataDir = Join-Path $env:ProgramData` до `try` давал
неформатированную ошибку при пустом `ProgramData`; шапка/меню не упоминали
`Validate` и неточно говорили об админе.

# What Changes

- Убран `-Gui` из `param()` и из `docs/AGENT-GUIDE.md`.
- `Test-InteractiveInstall($silent, $clients, $components)` — интерактив только
  когда все три пусты/false; `Invoke-Install` использует её.
- `Assert-Admin 'Install'` уже стоит до диалогов; добавлены проверки порядка в
  трассировке `install-flow-test`.
- `$DataDir`/`$InstallLogFile` инициализируются внутри `try`; при пустом
  `ProgramData` (кроме `-Install -TrayOnly`) — понятная ошибка.
- Шапка: действия включают `Validate`, админ нужен для Install/Uninstall/Update/
  Configure; в `Show-Menu` добавлен пункт `[6] Validate`.

# Risks

- `-Gui` удалён как мёртвый: GUI по-прежнему используется интерактивно, когда
  не заданы `-Silent`, `-Clients`, `-Components`.
