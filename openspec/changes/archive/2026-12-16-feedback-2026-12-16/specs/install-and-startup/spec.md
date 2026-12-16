## ADDED Requirements

### Requirement: Installer copies documentation

Установщик SHALL копировать в `$DataDir` `QUICKSTART.md`, `LICENSE` и содержимое `docs/` (USER_INSTRUCTIONS, ARCHITECTURE, VPN_CLIENT_CATALOG, AGENT-GUIDE, agent-manifest) при `Install` и `Update`, чтобы трей открывал руководство и папку с документацией из папки программы.

#### Scenario: Documentation in program folder

- **WHEN** установка или обновление завершены
- **THEN** в `C:\ProgramData\AppArbiter` есть `QUICKSTART.md`, `LICENSE` и `docs\USER_INSTRUCTIONS.md`, `docs\ARCHITECTURE.md` и остальные поставочные документы

#### Scenario: Update refreshes docs

- **WHEN** выполнен `-Action Update`
- **THEN** скопированные документы обновлены вместе со скриптами

### Requirement: Service startup hint is fully visible

Окно согласия на перевод служб SHALL показывать легенду под списком целиком (две строки, высота не меньше 36), не обрезая текст.

#### Scenario: Legend fits in dialog

- **WHEN** открыто окно «тип запуска служб»
- **THEN** легенда «Выделено то, что будет переведено…» видна полностью, галка и кнопки не перекрывают её

## MODIFIED Requirements

### Requirement: About dialog and contacts

Программа SHALL показывать в меню трея пункт «О программе» с описанием компонентов, автором `Emvylton`, лицензией MIT (файл `LICENSE` в папке программы), путём к папке данных и ссылками на проект, последнюю версию и почту. Документация SHALL содержать те же ссылки.

#### Scenario: Open About

- **WHEN** пользователь выбирает «О программе» в меню трея
- **THEN** открывается окно с описанием Watch и Gate, автором, лицензией MIT и тремя кликабельными ссылками

#### Scenario: Latest version link

- **WHEN** пользователь нажимает «Последняя версия»
- **THEN** открывается страница релизов проекта в браузере по умолчанию
