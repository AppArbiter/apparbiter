## MODIFIED Requirements

### Requirement: Kill the newcomer

Монитор SHALL, если стартующий процесс принадлежит одной группе, а процесс противоположной группы уже запущен, завершить новичка через `taskkill /F /T /PID` (дерево процессов), записать `monitor.log` и `stats.log` и показать `MessageBox` в отдельном STA-потоке. Серия убийств одного конфликта SHALL показываться одним окном со списком жертв: жертвы копятся ~0,7 с, пока окно открыто, новых окон нет; повторные события по тому же PID окно не дублируют.

#### Scenario: Conflict kill

- **WHEN** `ngateclient` работает и стартует `Happ`
- **THEN** `Happ` убивается через `taskkill /F /T`, пишется строка `conflict:`, в `stats.log` добавляется строка, показывается предупреждение

#### Scenario: Work newcomer is the victim

- **WHEN** `Happ` работает и стартует `ngateclient` (или другая программа рабочей группы)
- **THEN** убивается `ngateclient` через `taskkill /F /T`, в лог пишется `conflict: victim='ngateclient' (pid=…) [newcomer]`, в `stats.log` добавляется строка, показывается предупреждение; `Happ` продолжает работу

#### Scenario: Burst of victims in one window

- **WHEN** в течение долей секунды убиты `Happ` и `xray` (демон `happd` не матчится)
- **THEN** показывается одно окно «Закрыто: Happ, xray» (в `stats.log` — две строки), а не два отдельных окна

#### Scenario: While the window is open

- **WHEN** окно конфликта ещё на экране, а Watch убивает ещё один процесс
- **THEN** новое окно не открывается; накопленные жертвы показываются следующим окном после закрытия текущего

#### Scenario: MessageBox debounce

- **WHEN** по одному и тому же PID приходят повторные события конфликта, пока предупреждение по нему ещё обрабатывается
- **THEN** окно не дублируется: дедупликация по PID и по активному окну

#### Scenario: Kill without admin rights

- **WHEN** монитор запущен без прав администратора и происходит конфликт
- **THEN** `taskkill` возвращает `exit=5` (Access denied), это пишется в лог, процесс не убит

### Requirement: Service-only processes excluded from matcher specs

`Resolve-AppConfig` SHALL исключать из `WorkNames`, `PersonalNames` и `MatcherSpecs` матчеры с `serviceOnly: true` (Happ `happd`, Tailscale `tailscaled`, Mullvad `mullvad-gui`/`mullvad-daemon`, ZeroTier `zerotier-one_x64`), сохраняя службы в `ServiceApps`/`ServiceNames`. Трей SHALL также скрывать такие процессы в «Статус приложений». Каталог SHALL помечать такие процессы `serviceOnly: true`, а редактор SHALL писать `editor.log` в `$DataDir` и ставить `trap` до загрузки WinForms.

#### Scenario: Daemons are not matchers

- **WHEN** активны `tailscale`, `mullvad`, `zerotier`
- **THEN** `tailscaled`, `mullvad-gui`, `mullvad-daemon`, `zerotier-one_x64` не входят в `PersonalNames` и `MatcherSpecs`, а службы `Tailscale`, `MullvadVPN`, `ZeroTierOneService` остаются в `ServiceNames`

#### Scenario: Happ service daemon is not a victim

- **WHEN** запущен `Happ` при работающем `ngateclient` и служба `HappService` держит процесс `happd`
- **THEN** монитор убивает `Happ` (и `xray` с родителем `Happ`), но не `happd`; нет `ERROR: could not kill` и лишних строк в `stats.log`

#### Scenario: Editor log and early trap

- **WHEN** редактор запускается без WinForms/вне Windows
- **THEN** `editor.log` пишется в `$DataDir`, ошибка до `Add-Type` ловится `trap` и попадает в лог
