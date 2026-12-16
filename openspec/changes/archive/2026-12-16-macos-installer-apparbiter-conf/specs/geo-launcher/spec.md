## ADDED Requirements

### Requirement: macOS scripts honor APPARBITER_CONF

Установщик macOS (`install-AppArbiterGate.sh`) и скрипт удаления (`uninstall-AppArbiterGate.sh`) SHALL использовать путь конфига из `APPARBITER_CONF`, если переменная задана, иначе `$G_DATA_DIR/launchers.conf` — как `AppArbiterGate.sh` и `set-AppArbiterGateCheck.sh`; установщик SHALL создавать каталог для `APPARBITER_CONF` при необходимости.

#### Scenario: Install honors custom config path

- **WHEN** `APPARBITER_CONF=/path/x.conf` задан и запущен `install-AppArbiterGate.sh`
- **THEN** запись появляется в `/path/x.conf`, каталог создаётся при необходимости

#### Scenario: Uninstall honors custom config path

- **WHEN** `APPARBITER_CONF=/path/x.conf` задан и запущен `uninstall-AppArbiterGate.sh`
- **THEN** удаляется `/path/x.conf`, основной `launchers.conf` не тронут
