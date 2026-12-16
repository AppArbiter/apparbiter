# Why

`--host-port abc --host-expect down` сохранялся как есть; `nc -z -G 2 host abc`
падал → `down` → для сторожа (expect=down) это `ok` — личный VPN запускался при
включённом рабочем. `--host-timeout 0`/мусор давал зависание или тот же fail-open;
`--guard-port` в установщике тоже не проверялся (находка 61 / M42).

# What Changes

- `macos/set-AppArbiterGateCheck.sh`: `int_in_range` и `fail_value`; `--host-port`
  1..65535, `--host-timeout` 1..30 — код 2 без изменения конфига.
- `macos/install-AppArbiterGate.sh`: `gate_valid_port`; `--guard-port` и
  интерактивный порт — 1..65535, иначе код 2.
- `macos/AppArbiterGate.sh`: в `gate_config_lookup` недопустимые port/timeout
  заменяются на 443/3.
- Тесты: check-cli-test 47 → 61, install-test 86 → 94, gate-test 163 → 166.

# Risks

- Старые записи с корректными портами/таймаутами не меняются; некорректные в
  существующем конфиге подставляют безопасные значения по умолчанию.
