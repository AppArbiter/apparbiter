# process-conflict-guard Specification

## Purpose

Взаимоисключение двух групп приложений (рабочий контур и личный VPN) на уровне процессов: мгновенная блокировка конфликтующего новичка до того, как он установит сетевое соединение.

## Requirements

### Requirement: Group definitions

The system SHALL определять две взаимоисключающие группы из `config.json` (см. `client-configuration`); состав групп — активные клиенты с их матчерами, а не жёсткий список имён. Имена — имена процессов без `.exe`. Программы внутри одной группы MAY работать параллельно; ограничение действует только между группами. Службы SHALL NOT дублироваться в группах.

#### Scenario: Default group membership

- **WHEN** конфиг не задаёт группы явно
- **THEN** work-группа = `IVA Connect`, `ngateclient`, `Onyx`, `Citrix.DesktopViewer.App`, `Citrix.EngineUI.App`; personal-группа = `Happ`, `FlClash`, `v2rayN` и их ядра

#### Scenario: Same-group parallel

- **WHEN** клиенты одной группы работают одновременно
- **THEN** все продолжают работать, конфликт не срабатывает

#### Scenario: Cross-group conflict

- **WHEN** `ngateclient` работает и стартует `Happ`
- **THEN** `Happ` определяется как жертва конфликта

#### Scenario: Citrix in work group

- **WHEN** стартует `Citrix.DesktopViewer.App` или `Citrix.EngineUI.App`, а личный VPN активен
- **THEN** процесс личного VPN определяется как жертва конфликта

### Requirement: Event-driven detection

The system SHALL подписаться на `Win32_ProcessStartTrace` через `ManagementEventWatcher` только по именам процессов **активных** клиентов и реагировать в потоке WMI-события; при имя-совпадении SHALL до-запросить `Win32_Process` (путь, командная строка, родитель) и применить полный матчер клиента, прежде чем считать процесс принадлежащим клиенту.

#### Scenario: Process start event

- **WHEN** стартует процесс, чьё имя входит в активные матчеры
- **THEN** guard разрешает его через путь/родителя/командную строку и проверяет против запущенных процессов противоположной группы

#### Scenario: Shared core disambiguation

- **WHEN** стартует `xray.exe`, запущенный клиентом `Happ` (родитель `Happ`)
- **THEN** он относится к `Happ`; `xray.exe`, однозначно атрибутированный другому активному клиенту, относится к тому клиенту; неатрибутируемый `xray.exe` обрабатывается по правилу неоднозначного ядра (kill-first + вопрос)

### Requirement: Kill the newcomer

The system SHALL, если стартующий процесс принадлежит одной группе, а процесс противоположной группы уже запущен, завершить новичка через `taskkill /F /T /PID` (дерево процессов), записать `monitor.log` и `stats.log` и показать `MessageBox` в отдельном STA-потоке с дебаунсом 2 секунды.

#### Scenario: Conflict kill

- **WHEN** `ngateclient` работает и стартует `Happ`
- **THEN** `Happ` убивается через `taskkill /F /T`, пишется строка `conflict:`, в `stats.log` добавляется строка, показывается предупреждение

#### Scenario: MessageBox debounce

- **WHEN** попытки конфликта идут чаще, чем раз в 2 секунды
- **THEN** показывается не более одного `MessageBox` за 2 секунды

#### Scenario: Kill without admin rights

- **WHEN** монитор запущен без прав администратора и происходит конфликт
- **THEN** `taskkill` возвращает `exit=5` (Access denied), это пишется в лог, процесс не убит

### Requirement: Initial state check

The system SHALL при старте монитора, если обе группы уже запущены, завершить самый молодой процесс (`CheckInitialState`).

#### Scenario: Both groups at startup

- **WHEN** монитор стартует и в обеих группах есть запущенные процессы
- **THEN** завершается самый молодой конфликтующий процесс

### Requirement: Process matcher

The system SHALL определять принадлежность процесса клиенту матчером — конъюнкцией полей `name` (обязательно), `pathContains`, `parentName`, `cmdlineContains` (все заданные должны совпасть, case-insensitive); обученные правила (`learnedRules`) SHALL применяться наравне с каталог/конфиг-матчерами.

#### Scenario: Matcher conjunction

- **WHEN** матчер задан как `name=xray` + `parentName=Happ`
- **THEN** процесс `xray.exe` считается клиентом Happ только если его родитель — `Happ`

### Requirement: Ambiguous core decision

The system SHALL при старте неатрибутируемого общего ядра в пути конфликта сначала завершить процесс (`taskkill /F /T /PID`), затем через трей показать вопрос «мониторить этого клиента / не реагировать на чужой exe»; выбор SHALL сохраняться в `config.json.learnedRules` и применяться к последующим событиям без повторного вопроса для той же сигнатуры.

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
