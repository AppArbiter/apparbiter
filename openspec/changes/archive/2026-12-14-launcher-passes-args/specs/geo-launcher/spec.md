## ADDED Requirements

### Requirement: Launcher passes shortcut arguments

Лаунчер SHALL передавать программе поле `args` записи ярлыка: строка передаётся в `Start-Process -ArgumentList` целиком, без разбиения по пробелам и без изменения кавычек; пустое поле — запуск без аргументов. Факт передачи SHALL фиксироваться в `launcher.log` как `args=<длина>` (без значений).

#### Scenario: Arguments passed

- **WHEN** запись ярлыка содержит `args = "--profile=work"`
- **THEN** программа запускается с этим аргументом (`Start-Process -ArgumentList`)

#### Scenario: Quotes preserved

- **WHEN** `args = '"C:\путь с пробелом" -x'`
- **THEN** аргументы передаются как есть, кавычки пользователя не меняются

#### Scenario: No arguments

- **WHEN** поле `args` пустое или отсутствует
- **THEN** запуск без `-ArgumentList` (как раньше)

#### Scenario: Logged length only

- **WHEN** запуск с аргументами
- **THEN** в `launcher.log` добавляется `args=<длина>` (значения не пишутся)

#### Scenario: Validator warns on args without exe

- **WHEN** `Test-LaunchersFile` встречает запись с `args`, но пустым `exePath`
- **THEN** выдаётся предупреждение
