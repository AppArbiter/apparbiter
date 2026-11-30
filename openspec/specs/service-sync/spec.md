# service-sync Specification

## Purpose

Синхронизация связанных служб Windows с приложениями через `ServiceController`, независимо от `ProcessGuard`: запуск службы при старте приложения и остановка при его закрытии.

## Requirements

### Requirement: Service rules

The system SHALL поддерживать независимые пары «приложение → служба»: `Happ → HappService`, `ngateclient → ngatetunservice`, `FlClashX → FlClashHelperService`. Каждое правило реагирует только на своё приложение; приложения внутри Group 2 независимы.

#### Scenario: Happ only

- **WHEN** стартует `Happ`
- **THEN** затрагивается только `HappService`, не `FlClashHelperService`

### Requirement: Polling loop

The system SHALL опрашивать приложение каждого правила через `Process.GetProcessesByName` раз в 1 секунду. При переходе «запустилось» (`false → true`) ждать `AppStartSettle` (1 с) и при необходимости вызвать `ServiceController.Start()`; при переходе «остановилось» (`true → false`) ждать `StopDelay` (2 с) и при необходимости вызвать `ServiceController.Stop()` с `WaitForStatus`.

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

The system SHALL в первые `StartupGraceSec` секунд после старта монитора (из `config.json`, default 10, диапазон 0–600) только наблюдать за службами и не запускать/не останавливать их.

#### Scenario: Grace active

- **WHEN** монитор перезапускается с `grace=10`
- **THEN** службы не затрагиваются 10 секунд (Wi-Fi не мигает)

#### Scenario: Grace zero

- **WHEN** `grace=0`
- **THEN** службы управляются сразу (Wi-Fi может мигать)

### Requirement: Missing services

The system SHALL, если `ServiceController.Status` бросает `InvalidOperationException` «not found / не найдена», пометить правило `ServiceMissing`, записать одну строку в лог, пропускать дальнейшие проверки и перепроверять раз в 5 минут; при появлении службы — реактивировать правило.

#### Scenario: Service removed

- **WHEN** `FlClashHelperService` удалена
- **THEN** пишется одна строка `rule disabled: ...`, спама раз в секунду нет

#### Scenario: Service reinstalled

- **WHEN** служба установлена обратно
- **THEN** в течение ≤ 5 минут правило реактивируется и пишется `became available — rule re-enabled`

### Requirement: ServiceController not taskkill

The system SHALL управлять службами через `ServiceController.Start()` / `.Stop()`, а не убийством процесса службы, чтобы сохранять консистентность SCM.

#### Scenario: Service stop

- **WHEN** службу нужно остановить
- **THEN** используется `ServiceController.Stop()`, не `taskkill`
