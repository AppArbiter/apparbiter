## MODIFIED Requirements

### Requirement: Balloon notifications

Трей SHALL читать `monitor.log` раз в 2 секунды (`Get-LogTail`) и показывать новые строки `conflict:`, `service-policy:`, `service: <служба> started|stopped` и `AppArbiter <версия> started` как `BalloonTip` с дедупликацией через `HashSet` (лимит 500 записей). Строки `service-policy:` и `service: … started|stopped` SHALL идти с заголовком о службах, отличным от заголовка конфликта; строка старта монитора — с заголовком приложения и текстом «Монитор запущен (<версия>)».

#### Scenario: Conflict balloon

- **WHEN** появляется новая строка `conflict:`
- **THEN** balloon показывается один раз

#### Scenario: Service policy balloon

- **WHEN** появляется новая строка `service-policy:` о возврате типа запуска или остановке службы без клиента
- **THEN** balloon показывается один раз с заголовком о службах

#### Scenario: Anti-flap warning balloon

- **WHEN** появляется строка `service-policy:` о невозможности удержать тип запуска
- **THEN** пользователь видит одно предупреждение, а не поток уведомлений

#### Scenario: Service operation balloon

- **WHEN** появляется новая строка `service: ngatetunservice started` (или `service: ngatetunservice stopped`)
- **THEN** balloon с заголовком о службах и текстом «Служба ngatetunservice запущена» (или «Служба ngatetunservice остановлена») показывается один раз; строки `service: … already running`, `… already stopped`, `… exited, will stop …`, `… started, will start …`, `… kept by another owner` балун не дают

#### Scenario: Monitor started balloon

- **WHEN** при работающем трее появляется новая строка `AppArbiter <версия> started (…)` (после «Запустить» или «Перезапустить монитор»)
- **THEN** balloon «Монитор запущен (<версия>)» с заголовком приложения показывается один раз; строки, уже бывшие в логе к первому чтению после старта трея, балун не дают
