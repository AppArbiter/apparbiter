## ADDED Requirements

### Requirement: Service-only processes excluded from matcher specs

`Resolve-AppConfig` SHALL исключать из `WorkNames`, `PersonalNames` и `MatcherSpecs` матчеры с `serviceOnly: true` (Tailscale `tailscaled`, Mullvad `mullvad-gui`/`mullvad-daemon`, ZeroTier `zerotier-one_x64`), сохраняя службы клиентов в `ServiceApps`/`ServiceNames` для `ServiceManager`. Каталог SHALL помечать такие процессы `serviceOnly: true`, а редактор SHALL писать `editor.log` в `$DataDir` и ставить `trap` до загрузки WinForms.

#### Scenario: Daemons are not matchers

- **WHEN** активны `tailscale`, `mullvad`, `zerotier`
- **THEN** `tailscaled`, `mullvad-gui`, `mullvad-daemon`, `zerotier-one_x64` не входят в `PersonalNames` и `MatcherSpecs`, а службы `Tailscale`, `MullvadVPN`, `ZeroTierOneService` остаются в `ServiceNames`

#### Scenario: Editor log and early trap

- **WHEN** редактор запускается без WinForms/вне Windows
- **THEN** `editor.log` пишется в `$DataDir`, ошибка до `Add-Type` ловится `trap` и попадает в лог
