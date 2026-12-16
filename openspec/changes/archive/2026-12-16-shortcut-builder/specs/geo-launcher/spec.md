## ADDED Requirements

### Requirement: Shortcut builder

Отдельная утилита SHALL позволять добавлять, изменять и удалять ярлыки с проверкой перед запуском для произвольных программ и SHALL хранить их в `launchers.json` версии 3. Проверка SHALL задаваться полями `check.country`, `check.host` и `onFail` (`block`/`warn`/`allow`); новые записи конструктора SHALL получать `source: "ctor"`.

#### Scenario: Add own program shortcut

- **WHEN** пользователь добавляет программу, указывает `.exe` и оставляет проверку «страна RU»
- **THEN** запись сохраняется в `launchers.json` версии 3 с `source: "ctor"`, ярлык создаётся в выбранном месте и при запуске проверяет страну

#### Scenario: No check

- **WHEN** у ярлыка выключены `check.country` и `check.host` (проверка «без проверки»)
- **THEN** `Start-WorkApp.ps1` запускает программу без гео-запросов и показывает отчёт

#### Scenario: Block on failure

- **WHEN** проверка вернула не-RU, а `onFail = block`
- **THEN** показывается окно «Запуск … заблокирован.» с кнопкой OK, программа не запускается

#### Scenario: Allow on failure

- **WHEN** `onFail = allow`
- **THEN** программа запускается после отчёта о провале, факт пишется в `launcher.log`