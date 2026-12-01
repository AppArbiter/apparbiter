# service-sync Delta

## MODIFIED Requirements

### Requirement: Service rules

The system SHALL строить пары «клиент → служба» из **активных** клиентов конфига с непустым полем `service` (дефолт: `Happ → HappService`, `ngateclient → ngatetunservice`, `FlClash → FlClashHelperService`); каждое правило реагирует только на своё приложение; клиенты внутри личной группы независимы.

#### Scenario: Happ only

- **WHEN** стартует `Happ`
- **THEN** затрагивается только `HappService`, не `FlClashHelperService`

#### Scenario: Inactive client service

- **WHEN** клиент с `service` не входит в `activeClients`
- **THEN** его служба не управляется

### Requirement: Polling loop

The system SHALL опрашивать приложение каждого активного правила раз в 1 секунду, подтверждая presence матчером клиента (имя + путь/родитель/командная строка), а не только `GetProcessesByName`. При переходе «запустилось» (`false → true`) ждать `AppStartSettle` (1 с) и при необходимости вызвать `ServiceController.Start()`; при переходе «остановилось» (`true → false`) ждать `StopDelay` (2 с) и при необходимости вызвать `ServiceController.Stop()` с `WaitForStatus`.

#### Scenario: App start

- **WHEN** `ngateclient` переходит в состояние «запущен»
- **THEN** примерно через 1 с `ngatetunservice` запускается, если не запущен

#### Scenario: App stop

- **WHEN** `ngateclient` переходит в состояние «остановлен»
- **THEN** примерно через 2 с `ngatetunservice` останавливается

#### Scenario: Quick restart

- **WHEN** `ngateclient` останавливается и перезапускается в течение 2 секунд
- **THEN** служба не затрагивается