## MODIFIED Requirements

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
