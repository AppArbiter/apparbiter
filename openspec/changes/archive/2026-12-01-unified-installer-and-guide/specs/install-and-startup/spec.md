# install-and-startup Delta

## ADDED Requirements

### Requirement: Unified setup script

The system SHALL предоставлять единый скрипт `AppArbiterSetup.ps1` с действиями `Install`, `Uninstall`, `Update`, `Status`, `Configure` (параметры `-Action/-Clients/-Silent` и интерактивное меню); действия SHALL наследовать поведение установки/обновления/удаления, описанное в этой спеке; `Install-AppArbiter.ps1` и `Install-Tray.ps1` SHALL сохраняться как обёртки.

#### Scenario: Single entry point

- **WHEN** пользователь запускает `AppArbiterSetup.ps1` без параметров
- **THEN** отображается меню Install/Uninstall/Update/Status/Configure

#### Scenario: Silent install

- **WHEN** запуск `AppArbiterSetup.ps1 -Action Install -Clients default -Silent` от админа
- **THEN** установка выполняется неинтерактивно с дефолтным набором клиентов

### Requirement: Install-time client selection

The system SHALL при установке показывать два шага выбора из каталога: шаг 1 — VPN-клиенты личной группы, шаг 2 — ПО/службы рабочей группы (по умолчанию выбраны все; можно отдельные или ничего); результат SHALL записываться в `config.json.groups` и `activeClients`; выбор «ничего» SHALL NOT блокировать установку.

#### Scenario: Step 1 VPN clients

- **WHEN** выполняется шаг 1
- **THEN** выбираются клиенты личной группы (все / отдельные / выбрать потом), записываются в personal-группу и `activeClients`

#### Scenario: Step 2 default all

- **WHEN** шаг 2 оставлен без изменений
- **THEN** все элементы рабочей группы (NGate, IVA, Onyx, Citrix) выбраны и записаны в work-группу и `activeClients`

#### Scenario: Step 2 individual or none

- **WHEN** на шаге 2 выбраны отдельные элементы или «ничего»
- **THEN** work-группа содержит только выбранное (или пуста), установка завершается успешно, свой конфиг можно загрузить позже

### Requirement: Quick start guide

The system SHALL поставлять краткое руководство `docs/QUICKSTART.md` (цель ≤ ~60 строк), покрывающее установку, выбор клиентов, запуск, настройку, удаление и расположение логов, со ссылками на полные документы.

#### Scenario: Guide present

- **WHEN** пользователь открывает `docs/QUICKSTART.md`
- **THEN** доступны сжатые шаги установки/запуска/удаления и пути логов/конфига