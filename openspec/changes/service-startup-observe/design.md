# Design

## Монитор: `ServiceManager` (C#, `AppArbiter.ps1`)

- Константа `private const int _startupWindowSec = 60;` — окно старта. Без ключа
  `config.json`: значение покрывает гонку на входе в Windows и не требует настройки.
- `private static DateTime? OldestStartUtc(string appName)` — самое раннее `StartTime`
  (в UTC) среди процессов клиента с `SessionId != 0` (процессы служб пропускаются,
  как в `ProcessGuard.IsServiceSession`). Если ни одного подходящего экземпляра нет
  или `StartTime` любого экземпляра не читается — `null` (неизвестно).
- В `Start()` для каждого правила: `running = IsProcessRunning(app)`; при `running`
  вычисляется `upSec = (UtcNow − OldestStartUtc).TotalSeconds`; `adopt = (null) ||
  upSec < _startupWindowSec`; в `Rule` пишется `PendingStart = adopt` вместо
  `PendingStart = running`. `null` → прежнее поведение (старт после grace).
- Строка лога `service rule:` получает судьбу правила (скобки в конце):
  - `(initially stopped)` — клиент не запущен (как раньше);
  - `(initially running, up Ns — service start pending after grace)` — новичок,
    служба будет запущена после grace при необходимости;
  - `(initially running, up Ns — observe only, service untouched)` — работает дольше
    окна, служба не трогается до перехода «запустилось»;
  - `(initially running, start time unknown — service start pending after grace)` —
    время старта не прочитано, поведение прежнее.
  Трей эту строку не парсит (регексы `conflict:`/`service-policy:`/`service:`),
  формат в скобках свободный.
- `PollLoop`, `ControlService`, `ReconcileIdle` не меняются: после grace
  `PendingStart` новичка исполняется как раньше; остановка бесхозных служб
  (политика `manual`) идёт по `ReconcileIdle` независимо от окна.
- Гонки: клиент закрылся между `IsProcessRunning` и `StartTime` → `StartTime`
  бросает, `null` → `adopt`; `PollLoop` тут же видит переход «остановилось»,
  сбрасывает `PendingStart` (`:1946`) и ничего не запускает.

## Трей: `TrayIcon.ps1`

- `Get-NewLogEvents`: два новых вида событий, порядок проверок — конфликт,
  `service-policy:`, затем новые:
  - `AppArbitor (\S+) started \(` → `Kind='monitor'`, `Text=<версия>`;
  - `service:\s+(\S+) (started|stopped)$` → `Kind='svc'`, `Text='Служба <имя>
    запущена|остановлена'`. Якорь `$` отсекает `already running/stopped`,
    `… exited, will stop …`, `… started, will start …`, `kept by another owner`;
    `service-policy:` и `service rule:` под `service:` не подпадают (после
    `service` идёт не двоеточие).
- `Update-State`: `monitor` → заголовок `$AppTitle`, текст «Монитор запущен
  (<версия>)», 3 с; `svc` → заголовок «${AppTitle}: службы», как у `service-policy:`.
  `FirstPass` действует и на новые виды (старые строки при старте трея молчат).

## Тесты

- `tools/monitor-guard-test.ps1`: `ServiceManager.Start` — `public static`, а
  `OldestStartUtc` возвращает `DateTime?` — под `Get-Method` (только
  `private static`, тип без `?`) не попадают; тела вырезаются собственными
  регулярками до `\n    }`. Проверки: нет `PendingStart = running`, есть
  `PendingStart = adopt`, вызов `OldestStartUtc(`, `_startupWindowSec = 60`, обе
  строки судьбы правила; в теле `OldestStartUtc` — `StartTime`, `SessionId == 0`.
- `tools/tray-test.ps1`: юнит `Get-NewLogEvents` (AST) — положительные и
  отрицательные строки, `Update-State` содержит «Служба » / «Монитор запущен (».
- Живая проверка (Windows, пользователь): NGate запущен, VPN отключён →
  «Перезапустить монитор» → нет `service: ngatetunservice started`, есть
  `service rule: … observe only`, Wi-Fi жив, балун «Монитор запущен». Клиент,
  запущенный менее 60 с назад → `service start pending after grace` →
  `service: … started` и балун «Служба … запущена».

## Документы

- `docs/ARCHITECTURE.md`: §3 — переходы ServiceManager + пункт «Окно старта»;
  §7 — таблица строк лога (`service rule:` со судьбой) и балуны трея; §8.4 и §10
  (строка «Grace period») — grace откладывает, окно старта не запускает;
  §11.5 — пункт регрессии.
- `USER_INSTRUCTIONS.md`: «Что такое grace period» (после grace службы новичков
  запускаются, давно работающие — нет), совет «мигает Wi-Fi → увеличьте grace»
  заменяется, устранение неполадок «При рестарте монитора падает Wi-Fi», балуны
  трея, описание `ServiceManager`.
- `docs/AGENT-GUIDE.md`: пример `monitor.log` со строками `service rule:` и
  `service: … started`; `docs/agent-manifest.json` — критерий проверки.
- `tools/docs-test.ps1`: закрепить новые фразы.
