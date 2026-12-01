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

The system SHALL при установке предлагать выбор активных клиентов из каталога в режимах «все», «выбрать потом» (дефолтный набор) и «выбрать отдельные»; результат SHALL записываться в `config.json.activeClients`; режим «выбрать потом» SHALL NOT блокировать установку.

#### Scenario: Choose all

- **WHEN** выбран режим «все»
- **THEN** `activeClients` включает все id каталога и выводится предупреждение об общих ядрах

#### Scenario: Choose later

- **WHEN** выбран режим «выбрать потом»
- **THEN** устанавливается дефолтный набор, установка завершается успешно

#### Scenario: Choose individual

- **WHEN** пользователь отмечает отдельных клиентов
- **THEN** `activeClients` содержит только отмеченных

### Requirement: Quick start guide

The system SHALL поставлять краткое руководство `docs/QUICKSTART.md` (цель ≤ ~60 строк), покрывающее установку, выбор клиентов, запуск, настройку, удаление и расположение логов, со ссылками на полные документы.

#### Scenario: Guide present

- **WHEN** пользователь открывает `docs/QUICKSTART.md`
- **THEN** доступны сжатые шаги установки/запуска/удаления и пути логов/конфига