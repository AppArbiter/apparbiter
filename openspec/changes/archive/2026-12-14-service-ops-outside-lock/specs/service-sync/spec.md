## MODIFIED Requirements

### Requirement: Idle service stop

Монитор SHALL для политики `manual` останавливать службу через `ServiceController.Stop()`, если приложение клиента не запущено, нет ожидающих операций старта/остановки, истёк стартовый grace (`StartupGraceSec` секунд после старта монитора) и с последнего перехода правила прошло `StopDelay` (2 с). `StartupGraceSec` SHALL NOT использоваться как пауза перед остановкой после выхода GUI. Служба SHALL NOT останавливаться, если приложение клиента запущено.

#### Scenario: Service started at boot

- **WHEN** служба поднялась при загрузке Windows, клиент не запускался, grace истёк
- **THEN** служба останавливается и пишется строка `service-policy:` с причиной

#### Scenario: Client running

- **WHEN** приложение клиента запущено
- **THEN** служба не останавливается сверкой

#### Scenario: Grace is startup only

- **WHEN** `StartupGraceSec=120`, стартовый grace давно истёк, GUI закрыт и с перехода прошло `StopDelay` (2 с)
- **THEN** служба останавливается сразу, без ожидания 120 с

## ADDED Requirements

### Requirement: Service operations run outside state lock

`ServiceManager` SHALL держать `_lock` только при чтении и изменении состояния правил: `ControlService` (`Start`/`Stop`/`WaitForStatus` до 15 с) в `PollLoop` и `ServiceController.Stop`/`WaitForStatus` в `ReconcileIdle` SHALL выполняться вне `_lock`, чтобы watchdog (ACL, policy-sweep) и остальные правила SHALL NOT замирать на время операций службы.

#### Scenario: PollLoop actions after lock

- **WHEN** итерация `PollLoop` решает запустить/остановить службу
- **THEN** под `lock (_lock)` только собираются `toStart`/`toStop`/`kept`, а `ControlService` вызывается после выхода из блокировки

#### Scenario: ReconcileIdle stops outside lock

- **WHEN** `ReconcileIdle` нашёл службу к остановке
- **THEN** под `lock` собираются кандидаты, `sc.Stop()`/`WaitForStatus` выполняются вне блокировки с повторной проверкой, что клиент не запустился

#### Scenario: No wait under lock

- **WHEN** проверяется код `ServiceManager`
- **THEN** внутри блоков `lock (_lock)` в `PollLoop`/`ReconcileIdle` нет `ControlService(`, `WaitForStatus`, `sc.Stop()`
