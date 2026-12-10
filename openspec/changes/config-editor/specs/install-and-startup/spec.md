## ADDED Requirements

### Requirement: Config editor shipped

Поставка и установка SHALL включать `AppArbiterConfig.ps1`; обновление SHALL перезаписывать его вместе с остальными исполняемыми файлами.

#### Scenario: Install copies editor
- **WHEN** выполняется Install или Update
- **THEN** `AppArbiterConfig.ps1` копируется в рабочий каталог вместе с монитором и треем

#### Scenario: Archive contains editor
- **WHEN** пользователь распаковывает архив релиза
- **THEN** `AppArbiterConfig.ps1` лежит рядом с установщиком
