# client-configuration Specification

## Purpose

Конфигурируемый набор отслеживаемых клиентов: read-only каталог известных VPN-клиентов и рабочих приложений (`clients.catalog.json`) плюс пользовательский `config.json` (активные клиенты, две группы, переопределения, обученные правила). Определяет, какие процессы и службы монитор наблюдает, и как разрешает неоднозначные общие ядра.

## Requirements

### Requirement: Config file and catalog

The system SHALL хранить пользовательские настройки в `C:\ProgramData\AppArbiter\config.json` (схема v1) и поставлять read-only каталог известных клиентов `clients.catalog.json`; при старте монитор SHALL объединять каталог с пользовательскими переопределениями и использовать только активных клиентов.

#### Scenario: Merge catalog and config

- **WHEN** `config.json` задаёт `activeClients` и `clientOverrides`
- **THEN** для каждого активного клиента берётся запись каталога, поверх применяются override `match`/`service`/`label`

#### Scenario: Legacy config

- **WHEN** `config.json` содержит только `StartupGraceSec` (старый формат)
- **THEN** активируется дефолтный набор клиентов (эквивалент v1.3 + Citrix) и дефолтные группы work/personal

### Requirement: Active client selection

The system SHALL наблюдать только клиентов из `activeClients`: неактивные клиенты SHALL NOT попадать ни в WQL-подписку, ни в цикл служб; выбор активных клиентов SHALL поддерживаться при установке и изменением конфига в рантайме.

#### Scenario: Inactive client ignored

- **WHEN** клиент есть в каталоге, но не в `activeClients`
- **THEN** его процессы не отслеживаются и его служба не управляется

### Requirement: Groups from config

The system SHALL определять ровно две взаимоисключающие группы из `config.json` (`groups[].members`); члены групп SHALL быть подмножеством `activeClients`; клиент вне групп MAY иметь службу, но SHALL NOT участвовать в конфликте групп.

#### Scenario: Two groups

- **WHEN** конфиг задаёт группы `work` и `personal`
- **THEN** конфликт срабатывает только между членами разных групп

### Requirement: Config validation and fallback

The system SHALL валидировать конфиг (существование id в каталоге, ровно 2 группы, members ⊆ activeClients, диапазон `startupGraceSec` 0–600) и при ошибке SHALL записать причину в `monitor.log` и использовать безопасный дефолтный набор, а не падать.

#### Scenario: Invalid config

- **WHEN** `config.json` повреждён или ссылается на неизвестный id
- **THEN** пишется строка `config: ...`, применяется дефолтный набор, монитор продолжает работу

### Requirement: Learned rules persistence

The system SHALL хранить обученные правила разрешения неоднозначных ядер в `config.json.learnedRules` (матчер клиента или ignore-правило по сигнатуре name+путь/родитель); монитор SHALL применять их при последующих событиях, а трей SHALL записывать выбор пользователя и удалять `pending-decision.json`.

#### Scenario: Persist decision

- **WHEN** пользователь ответил на вопрос трея о неоднозначном ядре
- **THEN** правило записывается в `learnedRules`, `pending-decision.json` удаляется, монитор применяет правило без повторного вопроса
