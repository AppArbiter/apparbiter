## ADDED Requirements

### Requirement: set-AppArbiterGateCheck help before config

`set-AppArbiterGateCheck.sh` SHALL обрабатывать `-h`/`--help` до `conf_read_all`: без установленного конфига и с ним справка SHALL выводиться с кодом 0; вывод справки SHALL содержать раздел «Использование» и не содержать строк кода (`G_DATA_DIR=`, `G_CONF=`).

#### Scenario: Help without installed config

- **WHEN** `set-AppArbiterGateCheck.sh --help` или `-h` запущен без `launchers.conf`
- **THEN** код 0, справка с «Использование», нет `G_DATA_DIR=`/`G_CONF=`

#### Scenario: Help with config

- **WHEN** справка запрошена при существующем `launchers.conf`
- **THEN** код 0, тот же текст без строк кода и без изменения конфига
