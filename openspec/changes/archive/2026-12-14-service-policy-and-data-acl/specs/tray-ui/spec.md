## MODIFIED Requirements

### Requirement: Balloon notifications

Трей SHALL читать `monitor.log` раз в 2 секунды (`Get-LogTail`) и показывать новые строки `conflict:` и `service-policy:` как `BalloonTip` с дедупликацией через `HashSet` (лимит 500 записей). Строки `service-policy:` SHALL показываться с заголовком о службах, отличным от заголовка конфликта.

#### Scenario: Conflict balloon

- **WHEN** появляется новая строка `conflict:`
- **THEN** balloon показывается один раз

#### Scenario: Service policy balloon

- **WHEN** появляется новая строка `service-policy:` о возврате типа запуска или остановке службы без клиента
- **THEN** balloon показывается один раз с заголовком о службах

#### Scenario: Anti-flap warning balloon

- **WHEN** появляется строка `service-policy:` о невозможности удержать тип запуска
- **THEN** пользователь видит одно предупреждение, а не поток уведомлений
