## ADDED Requirements

### Requirement: macOS launchers.conf field validation

Установщик macOS и `set-AppArbiterGateCheck.sh` SHALL отклонять символ `|` и переводы строки в текстовых полях записи `launchers.conf` (`label`, `path`, `bundle id`, `host`, `url`, `port`) с понятным сообщением и кодом 2, не изменяя конфиг. `AppArbiterGate.sh` при чтении SHALL пропускать записи с числом полей больше 15 или меньше 4 и писать предупреждение с id в `launcher.log`.

#### Scenario: Installer rejects pipe and newline

- **WHEN** `--guard-host 'a|b'`, `--app` с `|` в имени или host с переводом строки
- **THEN** установщик выходит с кодом 2, сообщает о недопустимом поле, `launchers.conf` не изменён

#### Scenario: Check CLI rejects pipe

- **WHEN** `set-AppArbiterGateCheck.sh corp --host-url 'http://x|y'` или `--host-name 'a|b'`
- **THEN** код 2, сообщение, конфиг не изменён

#### Scenario: Gate skips corrupted record

- **WHEN** в `launchers.conf` запись имеет 16 полей
- **THEN** Gate пропускает её, пишет предупреждение с id и «вместо 15» в `launcher.log`; запись из 4–15 полей читается как раньше
