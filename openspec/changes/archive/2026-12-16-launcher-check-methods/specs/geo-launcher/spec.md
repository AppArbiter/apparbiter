## ADDED Requirements

### Requirement: Country direction

Проверка страны SHALL поддерживать два направления: страна выхода должна совпадать с выбранной (`allow`) или отличаться от неё (`deny`). Код страны SHALL соответствовать ISO 3166-1 alpha-2.

#### Scenario: Allow own country

- **WHEN** в ярлыке задано `mode: allow`, `code: RU`, а все geo-сервисы ответили `RU`
- **THEN** программа запускается

#### Scenario: Deny own country

- **WHEN** в ярлыке задано `mode: deny`, `code: NL`, а сервисы ответили `NL`
- **THEN** запуск блокируется согласно `onFail`

#### Scenario: Undefined direction result

- **WHEN** сервисы ответили разными странами или не ответили вовсе
- **THEN** ярлык предлагает решение вручную, запуск не выполняется автоматически

### Requirement: Host availability check

Ярлык SHALL уметь проверять доступность хоста одним из трёх способов: TCP-соединение `host:port`, ICMP ping или HTTP-ответ с кодом 200. Ожидание SHALL задаваться явно: хост должен быть доступен или недоступен.

#### Scenario: TCP port open

- **WHEN** задано `method: tcp`, `host: corp.local`, `port: 443`, `expect: up` и порт принимает соединения
- **THEN** проверка считается пройденной

#### Scenario: Ping expected down

- **WHEN** задано `method: ping`, `expect: down`, а хост отвечает на ICMP
- **THEN** проверка считается непройденной и применяется `onFail`

#### Scenario: HTTP expects 200

- **WHEN** задано `method: http`, `url: https://corp.local/health`, а сервер вернул 503
- **THEN** проверка считается непройденной

#### Scenario: Both checks enabled

- **WHEN** включены и проверка страны, и проверка хоста
- **THEN** запуск выполняется только если пройдены обе

#### Scenario: Unknown country plus host failure

- **WHEN** вердикт страны `mixed` или `noanswer`, проверка хоста провалена, `onFail: block`
- **THEN** запуск заблокирован без вопроса о ручной проверке: определённый провал хоста важнее неизвестной страны (находка 13)
