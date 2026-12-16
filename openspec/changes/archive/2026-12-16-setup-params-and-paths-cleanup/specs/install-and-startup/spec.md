## ADDED Requirements

### Requirement: Setup parameters and safe path initialization

Установщик `AppArbiterSetup.ps1` SHALL не иметь неиспользуемого параметра `-Gui`; интерактивный режим (`Test-InteractiveInstall`) SHALL включаться только без `-Silent`, `-Clients` и `-Components`. `Assert-Admin` для `Install` SHALL вызываться до `Show-Intro` и `Select-Components`. `$DataDir` и лог SHALL инициализироваться внутри `try` с проверкой `$env:ProgramData` и понятной ошибкой; шапка и `Show-Menu` SHALL упоминать `Validate`.

#### Scenario: Explicit components skip dialogs

- **WHEN** запущен `-Action Install -Components launcher` без `-Silent` и `-Clients`
- **THEN** `Test-InteractiveInstall` возвращает false, знакомство и выбор состава не показываются

#### Scenario: Admin check before dialogs

- **WHEN** выполняется интерактивная установка
- **THEN** `Assert-Admin 'Install'` вызывается раньше `Show-Intro` и `Select-Components`

#### Scenario: Empty ProgramData is reported clearly

- **WHEN** `$env:ProgramData` пуст и действие требует папку данных
- **THEN** выводится понятная ошибка «Переменная окружения ProgramData не задана», а не исключение `Join-Path` до `try`

#### Scenario: Menus mention Validate

- **WHEN** открыто меню установщика или его шапка
- **THEN** `Validate` и список действий с требованием админа указаны точно
