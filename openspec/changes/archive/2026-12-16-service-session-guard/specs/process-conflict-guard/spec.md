## ADDED Requirements

### Requirement: Service process sessions are never killed

ProcessGuard SHALL NOT завершать процессы Windows-служб (SessionId 0), даже если имя совпадает с матчером, и SHALL не считать их запущенными GUI-клиентами (event handler, стартовая проверка, `PersonalRunning`/`WorkRunning`/`IsRunning`, убийцы). Они не попадают в `stats.log` и окно конфликта, а в `monitor.log` один раз пишется `service-process: пропуск '<имя>'`. Службами управляет только `ServiceManager` через `ServiceController`.
#### Scenario: Same-name service process is skipped

- **WHEN** служба запускает процесс `wireguard` в Session 0, а имя `wireguard` есть в матчерах
- **THEN** монитор пишет один раз `service-process: пропуск 'wireguard' …`, не вызывает `taskkill`, не пишет `conflict` и не добавляет строку в `stats.log`

#### Scenario: Service stop is clean

- **WHEN** программа закрыта и её служба больше не нужна
- **THEN** `ServiceManager` останавливает службу через `ServiceController.Stop()`, а не убивает её процесс; восстановление службы (recovery) не запускается

#### Scenario: GUI in user session still tracked

- **WHEN** пользователь запустил GUI-программу с тем же именем, что у службы, в своей сессии (SessionId > 0)
- **THEN** GUI-процесс по-прежнему отслеживается и участвует в разрешении конфликтов

## MODIFIED Requirements

### Requirement: Service-only processes excluded from matcher specs

`Resolve-AppConfig` SHALL исключать из `WorkNames`, `PersonalNames` и `MatcherSpecs` матчеры с `serviceOnly: true` (Happ `happd`, IVPN `ivpn-service`, Tailscale `tailscaled`, Mullvad `mullvad-gui`/`mullvad-daemon`, ZeroTier `zerotier-one_x64`), сохраняя службы в `ServiceApps`/`ServiceNames`. Трей SHALL скрывать такие процессы в «Статус приложений».
#### Scenario: Daemons are not matchers

- **WHEN** активны `tailscale`, `mullvad`, `zerotier`, `ivpn`
- **THEN** `tailscaled`, `mullvad-gui`, `mullvad-daemon`, `zerotier-one_x64`, `ivpn-service` не входят в `PersonalNames` и `MatcherSpecs`, а службы `Tailscale`, `MullvadVPN`, `ZeroTierOneService`, `IVPN` остаются в `ServiceNames`

#### Scenario: Happ service daemon is not a victim

- **WHEN** запущен `Happ` при работающем `ngateclient` и служба `HappService` держит процесс `happd`
- **THEN** монитор убивает `Happ` (и `xray` с родителем `Happ`), но не `happd`; нет `ERROR: could not kill` и лишних строк в `stats.log`

#### Scenario: Editor log and early trap

- **WHEN** редактор запускается без WinForms/вне Windows
- **THEN** `editor.log` пишется в `$DataDir`, ошибка до `Add-Type` ловится `trap` и попадает в лог
