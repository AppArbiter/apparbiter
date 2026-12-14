## ADDED Requirements

### Requirement: Service policy configuration keys

Конфиг SHALL поддерживать ключ `serviceCheckSec` (целое: 0 или 10–600, default 60), поле `serviceStartup` в `clientOverrides.<id>` (`manual` | `auto` | `none`) и объект `serviceStartupOriginal` — карту «имя службы → исходный тип запуска», записываемую установщиком для возврата при удалении. Редактор конфигурации SHALL показывать политику на каждую службу и значение `serviceCheckSec`; валидатор SHALL проверять допустимость значений и диапазон.

#### Scenario: Edit policy in editor

- **WHEN** пользователь меняет политику службы в редакторе
- **THEN** значение сохраняется в `clientOverrides.<id>.serviceStartup`, каталог не изменяется

#### Scenario: Invalid interval

- **WHEN** `serviceCheckSec=5`
- **THEN** валидатор сообщает об ошибке диапазона, монитор использует 60 с записью причины в лог

#### Scenario: Policy value case

- **WHEN** в `serviceStartup` написано `Manual` или `AUTO`
- **THEN** значение нормализуется к нижнему регистру и применяется как `manual` / `auto`

#### Scenario: Original types recorded

- **WHEN** установщик перевёл службу в «Вручную»
- **THEN** в `serviceStartupOriginal` записан исходный тип этой службы

## MODIFIED Requirements

### Requirement: Config validation and fallback

Монитор SHALL валидировать конфиг (существование id в каталоге, ровно 2 группы, members ⊆ activeClients, диапазон `startupGraceSec` 0–600, `serviceCheckSec` = 0 или 10–600, допустимые значения `serviceStartup`) и при ошибке SHALL записать причину в `monitor.log` и использовать безопасный дефолтный набор, а не падать.

#### Scenario: Invalid config

- **WHEN** `config.json` повреждён или ссылается на неизвестный id
- **THEN** пишется строка `config: ...`, применяется дефолтный набор, монитор продолжает работу

#### Scenario: Invalid service policy

- **WHEN** `serviceStartup` содержит недопустимое значение
- **THEN** пишется строка `config: ...`, для этой службы применяется `none` (тип запуска не меняется без согласия), монитор продолжает работу
