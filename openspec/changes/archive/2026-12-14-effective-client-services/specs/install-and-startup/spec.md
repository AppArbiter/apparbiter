## ADDED Requirements

### Requirement: Effective client services in installer and Status

`Get-ClientServices` установщика SHALL вычислять службы активных клиентов так же, как `Resolve-AppConfig` монитора: каталог (`service`/`services`), затем `customClients` из `config.json`, затем `clientOverrides.<id>` (`services`/`service` заменяют список; пустое значение — служб нет). Этот список SHALL использовать Install (согласие, `serviceStartupOriginal`), Update, `Status` и `Status -Json`; неустановленные службы в Status SHALL попадать с `installed: false`.

#### Scenario: Override replaces catalog service

- **WHEN** у `happ` в `clientOverrides` задано `services: ["OtherSvc"]`
- **THEN** установщик предлагает `OtherSvc`, а `HappService` не переводит и не записывает в `serviceStartupOriginal`

#### Scenario: Custom client service

- **WHEN** активна своя программа из `customClients` с полем `service`
- **THEN** её служба есть в списке согласия и в `Status`; `customClients` с id, совпадающим с каталожным, игнорируется

#### Scenario: Installer matches monitor

- **WHEN** в конфиге есть `clientOverrides` или `customClients`
- **THEN** множество имён служб из `Get-ClientServices` равно `ServiceNames` у `Resolve-AppConfig` монитора для того же `activeClients`

#### Scenario: Status shows effective services

- **WHEN** override заменил службу клиента
- **THEN** `Status` и `Status -Json` перечисляют эффективную службу; службы, отсутствующей в системе, соответствует запись с `installed: false`
