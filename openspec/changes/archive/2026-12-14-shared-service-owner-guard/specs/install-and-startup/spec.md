## ADDED Requirements

### Requirement: Shared service is not stopped while any owner runs

Если одной службой владеют несколько клиентов (общий `service` у разных записей каталога, `customClients` или `clientOverrides`), `Get-ClientServices` SHALL возвращать в `guis` GUI-имена всех владельцев, а `Apply-ServiceStartup` SHALL останавливать службу только если не запущен GUI ни одного из них — как `ServiceManager.AnyOwnerRunning` монитора. Тип запуска при этом переводится как обычно.

#### Scenario: Other owner GUI running

- **WHEN** службу `S` делят клиенты A и B, GUI B запущен, а GUI A — нет
- **THEN** `Stop-Service S` не вызывается (туннель B не рвётся), тип службы переводится в `Manual`

#### Scenario: No owner GUI running

- **WHEN** ни один из GUI-владельцев службы `S` не запущен
- **THEN** `Stop-Service S` вызывается

#### Scenario: Single owner regression

- **WHEN** у службы один владелец, его GUI не запущен
- **THEN** служба останавливается; если GUI запущен — не останавливается

#### Scenario: Owners resolved through overrides and custom clients

- **WHEN** `clientOverrides` или `customClients` меняют набор служб клиентов
- **THEN** `guis` содержит GUI-имена всех эффективных владельцев этой службы
