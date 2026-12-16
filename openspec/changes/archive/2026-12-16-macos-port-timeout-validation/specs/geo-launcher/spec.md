## ADDED Requirements

### Requirement: macOS port and timeout validation

`set-AppArbiterGateCheck.sh` и установщик macOS SHALL проверять `host port`/`guard-port` как целое 1..65535 и `host timeout` как целое 1..30, отклоняя остальное с кодом 2 и не изменяя конфиг. `AppArbiterGate.sh` при чтении SHALL заменять недопустимые port/timeout на 443/3, чтобы `nc` не падал и сторож не получал fail-open.

#### Scenario: Invalid port or timeout rejected

- **WHEN** `set-AppArbiterGateCheck.sh` получает `--host-port abc/70000/0` или `--host-timeout 0/31/abc`, либо установщик `--guard-port abc/70000/0`
- **THEN** код 2, сообщение, конфиг не изменён

#### Scenario: Valid ranges accepted

- **WHEN** порт 443/65535 и timeout 30
- **THEN** значения сохранены в `launchers.conf`

#### Scenario: Gate sanitizes bad values

- **WHEN** в существующей записи port не число или вне 1..65535, timeout вне 1..30
- **THEN** Gate использует 443 и 3 соответственно
