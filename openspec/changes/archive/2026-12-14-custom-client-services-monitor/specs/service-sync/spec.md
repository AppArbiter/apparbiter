## ADDED Requirements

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
