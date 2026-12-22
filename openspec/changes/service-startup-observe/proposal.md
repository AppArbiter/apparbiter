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

# Решения, которые нужно подтвердить

1. Старт служб при (ре)старте монитора:
   - **A (рекомендация)** — окно старта 60 с, как описано в What Changes;
   - **B** — никогда не поднимать службу при старте монитора, только на переходе
     «клиент запущен» (проще, но клиент, стартовавший до монитора, останется без
     службы до своего перезапуска);
   - **C** — код не менять, добавить задержку в команду перезапуска и балун
     (проблему не решает: службу поднимает новый монитор после grace).
2. Состав балунов:
   - **A (рекомендация)** — операции со службами + «Монитор запущен (<версия>)»;
   - **B** — только операции со службами;
   - **C** — только «Монитор запущен».

Дельты написаны под вариант 1A/2A; при выборе 1B дельта `service-sync` упрощается
(окно не нужно), при 2B/2C — сокращается `tray-ui`.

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

Дата: 2026-12-22. Вердикт: FAIL — открыты развилки 1 и 2 (раздел выше), код до
ответа пользователя не меняется. Структура и сверка с кодом замечаний не имеют.

Команды:

- `npx --yes @fission-ai/openspec@2.4.1 validate service-startup-observe --strict` — valid.
- `python3 tools/openspec-check.py --self-test` — ok.
- `python3 tools/openspec-check.py` — ошибок 0; предупреждения — только маркеры
  «нужно подтвердить» в этом proposal (снимаются после решений).

Сверка с кодом:

- `AppArbiter.ps1:1788–1815` — `ServiceManager.Start`: `IsProcessRunning` (`:1796`),
  `PendingStart = running` (`:1804`), строка `service rule: … (initially running|stopped)` (`:1806–1807`);
- `:1897–1901` — `IsProcessRunning` без фильтра сеанса; `:1427–1437` —
  `ProcessGuard.IsServiceSession` (`SessionId == 0`);
- `:1929–1954` — `PollLoop`: `inStartupGrace`, исполнение `PendingStart` после grace;
  `:1985–2019` — `ControlService`: строки `service: <svc> already running` (`:1995`),
  `started` (`:2000`), `already stopped` (`:2006`), `stopped` (`:2011`);
- `:2034` — `AppArbiter $AppVersion started (…)`; `:2036–2040` — стартовая сверка
  после grace (`Invoke-ServicePolicySweep` → `ReconcileIdle`).
- `TrayIcon.ps1:957–978` — `Get-NewLogEvents` (regex `conflict:`, `service-policy:`,
  `FirstPass`); `:980–1034` — `Update-State` (балуны конфликта/служб);
  `:715–727` — `Get-ElevatedCommand` (не меняется).
- `tools/tray-test.ps1:214–238` — юнит `Get-NewLogEvents` (AST);
  `tools/monitor-guard-test.ps1:17–31` — `Get-Method` (только `private static`),
  `:41`, `:70–85` — статики `PollLoop`.
- Документы: `docs/ARCHITECTURE.md` §3 (`:128` grace и список переходов
  ServiceManager), §7 (`:477` `service rule:`), §8.4 (`:565–567`), §10 (`:666`),
  §11.5 (`:699–700`); `USER_INSTRUCTIONS.md` (`:316`, `:377`, `:380`, `:720–721`,
  `:734–735`, `:776`); `docs/AGENT-GUIDE.md` (`:226`, пример `monitor.log`);
  `docs/agent-manifest.json` (`:107`, критерий проверки).
- Новые имена: `_startupWindowSec`, `OldestStartUtc` (C# в `AppArbiter.ps1`), виды
  событий `svc`/`monitor` в `Get-NewLogEvents` (`TrayIcon.ps1`) — помечены как новые.

Карта сценарий → проверка:

- `Client already running at monitor start`, `Client started just before monitor`,
  `Client start time unreadable` (service-sync) → `tools/monitor-guard-test.ps1`:
  статика `ServiceManager.Start` (`PendingStart = adopt`, вызов `OldestStartUtc`,
  `_startupWindowSec = 60`, обе строки судьбы правила, отсутствие
  `PendingStart = running`) и тела `OldestStartUtc` (`StartTime`, `SessionId == 0`);
  живая проверка на Windows — рестарт при отключённом VPN (нет
  `service: ngatetunservice started`, Wi-Fi жив).
- `Service operation balloon`, `Monitor started balloon` (tray-ui) →
  `tools/tray-test.ps1`: юнит `Get-NewLogEvents` (строки `service: … started/stopped`,
  `AppArbiter … started`, отрицательные случаи) + статика `Update-State` (тексты
  балунов).
- Документы → `tools/docs-test.ps1` (новые фразы в `USER_INSTRUCTIONS.md` /
  `docs/ARCHITECTURE.md`).
