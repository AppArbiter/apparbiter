# service-sync Specification

## Purpose

Синхронизация связанных служб Windows с приложениями через `ServiceController`, независимо от сторожа процессов: запуск службы при старте приложения и остановка при его закрытии.

**Термины и акторы.**

- **Монитор** — актор всех требований этой спеки; синхронизация служб идёт в его процессе, независимо от сторожа процессов.
- **SCM** (Service Control Manager) — диспетчер служб Windows; **`ServiceController`** — .NET-класс обращения к нему.
- **Правило** — пара «клиент → служба», строящаяся из активного клиента с непустым полем `service`.
- **`ServiceMissing`** — отметка правила, чья служба не найдена в системе; такие правила пропускаются и перепроверяются раз в 5 минут.
- **Новичок** / **окно старта** — клиент, самый ранний процесс которого стартовал менее чем за 60 с до старта монитора; только для новичка монитор запускает службу после grace, остальные работающие клиенты наблюдаются.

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

### Requirement: Service startup type policy

Монитор SHALL применять политику `clientOverrides.<id>.serviceStartup`: `manual` — тип `Manual` (реестр `Start=3`) и остановка без клиента; `auto` — тип `Automatic` (`AutomaticDelayed` принимается как есть), idle-политика к `auto` SHALL NOT применяться; `none` — тип не меняется, служба без клиента не останавливается. При сбросе типа клиентом сверка SHALL возвращать целевой тип с антифлапом. По умолчанию для служб установщика — `manual`.

#### Scenario: Client update resets startup type

- **WHEN** служба клиента с политикой `manual` снова имеет тип «Автоматически» после обновления клиента
- **THEN** монитор возвращает тип «Вручную» и пишет строку `service-policy:` в `monitor.log`

#### Scenario: Policy none

- **WHEN** для службы задана политика `none`
- **THEN** тип запуска не меняется и служба без запущенного клиента не останавливается

#### Scenario: Policy auto

- **WHEN** для службы задана политика `auto`, а тип запуска «Вручную» или «Отключена»
- **THEN** монитор возвращает тип «Автоматически» (строка `service-policy: ... -> Automatic`); `AutomaticDelayed` не меняется; служба без клиента не гасится (`SetIdlePolicy` включает только `manual`)

#### Scenario: Policy auto already enabled

- **WHEN** у службы с политикой `auto` тип запуска уже «Автоматически»
- **THEN** `Get-ServicePolicyTarget` возвращает пустое значение — `Set-Service` не вызывается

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

### Requirement: Reconciliation anti-flap

Монитор SHALL ограничивать возвраты типа запуска: не более 3 попыток на службу за 10 минут. При исчерпании лимита SHALL выдерживаться пауза 10 минут и писаться одно предупреждение `service-policy:` для уведомления трея. Каждая попытка SHALL логироваться. Отсутствующая служба SHALL обрабатываться существующим правилом `ServiceMissing` без спама.

#### Scenario: Updater fights back

- **WHEN** тип запуска сброшен четвёртый раз за 10 минут
- **THEN** возврат не выполняется, пишется одно предупреждение, следующая попытка не ранее чем через 10 минут

#### Scenario: Service missing

- **WHEN** служба клиента удалена
- **THEN** сверка не падает и не спамит; действует правило `ServiceMissing`

### Requirement: Monitor reads services list of custom clients

`Resolve-AppConfig` SHALL читать службы записи через `Get-ServiceList`: приоритет у массива `services`, откат к legacy-полю `service` при отсутствии `services`; пустые значения отбрасываются; явный `services: []` означает «служб нет». Для `customClients` и `clientOverrides.<id>` это SHALL давать `ServiceApps`/`ServiceNames` и политику `serviceStartup`.

#### Scenario: Custom client with services list

- **WHEN** `customClients[{id: myvpn, match: [{name: myvpn}], services: ["MyVpnSvc","MyVpnHelper"]}]` и `myvpn` активен
- **THEN** `ServiceNames` содержит обе службы, `ServiceApps` для обеих пар — `myvpn`

#### Scenario: Legacy single service still works

- **WHEN** запись `customClients` использует одиночное `service: "LegacySvc"`
- **THEN** `ServiceNames` содержит `LegacySvc`

#### Scenario: Override replaces list

- **WHEN** `clientOverrides.myvpn.services = ["C"]`
- **THEN** `C` заменяет прежний список (`A`, `B` отсутствуют)

#### Scenario: Empty list — no services

- **WHEN** `services: []` и `service` не задан
- **THEN** служб у клиента нет, сам клиент остаётся наблюдаемым

#### Scenario: Empty entries dropped

- **WHEN** `services: ["A", null, "", "  "]`
- **THEN** служба только `A`

#### Scenario: Policy applies to custom client services

- **WHEN** `customClients.myvpn.services = ["MyVpnSvc"]` и `clientOverrides.myvpn.serviceStartup = "manual"`
- **THEN** политика `MyVpnSvc` — `manual`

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

### Requirement: Startup observation window

Монитор SHALL при своём старте планировать отложенный запуск службы (`PendingStart`) только для клиента, запущенного не ранее чем за 60 с до старта монитора (по самому раннему из его процессов, кроме процессов служб); клиента, работающего дольше, SHALL только наблюдать — его служба запускается лишь на переходе «запустилось». Недоступное время старта процесса SHALL считаться «запущен недавно». Судьба правила SHALL писаться в строку `service rule:`.

#### Scenario: Client already running at monitor start

- **WHEN** монитор перезапускается, `ngateclient` работает дольше 60 с, `ngatetunservice` остановлена самим клиентом (VPN отключён)
- **THEN** после grace служба не запускается и Wi-Fi не мигает; в `monitor.log` строка `service rule: ngateclient -> ngatetunservice (initially running, up <N>s — observe only, service untouched)`

#### Scenario: Client started just before monitor

- **WHEN** монитор стартует, `ngateclient` запущен за 5 с до этого
- **THEN** после grace `ngatetunservice` запускается при необходимости, как при переходе «запустилось»; строка `service rule: ngateclient -> ngatetunservice (initially running, up 5s — service start pending after grace)`

#### Scenario: Client start time unreadable

- **WHEN** время старта процесса клиента недоступно (`StartTime` бросает исключение)
- **THEN** правило ведёт себя как до 1.20.92: после grace служба запускается при необходимости; строка `service rule: ngateclient -> ngatetunservice (initially running, start time unknown — service start pending after grace)`
