## ADDED Requirements

### Requirement: Active process names resolution

Трей SHALL строить список имён процессов для окна статуса из каталога, `customClients` и `clientOverrides` — тем же порядком наложения, что и монитор.

#### Scenario: Status shows custom client
- **WHEN** активен пользовательский клиент из `customClients`
- **THEN** окно статуса показывает имена его процессов

#### Scenario: Status respects overrides
- **WHEN** для каталожного клиента задан `clientOverrides.<id>.match`
- **THEN** окно статуса показывает переопределённые имена, а не каталожные
