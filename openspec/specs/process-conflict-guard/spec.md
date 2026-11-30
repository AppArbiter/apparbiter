# process-conflict-guard Specification

## Purpose

Взаимоисключение двух групп приложений (рабочий контур и личный VPN) на уровне процессов: мгновенная блокировка конфликтующего новичка до того, как он установит сетевое соединение.

## Requirements

### Requirement: Group definitions

The system SHALL define two mutually exclusive process groups: Group 1 (рабочий контур) = `IVA Connect`, `ngateclient`, `Onyx`; Group 2 (личный VPN) = `Happ`, `xray`, `FlClashX`, `FlClashCore`. Имена — имена процессов без `.exe`. Программы внутри одной группы MAY работать параллельно; ограничение действует только между группами. Службы SHALL NOT дублироваться в группах.

#### Scenario: Same-group parallel

- **WHEN** `IVA Connect`, `ngateclient` и `Onyx` работают одновременно
- **THEN** все продолжают работать, конфликт не срабатывает

#### Scenario: Cross-group conflict

- **WHEN** `ngateclient` работает и стартует `Happ`
- **THEN** `Happ` определяется как жертва конфликта

### Requirement: Event-driven detection

The system SHALL подписаться на `Win32_ProcessStartTrace` через `ManagementEventWatcher` по всем именам обеих групп и реагировать в потоке WMI-события (целевая задержка < 5 мс), а не в основном цикле PowerShell.

#### Scenario: Process start event

- **WHEN** стартует процесс из любой группы
- **THEN** guard проверяет его против запущенных процессов противоположной группы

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
