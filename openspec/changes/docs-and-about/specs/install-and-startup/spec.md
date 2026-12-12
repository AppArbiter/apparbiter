## ADDED Requirements

### Requirement: About dialog and contacts

Программа SHALL показывать в меню трея пункт «О программе» с описанием компонентов, путём к папке данных и ссылками на страницу проекта, последнюю версию и почту. Документация SHALL содержать те же ссылки.

#### Scenario: Open About

- **WHEN** пользователь выбирает «О программе» в меню трея
- **THEN** открывается окно с описанием Watch и Gate и тремя кликабельными ссылками

#### Scenario: Latest version link

- **WHEN** пользователь нажимает «Последняя версия»
- **THEN** открывается страница релизов проекта в браузере по умолчанию

### Requirement: Agent guide

Поставка SHALL содержать инструкцию для ИИ-агента с командами установки, форматами файлов, проверкой конфига и правилами безопасности, чтобы настройка выполнялась без GUI.

#### Scenario: Agent installs silently

- **WHEN** агент читает `docs/AGENT-GUIDE.md` и выполняет команду установки с `-Silent`
- **THEN** в инструкции есть команда проверки состояния и критерии успеха (задача, компоненты, процессы)

## ADDED Requirements

### Requirement: Machine-readable status

Установщик SHALL отдавать состояние машине при `-Action Status -Json`: задача, компоненты, процессы, версия схемы конфига, активные клиенты, службы с типом запуска, ярлыки с разбором проверок и пути к логам.

#### Scenario: Agent reads status

- **WHEN** агент выполняет `AppArbiterSetup.ps1 -Action Status -Json`
- **THEN** он получает JSON с полем `components.guard`, `task.state`, `processes.monitor` и массивом `launchers`

### Requirement: Single validation command

Установщик SHALL проверять `config.json` и `launchers.json` одной командой `-Action Validate` и SHALL возвращать код 0 при отсутствии ошибок и 1 при ошибках.

#### Scenario: Broken launcher entry

- **WHEN** в `launchers.json` указан `host.method = "dig"`
- **THEN** `-Action Validate -Json` возвращает `ok = false` и ошибку с именем записи, код выхода 1

### Requirement: Agent manifest

Поставка SHALL содержать `docs/agent-manifest.json` с платформенными командами, параметрами, кодами выхода, путями и критериями проверки.

#### Scenario: Manifest matches docs

- **WHEN** харнесс `tools/docs-test.ps1` разбирает манифест
- **THEN** все документы, на которые он ссылается, существуют, а ссылки совпадают с README

