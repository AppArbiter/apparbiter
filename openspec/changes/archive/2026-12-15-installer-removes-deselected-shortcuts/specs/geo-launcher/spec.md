## ADDED Requirements

### Requirement: Installer removes deselected installer shortcuts

Установщик SHALL помечать создаваемые записи `launchers.json` полем `source = "installer"`. При переустановке записи установщика, не вошедшие в новый выбор, SHALL удаляться из `launchers.json` вместе со своими ярлыками (с предупреждением), а записи конструктора (`source = "ctor"` или без поля) SHALL сохраняться. Конструктор SHALL сохранять поле `source` при правке записи.

#### Scenario: Deselect drops installer entry

- **WHEN** в `launchers.json` есть записи `a` (`source: installer`) и `b` (`source: ctor`), повторный запуск установщика не выбрал ни одной программы
- **THEN** `a` удалена из `launchers.json`, её ярлыки сняты; `b` и её ярлык сохранены

#### Scenario: Legacy entries without source survive

- **WHEN** запись в `launchers.json` не содержит `source` (файл прежней версии) и не выбрана заново
- **THEN** запись и её ярлык сохраняются как раньше

#### Scenario: Selected entry becomes installer-managed

- **WHEN** установщик записывает выбранную программу
- **THEN** запись получает `source: installer`

#### Scenario: Constructor preserves source

- **WHEN** Конструктор ярлыков сохраняет существующую запись
- **THEN** её поле `source` остаётся прежним; новая запись конструктора получает `source: ctor`
