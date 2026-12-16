## ADDED Requirements

### Requirement: Status window groups processes by side

Окно «Статус приложений» SHALL группировать найденные процессы под заголовками «Рабочее ПО» и «Личное ПО» (по группе клиента из `groups`/`defaultGroup`), с отдельными разделами для learned-правил и прочего наблюдаемого; `serviceOnly`-процессы в список SHALL NOT попадать.

#### Scenario: Work and personal shown separately

- **WHEN** запущены `ngateclient` и `Happ`
- **THEN** окно показывает раздел «Рабочее ПО:» с `ngateclient`, затем «Личное ПО:» с `Happ`

#### Scenario: Service daemon hidden

- **WHEN** у клиента Happ есть `serviceOnly`-матчер `happd`
- **THEN** `happd` не показывается в «Статус приложений»

### Requirement: Tray menu opens program folder and quickstart

Трей SHALL иметь пункт «Открыть папку программы» (открывает `$DataDir` с логами, `config.json`, `QUICKSTART.md`, `docs\` и `LICENSE`) и пункт «Открыть QUICKSTART.md» над «О программе» (открывает `QUICKSTART.md` из папки программы); «О программе» SHALL показывать автора `Emvylton` и лицензию MIT.

#### Scenario: Open program folder

- **WHEN** нажат «Открыть папку программы»
- **THEN** `explorer.exe` открывает папку программы; ошибка пишется в `tray.log` и показывается MessageBox

#### Scenario: Open quickstart above About

- **WHEN** меню трея открыто
- **THEN** «Открыть QUICKSTART.md» расположен над «О программе»; нажатие открывает файл в `notepad.exe` или сообщает об отсутствии

#### Scenario: About credits

- **WHEN** открыто «О программе»
- **THEN** показаны автор Emvylton и лицензия MIT (файл `LICENSE` в папке программы)
