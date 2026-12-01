# Tasks: config-driven-client-guard

## 1. Каталог и конфиг
- [x] 1.1 Сформировать `clients.catalog.json` из `docs/VPN_CLIENT_CATALOG.md` (id, label, category, match, service, defaultGroup); флаги достоверности — в комментарии/поле `confidence`.
- [x] 1.2 Загрузчик конфига в `AppArbiter.ps1`: чтение каталога + `config.json`, слияние override, валидация (2 группы, members ⊆ activeClients, id из каталога), fallback на дефолтный набор при ошибках; лог причин.
- [x] 1.3 Обратная совместимость со старым `config.json` (только `StartupGraceSec`).

## 2. Матчер и разрешение процессов
- [x] 2.1 Реализовать матчер (name/pathContains/parentName/cmdlineContains) в C#-слое.
- [x] 2.2 До-запрос `Win32_Process` (path/cmdline/parent) при имя-совпадении в обработчике WMI; try/catch на умерший процесс.
- [x] 2.3 Подтверждение матчером в `FindFirstRunning`, `CheckInitialState`, service-цикле.
- [x] 2.4 Kill-first для неоднозначных общих ядер в пути конфликта: `taskkill /F /T /PID` + лог + `pending-decision.json`.
- [x] 2.5 Обученные правила (`learnedRules`): применение при событиях, запись выбора из трея, удаление `pending-decision.json`; очередь решений.
- [x] 2.6 Трей: обнаружение `pending-decision.json`, уведомление + диалог «мониторить клиента / не реагировать на чужой exe», запись в конфиг.

## 3. Группы и службы из конфига
- [x] 3.1 `ProcessGuard.Start` принимает активные матчеры/группы из конфига; WQL только по активным именам.
- [x] 3.2 Добавить `citrix` (Citrix.DesktopViewer.App, Citrix.EngineUI.App) в work-группу.
- [x] 3.3 `ServiceManager` строит правила из активных клиентов с `service`; детект через матчер.

## 4. Трей и документы
- [x] 4.1 `TrayIcon.ps1`: читать активные клиенты/группы из конфига для отображения (минимально, без редактора).
- [x] 4.2 Обновить `docs/ARCHITECTURE.md` (ссылка на каталог/конфиг), `CHANGELOG.md`, bump `$AppVersion` 1.3→1.4 в `AppArbiter.ps1`/`TrayIcon.ps1`/README/ARCHITECTURE/USER_INSTRUCTIONS.

## 5. Проверка
- [x] 5.1 BOM всех `.ps1` = EF BB BF; `pwsh tools/check-ps.ps1` чисто.
- [x] 5.2 `openspec validate config-driven-client-guard`.
- [ ] 5.3 Regression на Windows (хост): текущие сценарии §11 + новые (общее ядро xray у Happ vs чужой xray; Citrix конфликтует с личным VPN; неактивный клиент не наблюдается).
- [x] 5.4 archive/sync в том же коммите, что bump + CHANGELOG.