# Proposal: config-driven-client-guard

## Why

Сейчас группы и пары «приложение → служба» зашиты в `AppArbiter.ps1` (`$Group1/$Group2/$ServiceRules`), а конфиг знает только `StartupGraceSec`. Матчинг идёт **только по имени процесса**, поэтому общие ядра (`xray`, `sing-box`, `mihomo`, `openvpn`) неразличимы между клиентами. Это блокирует поддержку других VPN-клиентов и широкое использование (бэклог §9.1).

## What Changes

- **Новый capability `client-configuration`**: внешний `config.json` (схема v1) + встроенный каталог известных клиентов; выбор активных клиентов; слияние каталог+конфиг; валидация.
- **Механизм матчеров** (item 4): процесс определяется не только по имени, но и по пути exe, родительскому процессу и командной строке — чтобы различать общие ядра.
- **process-conflict-guard**: группы и состав берутся из конфига; WQL только по активным клиентам; разрешение события через `Win32_Process` + матчер. В рабочую группу добавляются `Citrix.DesktopViewer.App` и `Citrix.EngineUI.App` (item 5).
- **service-sync**: правила строятся из активных клиентов с полем `service`; детект приложения через матчер.
- **Каталог клиентов** (item 2): `docs/VPN_CLIENT_CATALOG.md` (исследование, 30 клиентов) → встроенный `clients.catalog.json`.
- Выбор клиентов при установке и в рантайме (item 3) — UI-часть в change `unified-installer-and-guide`; здесь — контракт конфига.

## Impact

- Affected specs: `client-configuration` (new), `process-conflict-guard`, `service-sync`.
- Affected code: `AppArbiter.ps1` (config load, ProcessGuard, ServiceManager), новый `clients.catalog.json`, `TrayIcon.ps1` (чтение активных клиентов — минимально).
- Поведение по умолчанию сохраняется: при отсутствии конфига используется набор, эквивалентный текущему v1.3 + Citrix.
- Версия: minor bump (1.3 → 1.4), обратно совместимо; формат `config.json` расширяется, старый ключ `StartupGraceSec` читается.
- BREAKING: нет (мутексы, формат логов, ключ grace не меняются).