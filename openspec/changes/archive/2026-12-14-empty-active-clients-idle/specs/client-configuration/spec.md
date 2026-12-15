## MODIFIED Requirements

### Requirement: Active client selection

Монитор SHALL наблюдать только клиентов из `activeClients`: неактивные SHALL NOT попадать ни в WQL-подписку, ни в цикл служб. Явный пустой `activeClients: []` SHALL означать «ничего не наблюдать»: режим ожидания, WMI-подписка не создаётся, в лог — строка `config: наблюдаемых клиентов нет…`. Состав по умолчанию SHALL применяться только при отсутствии ключа `activeClients` или файла конфига. Установщик SHALL поддерживать выбор активных клиентов; новое значение — после перезапуска монитора.

#### Scenario: Inactive client ignored

- **WHEN** клиент есть в каталоге, но не в `activeClients`
- **THEN** его процессы не отслеживаются и его служба не управляется

#### Scenario: Config change needs restart

- **WHEN** `activeClients` изменён в `config.json` во время работы монитора
- **THEN** монитор продолжает наблюдать прежний набор до перезапуска задачи

#### Scenario: Explicit empty list means idle

- **WHEN** `config.json` существует и содержит `activeClients: []`
- **THEN** `WorkNames`/`PersonalNames`/`ServiceNames` пусты, в логе строка про режим ожидания, WMI-подписка не создаётся

#### Scenario: Missing key falls back to default

- **WHEN** в `config.json` нет ключа `activeClients` (старый конфиг) или файла нет
- **THEN** применяется состав по умолчанию

#### Scenario: Empty entries treated as empty

- **WHEN** `activeClients: [null, "", " "]`
- **THEN** это эквивалентно пустому списку (режим ожидания)
