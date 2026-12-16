# Why

Группа мелочей из находки 68 (§7): мёртвые переменные/ветки legacy `StartupGraceSec`;
`Global\`-мутекс трея убивал второй экземпляр при быстром переключении пользователей;
`Start-Process` без `-ErrorAction Stop` при `SilentlyContinue` терял ошибки UAC/запуска;
`hiddify` `confidence: check` расходился с таблицей (✅/⚠️ → varies); служба
AmneziaVPN в документе названа иначе; демоны служб (`tailscaled`, `mullvad-gui`,
`mullvad-daemon`, `zerotier-one_x64`) попадали в матчеры и гасились с kill-циклом;
`editor.log` редактора шёл в `%ProgramData%`, а `trap` стоял после загрузки WinForms;
«Не менять» для override уже чистит пустой ключ (проверено).

# What Changes

- `AppArbiter.ps1`: удалены `$MaxLogBytes` и мёртвая ветка legacy `StartupGraceSec`;
  `Resolve-AppConfig` пропускает матчеры с `serviceOnly: true` (но сохраняет службы).
- `AppArbiterSetup.ps1`: удалена мёртвая ветка legacy `StartupGraceSec`.
- `TrayIcon.ps1`: мутекс трея `Local\AppArbiterTray_v1`; все `Start-Process` с
  `-ErrorAction Stop` и видимой ошибкой в `tray.log`/MessageBox.
- `AppArbiterConfig.ps1`: `editor.log` в `$DataDir`; `trap` до `Add-Type` WinForms.
- `clients.catalog.json`: `hiddify` → `varies`; `serviceOnly: true` у четырёх демонов;
  `sync-fallback.py` обновил встроенную копию. `docs/VPN_CLIENT_CATALOG.md`:
  `AmneziaVPN-service`, пояснение serviceOnly.
- `docs/ARCHITECTURE.md`, `AGENTS.md`: контракт мутексов (Monitor Global / Tray Local).
- Тесты: docs-test 288, tray-test 94, service-policy-test 175, config-editor-test 273.

# Risks

- Службы serviceOnly-клиентов остаются под `ServiceManager`; их GUI (`tailscale-ipn`,
  mullvad при необходимости) и матчеры не затрагиваются. Пустой `clientOverrides.<id>`
  уже удаляется в `Set-ClientServicePolicy`.
