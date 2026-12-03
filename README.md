# AppArbiter

Windows-утилита, которая не даёт одновременно работать программам из двух взаимоисключающих групп: рабочий контур (IVA Connect, CryptoPro NGate, Onyx, Citrix) и личный VPN (Happ, FlClash, v2rayN). Набор отслеживаемых клиентов конфигурируется (`config.json` + каталог `clients.catalog.json`, 39 клиентов).

Реакция на конфликт — по WMI-событию старта процесса (< 5 мс): новый процесс из противоположной группы убивается через `taskkill /F /T`, пользователю показывается предупреждение, событие пишется в лог и статистику. Параллельно монитор синхронизирует связанные службы Windows (`ServiceController`), а трей показывает состояние и даёт меню управления.

С 1.8 есть опциональные **ярлыки-лаунчеры** (`Start-WorkApp.ps1`): перед запуском рабочего ПО спрашивают три внешних сервиса о стране выходного IP и запускают программу только при RU. Это костыль против VPN на роутере, который монитор не видит; границы защиты — в [USER_INSTRUCTIONS.md](USER_INSTRUCTIONS.md).

Установщик начинается с короткого знакомства: что делает программа и от чего защищает каждый из двух компонентов, а от чего нет. Дальше — выбор состава: оба компонента, только сторож процессов или только ярлыки с проверкой страны (`-Components all|guard|launcher`).

**Текущая версия:** 1.9.1
**Платформа:** Windows 10/11, PowerShell 5.1 (несовместимо с PS7 из-за `System.Management`)
**Состав:** `AppArbiter.ps1`, `AppArbiterSetup.ps1`, `Start-WorkApp.ps1`, `Install-AppArbiter.ps1`, `TrayIcon.ps1`, `Install-Tray.ps1`, `clients.catalog.json`, `README.md`, `USER_INSTRUCTIONS.md`, `CHANGELOG.md`

**Быстрый старт:** `AppArbiterSetup.ps1` (меню: Install/Update/Configure/Status/Uninstall) — см. [docs/QUICKSTART.md](docs/QUICKSTART.md).

## Документация

- [docs/QUICKSTART.md](docs/QUICKSTART.md) — короткое руководство (установка/запуск/настройка/удаление).
- [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) — архитектура, ключевые решения, известные ограничения, бэклог, regression checklist.
- [CHANGELOG.md](CHANGELOG.md) — история версий.
- [USER_INSTRUCTIONS.md](USER_INSTRUCTIONS.md) — инструкция пользователю.
- [AGENTS.md](AGENTS.md) — правила работы с репозиторием.
- `openspec/specs/` — нормативные спецификации поведения (OpenSpec); изменения проходят через `openspec/changes/`.

## Лицензия

[MIT](LICENSE) — свободное использование, изменение и распространение, включая коммерческое,
с сохранением уведомления об авторстве. Программа поставляется «как есть», без гарантий.

## Проверка

`pwsh tools/check-ps.ps1` — синтаксис всех `*.ps1` и PSScriptAnalyzer с профилем Windows PowerShell 5.1. Запускается на Linux, Windows для проверки не нужен.
