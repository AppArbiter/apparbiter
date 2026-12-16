## ADDED Requirements

### Requirement: Show legacy onFail as warn

`set-AppArbiterGateCheck.sh show` для legacy-записи с пустым `onFail` SHALL показывать `onFail=warn`, совпадая с `apply_one` и `AppArbiterGate.sh` (умолчание `warn`); просмотр SHALL не изменять `launchers.conf`.

#### Scenario: Legacy record without onFail

- **WHEN** `set-AppArbiterGateCheck.sh ngate` показывает запись из 4 полей
- **THEN** в выводе `onFail=warn`, файл не изменяется
