## ADDED Requirements

### Requirement: Already-manual services keep type and are not stopped

Службы клиентов, уже стоящие в типе «Вручную» (`Manual`), `Apply-ServiceStartup` SHALL пропускать до `Set-Service`: тип не меняется, `Stop-Service` не вызывается, в `serviceStartupOriginal` такая служба не записывается; её идентификатор SHALL попадать в список политики `manual`. Install и Update SHALL трактовать уже-Manual службы одинаково.

#### Scenario: Manual service skipped

- **WHEN** согласие дано, а служба клиента уже имеет тип `Manual`
- **THEN** `Set-Service` и `Stop-Service` для неё не вызываются, в `serviceStartupOriginal` её нет, но политика `manual` записана

#### Scenario: Automatic service converted

- **WHEN** служба имеет тип `Automatic`
- **THEN** `Set-Service Manual` вызван, в `serviceStartupOriginal` записан `Automatic`, служба остановлена, только если её GUI-процесс не запущен

#### Scenario: Install and Update agree

- **WHEN** один и тот же набор служб проходит Install (весь список) и Update (фильтр `start -ne Manual`)
- **THEN** `serviceStartupOriginal` у обоих содержит только переведённые службы; уже-Manual попадают только в список политики

#### Scenario: Consent texts explain manual services

- **WHEN** показано окно или консольный вопрос о переводе служб
- **THEN** есть пояснение, что серые строки (уже «Вручную») тип не меняют и будут управляться без GUI
