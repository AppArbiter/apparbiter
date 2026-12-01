# История версий AppArbiter

Формат — [Keep a Changelog](https://keepachangelog.com/ru/1.1.0/).
Версия приложения хранится в `$AppVersion` (`AppArbiter.ps1`, `TrayIcon.ps1`) и дублируется в `README.md`, `docs/ARCHITECTURE.md`, `USER_INSTRUCTIONS.md`.

## [1.8] — 2026-12-01

### Добавлено
- **Опциональные ярлыки-лаунчеры с проверкой страны выходного IP** (`Start-WorkApp.ps1`) — костыль против VPN на роутере, который монитор не видит: на ПК нет ни процесса, ни адаптера, ни маршрута. Перед запуском рабочего ПО опрашиваются три сервиса (`cloudflare.com/cdn-cgi/trace`, `api.ipapi.is`, `ipinfo.io/country`) по IPv4 с таймаутом 2 с; запуск только при RU.
  - матрица вердиктов: все RU → окно «Регион RU — запускаю …» на 3 с и запуск; все не-RU → блок с осознанным обходом (`action=override`); разные страны или нет ответов → явный вопрос о ручной проверке VPN на роутере;
  - значения всех трёх сервисов (страна и IP) видны в любом предупреждении;
  - диалоги `WScript.Shell.Popup` с флагом 4096 (поверх остальных окон), без WinForms;
  - отдельный лог `launcher.log` (UTF-8 BOM) — `monitor.log` и парсер трея не затронуты.
- **Шаг 3 из 3 в установщике** — необязательный, по умолчанию ничего не выбрано: программы (NGate, IVA Connect, Onyx), места ярлыков (рабочий стол по умолчанию, меню Пуск), объяснение границ защиты и текстовая схема. GUI `CheckedListBox` с консольным fallback. Citrix исключён; панель задач не предлагается (Windows не даёт закрепить ярлык программно).
- Параметры `-Launchers` (`none` / `all` / `ngate,iva,onyx`) и `-LauncherLocations` (`desktop` / `startmenu` / `none`) для тихого режима.
- `launchers.json` в папке данных; `Start-WorkApp.ps1` копируется в `launchers\` при Install и Update; exe ищется рекурсивно по имени процесса, не найден — предупреждение и пропуск без прерывания установки.
- Uninstall снимает ярлыки лаунчеров и папку `launchers\`; Status показывает настроенные лаунчеры.

### Границы (осознанные ограничения)
- Защищает только от запуска при **уже включённом** VPN на роутере. Не защищает от включения VPN во время работы, от запуска в обход ярлыка (старый ярлык, прямой exe, автозапуск), от VPN с российским выходом и от split-routing. Прежние ярлыки не изменяются и не удаляются.

### Проверено
- `tools/check-ps.ps1` — синтаксис 7 файлов + PSScriptAnalyzer (PS 5.1), 0 находок; BOM+CRLF у всех `.ps1`.
- Харнесс логики лаунчера (AST-извлечение функций): нормализация страны, все ветки матрицы, формат строки сервисов; живой опрос из RU — `cf/ipapi/ipinfo = RU`, `verdict=ru`.
- Харнесс шага 3: `-Launchers` / `-LauncherLocations` (пусто / none / all / список, регистр, дедупликация), поиск exe (рекурсия, нет папки, нет exe).
- `openspec validate --strict`.
- Windows-регресс (ярлык при выключенном/включённом VPN, недоступные сервисы) — прогон на хосте пользователя.

## [1.7] — 2026-12-01

### Исправлено
- **Монитор «отваливался» после выхода Windows из сна/гибернации.** WMI-подписка `ManagementEventWatcher` переставала доставлять события, процесс оставался жив, мьютекс удерживался, трей показывал «работает», а конфликты не пресекались до ручного перезапуска/перелогина. Добавлено:
  - `ProcessGuard.RestartWatcher(reason)` — пересоздание подписки из текущих активных имён с освобождением прежнего вотчера;
  - обработчик `_watcher.Stopped` — автоматическое восстановление при остановке подписки (например, перезапуск WMI-сервиса);
  - `SystemEvents.PowerModeChanged` → `Resume`: переподписка + `CheckInitialState` (закрытие окна конфликта, возникшего во время простоя подписки);
  - watchdog в главном цикле — переподписка раз в 60 с как страховка от «тихой» смерти подписки (ограничивает окно отказа одной минутой). Штатные циклы не логируются, чтобы не вытеснять `conflict`-строки из окна трея.

### Проверено
- `tools/check-ps.ps1` — синтаксис + PSScriptAnalyzer (PS 5.1), 0 находок; `openspec validate`.
- Компиляция inline-C# `ProcessGuard` (Roslyn) и функциональные тесты `RestartWatcher`: пустой набор клиентов, набор с клиентами, 5 циклов watchdog, идемпотентность хука питания — без исключений.
- Windows-regression (сон/гибернация → конфликт после resume) — прогон на хосте пользователя.

## [1.6] — 2026-12-01

### Изменено
- **v2rayN добавлен в дефолтный набор личного VPN** (`$DefaultPersonalActive`): преднажатые флажки шага 1 установщика, тихий `-Clients default`, fallback монитора и трея. Дефолтный personal = `happ`, `flclash`, `v2rayn`.
- `docs/QUICKSTART.md`: убрано упоминание тихого режима.

### Проверено
- `tools/check-ps.ps1` — синтаксис + PSScriptAnalyzer (PS 5.1), 0 находок; `openspec validate`.
- Windows-regression (дефолтный набор с v2rayN) — прогон на хосте пользователя.

## [1.5] — 2026-12-01

### Добавлено
- **Единый установщик `AppArbiterSetup.ps1`:** действия Install / Uninstall / Update / Status / Configure; без параметров — цветное интерактивное меню, с параметрами — тихий режим (`-Action Install -Clients default -Silent`). Install/Uninstall/Update требуют администратора.
- **Выбор клиентов при установке в два шага:** шаг 1 — VPN-клиенты (личная группа: все / отдельные / дефолтный набор), шаг 2 — рабочая группа (по умолчанию все; отдельные или ничего). Пикер WinForms `CheckedListBox` с консольным fallback. Выбор пишется в `config.json` (`activeClients` + `groups`), `learnedRules` сохраняются.
- **`docs/QUICKSTART.md`** — короткое руководство; ссылки из README и USER_INSTRUCTIONS.

### Изменено
- `Install-AppArbiter.ps1` и `Install-Tray.ps1` — тонкие обёртки над `AppArbiterSetup.ps1` (обратная совместимость). Установка копирует в `C:\ProgramData\AppArbiter` также `TrayIcon.ps1` и `clients.catalog.json`; трей и монитор работают из папки данных.
- Uninstall: подтверждение и опция сохранить конфиг/логи; Update: перезапись файлов с сохранением `config.json` и перезапуском.

### Проверено
- Синтаксис всех `*.ps1` и PSScriptAnalyzer (профиль Windows PowerShell 5.1) — находок нет (`tools/check-ps.ps1`). Логика выбора клиентов и сборки `config.json` прогнана в pwsh (дефолтный/полный/кастомный наборы, сохранение `learnedRules`).
- Regression на Windows (установка/выбор/удаление, §11.9) — прогон на хосте пользователя.

## [1.4] — 2026-12-01

Конфигурируемые клиенты и обучение неоднозначных ядер (OpenSpec change `config-driven-client-guard`); первый релиз по spec-driven workflow.

### Добавлено

- OpenSpec (spec-driven workflow): `openspec/specs/` — нормативные спецификации поведения (process-conflict-guard, service-sync, logging-and-stats, tray-ui, install-and-startup), засеяны из `docs/ARCHITECTURE.md` v1.3; `openspec/changes/` — дельты изменений; навыки Hermes в `.hermes/skills/` / `.agents/skills/`. Поведение меняется через propose → apply → archive.
- Каталог клиентов `clients.catalog.json` (read-only): 39 клиентов — топ OSS VPN-клиентов Windows + Citrix, с матчерами процессов/ядер и службами. Источник — `docs/VPN_CLIENT_CATALOG.md`.
- Полноценный `config.json` (схема v1): `activeClients`, 2 группы (`work`/`personal`), `clientOverrides`, `learnedRules`, `startupGraceSec`. Наблюдаются только активные клиенты.
- Атрибуция процессов матчером `name + pathContains + parentName + cmdlineContains` вместо одного имени — общие ядра (`xray`, `sing-box`, `mihomo`, `openvpn`) различаются по пути/родителю.
- Kill-first + обучение для неоднозначных ядер: первый неопознанный процесс убивается, монитор пишет `pending-decision.json`, трей спрашивает «мониторить клиента / не реагировать на чужой exe»; ответ сохраняется в `learnedRules` и `learned-rules.txt`.
- Citrix (`Citrix.DesktopViewer.App`, `Citrix.EngineUI.App`) в рабочей группе по умолчанию.
- Трей: диалог решения по `pending-decision.json`, статус приложений из активных клиентов.

### Изменено

- Группы и службы больше не зашиты в скрипт — берутся из каталога + config.json.
- Трей сохраняет полный конфиг при смене grace (не затирает `activeClients`/`groups`/`learnedRules`).
- Логирование монитора — через C# `ProcessGuard.Log` (без PowerShell-функции, чтобы не ловить `PSUseCompatibleCommands`).
- `docs/ARCHITECTURE.md` — конфигурируемая модель (§2, §3.2, §3.5, §6), бэклог 9.1 отмечен частично реализованным, regression §11.7–11.8.

### Совместимость

- Старый `config.json` только с `StartupGraceSec` → дефолтный набор (v1.3 + Citrix) и дефолтные группы.
- Мутексы, формат логов, задача `AppArbiterMonitor` — без изменений.

### Проверено

- Синтаксис PowerShell и PSScriptAnalyzer (профиль 5.1): находок нет.
- Логика разрешения конфига (`Resolve-AppConfig`) прогнана в pwsh: дефолты, кастомные группы, learnedRules, службы только активных клиентов.
- Поведение на Windows/PS 5.1 (regression §11.7–11.8) — прогоняет пользователь на хосте.

## [1.3] — 2026-11-09

### Добавлено

- `tray.log` в `C:\ProgramData\AppArbiter` — ошибки самого трея (`Write-TrayLog`), формат `YYYY-MM-DD HH:mm:ss.fff  [tray]  <message>`, UTF-8 BOM, не ротируется.
- `PSScriptAnalyzerSettings.psd1` — профиль совместимости Windows PowerShell 5.1 (`PSUseCompatibleSyntax` + `PSUseCompatibleCommands`) и правила корректности.
- `tools/check-ps.ps1` — единая проверка: парсер всех `*.ps1` + PSScriptAnalyzer с настройками репозитория; код возврата 1 при находках. Работает на Linux, Windows не нужен.
- `.vscode/settings.json` — анализатор подключён, для `[powershell]` зафиксированы UTF-8 BOM и CRLF.

### Изменено

- Пустые `catch` заменены логированием (правило AGENTS.md «не глотать исключения молча»):
  - `AppArbiter.ps1` — ошибки чтения и создания `config.json` пишутся в `monitor.log` (текст копится в `$ConfigLoadError`, пишется после инициализации `Logger`);
  - `TrayIcon.ps1` — ошибка чтения `config.json` пишется в `tray.log`; неудачная очистка статистики — в `tray.log` и MessageBox.
- `AGENTS.md` — «Проверка перед отдачей» начинается с `pwsh tools/check-ps.ps1`; проверка на Windows осталась вторым пунктом.
- `docs/ARCHITECTURE.md` — `tray.log` в §2, новый §4.5, формат в §7.3; версия 1.3.

## [1.2] — импорт в репозиторий (дата неизвестна)

### Добавлено

- Исходники v1.2 перенесены в репозиторий из предыдущего окружения разработки: `AppArbiter.ps1`, `TrayIcon.ps1`, `Install-AppArbiter.ps1`, `Install-Tray.ps1`, `USER_INSTRUCTIONS.md`.

### Примечание

- Пользовательская инструкция `USER_INSTRUCTIONS.md` на момент импорта описывала 1.1; к 1.3 обновлены заголовок и версия в проверках, раздел «Что нового в 1.1» оставлен как исторический.

## [1.1] — по документации (дата неизвестна)

- В группу 2 добавлены `xray.exe` (вспомогательный процесс Happ), `FlClashX.exe`, `FlClashCore.exe`.
- Добавлена служба `FlClashHelperService`.
- В окне «Статистика» числа выровнены по правому краю.
- У пункта «Настройки» стрелка-треугольник видна сразу, а не только при наведении.
- Пункт «Открыть config.json» стал кликабельным.
