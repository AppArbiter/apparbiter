## ADDED Requirements

### Requirement: Service startup type policy

Монитор SHALL применять политику типа запуска службы из `clientOverrides.<id>.serviceStartup` со значениями `manual`, `auto`, `none`. Для `manual` тип запуска SHALL быть `Manual` (в реестре `Start=3`); для `auto` и `none` тип запуска SHALL NOT изменяться. Политика `none` дополнительно SHALL NOT останавливать службу, работающую без клиента. Политика по умолчанию для службы, обработанной установщиком, — `manual`.

#### Scenario: Client update resets startup type

- **WHEN** служба клиента с политикой `manual` снова имеет тип «Автоматически» после обновления клиента
- **THEN** монитор возвращает тип «Вручную» и пишет строку `service-policy:` в `monitor.log`

#### Scenario: Policy none

- **WHEN** для службы задана политика `none`
- **THEN** тип запуска не меняется и служба без запущенного клиента не останавливается

#### Scenario: Policy auto

- **WHEN** для службы задана политика `auto`
- **THEN** тип запуска не меняется; зеркалирование жизненного цикла клиента (старт/стоп по фронту) продолжает работать

### Requirement: Periodic service reconciliation

Монитор SHALL сверять тип запуска и состояние управляемых служб при старте, периодически и после остановки службы по событию закрытия клиента. Период SHALL задаваться ключом `serviceCheckSec`; сверка SHALL выполняться на существующем watchdog-тике без отдельного таймера.

#### Scenario: Reconciliation at start

- **WHEN** монитор запущен и grace истёк
- **THEN** выполняется сверка всех управляемых служб до первого периодического тика

#### Scenario: Reconciliation interval

- **WHEN** `serviceCheckSec=60` (default; допустимо 0 или 10–600)
- **THEN** сверка выполняется не чаще раза в 60 секунд; тип запуска читается из реестра службы, состояние — через `ServiceController.Status`

#### Scenario: Interval out of range

- **WHEN** `serviceCheckSec` вне допустимого диапазона
- **THEN** используется 60 с, причина пишется в `monitor.log`

#### Scenario: Check only at start

- **WHEN** `serviceCheckSec=0`
- **THEN** сверка выполняется только при старте монитора

### Requirement: Idle service stop

Монитор SHALL для политики `manual` останавливать службу через `ServiceController.Stop()`, если приложение клиента не запущено, нет ожидающих операций старта/остановки и истёк grace. Служба SHALL NOT останавливаться, если приложение клиента запущено.

#### Scenario: Service started at boot

- **WHEN** служба поднялась при загрузке Windows, клиент не запускался, grace истёк
- **THEN** служба останавливается и пишется строка `service-policy:` с причиной

#### Scenario: Client running

- **WHEN** приложение клиента запущено
- **THEN** служба не останавливается сверкой

### Requirement: Reconciliation anti-flap

Монитор SHALL ограничивать возвраты типа запуска: не более 3 попыток на службу за 10 минут. При исчерпании лимита SHALL выдерживаться пауза 10 минут и писаться одно предупреждение `service-policy:` для уведомления трея. Каждая попытка SHALL логироваться. Отсутствующая служба SHALL обрабатываться существующим правилом `ServiceMissing` без спама.

#### Scenario: Updater fights back

- **WHEN** тип запуска сброшен четвёртый раз за 10 минут
- **THEN** возврат не выполняется, пишется одно предупреждение, следующая попытка не ранее чем через 10 минут

#### Scenario: Service missing

- **WHEN** служба клиента удалена
- **THEN** сверка не падает и не спамит; действует правило `ServiceMissing`
