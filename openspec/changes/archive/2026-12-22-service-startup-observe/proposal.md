# Why

В трее «Перезапустить монитор» на машине с NGate роняет сеть (Wi-Fi «умирает» до
переподключения клиента), а «Остановить» → пауза → «Запустить» проходит нормально.
В `monitor.log` оба перезапуска выглядят одинаково:

```text
15:43:10.214  ServiceManager started (grace=10s, stopDelay=2s, appStartSettle=1s)
15:43:20.731  service: ngatetunservice started
15:45:51.476  ServiceManager started (grace=10s, stopDelay=2s, appStartSettle=1s)
15:46:01.881  service: ngatetunservice started
```

Ровно через `startupGraceSec` монитор сам запускает TUN-службу NGate. Причина в
коде: `ServiceManager.Start` (`AppArbiter.ps1:1804`) создаёт каждое правило с
`PendingStart = running` — «клиент работает → служба обязана работать», — и после
grace `PollLoop` (`:1950–1953`) вызывает `ControlService(start)` → `sc.Start()`
(`:1998`). Служба в этот момент остановлена: пока клиент работает, монитор её не
глушит никогда (`PollLoop` стопит только по переходу «клиент закрылся»,
`ReconcileIdle` — только без клиента), значит её остановил сам NGate (при
отключении VPN). Монитор следит за процессом клиента, а не за состоянием службы, и
на каждом своём старте заново «убеждается», что служба обязана быть запущенной.
TUN-служба, поднятая под работающим, но отключённым клиентом, поднимает
виртуальный адаптер — сеть падает (в `docs/ARCHITECTURE.md` §10 уже записано, что
операция со службой в момент рестарта задевает адаптер и сбрасывает Wi-Fi).

Grace period только откладывает запуск службы на N секунд; таймаут в команде
перезапуска ничего не меняет — службу поднимает уже новый монитор. Трей при этом
молчит: строки `service: … started/stopped` балунами не показываются.

# What Changes

- **Монитор (`AppArbiter.ps1`, `ServiceManager`)**: окно старта 60 с. При старте
  монитора отложенный старт службы (`PendingStart`) планируется только для клиента,
  самый ранний процесс которого стартовал не ранее чем за 60 с до старта монитора
  (гонка на входе в Windows: клиент успел стартовать до подписки монитора). Клиент,
  работающий дольше, только наблюдается; его служба запускается на переходе
  «запустилось», как раньше. Время старта, недоступное для чтения, трактуется как
  «запущен недавно» (прежнее поведение). Строка `service rule:` получает судьбу
  правила: `(initially running, up Ns — service start pending after grace)` /
  `(initially running, up Ns — observe only, service untouched)`. Остановка бесхозных
  служб после grace (политика `manual`) не меняется.
- **Трей (`TrayIcon.ps1`)**: балуны для строк `service: <служба> started|stopped`
  («Служба <служба> запущена/остановлена», заголовок о службах) и
  `AppArbiter <версия> started (` («Монитор запущен (<версия>)»). Прочие строки
  `service:` (`already running`, `exited, will stop …`, `kept by another owner`)
  балун не дают; при первом чтении лога после старта трея — тоже (FirstPass).
- Команда перезапуска (`Get-ElevatedCommand`), grace, `StopDelay`, `AppStartSettle`,
  формат `config.json` и имя мьютекса не меняются.

# Decisions

- Окно старта — константа `_startupWindowSec = 60` в `ServiceManager`, без нового
  ключа `config.json`: значение покрывает гонку на входе в Windows (задача
  планировщика стартует при входе, клиент — из автозагрузки) и не требует настройки.
- «Самый ранний процесс» (а не самый поздний): клиент, у которого один экземпляр
  работает час, а второй только что появился, новичком не считается.
- Процессы служб (`SessionId == 0`) при оценке времени старта пропускаются, как в
  `ProcessGuard.IsServiceSession`.
- Балун «Монитор запущен» показывается на каждую новую строку старта монитора при
  работающем трее (после «Запустить»/«Перезапустить»); на входе в Windows строка
  обычно уже в логе к старту трея и подавляется FirstPass.

# Решения (согласованы с пользователем)

1. Старт служб при (ре)старте монитора — **A, окно старта 60 с**, как описано в
   What Changes. Отклонены: B (никогда не поднимать при старте — клиент, стартовавший
   до монитора, остался бы без службы) и C (задержка в команде перезапуска — службу
   поднимает новый монитор после grace, пауза ничего не меняет).
2. Состав балунов — **A, оба**: операции со службами + «Монитор запущен (<версия>)».

# Out of Scope

- Поведение самого NGate (почему его TUN-служба без подключения роняет сеть) —
  внешнее, монитор лишь перестаёт его провоцировать.
- Отслеживание состояния службы при работающем клиенте (монитор по-прежнему не
  перезапускает службу, остановленную клиентом).
- Задержка/таймаут в команде «Перезапустить монитор»; тексты окон Gate.

# Risks

- Клиент, запущенный раньше монитора более чем на 60 с и не поднимающий свою
  службу сам, после старта монитора останется без службы до перезапуска клиента
  (сегодня монитор поднял бы службу через grace). Известные клиенты каталога
  (`ngate`, `happ`) службу поднимают сами — в `monitor.log` видно, как NGate меняет
  тип запуска своей службы.
- Время старта процесса может быть недоступно (защищённый процесс, чужой сеанс) —
  тогда правило ведёт себя как раньше.
- C# (`Add-Type`) и WinForms в Linux-ВМ не исполняются: проверяются статические
  инварианты исходника (`tools/monitor-guard-test.ps1`, `tools/tray-test.ps1`),
  живая проверка — на Windows.

## Spec Verification

Дата: 2026-12-22. Вердикт: PASS — решения 1A/2A получены, замечаний по структуре и
сверке с кодом нет.

Команды:

- `npx --yes @fission-ai/openspec@2.4.1 validate service-startup-observe --strict` — valid.
- `python3 tools/openspec-check.py --self-test` — ok (4 проверок).
- `python3 tools/openspec-check.py` — ошибок 0, предупреждений 0.

Сверка с кодом:

- `AppArbiter.ps1` `ServiceManager.Start`: `IsProcessRunning`, `PendingStart = running`
  (до правки — `:1804`), строка `service rule: … (initially running|stopped)`;
- `IsProcessRunning` без фильтра сеанса; `ProcessGuard.IsServiceSession` (`SessionId == 0`);
- `PollLoop`: `inStartupGrace`, исполнение `PendingStart` после grace (не менялся);
  `ControlService`: строки `service: <svc> already running` / `started` / `already stopped` / `stopped`;
- `AppArbiter $AppVersion started (…)`; стартовая сверка после grace (`Invoke-ServicePolicySweep` → `ReconcileIdle`,
  остановка бесхозной службы пишет только `service-policy:` — дублей балунов нет);
- `TrayIcon.ps1` `Get-NewLogEvents` (regex `conflict:`, `service-policy:`, `FirstPass`) и `Update-State`
  (балуны конфликта/служб); `Get-ElevatedCommand` не меняется.
- `tools/tray-test.ps1` — юнит `Get-NewLogEvents` (AST); `tools/monitor-guard-test.ps1` — `Get-Method`
  (только `private static`, поэтому `Start`/`OldestStartUtc` вырезаются отдельными регулярками).
- Документы: `docs/ARCHITECTURE.md` §3, §4.4, §7, §8.4, §10, §11.5; `USER_INSTRUCTIONS.md`
  (меню трея, grace period, устранение неполадок, ServiceManager); `docs/AGENT-GUIDE.md` (пример `monitor.log`);
  `docs/agent-manifest.json` (критерий проверки); `tools/docs-test.ps1`.
- Новые имена: `_startupWindowSec`, `OldestStartUtc` (C# в `AppArbiter.ps1`), виды событий
  `svc`/`monitor` в `Get-NewLogEvents` (`TrayIcon.ps1`).

Карта сценарий → проверка:

- `Client already running at monitor start`, `Client started just before monitor`, `Client start time unreadable`
  (service-sync) → `tools/monitor-guard-test.ps1` (85/85): статика `ServiceManager.Start` и тела `OldestStartUtc`;
  поведенческая проверка C#-хелпера на настоящих процессах под Roslyn (свежий → pending, старше окна → observe,
  граница 59/61 с, несколько экземпляров → самый ранний) и компиляция настоящего `Start` с заглушками — строки
  `service rule:` совпали со спекой; живая проверка на Windows — задача 6.1.
- `Service operation balloon`, `Monitor started balloon` (tray-ui) → `tools/tray-test.ps1` (112/112): юнит
  `Get-NewLogEvents` (положительные/отрицательные строки, FirstPass) + статика `Update-State`.
- Документы → `tools/docs-test.ps1` (9 новых проверок «1.20.92: …»).
