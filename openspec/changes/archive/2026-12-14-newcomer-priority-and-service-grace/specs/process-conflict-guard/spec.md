## MODIFIED Requirements

### Requirement: Group definitions

Монитор SHALL определять две взаимоисключающие группы из `config.json` (см. `client-configuration`); состав групп — активные клиенты с их матчерами, а не жёсткий список имён. Имена — имена процессов без `.exe`. Программы внутри одной группы MAY работать параллельно; ограничение действует только между группами. Службы SHALL NOT дублироваться в группах.

Определения «ядро» и «общее ядро» — в Purpose этой спеки.

#### Scenario: Default group membership

- **WHEN** конфиг не задаёт группы явно
- **THEN** work-группа = `IVA Connect`, `ngateclient`, `Onyx`, `Citrix.DesktopViewer.App`, `Citrix.EngineUI.App`; personal-группа = `Happ`, `FlClash`, `v2rayN` и их ядра (`happd`, `FlClashX`, `FlClashCore`, а также `xray`, `v2ray`, `sing-box`, `mihomo` с родителем соответствующего клиента); полный состав матчеров — в `clients.catalog.json`

#### Scenario: Same-group parallel

- **WHEN** клиенты одной группы работают одновременно
- **THEN** все продолжают работать, конфликт не срабатывает

#### Scenario: Cross-group conflict

- **WHEN** `ngateclient` работает и стартует `Happ`
- **THEN** `Happ` определяется как жертва конфликта

#### Scenario: Citrix in work group

- **WHEN** личный VPN работает и стартует `Citrix.DesktopViewer.App` или `Citrix.EngineUI.App`
- **THEN** новичок (Citrix) определяется как жертва конфликта, личный VPN продолжает работу

### Requirement: Kill the newcomer

Монитор SHALL, если стартующий процесс принадлежит одной группе, а процесс противоположной группы уже запущен, завершить новичка через `taskkill /F /T /PID` (дерево процессов), записать `monitor.log` и `stats.log` и показать `MessageBox` в отдельном STA-потоке (однопоточная модель COM, необходимая для диалогов). Повторные события по тому же PID SHALL NOT дублировать окно, пока оно обрабатывается; интервального дебаунса нет.

#### Scenario: Conflict kill

- **WHEN** `ngateclient` работает и стартует `Happ`
- **THEN** `Happ` убивается через `taskkill /F /T`, пишется строка `conflict:`, в `stats.log` добавляется строка, показывается предупреждение

#### Scenario: Work newcomer is the victim

- **WHEN** `Happ` работает и стартует `ngateclient` (или другая программа рабочей группы)
- **THEN** убивается `ngateclient` через `taskkill /F /T`, в лог пишется `conflict: victim='ngateclient' (pid=…) [newcomer]`, в `stats.log` добавляется строка, показывается предупреждение; `Happ` продолжает работу

#### Scenario: MessageBox debounce

- **WHEN** по одному и тому же PID приходят повторные события конфликта, пока предупреждение по нему ещё обрабатывается
- **THEN** окно показывается один раз: дедупликация идёт по PID, а не по времени; интервального дебаунса в мониторе нет

#### Scenario: Kill without admin rights

- **WHEN** монитор запущен без прав администратора и происходит конфликт
- **THEN** `taskkill` возвращает `exit=5` (Access denied), это пишется в лог, процесс не убит
