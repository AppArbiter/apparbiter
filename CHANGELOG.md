# История версий AppArbiter

Формат — [Keep a Changelog](https://keepachangelog.com/ru/1.1.0/).
Версия приложения хранится в `$AppVersion` (`AppArbiter.ps1`, `TrayIcon.ps1`) и дублируется в `README.md`, `docs/ARCHITECTURE.md`, `USER_INSTRUCTIONS.md`.

## [Не выпущено]

### Добавлено

- OpenSpec (spec-driven workflow): `openspec/specs/` — нормативные спецификации поведения (process-conflict-guard, service-sync, logging-and-stats, tray-ui, install-and-startup), засеяны из `docs/ARCHITECTURE.md` v1.3; `openspec/changes/` — дельты изменений; навыки Hermes в `.hermes/skills/` / `.agents/skills/`. Поведение меняется через propose → apply → archive.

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
