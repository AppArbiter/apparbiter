## ADDED Requirements

### Requirement: Launcher port and timeout ranges

Конструктор ярлыков SHALL проверять диапазоны при чтении записи: `host.port` 1..65535 (иначе 443), `host.timeoutSec` 1..30 (иначе 3), включая нечисловые значения, с предупреждением в `shortcuts.log`; карточка SHALL ограничивать `port` перед присвоением `NumericUpDown`. Валидатор `Test-LaunchersFile` SHALL считать ошибкой `host.port` вне 1..65535 и `host.timeoutSec` вне 1..30.

#### Scenario: Out-of-range port is clamped on read

- **WHEN** в `launchers.json` указан `host.port = 70000` (или нечисловое значение)
- **THEN** `Read-Launchers` возвращает `port = 443`, не падает, а в `shortcuts.log` пишется предупреждение

#### Scenario: Out-of-range timeout is clamped on read

- **WHEN** в `launchers.json` указан `host.timeoutSec = 99`
- **THEN** `Read-Launchers` возвращает `timeoutSec = 3` и пишет предупреждение в `shortcuts.log`

#### Scenario: Valid ranges are preserved

- **WHEN** `port` в 1..65535 и `timeoutSec` в 1..30
- **THEN** значения читаются и сохраняются как есть

#### Scenario: Card clamps port

- **WHEN** карточка конструктора открывает запись с портом вне диапазона
- **THEN** в `NumericUpDown` попадает допустимое значение (443), исключения нет

#### Scenario: Validator rejects ranges

- **WHEN** `Test-LaunchersFile` проверяет `host.port = 70000` или `host.timeoutSec = 99`
- **THEN** `ok = false` и в `issues` есть ошибка с именем записи и полем
