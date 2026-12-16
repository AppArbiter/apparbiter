## ADDED Requirements

### Requirement: macOS launch fallback by config path

Запасной запуск приложения в `AppArbiterGate.sh` (`gate_launch`) SHALL после неудачи `open -b <bundle id>` открывать путь из конфига (`open <путь>`), а поиск по имени (`open -a <basename>`) SHALL использоваться только третьим уровнем, если открыть путь не удалось.

#### Scenario: Bundle id failed

- **WHEN** `open -b <id>` завершился ошибкой
- **THEN** второй вызов — `open <путь из конфига>`, не `open -a <имя>`

#### Scenario: Path failed

- **WHEN** не сработали и `-b`, и путь
- **THEN** только тогда вызывается `open -a <basename>`
