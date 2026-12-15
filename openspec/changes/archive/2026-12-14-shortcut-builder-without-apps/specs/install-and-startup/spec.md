## ADDED Requirements

### Requirement: Shortcut builder installs without selected apps

Выбор только «Установить Конструктор ярлыков» (без программ и без мест) SHALL устанавливать `AppArbiterShortcuts.ps1` и ярлык конструктора: `Install-Launchers` SHALL NOT выходить раньше `Install-ShortcutBuilder` из-за пустых `locations`. Если программы выбраны, а места не выбраны, SHALL выводиться предупреждение, ярлыки программ SHALL NOT создаваться, а конструктор (если отмечен) SHALL устанавливаться.

#### Scenario: Builder only

- **WHEN** `ids = []`, `locations = []`, `ctor = $true`
- **THEN** `Install-ShortcutBuilder` вызван (сам подставляет `desktop`), предупреждения «программы выбраны, но места ярлыков не выбраны» нет, ярлыков программ нет

#### Scenario: Apps without locations with builder

- **WHEN** `ids = ['ngate']`, `locations = []`, `ctor = $true`
- **THEN** выведено предупреждение про места, ярлыки программ не созданы, `Install-ShortcutBuilder` вызван, лишнего «Ни один exe не найден» нет

#### Scenario: Apps with locations unchanged

- **WHEN** `ids = ['ngate']`, `locations = ['desktop']`, `ctor = $true`
- **THEN** ярлык программы создан и конструктор установлен — как раньше

#### Scenario: Apps without locations and without builder

- **WHEN** `ids = ['ngate']`, `locations = []`, `ctor = $false`
- **THEN** только предупреждение про места, без «Ни один exe не найден»
