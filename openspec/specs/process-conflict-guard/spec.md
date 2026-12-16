# process-conflict-guard Specification

## Purpose

Взаимоисключение двух групп приложений (рабочий контур и личный VPN) на уровне процессов: мгновенная блокировка конфликтующего новичка до того, как он установит сетевое соединение.

**Термины и акторы.**

- **Монитор** — актор всех требований этой спеки. Другие имена того же компонента: сторож процессов, Watch; в коде — `AppArbiter.ps1` (класс `ProcessGuard`).
- **Ядро** — вспомогательный процесс VPN-движка: `xray`, `sing-box`, `mihomo`, `openvpn`.
- **Общее ядро** — exe, который запускают несколько клиентов, поэтому по одному имени процесса владелец не определяется. Для него действует правило «сначала завершить, потом спросить» (kill-first + вопрос).
- **WMI** (Windows Management Instrumentation) — штатный источник событий Windows о процессах. **WQL** — язык запросов WMI.
- **STA-поток** — однопоточная модель COM; диалоги `MessageBox` показываются в таком потоке.

## Requirements

### Requirement: Group definitions

Монитор SHALL определять две взаимоисключающие группы из `config.json` (см. `client-configuration`); состав групп — активные клиенты с их матчерами, а не жёсткий список имён. Имена — имена процессов без `.exe`. Программы внутри одной группы MAY работать параллельно; ограничение действует только между группами. Службы SHALL NOT дублироваться в группах.

Определения «ядро» и «общее ядро» — в Purpose этой спеки.

#### Scenario: Default group membership

- **WHEN** конфиг не задаёт группы явно
- **THEN** work-группа = `IVA Connect`, `ngateclient`, `Onyx`, `Citrix.DesktopViewer.App`, `Citrix.EngineUI.App`; personal-группа = `Happ`, `FlClash`, `v2rayN` и их ядра (`happd`, `FlClashX`, `FlClashCore`, а также `xray`, `v2ray`, `sing-box`, `mihomo` с родителем соответствующего клиента); полный состав матчеров — в `clients.catalog.json`

#### Scenario: Same-group parallel

- **WHEN** клиенты одной группы работают одновременно
- **THEN** все продолжают работать, конфликт не срабатывает

#### Scenario: Cross-group conflict

- **WHEN** `ngateclient` работает и стартует `Happ`
- **THEN** `Happ` определяется как жертва конфликта

#### Scenario: Citrix in work group

- **WHEN** личный VPN работает и стартует `Citrix.DesktopViewer.App` или `Citrix.EngineUI.App`
- **THEN** новичок (Citrix) определяется как жертва конфликта, личный VPN продолжает работу
### Requirement: Event-driven detection

Монитор SHALL подписаться на `Win32_ProcessStartTrace` через `ManagementEventWatcher` (WMI — Windows Management Instrumentation, штатный источник событий о процессах) только по именам процессов **активных** клиентов и реагировать в потоке WMI-события; при имя-совпадении SHALL до-запросить `Win32_Process` (путь, командная строка, родитель) и применить полный матчер клиента, прежде чем считать процесс принадлежащим клиенту.

#### Scenario: Process start event

- **WHEN** стартует процесс, чьё имя входит в активные матчеры
- **THEN** монитор определяет принадлежность процесса по пути/родителю/командной строке и проверяет его против запущенных процессов противоположной группы

#### Scenario: Shared core disambiguation

- **WHEN** стартует `xray.exe`, запущенный клиентом `Happ` (родитель `Happ`)
- **THEN** он относится к `Happ`; `xray.exe`, однозначно атрибутированный другому активному клиенту, относится к тому клиенту; неатрибутируемый `xray.exe` обрабатывается по правилу неоднозначного ядра (kill-first + вопрос)
### Requirement: Kill the newcomer

Монитор SHALL, если стартующий процесс принадлежит одной группе, а процесс противоположной группы уже запущен, завершить новичка через `taskkill /F /T /PID` (дерево процессов), записать `monitor.log` и `stats.log` и показать `MessageBox` в отдельном STA-потоке. Серия убийств одного конфликта SHALL показываться одним окном со списком жертв: жертвы копятся ~0,7 с, пока окно открыто, новых окон нет; повторные события по тому же PID окно не дублируют.

#### Scenario: Conflict kill

- **WHEN** `ngateclient` работает и стартует `Happ`
- **THEN** `Happ` убивается через `taskkill /F /T`, пишется строка `conflict:`, в `stats.log` добавляется строка, показывается предупреждение

#### Scenario: Work newcomer is the victim

- **WHEN** `Happ` работает и стартует `ngateclient` (или другая программа рабочей группы)
- **THEN** убивается `ngateclient` через `taskkill /F /T`, в лог пишется `conflict: victim='ngateclient' (pid=…) [newcomer]`, в `stats.log` добавляется строка, показывается предупреждение; `Happ` продолжает работу

#### Scenario: Burst of victims in one window

- **WHEN** в течение долей секунды убиты `Happ` и `xray` (демон `happd` не матчится)
- **THEN** показывается одно окно «Закрыто: Happ, xray» (в `stats.log` — две строки), а не два отдельных окна

#### Scenario: While the window is open

- **WHEN** окно конфликта ещё на экране, а Watch убивает ещё один процесс
- **THEN** новое окно не открывается; накопленные жертвы показываются следующим окном после закрытия текущего

#### Scenario: MessageBox debounce

- **WHEN** по одному и тому же PID приходят повторные события конфликта, пока предупреждение по нему ещё обрабатывается
- **THEN** окно не дублируется: дедупликация по PID и по активному окну

#### Scenario: Kill without admin rights

- **WHEN** монитор запущен без прав администратора и происходит конфликт
- **THEN** `taskkill` возвращает `exit=5` (Access denied), это пишется в лог, процесс не убит
### Requirement: Initial state check

Монитор SHALL при старте и после восстановления WMI-подписки проверять текущее состояние (`CheckInitialState`): если рабочая группа уже запущена — завершить все обнаруженные процессы личной группы; если рабочая группа не запущена — ничего не завершать.

#### Scenario: Both groups at startup

- **WHEN** монитор стартует и в обеих группах есть запущенные процессы
- **THEN** завершаются все обнаруженные процессы личной группы, каждый — через `taskkill /F /T` с записью в лог и предупреждением

#### Scenario: Work group idle at startup

- **WHEN** монитор стартует, а процессов рабочей группы нет
- **THEN** процессы личной группы не завершаются
### Requirement: Process matcher

Монитор SHALL определять принадлежность процесса клиенту матчером — конъюнкцией полей `name` (обязательно), `pathContains`, `parentName`, `cmdlineContains` (все заданные должны совпасть, case-insensitive); обученные правила (`learnedRules`) SHALL применяться наравне с каталог/конфиг-матчерами.

#### Scenario: Matcher conjunction

- **WHEN** матчер задан как `name=xray` + `parentName=Happ`
- **THEN** процесс `xray.exe` считается клиентом Happ только если его родитель — `Happ`
### Requirement: Ambiguous core decision

Монитор SHALL при старте неатрибутируемого общего ядра в пути конфликта сначала завершить процесс (`taskkill /F /T /PID`), затем через трей показать вопрос «мониторить этого клиента / не реагировать на чужой exe»; выбор SHALL сохраняться в `config.json.learnedRules` и применяться к последующим событиям без повторного вопроса для той же сигнатуры.

#### Scenario: First ambiguous encounter

- **WHEN** рабочая группа активна и стартует неатрибутируемый `xray.exe` без обученного правила
- **THEN** процесс завершается, пишется лог, трей показывает вопрос «мониторить клиента / не реагировать на чужой exe»

#### Scenario: Learn to monitor

- **WHEN** пользователь выбирает «мониторить этого клиента»
- **THEN** сигнатура (name + путь/родитель) сохраняется как матчер клиента, последующие такие процессы атрибутируются точно

#### Scenario: Learn to ignore

- **WHEN** пользователь выбирает «не реагировать на чужой exe»
- **THEN** сигнатура сохраняется как ignore-правило, последующие такие процессы пропускаются

#### Scenario: Tray not running

- **WHEN** трей не запущен в момент неоднозначного события
- **THEN** монитор применяет kill-first, решение остаётся в `pending-decision.json`, вопрос показывается при следующем запуске трея
### Requirement: Subscription resilience

Монитор SHALL восстанавливать WMI-подписку `Win32_ProcessStartTrace` после сна/гибернации и после неожиданной остановки без перезапуска процесса и перелогина: пересоздавать `ManagementEventWatcher` из активных имён, освобождая прежний вотчер, и периодически переподписываться (watchdog). Остановка вотчера самим монитором SHALL NOT считаться неожиданной и SHALL NOT запускать повторное восстановление.

#### Scenario: Resume from sleep

- **WHEN** система вышла из сна или гибернации (`PowerModeChanged` = `Resume`)
- **THEN** подписка пересоздаётся, пишется строка в `monitor.log`, выполняется `CheckInitialState`

#### Scenario: Subscription stopped unexpectedly

- **WHEN** WMI-подписка остановилась (событие `Stopped`, например после перезапуска WMI-сервиса)
- **THEN** подписка пересоздаётся автоматически, событие пишется в `monitor.log`

#### Scenario: Silent subscription death

- **WHEN** подписка перестала доставлять события без события `Stopped` и без `PowerModeChanged`
- **THEN** периодический watchdog (не реже раза в 60 секунд) пересоздаёт подписку

#### Scenario: Intentional restart is not a failure

- **WHEN** монитор сам пересоздаёт подписку (watchdog, `Resume`, смена активных клиентов)
- **THEN** строка «stopped unexpectedly» не пишется, повторное восстановление не запускается, в памяти остаётся один вотчер

#### Scenario: Conflict window during outage

- **WHEN** пока подписка не работала, были запущены процессы обеих групп
- **THEN** после восстановления `CheckInitialState` завершает конфликтующий личный процесс, как при старте монитора

#### Scenario: No active clients

- **WHEN** активных клиентов нет и происходит `Resume` или срабатывание watchdog
- **THEN** подписка не создаётся, ошибки не возникает

### Requirement: Monitor reloads learned rules live

Монитор SHALL перечитывать `learned-rules.txt`, когда файл изменился, без перезапуска: watchdog-цикл каждые 5 с вызывает `Update-LearnedRules` (`Test-LearnedFileChanged` по штампу `LastWriteTimeUtc` → `[ProcessGuard]::ReloadLearned()`), при изменении пишет `learned rules reloaded: N` в `monitor.log`. Замена списка правил SHALL быть потокобезопасной (`_learnedLock`), читатели WMI видят старый или новый список целиком.

#### Scenario: Rule written by tray takes effect live

- **WHEN** трей дописал `learned-rules.txt` после ответа пользователя
- **THEN** в течение 5 с watchdog перечитывает файл, в `monitor.log` — `learned rules reloaded: N`, повторный запуск ядра не даёт `pending-decision`

#### Scenario: Unchanged file is not re-read

- **WHEN** штамп файла совпадает с сохранённым
- **THEN** `Test-LearnedFileChanged` возвращает false, перечитывания нет

#### Scenario: Missing file or empty path

- **WHEN** файла нет или путь пуст
- **THEN** `Test-LearnedFileChanged` возвращает false

#### Scenario: Reload is thread-safe

- **WHEN** `ReloadLearned` заменяет правила во время обработки событий WMI
- **THEN** ссылка `_learned` заменяется под `lock (_learnedLock)` новым неизменяемым списком

#### Scenario: Tray balloon says when it applies

- **WHEN** трей сохранил правило
- **THEN** балун содержит «(применится в течение 5 с)»

### Requirement: Watcher resubscription checks current state

После каждой (пере)подписки WMI `ProcessGuard.RestartWatcher` SHALL вызывать `CheckInitialState()`: старты процессов, случившиеся в «мёртвом» окне подписки (до 60 с до watchdog-переподписки), SHALL быть проверены. Для причин, кроме штатного `watchdog`, SHALL писаться строка `watchdog: resubscribed (<reason>), initial check done`; `Start` и `OnPowerModeChanged` SHALL NOT вызывать `CheckInitialState` повторно.

#### Scenario: Watchdog resubscribe checks state

- **WHEN** подписка пересоздана по `watchdog` (или `stopped-event`, `resume`)
- **THEN** после `_watcher = w` вызывается `CheckInitialState()`; конфликт, возникший в «мёртвом» окне, закрывается и пишется `conflict:`

#### Scenario: No duplicate checks

- **WHEN** `Start` или `OnPowerModeChanged` вызывают `RestartWatcher`
- **THEN** отдельного вызова `CheckInitialState` в них нет

#### Scenario: Watchdog tick stays quiet in log

- **WHEN** переподписка вызвана штатным `watchdog`
- **THEN** строка `resubscribed … initial check done` не пишется (чтобы не вытеснять `conflict`-строки)

### Requirement: Work group matchers honor refinements

Монитор SHALL учитывать уточнения матчеров (`pathContains`/`parentName`/`cmdlineContains`) для обеих групп: `Resolve-AppConfig` SHALL передавать work-матчеры в `MatcherSpecs` с группой `work`; процесс SHALL считаться рабочим только при совпадении с work-матчером (`WorkProcessMatches`, `WorkRunning`); `Attribute()` SHALL пропускать work-матчеры. Имя без уточнений SHALL совпадать с любым путём; без work-матчеров в старом `MatcherSpecs` монитор SHALL синтезировать голые матчеры.

#### Scenario: Refined work matcher checks process path

- **WHEN** рабочая программа имеет матчер `generic` с `pathContains: "CorpApp"`
- **THEN** `generic` из папки `CorpApp` считается рабочим, `generic` из другой папки — нет (лог `не совпал с уточнениями рабочего матчера`)

#### Scenario: Plain work name matches any path

- **WHEN** work-матчер без уточнений (например `ngateclient`)
- **THEN** процесс с этим именем считается рабочим при любом пути (поведение прежнее)

#### Scenario: Shared name falls through to personal

- **WHEN** имя есть и в work-матчерах с уточнением, и в personal
- **THEN** процесс, не подошедший под work-уточнение, обрабатывается как личный (обычная ветка `_personalNames`)

#### Scenario: Attribute ignores work matchers

- **WHEN** процесс с личным именем проверяется `Attribute()`
- **THEN** work-матчеры не делают его `personal`

#### Scenario: Legacy specs get plain work matchers

- **WHEN** в `MatcherSpecs` нет work-записей для имён из `WorkNames`
- **THEN** `Start()` добавляет голые work-матчеры, поведение прежнее

### Requirement: Learned ignore rule requires non-empty path

Правило `learnedRules` с `action = ignore` и пустым `pathContains` SHALL NOT действовать: `Attribute()` пропускает такие правила, `Resolve-AppConfig` не передаёт их в `LearnedSpecs` (строка `config: learned ignore без pathContains …` в логе). Правило `monitor` без пути SHALL оставаться допустимым. Причина: `FieldMatch` с пустым ограничением совпадает с любым значением, и `ignore` по одному имени отключал бы защиту для всех процессов с таким именем.

#### Scenario: Ignore without path is inert in monitor

- **WHEN** в `learnedRules` есть `{action: "ignore", name: "xray", pathContains: ""}`
- **THEN** `LearnedSpecs` его не содержит, в логе строка про пропуск; `Attribute` не вернёт `ignore` по такому правилу

#### Scenario: Ignore with path still works

- **WHEN** `{action: "ignore", name: "xray", pathContains: "C:\\Evil"}`
- **THEN** правило передаётся в монитор и действует как раньше

#### Scenario: Monitor rule without path is allowed

- **WHEN** `{action: "monitor", name: "singbox", pathContains: ""}`
- **THEN** правило передаётся в `LearnedSpecs`

### Requirement: Service-only processes excluded from matcher specs

`Resolve-AppConfig` SHALL исключать из `WorkNames`, `PersonalNames` и `MatcherSpecs` матчеры с `serviceOnly: true` (Happ `happd`, IVPN `ivpn-service`, Tailscale `tailscaled`, Mullvad `mullvad-gui`/`mullvad-daemon`, ZeroTier `zerotier-one_x64`), сохраняя службы в `ServiceApps`/`ServiceNames`. Трей SHALL скрывать такие процессы в «Статус приложений».
#### Scenario: Daemons are not matchers

- **WHEN** активны `tailscale`, `mullvad`, `zerotier`, `ivpn`
- **THEN** `tailscaled`, `mullvad-gui`, `mullvad-daemon`, `zerotier-one_x64`, `ivpn-service` не входят в `PersonalNames` и `MatcherSpecs`, а службы `Tailscale`, `MullvadVPN`, `ZeroTierOneService`, `IVPN` остаются в `ServiceNames`

#### Scenario: Happ service daemon is not a victim

- **WHEN** запущен `Happ` при работающем `ngateclient` и служба `HappService` держит процесс `happd`
- **THEN** монитор убивает `Happ` (и `xray` с родителем `Happ`), но не `happd`; нет `ERROR: could not kill` и лишних строк в `stats.log`

#### Scenario: Editor log and early trap

- **WHEN** редактор запускается без WinForms/вне Windows
- **THEN** `editor.log` пишется в `$DataDir`, ошибка до `Add-Type` ловится `trap` и попадает в лог
### Requirement: Service ownership

Монитор SHALL строить правило службы на каждую пару «программа — служба» и SHALL останавливать службу после выхода программы только тогда, когда её не держит ни одна другая запущенная программа-владелец.

#### Scenario: Shared service kept by another program

- **WHEN** программа A и программа B указывают одну службу, A закрывается, а B работает
- **THEN** служба не останавливается, в `monitor.log` пишется, что службу держит B

#### Scenario: Last owner exits

- **WHEN** закрывается последняя запущенная программа, указывающая службу
- **THEN** служба останавливается после настроенной задержки

#### Scenario: Multiple services of one program

- **WHEN** программа указывает две службы и запускается
- **THEN** в `monitor.log` появляются две строки `service rule: <app> -> <svc>`, обе службы запускаются по правилам

### Requirement: Service process sessions are never killed

ProcessGuard SHALL NOT завершать процессы Windows-служб (SessionId 0), даже если имя совпадает с матчером, и SHALL не считать их запущенными GUI-клиентами (event handler, стартовая проверка, `PersonalRunning`/`WorkRunning`/`IsRunning`, убийцы). Они не попадают в `stats.log` и окно конфликта, а в `monitor.log` один раз пишется `service-process: пропуск '<имя>'`. Службами управляет только `ServiceManager` через `ServiceController`.
#### Scenario: Same-name service process is skipped

- **WHEN** служба запускает процесс `wireguard` в Session 0, а имя `wireguard` есть в матчерах
- **THEN** монитор пишет один раз `service-process: пропуск 'wireguard' …`, не вызывает `taskkill`, не пишет `conflict` и не добавляет строку в `stats.log`

#### Scenario: Service stop is clean

- **WHEN** программа закрыта и её служба больше не нужна
- **THEN** `ServiceManager` останавливает службу через `ServiceController.Stop()`, а не убивает её процесс; восстановление службы (recovery) не запускается

#### Scenario: GUI in user session still tracked

- **WHEN** пользователь запустил GUI-программу с тем же именем, что у службы, в своей сессии (SessionId > 0)
- **THEN** GUI-процесс по-прежнему отслеживается и участвует в разрешении конфликтов
