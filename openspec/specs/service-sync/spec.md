# service-sync Specification

## Purpose

Синхронизация связанных служб Windows с приложениями через `ServiceController`, независимо от сторожа процессов: запуск службы при старте приложения и остановка при его закрытии.

**Термины и акторы.**

- **Монитор** — актор всех требований этой спеки; синхронизация служб идёт в его процессе, независимо от сторожа процессов.
- **SCM** (Service Control Manager) — диспетчер служб Windows; **`ServiceController`** — .NET-класс обращения к нему.
- **Правило** — пара «клиент → служба», строящаяся из активного клиента с непустым полем `service`.
- **`ServiceMissing`** — отметка правила, чья служба не найдена в системе; такие правила пропускаются и перепроверяются раз в 5 минут.

## Requirements

### Requirement: Service rules

Монитор SHALL строить пары «клиент → служба» из **активных** клиентов конфига с непустым полем `service` (дефолт: `Happ → HappService`, `ngateclient → ngatetunservice`, `FlClash → FlClashHelperService`); каждое правило реагирует только на своё приложение; клиенты внутри личной группы независимы.

#### Scenario: Happ only

- **WHEN** стартует `Happ`
- **THEN** затрагивается только `HappService`, не `FlClashHelperService`

#### Scenario: Inactive client service

- **WHEN** клиент с `service` не входит в `activeClients`
- **THEN** его служба не управляется
### Requirement: Polling loop

Монитор SHALL опрашивать приложение каждого активного правила раз в 1 секунду, подтверждая наличие процесса матчером клиента (имя + путь/родитель/командная строка), а не только `GetProcessesByName`. При переходе «запустилось» (`false → true`) ждать `AppStartSettle` (1 с) и при необходимости вызвать `ServiceController.Start()`; при переходе «остановилось» (`true → false`) ждать `StopDelay` (2 с) и при необходимости вызвать `ServiceController.Stop()` с `WaitForStatus`.

#### Scenario: App start

- **WHEN** `ngateclient` переходит в состояние «запущен»
- **THEN** примерно через 1 с `ngatetunservice` запускается, если не запущен

#### Scenario: App stop

- **WHEN** `ngateclient` переходит в состояние «остановлен»
- **THEN** примерно через 2 с `ngatetunservice` останавливается

#### Scenario: Quick restart

- **WHEN** `ngateclient` останавливается и перезапускается в течение 2 секунд
- **THEN** служба не затрагивается
### Requirement: Startup grace period

Монитор SHALL в первые `StartupGraceSec` секунд после старта монитора (из `config.json`, default 10, диапазон 0–600) только наблюдать за службами и не запускать/не останавливать их: переходы состояния фиксируются, отложенные действия выполняются после окончания grace. Grace SHALL NOT задерживать остановку службы при закрытии приложения после окончания grace: при переходе «остановилось» служба останавливается через `StopDelay` (2 с) без дополнительного ожидания.

#### Scenario: Grace active

- **WHEN** монитор перезапускается с `grace=10`
- **THEN** службы не затрагиваются 10 секунд (Wi-Fi не мигает)

#### Scenario: Grace zero

- **WHEN** `grace=0`
- **THEN** службы управляются сразу (Wi-Fi может мигать)

#### Scenario: App close after grace

- **WHEN** после окончания grace приложение закрывается (`Happ` завершён)
- **THEN** через `StopDelay` (2 с) вызывается `ServiceController.Stop()` для `HappService`, без grace-задержки; процесс службы `happd` завершается

### Requirement: Missing services

Монитор SHALL, если `ServiceController.Status` бросает `InvalidOperationException` «not found / не найдена», пометить правило `ServiceMissing`, записать одну строку в лог, пропускать дальнейшие проверки и перепроверять раз в 5 минут; при появлении службы — реактивировать правило.

#### Scenario: Service removed

- **WHEN** `FlClashHelperService` удалена
- **THEN** пишется одна строка `rule disabled: ...`, спама раз в секунду нет

#### Scenario: Service reinstalled

- **WHEN** служба установлена обратно
- **THEN** в течение ≤ 5 минут правило реактивируется и пишется `became available — rule re-enabled`
### Requirement: ServiceController not taskkill

Монитор SHALL управлять службами через `ServiceController.Start()` / `.Stop()`, а не убийством процесса службы, чтобы сохранять консистентность SCM (диспетчера служб Windows).

#### Scenario: Service stop

- **WHEN** службу нужно остановить
- **THEN** используется `ServiceController.Stop()`, не `taskkill`

### Requirement: Service startup policy is set only explicitly

Политика типа запуска служб (`clientOverrides.<id>.serviceStartup`) SHALL задаваться только явным действием: вкладкой «Службы» редактора (`Set-ClientServicePolicy`) или установщиком (шаг согласия, с записью `serviceStartupOriginal`). Сохранение карточки программы (`Set-Program`) SHALL NOT добавлять `serviceStartup`. Выбор «не трогать» (`none`) SHALL удалять ключ, а override без свойств SHALL удаляться из `clientOverrides`.

#### Scenario: Card rename keeps startup policy untouched

- **WHEN** пользователь меняет название (или процессы/службы) каталожной программы в карточке
- **THEN** `clientOverrides.<id>.serviceStartup` не появляется, монитор не меняет тип запуска служб

#### Scenario: Explicit policy via Services tab

- **WHEN** `Set-ClientServicePolicy <id> manual` (или `auto`)
- **THEN** `clientOverrides.<id>.serviceStartup = manual`

#### Scenario: None removes the policy key

- **WHEN** `Set-ClientServicePolicy <id> none`
- **THEN** ключ `serviceStartup` удалён; если других свойств в override не осталось — ключ программы удаляется из `clientOverrides`; если override не было — пустой объект не создаётся
