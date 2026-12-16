## ADDED Requirements

### Requirement: Custom client definitions

Монитор SHALL принимать пользовательские определения клиентов из `config.json.customClients` и объединять их с каталогом в порядке «каталог → customClients → clientOverrides»; каталог SHALL NOT изменяться.

#### Scenario: Custom client activated
- **WHEN** `customClients` содержит запись с `id`, `label`, `group` и непустым `match`, а её `id` указан в `activeClients`
- **THEN** монитор наблюдает имена процессов из `match` в объявленной группе и пишет в лог строку о пользовательском клиенте

#### Scenario: Catalog id collision
- **WHEN** `id` записи `customClients` совпадает с каталожным
- **THEN** запись пропускается с записью в лог, каталожное определение остаётся в силе

#### Scenario: Invalid custom entry
- **WHEN** запись без `id`, без имён процессов в `match` или с `id` вне формата `^[a-z0-9][a-z0-9-]{0,31}$`
- **THEN** запись пропускается с записью в лог, остальные клиенты работают

#### Scenario: Config without customClients
- **WHEN** `config.json` не содержит ключа `customClients`
- **THEN** поведение совпадает с версией 1.9.1: словарь строится только из каталога

#### Scenario: Custom client survives update
- **WHEN** установщик выполняет Update и перезаписывает файлы времени выполнения
- **THEN** `customClients` сохраняется, так как живёт в `config.json`, а не в каталоге
