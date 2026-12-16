# Why

`launchers.conf` — 15 полей через `|`; поля не проверялись: `--guard-host 'a|b'`
или имя приложения с `|` давали строку из 16 полей, колонки сдвигались, и Gate
читал мусор как валидную запись (находка 58 / M39).

# What Changes

- `macos/install-AppArbiterGate.sh`: `gate_bad_field` (символ `|`, `\n`, `\r`),
  проверка `--app`, `--guard-host/-port/-url`, интерактивных хоста/URL/порта,
  финальная проверка полей в `gate_make_wrapper` (возврат 2, вызывающие выходят 2).
- `macos/set-AppArbiterGateCheck.sh`: `bad_field`/`fail_field` для `--host-name`,
  `--host-port`, `--host-url`, `--host-timeout` — код 2 без изменения конфига.
- `macos/AppArbiterGate.sh`: в `gate_config_lookup` запись с NF > 15 или NF < 4
  пропускается, в `launcher.log` пишется предупреждение с id и числом полей.
- Тесты: install-test 78 → 86, check-cli-test 30 → 37, gate-test 161 → 163.

# Risks

- Старые записи из 4–15 полей по-прежнему читаются (недостающие поля — умолчания).
- Код 2 — только для недопустимых символов поля; прочие ошибки `set-AppArbiterGateCheck.sh`
  остаются с кодом 1.
