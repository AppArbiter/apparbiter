# История версий AppArbiter

Формат — [Keep a Changelog](https://keepachangelog.com/ru/1.1.0/).
Версия приложения хранится в `$AppVersion` (`AppArbiter.ps1`, `TrayIcon.ps1`, `AppArbiterSetup.ps1`) и дублируется в `README.md`, `docs/ARCHITECTURE.md`, `USER_INSTRUCTIONS.md`.

## [1.20.96] — 2026-12-25

### Изменено
- **Шаг ярлыков: все найденные программы отмечены по умолчанию.** В окне шага при
  установке Watch + Gate (и «только Gate») список программ открывается с отмеченными
  строками — лишние снимаются, шаг по-прежнему можно пропустить. Подпись списка:
  «все программы выбраны по умолчанию, лишние снимите».
- **Консольный шаг ярлыков восстановлен:** функция `Select-LaunchersConsole` была
  случайно удалена в 1.20.10 (вызов остался, определения не было), поэтому установка
  без WinForms падала с `CommandNotFoundException`. Теперь Enter выбирает все
  программы, `0` или `none` — пропуск шага, номера через запятую — отдельные программы.

### Добавлено
- **Руководства предупреждают про антивирус и доверие.** `USER_INSTRUCTIONS.md`
  (раздел «Антивирус может ругаться — это ожидаемо») и `docs/QUICKSTART.md`
  (короткая врезка «Антивирус и доверие»): антивирус может срабатывать на установщик
  из-за особенностей задачи Watch (задача Планировщика, автозапуск, службы, завершение
  процессов), это ложное срабатывание; что делать при срабатывании; явно сказано, что
  использование программы — вопрос доверия автору и самостоятельной проверки открытого
  кода (в том числе с помощью ИИ).

## [1.20.95] — 2026-12-23

### Изменено
- **macOS: пустой рабочий хост больше не создаёт обёртку без проверок.** Вопрос о хосте
  сторожа переспрашивается до трёх попыток («Внимание: хост обязателен для сторожа: введите
  имя или IP»); после третьей пустой — «Хост не указан — ярлык личного VPN не создаётся.»,
  обёртка и запись в `launchers.conf` не создаются (в обходе каталога программа пропускается,
  в диалоге «другая программа» меню типа проверки показывается заново). Ответ «нет» на вопрос
  сторожа, как и раньше, даёт обёртку личного VPN без проверок (вариант А).
- **Подсказки называют список: «список поддерживаемых личных VPN (например, Happ)».**
  Консоль установщика Windows, «Что это?» и подсказка окна шага ярлыков,
  `USER_INSTRUCTIONS.md`, `docs/QUICKSTART.md`; «Список программ — установленные
  поддерживаемые личные VPN из каталога AppArbiter.» `macos/USER_INSTRUCTIONS.md` — про
  пустой хост на macOS.


## [1.20.94] — 2026-12-23

### Изменено
- **Подсказки установщика называют источник списка личных программ, а не пару Happ/INCY:**
  консоль — «Ярлык личного VPN — отдельный ярлык для программы из личной группы каталога»,
  «Что это?» — «Это отдельный ярлык для программы из личной группы каталога»; в
  `USER_INSTRUCTIONS.md` и `docs/QUICKSTART.md` так же. Список строится из личной группы
  каталога (Happ, INCY, FlClash, v2rayN, WireGuard, …), поэтому перечисление пары вводило
  в заблуждение.
- **Вопрос про порт называет значение по умолчанию:** в установщике macOS «Порт (Enter — 443): »,
  в консоли Windows «Порт (Enter — 443)» (было `[443]`); пустой ввод, как и раньше, — 443.
- `USER_INSTRUCTIONS.md`: таймаут проверки сторожа — 3 с (в `New-GuardCheck` 3 с; было «2 с»).


## [1.20.93] — 2026-12-23

### Изменено
- **Подсказки про рабочий хост называют пример `mob22.example.com`.** Установщик macOS: вопрос
  «Рабочий хост (имя или IP, например mob22.example.com): ». Установщик Windows: в консоли тот же
  текст вопроса и вводная строка «Хост вводите сами: например, mob22.example.com (внутренний адрес
  рабочего портала)»; в окне шага ярлыков пример добавлен в подсказку под блоком личного VPN и в
  разбор «Что это?» (подпись поля не менялась — пример в неё не влезает по ширине). Конструктор
  ярлыков: подсказка «Например: mob22.example.com или https://mob22.example.com/health» (было
  `host22.example.com`). Разбор ввода, дефолты и записи проверок не менялись.

## [1.20.92] — 2026-12-22

### Исправлено
- **«Перезапустить монитор» больше не поднимает службу клиента, остановленную им самим —
  Wi-Fi не падает.** Монитор следит за процессом клиента, а не за состоянием его службы:
  при каждом своём старте он считал «клиент работает ⇒ служба обязана работать» и после
  grace запускал службу (`ServiceController.Start()`), даже если клиент остановил её сам
  (NGate глушит `ngatetunservice` при отключённом VPN). TUN-служба, поднятая под
  отключённым клиентом, роняла сеть. Теперь при старте монитор запускает службу только
  для «новичка» — клиента, самый ранний процесс которого стартовал менее чем за 60 с до
  старта монитора (окно старта `_startupWindowSec`; гонка на входе в Windows); клиент,
  работающий дольше, наблюдается, служба запускается на переходе «запустилось». Время
  старта процесса, недоступное для чтения, трактуется как «запущен недавно» (прежнее
  поведение). Строка `service rule: <клиент> -> <служба> (…)` получила судьбу правила:
  `initially running, up Ns — service start pending after grace` / `initially running,
  up Ns — observe only, service untouched` / `initially running, start time unknown —
  service start pending after grace` / `initially stopped`. Grace, `StopDelay`,
  `AppStartSettle`, остановка бесхозных служб (политика `manual`) и команда перезапуска
  не менялись. Документы: совет «мигает Wi-Fi — увеличьте grace» разведён с падением
  сети при рестарте (`USER_INSTRUCTIONS.md`, `docs/ARCHITECTURE.md` §3, §8.4, §10, §11.5).

### Добавлено
- **Трей: балуны об операциях монитора со службами и о запуске монитора.** Строки
  `service: <служба> started|stopped` показываются как «Служба <служба> запущена /
  остановлена» под заголовком о службах (ранее операции со службами были видны только в
  логе); строка `AppArbiter <версия> started` — «Монитор запущен (<версия>)» (рестарт
  занимает ~1 с, иконка не успевает мигнуть). Промежуточные `… will start/stop …`,
  `already …`, `kept by another owner` балун не дают; при первом чтении лога после старта
  трея — тоже.
- **OpenSpec:** виток `service-startup-observe` — `service-sync` (Startup observation window),
  `tray-ui` (Balloon notifications).
- **Проверки:** `monitor-guard-test.ps1` 85/85 (статики `ServiceManager.Start` / `OldestStartUtc`),
  `tray-test.ps1` 112/112 (юнит `Get-NewLogEvents`: виды `svc`/`monitor`), `docs-test`
  (9 проверок «1.20.92», после архива), `openspec validate --all --strict`; C#-хелпер
  дополнительно прогнан на настоящих процессах под Roslyn (свежий → pending, старше окна →
  observe, граница 59/61 с, несколько экземпляров → самый ранний); линтер и leak-check чисты.

## [1.20.91] — 2026-12-22

### Добавлено
- **Окно отчёта Gate: кнопка «Запустить» и обратный отсчёт** (Windows и macOS).
  В окнах с автозапуском через 5 секунд (успех и `onFail = allow`) появилась кнопка
  «Запустить»: она закрывает окно и запускает программу сразу, не дожидаясь таймаута.
  На Windows хвост окна обновляется раз в секунду обратным отсчётом 5 → 4 → 3 → 2 → 1
  (чистая функция `Format-ReportCountdown`); на macOS кнопка «Запустить» стала кнопкой
  по умолчанию, а живой отсчёт не переносится (`osascript display dialog` не обновляет
  текст — остаётся статичное «через 5 секунд»). Автозакрытие по таймауту запуск не
  отменяет; `onSuccess = ask` и окна блокировки/предупреждений не менялись.
- **OpenSpec:** виток `gate-run-now-countdown` — `geo-launcher` (Success confirmation
  window, Allow policy reports before launch), `macos-gate` (Native dialogs).
- **Проверки:** `gate-test.ps1` 159/159, `macos/tests/gate-test.sh` 175/0, `docs-test`
  (после архива), `openspec validate --all --strict`; линтер, `check-sh` и leak-check чисты.

## [1.20.90] — 2026-12-21

### Изменено
- **Окно при `onFail = block`: «Запуск <программа> отменён: проверка не пройдена.» вместо
  «Запуск <программа> заблокирован.»** (Windows и macOS). Слово «заблокирован» читалось
  как внешнее ограничение, а не как решение проверки; новая строка называет причину и
  совпадает с логом (`action=cancel`). Кнопка OK, без автозакрытия, иконка stop/error —
  как раньше; остальные тексты окон не менялись.
- **OpenSpec:** архивирован виток `2026-12-21-launcher-block-wording` — формулировка в
  пяти сценариях `geo-launcher` («All non-RU», «Definite host failure beats unknown»,
  «Country passed, host failed», «Unknown country plus host failure», «Block on failure»).
- **Проверки:** `gate-test` 153/153, `macos/tests/gate-test.sh` 172/0, `docs-test` 351/351,
  `openspec validate --all --strict` 9/9; линтер и leak-check чисты.

## [1.20.89] — 2026-12-21

### Добавлено (Конструктор ярлыков)
- **Тип программы в карточке «Добавить / Изменить»: «Рабочее ПО» / «Личное ПО».** Для
  рабочего ПО всегда включена проверка страны выходного IP (блок хоста скрыт), для
  личнего — всегда проверка доступности хоста (блок страны скрыт). Галок «Проверять
  страну/хост» больше нет, «без проверки» карточка не создаёт. Запись с обеими
  проверками открывается как «Личное ПО» с подсказкой; при сохранении страна отключается.
- **Блок «Действия»:** «Если проверка пройдена» — «Запустить программу» / «Спросить,
  запускать ли»; «Если проверка не пройдена» — «Не запускать» / «Спросить, запускать ли»
  (пункт «Запустить всё равно» показывается только у старых записей, где он уже был).
  Новое поле `check.onSuccess` (`launch` | `ask`): при `ask` лаунчер показывает отчёт
  без автозакрытия и спрашивает «Запустить <программа>?» — «Нет» пишет `action=cancel`.
- **Одно поле «Хост или URL»** вместо «Хост» + «URL для HTTP 200» (пример
  `host22.example.com`): для TCP/ping — имя или IP (схема — ошибка «укажите только имя
  или IP»), для HTTP — URL, голый хост или `хост:порт/путь` (`Resolve-HostInput`).
- **Уведомление после «Создать ярлыки» с разбивкой по местам:** «Рабочий стол: N»,
  «Меню Пуск: M», «Всего: K» (+ «Не удалось создать: <место> (n)»). Строка состояния
  считает записи и файлы раздельно («Записей: 5 · ярлыков: 9 (рабочий стол 5, Пуск 4)»),
  в списке новая колонка «Где», колонка «Если не прошла» → «Если не пройдена».
- **Окно результата перед запуском — 5 секунд и цвет:** пройденная проверка — «✔»
  зелёным, проваленная — «✘» красным, значения сервисов — серым (Windows — цветные метки
  `Show-Report`; macOS — тот же знак в тексте, `giving up after 5`). Отчёт о провале при
  `onFail = allow` — тоже 5 с. Паритет текстов и времени между платформами сохранён.

### Изменено
- **Способ «HTTP 200» → «HTTP-ответ 2xx/3xx»** в карточке, установщике (GUI, консоль,
  помощь) и консоли macOS-установщика — название приведено к фактической логике:
  успех — любой код 2xx/3xx после редиректов, для сторожа («должен быть недоступен»)
  живым считается любой ответ, включая 401/403/5xx. Доки (`USER_INSTRUCTIONS`,
  `QUICKSTART`, `ARCHITECTURE`, `AGENT-GUIDE`, руководства macOS) и спека
  «Host availability check» выровнены с «Host check over HTTP».
- **Личный VPN по умолчанию:** в карточке для «Личное ПО» выбрано «хост должен быть
  недоступен (рабочий VPN выключен)».
- **OpenSpec:** архивирован виток `2026-12-21-shortcut-card-and-gate-report` — дельты
  `geo-launcher` (матрица решений, окно отчёта, allow-отчёт, отчёт о провале, проверка
  хоста, конструктор, новый инпут, отчёт по местам, список мест; требование «поля страны
  следуют галке» удалено), `install-and-startup` (подписи способа), `macos-gate`
  (диалоги 5 с и ✔/✘).
- **Граница:** на macOS `onSuccess` не поддерживается — записи `launchers.conf` при
  успехе всегда запускают программу.

### Проверки
- Windows-харнессы: `gate-test` 152/152, `launcher-guard-test` 206/0,
  `config-editor-test` 273/273, `docs-test` 351/351, `check-ps.ps1` — находок нет.
- macOS: `gate-test.sh` 172/0, `install-test.sh` 131/0, `check-cli-test.sh` 61/0,
  `check-sh.sh` чист. `openspec validate --all --strict` 10/10, `openspec-check.py` 0/0.

## [1.20.88] — 2026-12-17

### Изменено (ускорение leak-check)
- **`tools/leak-check.py --history`: 109,6 с → 3,88 с (≈28×) на полной истории
  AppArbiter.** Профилирование показало: 1,56 млн строк проверялись построчно
  (93% времени — `check_line` с regex), а 2412 blob'ов читались отдельным процессом
  `git cat-file` (12,7 с).
- **Что сделано:** один `git cat-file --batch` вместо подпроцесса на blob; кэш
  `check_line` по строке (в истории 1,56 млн строк, уникальных — 29,7 тыс.);
  быстрые префильтры (ASCII-нормализация, суффиксный поиск в allowlist, проверка
  доменов только при точке, маркеры токенов, один regex слов, убрано замыкание
  `add` на каждую строку).
- **Совместимость:** вывод совпал со старой версией на 29 696 уникальных и
  синтетических строках (0 различий); `--self-test`, `--staged`, `--tracked`,
  `--history` проверены, синтетический репозиторий находит утечку в теге, старом
  blob'е и staged-файле. Pre-push hook теперь проходит за ~4 с вместо ~1–2 мин.
- **Проверки:** `docs-test` 351/351, `leak-check --self-test` ok,
  `openspec validate --all --strict` 9/9, `openspec-check.py` — 0/0.

### Изменено (macOS Gate: установщик — каталог, выбор и диалоги)
- **Вывод установщика macOS соответствует поиску.** Вместо «Ищу рабочее ПО…» печатается
  «Ищу программы в /Applications и ~/Applications:» и два списка: рабочее ПО
  (CryptoPro NGate, IVA Connect, Onyx) и личный VPN (Happ, INCY, Pepper VPN, HitVPN).
- **Находятся все совпадения по имени бандла, а не первое.** Если найдено несколько
  `.app` (например, Happ в `/Applications` и `~/Applications`), выводится нумерованный
  список путей и отдельный вопрос, какое приложение обернуть (`0` — пропустить,
  Enter — первое, неверный номер переспрашивается); выбранный путь пишется в конфиг.
- **Каталог macOS-установщика:** рабочее ПО дополнено Onyx; добавлены личные VPN
  Pepper VPN (`pepper`) и HitVPN (`hitvpn`) — как Happ/INCY, с вопросом про сторож
  рабочего VPN. Оба ставятся из Mac App Store в `/Applications`; поиск — подстрока
  имени бандла без учёта регистра.
- **Диалоговый ярлык для любой программы.** После обхода каталога установщик
  спрашивает «Создать ярлык для другой программы? [y/N]»: список `.app` из каталогов
  поиска или ручной ввод пути (с кавычками и экранированием пробелов при перетаскивании
  из Finder), тип проверки (страна RU / сторож рабочего VPN / без проверок), место
  размещения, id по правилам `--app`. Флаги `--app`/`--guard-*` остаются для агента.
- **Путь приложения в `launchers.conf` сохраняется как задан** (`gate_abs_path`):
  `cd … && pwd` на macOS заменял `/var/…` на физический `/private/var/…`, и путь
  в конфиге расходился с переданным в `--app` или выбранным в диалоге.
- **Проверки:** `macos/tests/install-test.sh` 99 → 131 (списки в выводе, несколько
  совпадений, Onyx/Pepper VPN/HitVPN, диалог любой программы и ручной путь);
  `gate-test.sh` 170, `check-cli-test.sh` 61, `check-sh.sh` — чисто.

### OpenSpec
- `public-repo-hygiene`: ADDED «History leak scan is batched and memoized»
  (2 сценария); дельта `fast-history-leak-check` заархивирована.
- `macos-gate`: MODIFIED «Work app discovery», ADDED «Interactive arbitrary app wrapper»;
  дельта `macos-installer-catalog-dialogs` заархивирована.

## [1.20.86] — 2026-12-16

### Исправлено (защита процессов служб, фидбек 16.12)
- **Процессы Windows-служб (Session 0) больше не убиваются монитором.**
  В `ProcessGuard` добавлены `IsServiceSession(pid)` (`Process.SessionId == 0`) и
  `NoteServiceProcess`; процессы служб пропускаются в `OnProcessStart`,
  `HandlePersonal`, `KillNewcomer`, `KillAndWarn`, `KillFirstAmbiguous` и
  `CheckInitialState`, а `PersonalRunning`, `WorkRunning` и `IsRunning` не считают
  их запущенными GUI-клиентами. В `monitor.log` один раз на имя пишется
  `service-process: пропуск '<имя>' (pid=…) — процесс службы (Session 0), им управляет ServiceManager`.
  Это исключает цикл «конфликт → taskkill процесса службы → SCM recovery →
  рестарт службы через минуту → ошибка/статистика» для всех служб, включая
  случаи, когда имя процесса службы совпадает с именем GUI (`wireguard`,
  `v2rayA`, `netbird`, `freelan`).
- **Каталог:** `ivpn-service` помечен `serviceOnly: true` (теперь 6 serviceOnly-матчеров:
  `happd`, `ivpn-service`, `tailscaled`, `mullvad-gui`, `mullvad-daemon`,
  `zerotier-one_x64`); встроенный fallback-каталог синхронизирован.
- **Основной функционал сохранён:** конфликты GUI-программ по-прежнему разрешаются
  закрытием новичка с окном/статистикой; `ServiceManager` запускает и останавливает
  парные службы только через `ServiceController` (`Start`/`Stop`, `StopDelay` 2 с).
- Документация: `docs/ARCHITECTURE.md`, `docs/VPN_CLIENT_CATALOG.md`,
  `USER_INSTRUCTIONS.md`; OpenSpec `process-conflict-guard` — ADDED «Service process
  sessions are never killed», MODIFIED «Service-only processes excluded from matcher specs».
- **Проверки:** `docs-test` 349/349 (+6), `monitor-guard-test` 74 ok (+9),
  `service-policy-test` 178 ok (+3); `validate --all --strict` 9/9,
  `openspec-check.py` — 0 ошибок/0 предупреждений, `pendingCount: 0`.

### OpenSpec
- `process-conflict-guard`: ADDED «Service process sessions are never killed» (3 сценария),
  MODIFIED «Service-only processes excluded from matcher specs» (IVPN `ivpn-service`);
  дельта `service-session-guard` заархивирована.

## [1.20.85] — 2026-12-16

### Исправлено (фидбек после проверки на Windows, 16.12.2026)
- **Окно перевода служб в «Вручную».** Легенда под списком служб теперь занимает две
  строки (`Size 496×36`), окно выше на 42 px — текст больше не обрезается.
- **Документация в папке программы.** `Copy-Documentation` копирует `QUICKSTART.md`
  (или `docs/QUICKSTART.md` при запуске из репозитория), `LICENSE` и файлы `docs/`
  в `C:\ProgramData\AppArbiter` при `Install` и `Update`.
- **Меню трея.** «Открыть папку лога» → **«Открыть папку программы»** (логи, config,
  QUICKSTART.md, docs\, LICENSE); над «О программе» добавлен пункт **«Открыть QUICKSTART.md»**.
- **«Статус приложений».** Окно разбито на разделы **«Рабочее ПО»**, **«Личное ПО»**,
  «Наблюдаемые по learned-правилам», «Прочее наблюдаемое ПО»; группа берётся из
  `groups`/`defaultGroup`, `serviceOnly`-процессы скрыты.
- **Happ/happd.** `happd` в каталоге помечен `serviceOnly: true` (как демоны служб
  Tailscale/Mullvad/ZeroTier): монитор больше не пытается убить процесс `HappService`
  через `taskkill`, не пишет `ERROR: could not kill 'happd'` и не добавляет лишние
  строки в `stats.log` каждую минуту; службой управляет только `ServiceManager`.
  Встроенный fallback-каталог обновлён (5 serviceOnly-матчеров).
- **Конструктор ярлыков.** Без галки «Проверять страну» выпадающий список страны,
  подпись ISO и радиокнопки «должна быть / должна быть НЕ» неактивны.
- **QUICKSTART.md.** Добавлен раздел «Документация в папке программы» (QUICKSTART.md,
  LICENSE и подпапка docs\ с подробными документами) и новые пункты меню трея.
- **«О программе».** Добавлены автор `Emvylton` и лицензия MIT (со ссылкой на файл
  `LICENSE` в папке программы), путь к папке данных упоминает QUICKSTART.md и docs\.
- **Документация синхронизирована:** `USER_INSTRUCTIONS.md`, `docs/QUICKSTART.md`,
  `docs/AGENT-GUIDE.md`, `docs/ARCHITECTURE.md`, `docs/VPN_CLIENT_CATALOG.md`.
- **Проверки:** `docs-test` 343/343 (+12), `tray-test` 105 ok, `launcher-guard-test`
  151 ok, `install-flow-test` 111 ok; OpenSpec `validate --all --strict` 9/9,
  `openspec-check.py` — 0 ошибок/0 предупреждений, `pendingCount: 0`.

### OpenSpec
- `tray-ui`: ADDED «Status window groups processes by side», «Tray menu opens program
  folder and quickstart»; `install-and-startup`: ADDED «Installer copies documentation»,
  «Service startup hint is fully visible», MODIFIED «About dialog and contacts»;
  `process-conflict-guard`: MODIFIED «Kill the newcomer», «Service-only processes
  excluded from matcher specs»; `geo-launcher`: ADDED «Shortcut builder country
  controls follow checkbox»; `public-repo-hygiene`: ADDED «Feedback docs stay in sync».
  Дельта `feedback-2026-12-16` заархивирована.

## [1.20.84] — 2026-12-16

### Документация (находка 66)
- **Восстановлены архивы OpenSpec за 1.10–1.20.** Заархивированы шесть оставшихся
  витков, дельты слиты в `openspec/specs/`:
  - `custom-clients` — `client-configuration` («Custom client definitions»), `tray-ui`
    («Active process names resolution»);
  - `config-editor` (помечен `superseded_by: configurator-redesign`) —
    `client-configuration` (редактор, `-Validate`, атомарная запись), `logging-and-stats`
    (`editor.log`), `install-and-startup`, `tray-ui` (пункт меню);
  - `configurator-redesign` — `client-configuration` («Program list by group»,
    «Custom program with services», «Catalog picker», «Program conflict check»,
    «Config schema 2», MODIFIED «Config editor process» с вкладками «Личное ПО»/
    «Рабочее ПО»/«Службы» и `$DataDir\editor.log`), `process-conflict-guard`
    («Service ownership»);
  - `launcher-check-methods` — `geo-launcher` («Country direction», «Host availability
    check» + сценарий «unknown + провал хоста + block»);
  - `macos-gate` — новая спека `macos-gate` (Purpose, 13 требований: 15 полей
    `launchers.conf`, слияние по id, `--guard-*`, полные имена стран, `expect=down`,
    обёртки, логи, установка/удаление; дубль секции ADDED убран);
  - `shortcut-builder` — `geo-launcher` («Shortcut builder», `launchers.json` v3,
    `source: "ctor"`, `onFail`; задача 4.1 закрыта как реализованная в `macos-gate`).
- **`docs/ARCHITECTURE.md`:** запись о заморозке спек в 1.10–1.20 и восстановлении
  архивов задним числом (до этого нормативным были код + CHANGELOG).
- **Проверки:** `openspec validate --all --strict` — 9/9, `openspec-check.py` — 0 ошибок
  и 0 предупреждений, `release-check.py --fail-on-pending` — `pendingCount: 0` (код 0),
  `openspec list` пуст; `docs-test` 325 → 331.

### OpenSpec
- `public-repo-hygiene`: ADDED «OpenSpec changes are archived before release»
  (2 сценария); дельта `openspec-pending-gate` заархивирована.

## [1.20.83] — 2026-12-16

### Исправлено (находка 24)
- **`README.md` — состав поставки совпадает со сборщиком.** Перечни Windows (18 файлов)
  и macOS (10 файлов) приведены к `LAYOUT`/`MACOS_LAYOUT` (включая `AppArbiterShortcuts.ps1`,
  `INSTALL.cmd`, `QUICKSTART.md` в корне, `LICENSE`, `docs/*` и `TESTING.md` в macOS-архиве);
  вкладки редактора — «Личное ПО»/«Рабочее ПО»/«Службы»; устаревшие «94 проверки» убраны.
- **Манифест для агентов.** `docs/agent-manifest.json` локализуется при сборке
  (`localize_manifest`), пути `docs` существуют внутри zip и tar.gz; `build-dist-test.py`
  проверяет оба архива.
- **`AGENTS.md`.** Девять корневых `.ps1` (добавлены `AppArbiter.Acl.ps1`,
  `AppArbiterConfig.ps1`, `AppArbiterShortcuts.ps1`) и строки в таблице «Что где менять»;
  версия Windows — в пяти файлах; macOS-харнессы без устаревшего числа.
- **`CHANGELOG.md`.** Раздел 1.19.3 заполнен по коммиту `7d06ac1` (актуализация
  `docs/TESTING-macOS.md`, подсказка Gate при провале `expect=down`).
- **macOS и шаблон issue.** `macos/USER_INSTRUCTIONS.md` больше не предлагает команды
  `sh macos/tests/…` (в архиве тестов нет); `macos/AGENT-GUIDE.md` — фактический формат
  `host=tcp:corp.local:443:down`; `bug_report.yml` — версия macOS через `grep G_VERSION`
  (трея и меню «О программе» на macOS нет).
- **Проверки.** `docs-test` 316 → 325.

### OpenSpec
- `public-repo-hygiene`: ADDED «Distribution layout and docs stay in sync» (3 сценария);
  дельта `distribution-docs-sync` заархивирована.

## [1.20.82] — 2026-12-16

### Исправлено (находка 23)
- **`docs/ARCHITECTURE.md` актуализирован по коду 1.20.x.** Убраны устаревшие
  описания: «дебаунс 2 секунды» (фактически дедупликация окон по PID,
  `_reportInProgress`), `schemaVersion: 1` (схема v2), вкладки «Программы»/«Группы»
  (фактически «Личное ПО»/«Рабочее ПО»/«Службы»), запуск редактора со скрытой
  консолью (сейчас `-STA` без `-WindowStyle Hidden`), `WScript.Shell.Popup`,
  несуществующие строки `monitor.log` (таблица §7.1 переписана по фактическим
  `ProcessGuard.Log`), «Modify на папку» и копирование 3 файлов (единая схема ACL
  `AppArbiter.Acl.ps1`, пять защищённых скриптов), «добавить программу нельзя вообще»
  и «дизайн, не реализовано» (`customClients` и редактор реализованы), старые числа
  проверок и `macos-latest` (теперь `macos-15-intel`).
- **Факты по коду.** Стартовая проверка закрывает все обнаруженные личные процессы;
  `stats.log` — `yyyy-MM-dd HH:mm:ss  <victim>`, ≈0,95 МБ в год; дефолтный набор:
  установщик — рабочая четвёрка + Happ, fallback монитора — +FlClash, v2rayN;
  `StartupGraceSec` — стартовый grace, `StopDelay` (2 с) — отдельная пауза;
  `launcher.log`/меню трея дополнены «Конструктором ярлыков…» и «О программе»;
  сценарий Happ → NGate исправлен; `editor.log` в `$DataDir`.
- **Проверки.** `docs-test` 316/316 (+10 семантических проверок ARCHITECTURE).

### OpenSpec
- `public-repo-hygiene`: ADDED «Architecture document matches code» (2 сценария);
  дельта `architecture-actual-1-20` заархивирована.

## [1.20.81] — 2026-12-16

### Исправлено (находка 22)
- **`USER_INSTRUCTIONS.md` приведён к фактическому поведению.** Исправлены советы,
  ведущие к неверным действиям: удаление папки данных — через `-Action Uninstall`
  (а не `Remove-Item` при `Deny` для `Users`); `groups[].members` содержит id клиентов,
  а не службы; примеры логов — реальные строки `service: … exited, will stop …` /
  `service: … stopped`; по умолчанию установщик ставит рабочую четвёрку и Happ.
- **UI и конфигурация.** Вкладки редактора — «Личное ПО», «Рабочее ПО», «Службы»
  (без галочки «наблюдать»); меню трея включает «Редактор конфигурации…»,
  «Конструктор ярлыков…», «О программе»; `onFail = block` — блок с OK без кнопки «Да»;
  список ярлыков — каталог ∩ найденные exe; описаны конструктор и `launchers.json` v3.
- **Форматы и оценки.** `stats.log` — `yyyy-MM-dd HH:mm:ss  <victim>` (≈ 26 байт/строка,
  ≈ 0,95 МБ в год вместо «40 КБ»); строка запуска — `AppArbiter <версия> started (…)`
  без `v`; версия хранится в пяти файлах (добавлен `AppArbiterShortcuts.ps1`);
  защищены пять скриптов + каталог и лаунчер.
- **История и ссылки.** Раздел «Что нового» (1.13–1.20) убран из руководства
  (история — в CHANGELOG); убраны dev-ссылки `openspec/`, `tools/`, `macos/tests/`;
  `docs/VPN_CLIENT_CATALOG.md` — пометка «(не тестировался)»; в `docs/QUICKSTART.md`
  и руководстве убрана ссылка на `macos/QUICKSTART.md` (само-ссылка в Windows-архиве).
- **Сборка.** `build-dist.py`: `fix_links` больше не переписывает ссылку на сам файл;
  `build-dist-test.py` 29 → 30 (нет само-ссылок в архиве).
- **Проверки.** `docs-test` 290 → 306 (меню трея, вкладки, форматы логов, отсутствие
  dev-ссылок и старых советов).

### OpenSpec
- `public-repo-hygiene`: ADDED «User instructions match shipped behavior» (3 сценария);
  дельта `user-guide-factual-accuracy` заархивирована.

## [1.20.80] — 2026-12-16

### Исправлено (находка 69)
- **`INSTALL.cmd` — путь с апострофом.** `HERE_Q` и `SELF_Q` удваивают `'`
  (`%HERE:'=''%`, `%SELF:'=''%`); `Start-Process` для UAC и `Unblock-File` получают
  экранированные пути — установка из `C:\Users\O'Neil\…` больше не рвёт команду.
- **Проверка PowerShell.** До `fltmc` выполняется `where powershell >nul 2>&1`;
  без PowerShell выводится «PowerShell не найден. Установка невозможна.» и код 1,
  а не 9009 с неверным текстом «Запуск отменён».
- **`setlocal EnableExtensions DisableDelayedExpansion`** — `!` в путях безопасен.
- **Обёртки `Install-AppArbiter.ps1` / `Install-Tray.ps1`** возвращают код
  внутреннего установщика (`exit $LASTEXITCODE`); двойной BOM снят (один UTF-8 BOM).
- Тесты: `install-flow-test` 104 → 111, `docs-test` 288 → 290.

### OpenSpec
- `install-and-startup`: ADDED «Installer batch entry handles quotes and missing
  PowerShell» (3 сценария); дельта `installer-cmd-entry-safety` заархивирована.

## [1.20.79] — 2026-12-16

### Исправлено (находка 68)
- **Трей — локальный мутекс.** `Local\AppArbiterTray_v1` вместо `Global\…`:
  при быстром переключении пользователей трей второго вошедшего больше не выходит
  молча. Мутекс монитора остаётся `Global\AppArbiterMonitor_v1` (контракт обновлён
  в `docs/ARCHITECTURE.md`, `AGENTS.md`, `openspec/specs/tray-ui`).
- **Ошибки `Start-Process` в трее видны.** Все вызовы получили `-ErrorAction Stop`,
  отказ (UAC, нет notepad/explorer) пишется в `tray.log` и показывается MessageBox;
  `Show-About` больше не имеет недостижимого `catch`.
- **Редактор конфигурации.** `editor.log` пишется в `$DataDir` (рядом с `config.json`,
  а не в `%ProgramData%`), `trap` и лог ставятся до загрузки WinForms — ошибка запуска
  вне Windows попадает в лог. Пустой `clientOverrides.<id>` при «Не менять» уже
  удаляется.
- **Каталог клиентов.** `hiddify` `confidence: varies` (в таблице ✅/⚠️);
  в документе служба AmneziaVPN исправлена на `AmneziaVPN-service`.
- **Демоны служб больше не гасятся.** `tailscaled`, `mullvad-gui`, `mullvad-daemon`,
  `zerotier-one_x64` помечены `serviceOnly: true` и исключены из `PersonalNames`/
  `MatcherSpecs`; службы клиентов (`Tailscale`, `MullvadVPN`, `ZeroTierOneService`)
  остаются в `ServiceNames` под `ServiceManager`.
- **Мёртвый код убран.** `$MaxLogBytes` (C# использует 1 МБ) и недостижимые ветки
  legacy `StartupGraceSec` в мониторе и установщике.
- Тесты: `docs-test` 288/288, `tray-test` 94 ok, `service-policy-test` 175 ok,
  `config-editor-test` 273 ok; остальные харнессы и `build-dist-test.py` зелёные.

### OpenSpec
- `tray-ui`: MODIFIED «Tray single instance» (Local-мутекс);
  `process-conflict-guard`: ADDED «Service-only processes excluded from matcher specs»;
  `public-repo-hygiene`: ADDED «Catalog matches reference table»;
  дельта `cleanup-finding-68` заархивирована.

## [1.20.78] — 2026-12-16

### Исправлено (находка 67)
- **Байткод Python больше не отслеживается в git.** В репозитории лежал
  `tools/__pycache__/bump-version.cpython-314.pyc`, а `.gitignore` не содержал
  правил Python — `git add -A` добавлял новый байткод.
- `.gitignore`: `__pycache__/`, `*.pyc`; файл удалён из индекса.
- `docs.yml`: шаг «Нет байткода Python в git» — `git ls-files | grep -E
  '__pycache__|\.pyc$'` и `git check-ignore -q tools/__pycache__/probe.pyc`.
- `docs-test` 280 → 282 (`.gitignore` и CI-шаг).

### OpenSpec
- `public-repo-hygiene`: ADDED «Git ignores Python bytecode» (2 сценария);
  дельта `gitignore-python-bytecode` заархивирована.

### Проверки
- `git ls-files | grep -E '__pycache__|\.pyc$'` пусто; `git check-ignore`
  подтверждает игнорирование; docs-test — 282/282.

## [1.20.77] — 2026-12-16

### Исправлено (находка 64)
- **CI проверяет дистрибутив и все Windows-харнессы на push/PR.**
  `docs.yml` теперь запускает `build-dist.py` (Windows и macOS вне репозитория)
  с проверкой `broken links: NONE`, `.ps1 без BOM: NONE`, `macOS .sh без +x: NONE`,
  а также `gate-test.ps1`, `config-editor-test.ps1`, `service-policy-test.ps1`,
  `monitor-guard-test.ps1` — раньше они были зелёными только локально.
- `tools/build-dist.py`: `localize_manifest` приводит пути `docs` в
  `agent-manifest.json` к раскладке каждого архива (лишние для платформы ключи
  убираются), поэтому пути манифеста внутри архива существуют.
- `tools/build-dist-test.py` 20 → 29: реальная сборка Windows+macOS, состав
  архивов по LAYOUT/MACOS_LAYOUT, пути `docs` манифеста внутри zip/tar.
- Actions запинены по SHA (checkout v4.4.0, setup-node v4.4.0, setup-python
  v5.6.0), PSScriptAnalyzer — `-RequiredVersion 1.25.0`; сбои smoke и linux-джобы
  `macos.yml` дают `::error::`-аннотации; `gate-test.ps1` использует
  `[System.IO.Path]::GetTempPath()` вместо `$env:TEMP`.
- `docs-test` 270 → 280.

### OpenSpec
- `install-and-startup`: ADDED «CI validates distribution and Windows harnesses»
  (4 сценария); дельта `ci-dist-and-harnesses` заархивирована.

### Проверки
- `tools/build-dist-test.py` — 29 ok; `docs-test` — 280/280; все PowerShell- и
  macOS-харнессы зелёные; `check-ps.ps1` и `check-sh.sh` — 0 находок.

## [1.20.76] — 2026-12-16

### Исправлено (находка 63)
- **macOS: установщик и удаление понимают `APPARBITER_CONF`.** Раньше они брали
  только `$G_DATA_DIR/launchers.conf`, хотя `AppArbiterGate.sh` и
  `set-AppArbiterGateCheck.sh` используют `APPARBITER_CONF`: агент/харнесс получал
  конфиг в другом месте.
- `install-AppArbiterGate.sh`: `G_CONF="${APPARBITER_CONF:-$G_DATA_DIR/launchers.conf}"`,
  каталог для `G_CONF` создаётся при необходимости.
- `uninstall-AppArbiterGate.sh`: тот же `G_CONF` с `APPARBITER_CONF`.
- `macos/tests/install-test.sh` 94 → 99: установка с `APPARBITER_CONF` пишет запись
  в указанный файл; удаление с `APPARBITER_CONF` удаляет только его, основной
  конфиг цел; `docs-test` 269 → 270.

### OpenSpec
- `geo-launcher`: ADDED «macOS scripts honor APPARBITER_CONF» (2 сценария); дельта
  `macos-installer-apparbiter-conf` заархивирована.

### Проверки
- `sh macos/tests/install-test.sh` — 99 PASS; `gate-test.sh` — 170 PASS;
  `check-cli-test.sh` — 61 PASS; `sh tools/check-sh.sh` — 0 находок.

## [1.20.75] — 2026-12-16

### Исправлено (находка 62)
- **macOS: запасной запуск идёт по пути из конфига, а не по имени.** Если
  `open -b <bundle id>` не сработал, Gate открывал `open -a <basename>` через
  LaunchServices и мог запустить другую копию приложения.
- `AppArbiterGate.sh`: `gate_launch` — `open -b <id>` → `open <путь>` →
  `open -a <имя>` (имя только третьим уровнем).
- `macos/tests/gate-test.sh` 166 → 170: заглушка `open` падает на `-b` и на пути;
  проверяется порядок: `-b`, затем путь, затем имя; `docs-test` 268 → 269.

### OpenSpec
- `geo-launcher`: ADDED «macOS launch fallback by config path» (2 сценария);
  дельта `macos-launch-fallback-path` заархивирована.

### Проверки
- `sh macos/tests/gate-test.sh` — 170 PASS; `sh tools/check-sh.sh` — 0 находок.

## [1.20.74] — 2026-12-16

### Исправлено (находка 61)
- **macOS: мусорный порт/таймаут сторожа больше не даёт fail-open.**
  `--host-port abc` сохранялся как есть, `nc` падал → `down` → сторож при
  `expect=down` считал проверку пройденной и запускал личный VPN.
- `set-AppArbiterGateCheck.sh`: `--host-port` 1..65535, `--host-timeout` 1..30
  (целое), иначе код 2 и конфиг не меняется.
- `install-AppArbiterGate.sh`: `--guard-port` и интерактивный порт — 1..65535,
  иначе код 2.
- `AppArbiterGate.sh`: недопустимые port/timeout из старого конфига заменяются
  на 443/3 при чтении.
- Тесты: check-cli-test 47 → 61, install-test 86 → 94, gate-test 163 → 166;
  `docs-test` 267 → 268.

### OpenSpec
- `geo-launcher`: ADDED «macOS port and timeout validation» (3 сценария); дельта
  `macos-port-timeout-validation` заархивирована.

### Проверки
- `sh macos/tests/check-cli-test.sh` — 61 PASS; `install-test.sh` — 94 PASS;
  `gate-test.sh` — 166 PASS; `sh tools/check-sh.sh` — 0 находок.

## [1.20.73] — 2026-12-16

### Исправлено (находка 60)
- **macOS: показ legacy-записи больше не обещает `onFail=block`.** Для записи из
  4 полей `set-AppArbiterGateCheck.sh show` печатал `onFail=block`, хотя Gate и
  `apply_one` применяют `warn`.
- `set-AppArbiterGateCheck.sh`: умолчание `onFail` в `show_one` — `warn`.
- `macos/tests/check-cli-test.sh` 45 → 47: legacy-запись показывает `onFail=warn`
  и не печатает `onFail=block`; `docs-test` 266 → 267.

### OpenSpec
- `geo-launcher`: ADDED «Show legacy onFail as warn» (сценарий); дельта
  `macos-show-legacy-onfail` заархивирована.

### Проверки
- `sh macos/tests/check-cli-test.sh` — 47 PASS; `sh tools/check-sh.sh` — 0 находок.

## [1.20.72] — 2026-12-16

### Исправлено (находка 59)
- **`set-AppArbiterGateCheck.sh --help` работает до установки.** Раньше
  `conf_read_all` вызывался до разбора аргументов: без конфига справка падала с
  «Не найден конфиг лаунчеров» и кодом 1.
- `set-AppArbiterGateCheck.sh`: `-h/--help` обрабатывается до `conf_read_all`;
  `usage()` печатает только ведущие строки-комментарии (до первой не `#`), без
  строк кода `G_DATA_DIR=`/`G_CONF=`; код 0.
- `macos/tests/check-cli-test.sh` 37 → 45: `--help`/`-h` без конфига и с ним —
  код 0, «Использование», нет строк кода; `docs-test` 265 → 266.

### OpenSpec
- `geo-launcher`: ADDED «set-AppArbiterGateCheck help before config» (2 сценария);
  дельта `macos-set-check-help` заархивирована.

### Проверки
- `sh macos/tests/check-cli-test.sh` — 45 PASS; `sh tools/check-sh.sh` — 0 находок.

## [1.20.71] — 2026-12-16

### Исправлено (находка 58)
- **macOS: поля `launchers.conf` проверяются на `|` и перевод строки.**
  `--guard-host 'a|b'` или имя приложения с `|` давали строку из 16 полей, колонки
  сдвигались, и Gate читал мусор как валидную запись.
- `macos/install-AppArbiterGate.sh`: `gate_bad_field` (символ `|`, `\n`, `\r`);
  проверка `--app`, `--guard-host/-port/-url`, интерактивных хоста/URL/порта и
  финальная проверка полей в `gate_make_wrapper` — код 2, конфиг не меняется.
- `macos/set-AppArbiterGateCheck.sh`: `fail_field` для `--host-name`,
  `--host-port`, `--host-url`, `--host-timeout` — код 2 без изменения конфига.
- `macos/AppArbiterGate.sh`: запись с числом полей > 15 или < 4 пропускается,
  в `launcher.log` — предупреждение с id и «вместо 15»; записи из 4–15 полей
  читаются как раньше.
- Тесты: install-test 78 → 86, check-cli-test 30 → 37, gate-test 161 → 163;
  `docs-test` 264 → 265.

### OpenSpec
- `geo-launcher`: ADDED «macOS launchers.conf field validation» (3 сценария);
  дельта `macos-conf-field-validation` заархивирована.

### Проверки
- `sh macos/tests/install-test.sh` — 86 PASS; `check-cli-test.sh` — 37 PASS;
  `gate-test.sh` — 163 PASS; `sh tools/check-sh.sh` — 0 находок.

## [1.20.70] — 2026-12-16

### Исправлено (находка 57)
- **macOS: имя приложения с `&` или `<` больше не ломает `Info.plist`.** Имя
  обёртки подставлялось в XML как есть: «Tom & Jerry.app» давал невалидный plist
  (`ExpatError`), LaunchServices такой бандл не запускал.
- `macos/install-AppArbiterGate.sh`: `gate_xml_escape` (`&`, `<`, `>`, `"`, `'`);
  `CFBundleName`/`CFBundleDisplayName` пишутся через `_w_xml`, идентификатор — через
  `_w_bid_xml`.
- `macos/tests/install-test.sh` 72 → 78: «Tom & Jerry.app» и «A <B> & C.app» —
  сущности в plist, валидность и точное исходное имя через `plistlib`;
  `docs-test` 263 → 264.

### OpenSpec
- `geo-launcher`: ADDED «macOS Info.plist XML escaping» (2 сценария); дельта
  `macos-plist-xml-escape` заархивирована.

### Проверки
- `sh macos/tests/install-test.sh` — 78 PASS, 0 FAIL; `sh tools/check-sh.sh` —
  0 находок; `tools/docs-test.ps1` — 264/264.

## [1.20.69] — 2026-12-16

### Исправлено (находка 44)
- **Мелочи установщика:** убран неиспользуемый параметр `-Gui` (и из
  `docs/AGENT-GUIDE.md`, и из `param()`); `-Action Install -Components …` без
  `-Silent`/`-Clients` больше не открывает знакомство и выбор состава и не
  перезаписывает явный `-Components` (`Test-InteractiveInstall`: интерактив только
  без всех трёх параметров).
- `Assert-Admin 'Install'` уже вызывался до диалогов — добавлены проверки порядка
  в трассировке; `$DataDir` и `$InstallLogFile` инициализируются внутри `try`,
  при пустом `$env:ProgramData` (кроме `-Install -TrayOnly`) — понятная ошибка
  вместо неформатированного исключения `Join-Path`.
- Шапка: `Validate` в списке действий, админ нужен для Install/Uninstall/Update/
  Configure; в `Show-Menu` добавлен пункт `[6] Validate`.
- `tools/install-flow-test.ps1` 96 → 104; `docs-test` 259 → 263.

### OpenSpec
- `install-and-startup`: ADDED «Setup parameters and safe path initialization»
  (4 сценария); дельта `setup-params-and-paths-cleanup` заархивирована.

### Проверки
- `tools/install-flow-test.ps1` — 104 ok, 0 FAIL; остальные харнессы зелёные,
  `check-ps.ps1` — 0 находок.

## [1.20.68] — 2026-12-16

### Исправлено (находка 43)
- **`-Action Update` на чистой машине больше не изображает частичную
  установку.** `Get-InstalledComponents` при отсутствии и задачи сторожа, и папки
  `launchers` возвращал `all`; Update копировал файлы, регистрировал задачу и
  запускал монитор с дефолтным `config.json`, печатая ложное «config.json сохранён».
- `AppArbiterSetup.ps1`: `Get-InstalledComponents` различает `none`, `guard`,
  `launcher`, `all`; `Invoke-Update` на `none` бросает
  `AppArbiter не установлен — выполните -Action Install.` (верхний `catch` —
  ошибка и код 1) до `Show-Title`, `Assert-Admin` и любых изменений.
- `docs/AGENT-GUIDE.md`, `docs/agent-manifest.json` (строка в verification).
- `tools/install-flow-test.ps1` 89 → 96: четыре состояния установки; отказ Update
  без запроса прав и без ложной строки про `config.json`; `docs-test` 257 → 259.

### OpenSpec
- `install-and-startup`: ADDED «Update refuses on clean machine» (3 сценария);
  дельта `update-refuses-clean-machine` заархивирована.

### Проверки
- `tools/install-flow-test.ps1` — 96 ok, 0 FAIL; остальные харнессы зелёные,
  `check-ps.ps1` — 0 находок.

## [1.20.67] — 2026-12-16

### Исправлено (находка 06)
- **`tools/build-dist.py` больше не удаляет `--out` без проверок.** Раньше
  `shutil.rmtree(out)` выполнялся до любых проверок: `--out .` удалял репозиторий
  вместе с `.git` и самим скриптом, опечатка с путём к родителю или общей папке
  VirtualBox приводила к безвозвратной потере данных.
- `tools/build-dist.py`: `check_out_path` отказывает для корня ФС, домашнего
  каталога и его предков, репозитория, пути внутри репозитория или его предка,
  точки монтирования. Существующий каталог пересоздаётся только при маркере
  `.apparbiter-dist` (или `--force`). Сборка Win/macOS идёт во временный соседний
  каталог с атомарной заменой после успеха; при сбое временный удаляется, прежний
  каталог не тронут; маркер не входит в zip/tar.
- `tools/build-dist-test.py` (20 проверок) и шаг в `.github/workflows/docs.yml`;
  `docs-test` 254 → 257 (тест, шаг CI, маркер).

### OpenSpec
- `install-and-startup`: ADDED «Distribution builder refuses dangerous output paths»
  (4 сценария); дельта `build-dist-path-safety` заархивирована.

### Проверки
- `python3 tools/build-dist-test.py` — 20 ok, 0 FAIL: `--out .`, внутри
  репозитория и предок репозитория — отказ без изменений файлов; чужой каталог —
  отказ; маркер создаётся и не попадает в zip; пересборка помеченного каталога;
  `--force`; `--macos-out` чужой каталог; сбой сборки оставляет прежний каталог
  и не оставляет временный. Обычная сборка 1.20.67 проходит.

## [1.20.66] — 2026-12-16

### Исправлено (находка 17)
- **`AppArbiterShortcuts.ps1 -Validate` теперь действительно проверяет
  `launchers.json`.** Раньше режим печатал записи и всегда выходил с кодом 0:
  дубли `id`, пустой `exePath`, неверные `method`/`expect`/код страны/порт/`locations`
  считались валидными, отсутствующий файл — «записей: 0», код 0.
- `AppArbiterShortcuts.ps1`: функция `Test-LaunchersIssues($Path)` — проверяет
  пустые `id`/`label`/`exePath`, дубли `id`, `check.type` ∈ {none,country,host},
  `country.mode`/`code` и старый `allow` (ISO 3166-1 alpha-2), `host.method`/`host`/
  `expect`, `host.port` 1..65535, `host.timeoutSec` 1..30, `onFail`, `locations`
  ⊆ {desktop,startmenu}; отсутствующий exe — предупреждение, файл/JSON — ошибка.
  `-Validate` печатает записи и замечания, ошибки дублирует в stderr и
  `shortcuts.log`, выходит 1 при ошибках и 0 без них. Комментарий шапки — «версии
  1–3».
- `docs/agent-manifest.json`: `platforms.windows.shortcutsValidate` с командой и
  кодами 0/1, строка в `verification.windows`; `docs/AGENT-GUIDE.md` (команда и
  проверки), `docs/ARCHITECTURE.md`.

### OpenSpec
- `geo-launcher`: ADDED «Shortcut builder validates launchers.json» (5 сценариев);
  дельта `shortcuts-validate-checks` заархивирована.

### Проверки
- `tools/launcher-guard-test.ps1` 135 → 149: валидный v3 — 0 замечаний; дубль id,
  port 70000, timeoutSec 99, method ftp, code RUS, onFail maybe, locations
  downloads, пустые exePath/id, check.type bogus, отсутствующий файл и битый JSON
  — ошибки; несуществующий exe — только предупреждение. `docs-test` 248 → 254
  (манифест `shortcutsValidate`, AGENT-GUIDE, `Test-LaunchersIssues`, ARCHITECTURE).

## [1.20.65] — 2026-12-16

### Исправлено (находка 16)
- **Конструктор ярлыков больше не падает молча на битом `launchers.json`.**
  После скрытия консоли файл читался без `try`/`trap`: битый JSON или ошибка
  разбора завершали процесс без окна и без строки в `shortcuts.log`.
- `AppArbiterShortcuts.ps1`: `trap` в начале файла (строка в `shortcuts.log`,
  попытка MessageBox, код 1); `Read-Launchers` при пустом файле или битом JSON
  бросает управляемую ошибку `launchers.json: …`; `-Validate` при ошибке чтения
  пишет в `shortcuts.log` и stderr, выходит с кодом 1; старт GUI (`Read-Launchers`
  + построение окна) обёрнут в `try/catch` — MessageBox «Не удалось прочитать
  launchers.json: …» (или «Ошибка запуска…»), запись в лог, код 1. Запись без
  `id` показывается в списке как «… (без id)».
- `docs/ARCHITECTURE.md`: поведение конструктора при ошибке чтения.

### OpenSpec
- `geo-launcher`: ADDED «Shortcut builder reports read errors» (5 сценариев);
  дельта `shortcuts-read-error-handling` заархивирована.

### Проверки
- `tools/launcher-guard-test.ps1` 133 → 135: битый JSON и пустой файл —
  управляемая ошибка `launchers.json: …`. `docs-test` 243 → 248: `trap`,
  `Read-Launchers` в `try`, MessageBox, метка «(без id)», ARCHITECTURE.

## [1.20.64] — 2026-12-16

### Исправлено (находка 14)
- **macOS: не-ASCII имена `.app` больше не схлопываются в id «app».** Для
  «Заметки.app» и «Сбербанк.app» слаг был пустым и заменялся на `app`; при слиянии
  конфига записи дедуплицировались по id, и обёртка «Сбербанк» запускала «Заметки».
- `macos/install-AppArbiterGate.sh`: `gate_hash8` (`md5 -q` на macOS, `md5sum` на
  Linux), `gate_app_id` (слаг; для пустого — `app-<8 hex md5(label)>`),
  `gate_id_taken` (занятость id другим путём в `.idmap` запуска и в
  `launchers.conf`). При коллизии слогов (`A B` / `A-B`) — суффикс `-<8 hex>` с
  предупреждением; неустранимая коллизия — код 2. `id` печатается в выводе.
- `macos/USER_INSTRUCTIONS.md`, `macos/AGENT-GUIDE.md`: правила id при `--app`.

### OpenSpec
- `geo-launcher`: ADDED «Unique ids for custom macOS app wrappers» (4 сценария);
  дельта `macos-unique-app-ids` заархивирована.

### Проверки
- `macos/tests/install-test.sh` 57 → 72: не-ASCII имена — разные id `app-xxxxxxxx`
  и свои пути/обёртки/runner; коллизия `A B` / `A-B` — разные id с хеш-суффиксом
  и предупреждением; ASCII-id (`notes`, `big-app`) не изменились. `docs-test`
  241 → 243; `sh tools/check-sh.sh` — 0 находок.

## [1.20.63] — 2026-12-16

### Исправлено (находка 51)
- **Конструктор ярлыков больше не падает на порте/таймауте вне диапазона.**
  `Read-Launchers` приводил `port`/`timeoutSec` через `[int]` без проверки: порт
  70000 ронял `Show-EntryCard` на `NumericUpDown.Value`, нечисловой порт ронял
  чтение целиком. `Test-LaunchersFile` диапазоны не проверял.
- `AppArbiterShortcuts.ps1`: `ConvertTo-RangeInt` — нечисловое/вне диапазона
  значение заменяется дефолтом с предупреждением в `shortcuts.log`; `port`
  1..65535 (иначе 443), `timeoutSec` 1..30 (иначе 3); карточка ограничивает порт
  перед присвоением `NumericUpDown.Value`.
- `AppArbiterSetup.ps1` — `Test-LaunchersFile`: `host.port` вне 1..65535 и
  `host.timeoutSec` вне 1..30 дают ошибку (`ok = false`).
- Сохранение `timeoutSec` существующей записи в карточке уже действует с 1.20.20
  (находка 56); теперь это покрыто тестом.
- `docs/ARCHITECTURE.md`, `USER_INSTRUCTIONS.md`: диапазоны и поведение валидатора.

### OpenSpec
- `geo-launcher`: ADDED «Launcher port and timeout ranges» (5 сценариев); дельта
  `range-validation-port-timeout` заархивирована.

### Проверки
- `tools/launcher-guard-test.ps1` 127 → 133: port 70000/нечисловой → 443,
  timeoutSec 99 → 3, валидные значения сохранены, предупреждение в логе, clamp в
  карточке. `tools/install-flow-test.ps1` 86 → 89: валидатор отклоняет 70000/99 и
  принимает границы 65535/30. `docs-test` 239 → 241.

## [1.20.62] — 2026-12-16

### Исправлено (находка 50)
- **Конструктор ярлыков больше не теряет неизвестные поля и записи без `id`.**
  `Save-Launchers` пересобирал запись из фиксированного набора полей (`note`,
  `workDir`, `check.*` исчезали), `Read-Launchers` молча отбрасывал записи без `id`.
- `AppArbiterShortcuts.ps1`: `ConvertTo-OrderedMap`; `Read-Launchers` сохраняет
  запись без `id` (предупреждение в `shortcuts.log`) и прикрепляет исходный объект
  `_raw`; `Save-Launchers` сливает известные поля с существующим файлом по `_raw`
  или `id`, сохраняя неизвестные поля записей, `check`/`country`/`host`, верхнего
  уровня и `version` (не ниже 3). Кнопка «Создать ярлыки» пропускает записи без `id`.
- **Запись `launchers.json` стала атомарной:** копия в `.bak`, запись в `.tmp`,
  `Move-Item -Force`; при сбое `.tmp` удаляется, исходный файл остаётся целым,
  ошибка пишется в `shortcuts.log`.
- `docs/ARCHITECTURE.md`, `USER_INSTRUCTIONS.md`: поведение конструктора.

### OpenSpec
- `geo-launcher`: ADDED «Shortcut builder preserves unknown fields and writes
  atomically» (5 сценариев); дельта `shortcuts-preserve-unknown-fields`
  заархивирована.

### Проверки
- `tools/launcher-guard-test.ps1` 113 → 127: неизвестные поля записи/`check`/
  `country`/`host`/верхнего уровня и `version` переживают `Read-Launchers` +
  `Save-Launchers`; запись без `id` сохранена и залогирована; `.bak` создан; при
  сбое `Set-Content` исходный файл цел и `.tmp` удалён; правка по `id` сохраняет
  неизвестные поля. `docs-test` 237 → 239.

## [1.20.61] — 2026-12-16

### Исправлено (находка 42)
- **Снятая галочка программы при переустановке теперь удаляет её ярлык.** При
  слиянии `launchers.json` все прежние записи, не вошедшие в новый выбор,
  переносились как «созданные конструктором» — установщик не различал свои записи
  и записи конструктора, поэтому снять ярлык через установщик было нельзя.
- `AppArbiterSetup.ps1`: записи установщика получают `source = "installer"`; при
  переустановке не выбранные записи с `source = "installer"` удаляются из
  `launchers.json`, их ярлыки `<label> (проверка VPN).lnk` снимаются (с
  предупреждением). Записи конструктора (`source = "ctor"` или без поля) и старые
  файлы без `source` сохраняются как раньше. Слияние выполняется и при пустом
  выборе программ, если отмечен конструктор.
- `AppArbiterShortcuts.ps1`: `Read-Launchers`/`Save-Launchers` сохраняют поле
  `source`; новые записи конструктора получают `source = "ctor"`, при правке
  источника запись сохраняет своё поле.
- `USER_INSTRUCTIONS.md`, `docs/ARCHITECTURE.md`: формат `launchers.json` с
  `source` и правило удаления снятых записей.

### OpenSpec
- `geo-launcher`: ADDED «Installer removes deselected installer shortcuts»
  (4 сценария); дельта `installer-removes-deselected-shortcuts` заархивирована.

### Проверки
- `tools/launcher-guard-test.ps1` 101 → 113: снятая запись установщика удалена
  вместе с ярлыком (desktop и Пуск), запись конструктора и её ярлык сохранены,
  `source` пишется/сохраняется, legacy без `source` не трогается.
- `tools/gate-test.ps1` 140 → 143: `source` отсутствует у старой записи,
  переживает `Read-Launchers`/`Save-Launchers` и есть в JSON. `docs-test` 235 → 237.

## [1.20.60] — 2026-12-15

### Исправлено (находка 41)
- **Карточка шага установки больше не «зависает» во время долгого поиска
  программ.** Обход `Program Files` и `LocalAppData` (`Get-ExeIndex`) шёл в том же
  потоке без выборки сообщений: через ~5 с Windows помечала окно «Не отвечает» и
  могла убить установку на середине копирования.
- `AppArbiterSetup.ps1`: `Start-StepNotice` создаёт карточку без кнопки закрытия
  (`ControlBox = $false`) и выставляет `$script:StepPump = { Application.DoEvents() }`;
  `Stop-StepNotice` сбрасывает `$script:StepPump`. `Get-ExeIndex` принимает
  `$Pump` (по умолчанию берёт `$script:StepPump`) и вызывает его каждые 50
  посещённых папок.
- `docs/ARCHITECTURE.md`: regression checklist — отзывчивость карточки при поиске.

### OpenSpec
- `install-and-startup`: ADDED «Step notice pumps messages during index scan»
  (3 сценария); дельта `step-notice-pump` заархивирована.

### Проверки
- `tools/exe-index-test.ps1` 34 → 42: дерево из 60 папок — вызов `$Pump` при
  явной передаче и через `$script:StepPump`; статические проверки `ControlBox`,
  установки/сброса pump и вызова каждые 50 папок. `docs-test` 234 → 235.

## [1.20.59] — 2026-12-15

### Исправлено (находка 40)
- **«Отмена» в окне выбора состава или клиентов больше не превращается в консольный
  вопрос.** GUI-функции возвращали `$null` и при недоступном WinForms, и при
  «Отмена»/Esc/крестике; `Select-Clients` и `Select-Components` трактовали `$null` как
  «GUI недоступен» и уходили в `Read-Host` (при скрытой консоли установка зависала).
- `AppArbiterSetup.ps1`: `Select-ClientsGui` и `Select-ComponentsGui` при не-OK
  результате `ShowDialog` возвращают `@{ cancelled = $true }`, `$null` — только
  недоступный WinForms; `Test-GuiCancelled` распознаёт сигнал; `Select-Clients` и
  `Select-Components` при отмене бросают `System.OperationCanceledException` без
  консольного fallback; верхний `catch` печатает «Установка отменена.» и выходит с
  кодом 0. `Select-ComponentsGui` без отмеченного варианта возвращает `all`.
- `docs/ARCHITECTURE.md` (regression checklist), `USER_INSTRUCTIONS.md`: отмена в окне
  выбора прерывает установку.

### OpenSpec
- `install-and-startup`: ADDED «GUI cancel stops selection» (3 сценария); дельта
  `gui-cancel-stops-selection` заархивирована.

### Проверки
- `tools/install-flow-test.ps1` 68 → 86: `Test-GuiCancelled`; для `Select-Clients` и
  `Select-Components` — отмена GUI (исключение, `Read-Host` не вызывается), `$null`
  (консольный fallback), выбор из GUI; статические проверки сигналов и верхнего
  `catch`. `docs-test` 232 → 234.

## [1.20.58] — 2026-12-15

### Исправлено (находка 39)
- **`-Action Update -Silent` больше не теряет трей.** Обновление всегда
  останавливало процессы трея, а запускало его только без `-Silent`; после тихого
  обновления значок исчезал до следующего входа, пользователь терял меню и окно
  запросов pending-decision.
- `AppArbiterSetup.ps1`: `Get-TrayProcesses` / `Test-TrayRunning` (выборка
  `*TrayIcon.ps1*`, общая со `Stop-TrayProcesses`); `Invoke-Update` запоминает
  `$trayWasRunning` до остановки и запускает трей по условию
  `if ($trayWasRunning -or -not $Silent)`.
- `docs/AGENT-GUIDE.md`: тихий Update восстанавливает ранее запущенный трей.

### OpenSpec
- `install-and-startup`: MODIFIED «Update» + сценарии «Silent update restores running
  tray» и «Silent update without tray»; дельта `update-silent-restores-tray`
  заархивирована.

### Проверки
- `tools/install-flow-test.ps1` 59 → 68: `Test-TrayRunning` (есть/нет процесса),
  `Invoke-Update` с заглушками `Get-CimInstance`/`Start-TrayNow` — трей был/не был ×
  `-Silent` да/нет. `docs-test` 231 → 232.

## [1.20.57] — 2026-12-15

### Исправлено (находка 38)
- **`-Action Validate` больше не считает установку «только Watch» ошибкой.** При
  отсутствии `launchers.json` (установка `-Components guard`) валидация всегда
  возвращала `ok = false` и код 1, хотя вывод показывал лишь предупреждение «ярлыки
  не настроены» — агент по манифесту ждал `ok = true` и переустанавливал.
- `AppArbiterSetup.ps1`: чистая `Get-ValidateOk($ConfigOk, $Launchers)` — итог
  `configOk -and ((-not present) -or launchers.ok)`; `Invoke-Validate` использует её.
  `Test-LaunchersFile` для отсутствующего файла возвращает `present = false` без
  записи `level = "error"` в `issues`; в человекочитаемом выводе остаётся
  предупреждение.
- `docs/agent-manifest.json`, `docs/AGENT-GUIDE.md`: отсутствие `launchers.json`
  при установке только Watch — не ошибка (`ok = true`, `launchers.present = false`,
  код 0).

### OpenSpec
- `install-and-startup`: MODIFIED «Single validation command» + сценарий
  «Guard-only install without launchers file»; дельта `validate-guard-only`
  заархивирована.

### Проверки
- `tools/install-flow-test.ps1`: 49 → 59 (нет/битый/невалидный/валидный
  `launchers.json`, ошибка `config.json`, коды выхода и предупреждение в тексте).
  `docs-test` 229 → 231 (манифест и AGENT-GUIDE про отсутствие `launchers.json`).

## [1.20.56] — 2026-12-15

### Исправлено (находка 36)
- **Места ярлыков, выбранные в этом запуске, больше не подменяются прежними.** Для
  существующих записей `$prev.locations` безусловно заменяли выбор пользователя: NGate был на
  рабочем столе, переустановка с `-LauncherLocations startmenu` оставляла ярлык на рабочем
  столе и не создавала в Пуске; очистка устаревших ярлыков тоже ориентировалась на прежние
  места.
- `AppArbiterSetup.ps1`: `Get-MergedLauncherLocations($HasOwn, $OwnLocs, $Current, $Prev)` —
  приоритет: собственные места записи (сторож — рабочий стол) → места этого запуска
  (непустые) → прежние (только если в этом запуске места не заданы). `$recLocs` хранит
  фактические места записей после слияния — создание ярлыков и удаление устаревших идут по
  ним (переезд desktop → startmenu удаляет старый ярлык).
- `docs/ARCHITECTURE.md` (launchers.json), `USER_INSTRUCTIONS.md` (создание ярлыков).

### OpenSpec
- `geo-launcher`: ADDED «Launcher locations chosen this run override previous» (5 сценариев);
  дельта `launcher-locations-this-run` заархивирована.

### Проверки
- `tools/launcher-guard-test.ps1` 85 → 94: unit `Get-MergedLauncherLocations` (4 случая);
  интеграция desktop→startmenu (запись = startmenu, создан ярлык startmenu, старый
  desktop-ярлык удалён) и обратно. `docs-test` 227 → 229.

## [1.20.55] — 2026-12-15

### Исправлено (находка 35)
- **Переустановка больше не переносит тип проверки ярлыка вслепую.** `$prev.check`
  копировался безусловно: если клиент был ярлыком-сторожем (`guard: true`, `host.enabled`,
  `expect='down'`, страна выключена), а теперь выбран обычным ярлыком, тот получал
  инвертированную проверку хоста вместо проверки страны.
- `AppArbiterSetup.ps1`: `New-DefaultLauncherCheck` и чистая `Get-MergedLauncherCheck`;
  `Install-Launchers` определяет прежний тип (`guard: true` или legacy `host.enabled` с
  `expect=down`) и сливает по правилам: сторож → обычный — обычный check (страна RU,
  хост выключен) + `onFail` из прежней; обычный/новая → сторож — guard-check
  (`New-GuardCheck`) + прежний `onFail`; сторож → сторож — ещё `country` и
  `host.timeoutSec`; обычный → обычный — прежний check целиком.
- `docs/ARCHITECTURE.md` (launchers.json), `USER_INSTRUCTIONS.md` (ярлык личного VPN).

### OpenSpec
- `geo-launcher`: ADDED «Installer merge respects check type chosen» (5 сценариев); дельта
  `launcher-check-merge-by-type` заархивирована.

### Проверки
- `tools/launcher-guard-test.ps1` 68 → 85: unit-таблица `Get-MergedLauncherCheck` (guard→обычный,
  обычный→обычный, обычный→сторож, новый без прежней, legacy guard, guard→guard со
  страной/таймаутом) и интеграция через `Install-Launchers` в temp. `docs-test` 225 → 227.

## [1.20.54] — 2026-12-15

### Исправлено (находка 55)
- **Пустой `folder` больше не даёт правила по одному имени.** Если монитор не смог
  прочитать `ExecutablePath` (pending-decision с пустым path/folder), трей сохранял правило
  с `pathContains = ''`, а `FieldMatch` с пустым ограничением матчит любой процесс: «Нет»
  игнорировал ВСЕ процессы с этим именем (включая настоящее ядро VPN), «Да» — мониторил
  любые чужие exe; предупреждения не было.
- `TrayIcon.ps1`: `Test-LearnedRuleAllowed($action, $folder)` — `ignore` с пустым путём
  запрещён; в диалоге при пустом поле — предупреждение («путь процесса неизвестен… для
  ВСЕХ процессов с именем N») и кнопка по умолчанию «Отмена»; ответ «Нет» при пустом пути
  не сохраняется (строка в `tray.log`, балун-предупреждение, возврат `pending-decision.json`,
  пауза 30 с); «Да» (`monitor` по имени) сохраняется как раньше.
- `AppArbiter.ps1`: `Resolve-AppConfig` пропускает `ignore` без `pathContains` (лог
  `learned ignore без pathContains…`); C# `Attribute()` не применяет такие правила — даже
  если они уже лежат в конфиге/`learned-rules.txt`.
- `docs/ARCHITECTURE.md` §3.2, `USER_INSTRUCTIONS.md` («Общие ядра VPN»).

### OpenSpec
- `process-conflict-guard`: ADDED «Learned ignore rule requires non-empty path» (3 сценария);
  `tray-ui`: ADDED «Empty folder warns and blocks ignore in tray» (4 сценария); дельта
  `learned-ignore-requires-path` заархивирована.

### Проверки
- `tools/tray-test.ps1` 80 → 89, `tools/monitor-guard-test.ps1` 63 → 65,
  `tools/service-policy-test.ps1` 164 → 168, `docs-test` 223 → 225.

## [1.20.53] — 2026-12-15

### Исправлено (находка 54)
- **Трей при входе больше не показывает балуны о конфликтах прошлых дней.** При старте
  множества `seen*` пусты, а первый `Update-State` (до `Application.Run`) сканирует хвост
  `monitor.log` — любая старая строка `conflict:`/`service-policy:` давала балун; после
  `Count > 500 → Clear()` те же строки объявлялись заново; балун показывал сырую строку лога.
- `TrayIcon.ps1`: чистая `Get-NewLogEvents($Lines, $Seen, $FirstPass)`; один `HashSet`
  `seenLogEvents` + `$script:firstLogPass` (первый проход только запоминает строки).
  Прунинг при >500 — `Clear()` + перезаполнение текущим хвостом. Балун конфликта —
  «жертва (PID N) — время» (`xray (PID 777) — 2026-12-15 09:00:01`).
- Заодно: `Get-LogTail` читает последние 64 КБ (Seek с конца, первая усечённая строка
  отбрасывается) вместо всего файла каждые 2 с; `Get-MonitorTaskState` кэширует состояние
  задачи на 15 с.
- `docs/ARCHITECTURE.md` §4.4.

### OpenSpec
- `tray-ui`: ADDED «Tray announces only fresh log events» (5 сценариев); дельта
  `tray-no-old-balloons` заархивирована.

### Проверки
- `tools/tray-test.ps1` 66 → 80: `Get-NewLogEvents` (первый проход → 0 и набор заполнен;
  повтор → 0; новая строка конфликта → жертва/PID/время; служба → текст; без даты → Time
  пуст; прочие строки не события); статика Update-State (firstLogPass, формат балуна,
  прунинг, нет старых seen*), `Get-LogTail` (64 КБ + Seek), кэш `Get-MonitorTaskState`.
  `docs-test` 222 → 223.

## [1.20.52] — 2026-12-15

### Исправлено (находка 53)
- **«Статус приложений» в трее совпадает с монитором.** `Get-ActiveProcessNames` не учитывал
  `learnedRules` (правило `monitor`, сохранённое самим треем, монитор применял, а окно
  процесс не показывало; `ignore` не исключалось), при отсутствии каталога брал
  захардкоженный список, а ядра перечислял по имени без `parentName`/`pathContains`.
- `TrayIcon.ps1`: `Get-EmbeddedCatalog` (та же встроенная копия каталога, что у монитора —
  из here-string `fallback-catalog` в `AppArbiter.ps1`); `Get-TrackedMatchers` (каталог →
  `customClients` → `clientOverrides` → `activeClients`; явный `[]` — ничего, без ключа —
  дефолтный набор); `Get-TrackedLearned`; `Select-TrackedProcesses` (ignore → скрыть,
  monitor → показать, иначе матчер: имя + `pathContains`/`parentName`/`cmdlineContains`);
  `Get-RunningProcesses` (`Win32_Process`: имя без `.exe`, путь, родитель по
  `ParentProcessId`, командная строка); `Get-StatusProcesses` — конвейер для окна статуса.
  Меню «Статус приложений» вызывает `Get-StatusProcesses`; `Get-ActiveProcessNames` удалён.
- `docs/ARCHITECTURE.md` §3.1/§9.2.1а, `docs/AGENT-GUIDE.md`, `USER_INSTRUCTIONS.md`
  («Статус приложений»).

### OpenSpec
- `tray-ui`: ADDED «Application status shows monitor-attributed processes» (6 сценариев);
  дельта `tray-status-matches-monitor` заархивирована.

### Проверки
- `tools/tray-test.ps1` 50 → 66: встроенный каталог (40 клиентов), матчеры (parentName у
  xray, `[]` → пусто, без ключа → дефолт, custom+override), learned, отбор (свой/чужой
  xray, monitor/ignore, pathContains, cmdlineContains, регистр), статика конвейера и меню.
  `docs-test` 220 → 222.

## [1.20.51] — 2026-12-15

### Исправлено (находка 20)
- **Трей больше не затирает битый `config.json`.** `Get-RawConfig` при ошибке разбора
  возвращал ту же заглушку `{ StartupGraceSec = 10 }`, что и при отсутствии файла, —
  следующее сохранение (ответ на pending-decision, смена grace) писало её поверх конфига:
  `customClients`, `groups`, `clientOverrides`, `serviceStartupOriginal` терялись
  безвозвратно, а трей рапортовал «Настройка сохранена». Запись была неатомарной.
- `TrayIcon.ps1`: `Get-RawConfig` различает «файла нет» (пустой объект) и «не разобран»
  (`$null` + строка в `tray.log`). Новый `Save-RawConfig`: при `$null` отказ без записи;
  иначе `.tmp` → `File.Replace(tmp, config.json, config.json.bak)` (или `Move-Item`, если
  файла нет). `Set-ConfigGrace` при `$null` показывает MessageBox «config.json не разобран…»;
  `Resolve-PendingDecision` не сохраняет правило, возвращает `pending-decision.json`, пауза
  30 с; `Get-Config`/`Get-ActiveProcessNames` — guard на `$null`.
- `docs/ARCHITECTURE.md` §3.4, `USER_INSTRUCTIONS.md` (трей/UAC).

### OpenSpec
- `tray-ui`: ADDED «Corrupt config is never overwritten by tray» (5 сценариев); дельта
  `tray-corrupt-config-safe` заархивирована.

### Проверки
- `tools/tray-test.ps1` 32 → 50: `Get-RawConfig`/`Save-RawConfig` на временном файле (нет
  файла → объект; битый → `$null` + лог; `Save $null` → false, байты файла те же; валидный
  save сохраняет все ключи, создаёт `.bak`, `.tmp` не остаётся; создание файла с нуля),
  статика `Set-ConfigGrace`/`Resolve-PendingDecision` и отсутствие прямого
  `Set-Content -Path $ConfigPath`. `docs-test` 218 → 220.

## [1.20.50] — 2026-12-15

### Исправлено (находка 11)
- **Диалог вопроса по неоднозначному ядру больше не множится.** `Resolve-PendingDecision`
  вызывался из 2-секундного таймера `Update-State`; WinForms Timer (WM_TIMER) продолжает
  тикать внутри модального MessageBox — пока пользователь читал вопрос, каждые 2 с
  открывался новый такой же диалог, а каждый ответ дописывал правило (дубли в
  `learnedRules`/`learned-rules.txt`, при разных ответах побеждал `ignore`).
- `TrayIcon.ps1`: `Enter-Modal`/`Exit-Modal` (флаг `$script:inModal`) — повторный вход из
  таймера возвращает `$false`; тело диалога обёрнуто в `try/finally { Exit-Modal }`.
- `pending-decision.json` удаляется ДО показа («прочитал — удалил»); «Отмена» и ошибка
  сохранения восстанавливают файл из прочитанного текста (если монитор не записал более
  свежий) с паузой 30 с.
- `Application.EnableVisualStyles()`, `SetCompatibleTextRenderingDefault($false)`,
  `add_ThreadException` → `tray.log` (`исключение UI: …`) — до создания контролов.
- `docs/ARCHITECTURE.md` §3.2, `USER_INSTRUCTIONS.md` («Общие ядра VPN»).

### OpenSpec
- `tray-ui`: ADDED «Pending decision dialog is single» (4 сценария); дельта
  `tray-pending-dialog-single` заархивирована.

### Проверки
- `tools/tray-test.ps1` 16 → 32: `Enter-Modal`/`Exit-Modal` (первый вход true, вложенный
  false, после Exit снова true), статика `Resolve-PendingDecision`, порядок WinForms-
  инициализации до `NotifyIcon`, ThreadException. `docs-test` 216 → 218.

## [1.20.49] — 2026-12-15

### Исправлено (находка 09)
- **«Перезапустить монитор» больше не убивает повышенного помощника самого себя.**
  Команда `Where-Object { $_.CommandLine -like '*AppArbiter.ps1*' } | Stop-Process`
  подходила под собственную командную строку помощника (`-Command "…AppArbiter.ps1…"`):
  он завершал себя до `Start-Sleep 5; Start-ScheduledTask` — монитор останавливался и не
  запускался («Перезапустить сейчас?» после смены grace не работал); `stop` при неудачном
  порядке WMI мог не убить монитор; отказ UAC глотался `SilentlyContinue`.
- `TrayIcon.ps1`: чистая `Get-ElevatedCommand($action)` — `start` только стартует задачу;
  `stop`/`restart` исключают себя (`$_.ProcessId -ne $PID`), матчат только процесс задачи
  (`*-File*AppArbiter.ps1*`), ждут освобождения мьютекса `Global\AppArbiterMonitor_v1`
  (до 30×0,5 с), затем `Start-ScheduledTask`. `Invoke-Elevated` берёт команду из неё и
  оборачивает `Start-Process … -ErrorAction Stop` в try/catch с MessageBox при отказе UAC.
- `docs/ARCHITECTURE.md` (трей), `USER_INSTRUCTIONS.md` (UAC).
- Новый харнесс `tools/tray-test.ps1` (16 проверок) + шаг в `docs.yml`.

### OpenSpec
- `tray-ui`: ADDED «Elevated monitor helper excludes itself» (4 сценария); дельта
  `tray-elevated-restart-helper` заархивирована.

### Проверки
- `tools/tray-test.ps1` 16 ok; `docs-test` 214 → 216.

## [1.20.48] — 2026-12-15

### Исправлено (находка 30)
- **Встроенный fallback-каталог больше не отстаёт от `clients.catalog.json`.** При
  отсутствии каталога монитор брал ручной список из 6 клиентов: терялись `v2rayn` (из
  дефолтного набора — лог «неизвестный клиент 'v2rayn' пропущен»), `incy` и остальные
  33 записи.
- Встроенная копия каталога (все 40 записей с матчерами, уточнениями и службами)
  генерируется в `AppArbiter.ps1` между маркерами `fallback-catalog` скриптом
  `tools/sync-fallback.py` (`--check` — синхрон; шаг в CI и проверка в `docs-test`).
- **Уточнения матчеров (`pathContains`/`parentName`/`cmdlineContains`) действуют и для
  рабочей группы.** `Resolve-AppConfig` передаёт work-матчеры в `MatcherSpecs` с группой
  `work`; C# `ProcessGuard`: `Matcher.Group`, `GroupMatchersMatch`/`WorkProcessMatches`,
  `WorkRunning()` учитывает уточнения, `Attribute()` пропускает work-матчеры,
  `OnProcessStart` для work проверяет уточнения (не совпал и не личный → лог «не совпал с
  уточнениями рабочего матчера»), общее с personal имя уходит в личную ветку; для старых
  `matcherSpecs` без work-записей `Start()` синтезирует голые work-матчеры.
- `docs/ARCHITECTURE.md` §3.1/§3.2/§9.2.1а, `USER_INSTRUCTIONS.md` («Общие ядра VPN»).

### OpenSpec
- `process-conflict-guard`: ADDED «Work group matchers honor refinements» (5 сценариев);
  `client-configuration`: ADDED «Fallback catalog equals shipped catalog» (3 сценария);
  дельта `work-matchers-and-fallback-catalog` заархивирована.

### Проверки
- `monitor-guard-test` 54 → 63, `service-policy-test` 157 → 164, `docs-test` 210 → 214.

## [1.20.47] — 2026-12-15

### Исправлено (находка 25)
- **Пустой `activeClients: []` — режим ожидания, а не набор по умолчанию.** Для монитора
  пустой массив был неотличим от отсутствующего ключа (`-not @()` → `DefaultActive`,
  7 программ): редактор позволял сохранить пустой состав, а после перезапуска монитор
  наблюдал программы, которых в UI нет, и мог их гасить.
- `Resolve-AppConfig`: дефолтный набор применяется только если ключа `activeClients` нет
  вовсе (старый конфиг) или нет файла конфига; явный пустой массив (и список только из
  пустых значений) → `WorkNames`/`PersonalNames`/`ServiceNames` пусты, WMI-подписка не
  создаётся, в лог — `config: наблюдаемых клиентов нет (activeClients пуст) — монитор в
  режиме ожидания`.
- Редактор (`Test-ConfigIssues`): предупреждение «activeClients пуст — монитор не будет
  наблюдать ни одной программы (режим ожидания).» вместо «возьмёт состав по умолчанию».
- `docs/ARCHITECTURE.md` §3.4, `USER_INSTRUCTIONS.md`.

### OpenSpec
- `client-configuration`: MODIFIED «Active client selection» (+2 сценария); дельта
  `empty-active-clients-idle` заархивирована.

### Проверки
- `tools/service-policy-test.ps1` 151 → 157: `[]` → пустые списки + лог режима ожидания;
  `[null, '', '   ']` — как пустой; без ключа — дефолт; `[ngate]` — только ngate; нет файла —
  дефолт. `tools/config-editor-test.ps1` 270 → 272: предупреждение про режим ожидания,
  старого текста нет. `docs-test` 208 → 210.

## [1.20.46] — 2026-12-15

### Исправлено (находка 27)
- **Операции служб выполняются вне `_lock`.** `PollLoop` держал блокировку на всей
  итерации, включая `ControlService` с `WaitForStatus` до 15 с; `ReconcileIdle` — во время
  `sc.Stop()`/`WaitForStatus`. Одна операция службы замораживала сверку idle, watchdog-цикл
  (ACL, policy-sweep) и остальные правила.
- `PollLoop`: под `lock (_lock)` только решения по состоянию (списки `toStart`/`toStop`/
  `kept`), `ControlService` вызывается после выхода из блокировки.
- `ReconcileIdle`: под `lock` собираются кандидаты, остановка — вне блокировки с
  повторной проверкой `IsProcessRunning`/`AnyOwnerRunning`; `ServiceMissing` пишется под
  `lock` только при исключении.
- `ReconcileIdle`: стартовый grace считается от `_startedAt` (`inStartupGrace`), окно после
  последнего перехода — `_stopDelaySec` (2 с); `startupGraceSec` больше не используется как
  пауза перед остановкой службы после выхода GUI.
- `docs/ARCHITECTURE.md` §3.3 (политика manual, блокировка).

### OpenSpec
- `service-sync`: MODIFIED «Idle service stop» (сценарий Grace is startup only), ADDED
  «Service operations run outside state lock» (3 сценария); дельта `service-ops-outside-lock`
  заархивирована.

### Проверки
- `tools/monitor-guard-test.ps1` 40 → 54: в `lock (_lock)` у `PollLoop`/`ReconcileIdle` нет
  `ControlService(`/`WaitForStatus`/`sc.Stop()`, кандидаты и решения под lock, действия после,
  стартовый grace от `_startedAt`, окно `_stopDelaySec`, повторная проверка. `docs-test`
  206 → 208.

## [1.20.45] — 2026-12-15

### Исправлено (находка 26)
- **После каждой переподписки WMI монитор сверяет текущее состояние.** Watchdog раз в 60 с
  и обработчик `Stopped` пересоздавали подписку без `CheckInitialState()` — старты
  процессов в «мёртвом» окне (до 60 с) не проверялись: личный VPN, запущенный при
  работающей рабочей программе, выживал неопределённо долго.
- `ProcessGuard.RestartWatcher`: после `w.Start(); _watcher = w;` вызывается
  `CheckInitialState()`; для причин кроме штатного `watchdog` — строка
  `watchdog: resubscribed (<reason>), initial check done`.
- `Start()` и `OnPowerModeChanged` больше не вызывают `CheckInitialState` отдельно
  (он внутри `RestartWatcher`, без дублей).
- `docs/ARCHITECTURE.md` §3.2 (устойчивость подписки).

### OpenSpec
- `process-conflict-guard`: ADDED «Watcher resubscription checks current state»
  (3 сценария); дельта `watcher-resubscribe-check` заархивирована.

### Проверки
- `tools/monitor-guard-test.ps1` 31 → 40: `RestartWatcher` содержит `CheckInitialState()`
  после `_watcher = w`, строку лога и условие `reason != "watchdog"`; `Start` и
  `OnPowerModeChanged` без отдельного `CheckInitialState`; `stopped-event` и watchdog PS
  вызывают `RestartWatcher`. `docs-test` 205 → 206.

## [1.20.44] — 2026-12-15

### Исправлено (находка 10)
- **Монитор перечитывает `learned-rules.txt` на ходу.** `LoadLearned()` вызывался только
  при старте: ответ на диалог «неоднозначное ядро» сохранялся в файл, трей показывал
  «Правило сохранено», а монитор продолжал считать ядро ambiguous — kill-first и новый
  вопрос при каждом запуске до перезапуска.
- C# `ProcessGuard`: `LoadLearned()` возвращает число правил, перечитывает с повтором при
  смене штампа (файл дописывают во время чтения), заменяет `_learned` под
  `lock (_learnedLock)`; новый публичный `ReloadLearned()`.
- PowerShell: `Test-LearnedFileChanged($Path, $CachedStamp)` по `LastWriteTimeUtc`;
  `Update-LearnedRules` (штамп → `ReloadLearned` → `learned rules reloaded: N` в
  `monitor.log`); штамп снимается после `[ProcessGuard]::Start`; watchdog-цикл
  (5-секундные шаги) вызывает `Update-LearnedRules`.
- `TrayIcon.ps1`: балун «Правило сохранено: … (применится в течение 5 с)».
- `docs/ARCHITECTURE.md` §3.2, `USER_INSTRUCTIONS.md` («Общие ядра VPN»),
  `docs/AGENT-GUIDE.md`.

### OpenSpec
- `process-conflict-guard`: ADDED «Monitor reloads learned rules live» (5 сценариев);
  дельта `learned-rules-live-reload` заархивирована.

### Проверки
- `tools/monitor-guard-test.ps1` 18 → 31: `Test-LearnedFileChanged` на реальном временном
  файле (не менялся → false; переписан → true; штамп обновлён → false; нет файла/пустой
  путь → false); статика — `lock (_learnedLock)`, повтор чтения, `ReloadLearned`,
  `_learnedLock`, `Update-LearnedRules` в watchdog-цикле, штамп после Start, строка лога,
  балун трея. `docs-test` 202 → 205.

## [1.20.43] — 2026-12-15

### Исправлено (находка 08)
- **Установщик больше не выбрасывает свои программы из `activeClients` и групп.**
  `Build-Config` собирал состав только из выбора установщика (он каталоговый), а
  `customClients` переносил лишь как определения — после `-Action Configure` или повторного
  `Install` свои программы молча переставали наблюдаться.
- `Build-Config` (`AppArbiterSetup.ps1`): активные свои программы (id из `customClients`, бывшие
  в `activeClients` или в `members` групп) сохраняются в своей группе (старая группа →
  `customClients[].group` → `personal`) и попадают в `activeClients`; неактивные не
  добавляются; каталожные id — строго по выбору. `$workIds`/`$personalIds` обёрнуты в `@(...)`.
- `Save-Config`: в сообщении — «своих программ: N».
- `docs/ARCHITECTURE.md` §3.4, `USER_INSTRUCTIONS.md` (Configure).

### OpenSpec
- `install-and-startup`: ADDED «Installer keeps custom client programs in active set»
  (5 сценариев); дельта `installer-keeps-custom-active` заархивирована.

### Проверки
- `tools/config-editor-test.ps1` 262 → 270: свой в personal и в work остаётся в своей группе и
  `activeClients`; выбор установщика применён; неактивный свой не добавляется; без existing —
  как раньше; текст `Save-Config`. `docs-test` 200 → 202.

## [1.20.42] — 2026-12-15

### Исправлено (находка 07)
- **Монитор читает `customClients[].services[]` — службы своих программ управляются.**
  Редактор пишет массив `services`, а `Resolve-AppConfig` читал только одиночное
  `cc.service`: службы своих программ не попадали ни в `ServiceApps`/`ServiceNames`, ни в
  политику `serviceStartup` (фича 1.13.0 в Watch не работала, хотя UI, валидатор и окно
  согласия её видели).
- `Get-ServiceList($Obj)` в `AppArbiter.ps1`: `services` (массив; пустые значения
  отбрасываются) → откат к legacy `service`; явный `services: []` — служб нет. Применён к
  каталогу, `customClients` и `clientOverrides.<id>`.
- `customClients`: `services` (и `service` как fallback); внутренний объект получает
  `services` только когда список непуст. `clientOverrides`: при наличии `services` или
  `service` список заменяется (явный пустой список очищает службы и у каталожного клиента).
- `docs/ARCHITECTURE.md` §3.1/§3.3/§3.4 (формат `customClients` с `services[]`, таблица
  конфига, `ServiceManager`, целевой тип политики), `USER_INSTRUCTIONS.md` (пример
  `customClients` → `services`).

### OpenSpec
- `service-sync`: ADDED «Monitor reads services list of custom clients» (6 сценариев);
  дельта `custom-client-services-monitor` заархивирована.

### Проверки
- `tools/service-policy-test.ps1` 142 → 151: custom `services[]` (обе службы, GUI в парах,
  клиент наблюдается), legacy `service`, `override.services` заменяет список,
  `services: []` (служб нет, клиент наблюдается), пустые значения отброшены, политика
  `manual` на службе своей программы, `override.services = []` у каталожного клиента
  убирает службу. `docs-test` 198 → 200.

## [1.20.41] — 2026-12-15

### Исправлено (находка 28)
- **Политика `serviceStartup: "auto"` теперь применяется монитором.** Редактор и установщик
  значение принимали, `Resolve-AppConfig` пробрасывал его в `ServicePolicies`, но
  `Invoke-ServicePolicySweep` проверял только `manual` — `auto` не делал ничего, хотя
  документация обещала «разрешить автозапуск».
- `Get-ServicePolicyTarget(Policy, CurrentType)` — чистая таблица решений: `manual` →
  `Manual`; `auto` → `Automatic` (`AutomaticDelayed` принимается как есть, `Missing` —
  ничего); `none`/прочее — ничего.
- Sweep обрабатывает `manual` и `auto`, пишет `service-policy: <name> тип запуска <type> ->
  <target>`, антифлап и предупреждение — общие; исправлена опечатка `$target:` → `${target}:`
  в строке ошибки. `SetIdlePolicy` по-прежнему только `manual` — служба с `auto` без
  клиента не гасится.
- `docs/ARCHITECTURE.md` §3.4 (`serviceStartup`), `USER_INSTRUCTIONS.md` (вкладка «Службы»).

### OpenSpec
- `service-sync`: MODIFIED «Service startup type policy» (новый сценарий Policy auto already
  enabled); дельта `policy-auto-applied` заархивирована.

### Проверки
- `tools/service-policy-test.ps1` 128 → 142: таблица `Get-ServicePolicyTarget`
  (manual/auto/none × Manual/Automatic/AutomaticDelayed/Disabled/Missing), статика sweep
  (manual+auto, `Get-ServicePolicyTarget`, `Set-Service` по `$target`) и `SetIdlePolicy`
  только для manual. `docs-test` 196 → 198.

## [1.20.40] — 2026-12-15

### Исправлено (находка 52)
- **Редактор больше не теряет `label` групп.** Установщик пишет `groups` с подписью
  («Рабочие»/«Личные»), а `Sync-ActiveClients`/`Set-ClientGroup` пересобирали группы из
  `id/members` — любое сохранение редактора (и даже открытие+сохранение, т.к. Sync идёт в
  `Refresh-Ui`) удаляло `label`.
- `Get-GroupLabel` / `New-GroupCanonical` / `New-GroupsCanonical`: канонические группы
  `[work, personal]` с сохранением подписи (первая непустая с тем же `id`) и порядком ключей
  `id, label, members`; без подписи она не добавляется. Переведены все 4 места пересборки:
  `Sync-ActiveClients`, `Set-ClientGroup`, `Repair-ActiveClientsGroups`, `Remove-Program`.
- `USER_INSTRUCTIONS.md` (groups), `docs/ARCHITECTURE.md` §3.5.

### OpenSpec
- `client-configuration`: ADDED «Group labels preserved by editor rewrite» (4 сценария);
  дельта `group-labels-preserved` заархивирована.

### Проверки
- `tools/config-editor-test.ps1` 255 → 262: Sync сохраняет подписи и порядок ключей;
  `Set-ClientGroup`/`Remove-Program`/`Repair` сохраняют `label`; без `label` не выдумывается.
  `docs-test` 194 → 196.

## [1.20.39] — 2026-12-15

### Исправлено (находка 49)
- **Проблемные записи конфига теперь видны и удаляются из редактора.** Записи, которые
  валидатор считает ошибкой, а `Get-EffectiveClients` молча пропускает (невалидные
  `customClients`: пустая, без/недопустимый `id`, `id` каталога, повтор, без имён процессов;
  `clientOverrides` неизвестных программ и пустые; неизвестные `activeClients`), в списках
  редактора не показывались — пользователь был заперт с «Конфигурация не сохранена» и должен
  был править JSON руками.
- `Get-ProblemRecords($Raw, $Catalog)` и `Remove-ProblemRecord($Raw, $Problem)`; в нижней
  панели — кнопка **«Проблемные (N)»** (между «Проверить» и «Сохранить», активна только при
  наличии записей): показывает список и по «Да» удаляет их, затем `Sync-ActiveClients` и
  обновление окна. `lblStatus` сужен до 300 px.
- `USER_INSTRUCTIONS.md` (кнопки редактора), `docs/ARCHITECTURE.md` §6.3.

### OpenSpec
- `client-configuration`: ADDED «Problem records are visible and removable in editor»
  (5 сценариев); дельта `editor-problem-records` заархивирована.

### Проверки
- `tools/config-editor-test.ps1` 243 → 255: custom с каталожным id, override неизвестной
  программы, неизвестный `activeClients` — найдены и совпадают с ошибками валидатора;
  удаление по записям до нуля проблем и нуля ошибок; custom без процессов и пустая правка
  override; валидный конфиг — пусто; статика кнопки/обработчика/Refresh-Ui. `docs-test`
  192 → 194.

## [1.20.38] — 2026-12-15

### Исправлено (находка 48)
- **Удалён мёртвый код редактора.** `Show-ClientDialog`, `Set-ClientEdit`, `Set-ClientActive`,
  `Remove-FromGroups`, `Remove-CustomClient`, `Reset-Override` не вызывались ни из одного
  обработчика (живые пути — `Show-ProgramCard`/`Set-Program`/`Remove-Program`), но харнесс
  проверял именно их — ложное покрытие; мёртвый диалог был единственным местом с полями
  `pathContains/parentName`.
- При переносе тестов на живые функции найден баг `Remove-Program`: после
  `Sync-ActiveClients` удалённый id возвращался в `activeClients` как «вне групп» (находка
  18). Теперь id убирается из `activeClients` до `Sync`.
- `tools/config-editor-test.ps1`: блок «правки групп и состава» переписан на живые
  `Set-ClientGroup`/`Sync-ActiveClients`/`Remove-Program`/`Set-Program`; добавлена проверка
  отсутствия мёртвых определений.
- `docs/ARCHITECTURE.md` §6.3: строки таблицы про функции редактора переведены на живые
  (`Set-ClientGroup`/`Sync-ActiveClients`, `Set-Program`/`Remove-Program`).

### OpenSpec
- `client-configuration`: ADDED «Editor uses live program-card paths only» (4 сценария);
  дельта `editor-no-dead-code` заархивирована.

### Проверки
- `tools/config-editor-test.ps1` 232 → 243: перевод в группу/из группы через
  `Set-ClientGroup` + Sync; удаление через `Remove-Program` (группы, `activeClients`,
  custom, override); `Set-Program` снимает `match` из override при возврате каталожных
  процессов; статика — мёртвых определений нет. `docs-test` 191 → 192.

## [1.20.37] — 2026-12-15

### Исправлено (находка 47)
- **Редактор спрашивает о несохранённых изменениях при закрытии.** Крестик и кнопка
  «Закрыть» закрывали окно без проверки — добавленные/перенесённые программы терялись без
  вопроса (`FormClosing` только писал в лог).
- `Test-Dirty($Raw, $OriginalJson)` — сравнение текущего JSON конфига со снимком. В
  `FormClosing`: есть изменения → MessageBox Да/Нет/Отмена: Отмена — окно остаётся;
  Да — нажатие «Сохранить» (та же проверка, предупреждения, `config.json.bak`), при
  неудаче окно остаётся открытым; Нет — закрыть без сохранения.
- Загрузка: `Sync-ActiveClients` перед снимком `OriginalJson` — `Refresh-Ui` больше не
  делает конфиг «грязным» сразу после открытия (нестандартный порядок групп не вызывает
  ложный вопрос).
- `USER_INSTRUCTIONS.md` (кнопки редактора), `docs/ARCHITECTURE.md` §6.3 (строка `Test-Dirty`).

### OpenSpec
- `client-configuration`: ADDED «Editor asks before closing with unsaved changes»
  (5 сценариев); дельта `editor-unsaved-changes-prompt` заархивирована.

### Проверки
- `tools/config-editor-test.ps1` 232 → 241: `Test-Dirty` (без правок / после правки /
  после возврата), Sync в Refresh-Ui не помечает изменённым, статика `FormClosing` и порядка
  `Sync` до `OriginalJson`. `docs-test` 189 → 191.

## [1.20.36] — 2026-12-15

### Исправлено (находка 46)
- **Имена процессов в редакторе нормализуются: `.exe` срезается.** Подсказка карточки
  требует имена без `.exe`, но ввод не нормализовался; монитор сравнивает имя процесса без
  расширения (`GetBaseName`), поэтому сохранённое `happ.exe` (имя скопировано из диспетчера
  задач) не совпало бы никогда — программа молча не наблюдалась.
- `Normalize-ProcessName` (`Trim()`, срез завершающего `.exe` без учёта регистра) и
  `Get-NormalizedProcesses` (плюс дедупликация без учёта регистра) применяются в
  `Set-Program`, `Test-ProgramConflict` и в карточке: разбор поля («Найти службы», «OK») и
  `add_Leave` (нормализация поля при уходе фокуса).
- Валидатор: предупреждение об именах с `.exe` в `customClients[].match` и
  `clientOverrides.<id>.match` («монитор сравнивает имена без .exe, правило не сработает»).
- `USER_INSTRUCTIONS.md`, `docs/ARCHITECTURE.md` §6.3.

### OpenSpec
- `client-configuration`: ADDED «Process names are normalized without .exe» (5 сценариев);
  дельта `process-names-without-exe` заархивирована.

### Проверки
- `tools/config-editor-test.ps1` 216 → 232: `Normalize-ProcessName` (`Happ.EXE`, `' foo.exe '`,
  `.exe`, `my.exe.tool`); `Set-Program` с `happ.exe`/`Happ.EXE`/` foo ` → `match` = `foo,happ`;
  `Test-ProgramConflict` с `xray.exe` (в т.ч. ловит уточнённое ядро Happ); валидатор —
  предупреждения про `.exe` в override и customClients; статика карточки и `Set-Program`.
  `docs-test` 187 → 189.

## [1.20.35] — 2026-12-15

### Исправлено (находка 45)
- **Валидатор (`-Validate`) ловит пересечение имён процессов между группами.** Раньше конфиг
  с `ngate` (work, override `match = happ`) и `happ` (personal) проходил проверку с 0
  замечаний, а монитор получал одно имя в `workNames` и `personalNames` — рабочая ветка
  срабатывала первой, личная проверка не выполнялась.
- `Test-ConfigIssues`: для активных клиентов собираются владельцы имён матчеров по группам
  (группа из `groups` → `defaultGroup` каталога → `group` своей программы; матчеры:
  override.match → каталог/`customClients`). Имя в обеих группах — ошибка «Процесс 'X'
  указан и в рабочей («A»), и в личной («B») группе: монитор проверит рабочую группу
  первой — личная проверка для него не сработает». Уточнения не спасают: у рабочей группы
  их нет.
- Проверки дубля `id` группы (ошибка) и `activeClients` вне групп (предупреждение) — из
  1.20.33 — остаются и покрыты тестами.
- `USER_INSTRUCTIONS.md` (валидатор), `docs/ARCHITECTURE.md` §6.3.

### OpenSpec
- `client-configuration`: ADDED «Validator reports cross-group process overlap and group
  bookkeeping errors» (4 сценария); дельта `validator-cross-group-processes` заархивирована.

### Проверки
- `tools/config-editor-test.ps1` 208 → 216: override ngate.match = happ + happ personal —
  ошибка с процессом и обеими программами; валидный конфиг — без ошибки пересечения;
  уточнённый personal xray + рабочая своя xray — ошибка; оба в рабочей — не ошибка;
  `activeClients` вне групп — предупреждение; две `personal` — ошибка. `docs-test`
  185 → 187.

## [1.20.34] — 2026-12-15

### Исправлено (находка 19, высоко)
- **Карточка не блокирует свою программу из-за неактивных записей каталога.**
  `Test-ProgramConflict` сравнивал имена процессов со **всеми** клиентами каталога и
  игнорировал уточнения матчеров: своя программа с процессом `xray` получала ошибку «Те же
  процессы уже наблюдает „Xray-core CLI"» и пять предупреждений про Happ/OneXray/Qv2ray/
  Throne/v2rayN, хотя ни один из них не наблюдается; название «Happ» блокировалось при
  неактивном Happ.
- Теперь учитываются только наблюдаемые (`Active`) записи; для неактивной записи с тем же
  названием — лишь подсказка «есть в каталоге, но не наблюдается».
- Совпадение введённого имени (без уточнений) с **уточнённым** матчером активного клиента
  (`parentName`/`pathContains`/`cmdlineContains`): в своей группе — предупреждение «ядро с
  уточнением — ваша запись заденет и его процессы», в чужой — ошибка. «Голые» матчеры —
  прежняя логика (те же процессы — ошибка; другая группа — ошибка; своя — предупреждение).
- `USER_INSTRUCTIONS.md` §«Как добавить свою программу», `docs/ARCHITECTURE.md` §6.3.

### OpenSpec
- `client-configuration`: ADDED «Program conflict check considers active clients only»
  (5 сценариев); дельта `program-conflict-active-only` заархивирована.

### Проверки
- `tools/config-editor-test.ps1` 195 → 208: пустой конфиг + общие ядра — 0/0; неактивный
  Happ не блокирует; активный Happ — название ошибка, `xray` в своей группе
  предупреждение, в чужой ошибка; `ngateclient` (голый матчер) — как раньше; старый блок
  `$eff` переведён на `Active`/`Matchers`. `docs-test` 183 → 185.

## [1.20.33] — 2026-12-15

### Исправлено (находка 18, высоко)
- **Редактор больше не обнуляет состав при v1-конфиге или id вне групп.**
  `Sync-ActiveClients` вызывался на каждом `Refresh-Ui` (включая открытие окна) и
  пересчитывал `activeClients` только из `groups`: если групп не было (схема v1) или в
  `activeClients` были id вне групп, они исчезали из памяти, а любое сохранение (даже
  смена паузы) писало пустой/усечённый `activeClients`; две группы с одним `id`
  перезаписывали друг друга.
- `Repair-ActiveClientsGroups`: при загрузке (до первого Sync и снимка `OriginalJson`) id из
  `activeClients` вне групп получают группу — `customClients.group` → `defaultGroup` каталога
  → `personal`; неизвестный id остаётся в `activeClients` (строка в `editor.log`, ошибка
  валидатора).
- `Sync-ActiveClients` накапливает членов всех групп `work`/`personal` (`+=`, затем
  уникальные) и сохраняет `activeClients` вне групп.
- Валидатор: повтор `id` группы — ошибка; `activeClients` вне групп — предупреждение.
- Документация: примеры `config.json` переведены со схемы v1 на v2
  (`USER_INSTRUCTIONS.md`, `docs/ARCHITECTURE.md`) + абзацы про миграцию.

### OpenSpec
- `client-configuration`: ADDED «Editor keeps active clients on load and sync» (5 сценариев);
  дельта `editor-keeps-active-clients` заархивирована.

### Проверки
- `tools/config-editor-test.ps1` 177 → 195: v1-конфиг → миграция и Sync; custom в `work`;
  две `personal`-группы накапливаются; неизвестный id остаётся, валидатор — ошибка;
  id вне групп Sync сохраняет; валидатор — дубль группы и предупреждение; статика вызова
  миграции до `OriginalJson`. `docs-test` 180 → 183.

## [1.20.32] — 2026-12-15

### Исправлено (находка 34)
- **«Только конструктор ярлыков» больше не теряется.** `Install-Launchers` выходил при
  пустых `locations` до вызова `Install-ShortcutBuilder`: в консольном шаге без
  найденных программ мест не было, и ответ «y» на «Установить Конструктор ярлыков»
  давал предупреждение «программы выбраны, но места ярлыков не выбраны» и не ставил
  конструктор; в GUI — то же при снятых обеих галочках мест.
- Теперь при пустых `locations` и наличии программ — предупреждение и сброс списка
  программ (их ярлыки не создаются), но шаг идёт дальше: `Install-ShortcutBuilder`
  вызывается всегда и сам подставляет рабочий стол. Без программ и мест шаг просто
  ставит конструктор, без ложного «Ни один exe не найден».
- `USER_INSTRUCTIONS.md` §«Как создать ярлыки» — пояснение про «только конструктор».

### OpenSpec
- `install-and-startup`: ADDED «Shortcut builder installs without selected apps»
  (4 сценария); дельта `shortcut-builder-without-apps` заархивирована.

### Проверки
- `tools/launcher-guard-test.ps1` 54 → 68: `Install-Launchers` с заглушками — «только
  конструктор» вызывает `Install-ShortcutBuilder` без предупреждения про места;
  программы без мест — предупреждение, конструктор ставится, ярлыков программ нет;
  программы + desktop — как раньше; программы без мест без конструктора — только
  предупреждение; статика. `docs-test` 179 → 180.

## [1.20.31] — 2026-12-15

### Исправлено (находка 33)
- **Общая служба больше не гасится по GUI одного клиента.** `Apply-ServiceStartup` решал
  «останавливать ли службу» по GUI-имени одного клиента (первый `match[].name`): для общей
  `OpenVPNService` двух клиентов установка останавливала службу, когда не запущен GUI A,
  хотя её держал работающий B — туннель B рвался. Теперь `Get-ClientServices` кладёт в
  поле `guis` GUI-имена **всех** владельцев службы (каталог → `customClients` →
  `clientOverrides`), а `Apply-ServiceStartup` останавливает службу, только если не
  запущен GUI ни одного из них (как `ServiceManager.AnyOwnerRunning` монитора). Тип запуска
  переводится как обычно; при живом GUI — строка «клиент запущен — служба не останавливается».
- ARCHITECTURE §6.1, USER_INSTRUCTIONS §«Тип запуска службы клиента».

### OpenSpec
- `install-and-startup`: ADDED «Shared service is not stopped while any owner runs»
  (4 сценария); дельта `shared-service-owner-guard` заархивирована.

### Проверки
- `tools/service-policy-test.ps1` 116 → 128: `guis` общей службы из двух клиентов;
  GUI второго владельца запущен → `Stop-Service` не вызывается, `Set-Service` вызывается;
  никто не запущен → вызывается; регрессия одного владельца; статика. `docs-test`
  177 → 179.

## [1.20.30] — 2026-12-14

### Исправлено (находка 32)
- **Уже «Вручную» службы больше не гасятся установкой и не пишутся в `serviceStartupOriginal`.**
  `Apply-ServiceStartup` пропускает службу с типом `Manual` до `Set-Service`: тип не меняется,
  `Stop-Service` не вызывается, в `serviceStartupOriginal` она не попадает (возвращать
  нечего), id только попадает в список политики `manual`. Раньше Install останавливал
  работающую Manual-службу без запущенного GUI без согласия (легенда окна обещала «не
  затрагивается») и писал `original = 'Manual'`; Update такие службы фильтровал.
- `Update`: ветка «уже Manual без политики» больше не пишет `serviceStartupOriginal =
  'Manual'` — только политику.
- Тексты согласия: легенда окна — «Серые — уже „Вручную": тип не меняется, будут
  управляться без GUI»; в консольном режиме — дополнительная строка.

### Документация
- `docs/ARCHITECTURE.md` §6.1, `USER_INSTRUCTIONS.md` §«Тип запуска службы клиента».

### OpenSpec
- `install-and-startup`: ADDED «Already-manual services keep type and are not stopped»
  (4 сценария); дельта `already-manual-services-untouched` заархивирована.

### Проверки
- `tools/service-policy-test.ps1` 97 → 116: Manual — без Set/Stop-Service и original;
  Automatic — перевод, original, остановка только без GUI; с GUI — без остановки;
  Install vs Update — одинаковый original; статика Apply/Update/текстов. `docs-test`
  175 → 177.

## [1.20.29] — 2026-12-14

### Исправлено (находка 31)
- **Установщик и `Status` видели только каталожные службы.** `Get-ClientServices` теперь
  считает службы по той же логике, что `Resolve-AppConfig` монитора: каталог
  (`service`/`services`) → `customClients` из `config.json` (id, совпадающий с
  каталожным, игнорируется) → `clientOverrides.<id>` (`services`/`service` заменяют
  список, пустое значение — служб нет). Окно согласия и `serviceStartupOriginal`
  записывают ту же службу, которую переводит монитор; при удалении тип вернётся.
- `Update` передаёт в `Get-ClientServices` существующий конфиг (`$cfg0`).
- `Get-StatusReport` и `Invoke-Status` используют `Get-ClientServices ... -IncludeMissing`:
  в отчёте и `Status -Json` видны override/custom-службы, неустановленные — с
  `installed: false`; формат строк «служба X: статус, запуск: тип» сохранён.
- ARCHITECTURE §6.1 — абзац про эффективные службы.

### OpenSpec
- `install-and-startup`: ADDED «Effective client services in installer and Status» (4
  сценария); дельта `effective-client-services` заархивирована.

### Проверки
- `tools/service-policy-test.ps1` 78 → 97: без override — регрессия; override.services /
  override.service / пустой; customClients (служба, подпись, имя процесса); клэш id с
  каталогом; равенство множеств с `Resolve-AppConfig().ServiceNames` на 4 конфигах;
  статические проверки Install/Update/Status. `docs-test` 174 → 175.

## [1.20.28] — 2026-12-14

### Исправлено (находка 21)
- **«Только Gate без прав администратора» больше не обещается.** Любой состав пишет в
  `C:\ProgramData\AppArbiter` (папка данных, ACL, `launchers.json`,
  `launchers\Start-WorkApp.ps1`), поэтому права администратора нужны всегда:
  `Invoke-Install` вызывает `Assert-Admin 'Install'` **до** экрана-знакомства и выбора
  состава (раньше — только при составе со сторожем и после первых диалогов), а раньше
  без админа установка падала в середине с сырой ошибкой `Set-Acl`/`Copy-Item`.
- **`Update` для состава «только Gate»** теперь тоже проверяет админа (безусловный
  `Assert-Admin 'Update'` до остановки монитора, `Set-DataAcl` и копирования) — раньше
  проверки не было вовсе.
- Убран комментарий «Без сторожа админ не нужен»; `-TrayOnly` (ярлык трея на исходный
  `TrayIcon.ps1`) админ-прав по-прежнему не требует.

### Документация
- `USER_INSTRUCTIONS.md`, `docs/QUICKSTART.md`: убрано обещание «без прав администратора»
  для состава «только ярлыки», добавлено пояснение (установка требует админа, ярлыки
  запускаются от пользователя); `docs/ARCHITECTURE.md` — чек-лист с ранним отказом.

### OpenSpec
- `install-and-startup`: MODIFIED «Component selection» (сценарий «Launcher only without
  admin» — ранний отказ) и «Component-aware update» (+ сценарий «Update requires
  administrator»); дельта `admin-required-for-install-and-update` заархивирована.

### Проверки
- `tools/install-flow-test.ps1` 41 → 49 (ожидание админа для «только Gate» + статические
  проверки порядка `Assert-Admin`); `tools/docs-test.ps1` 171 → 174.

## [1.20.27] — 2026-12-14

### Исправлено (находка 29)
- **Схема ACL — единый `AppArbiter.Acl.ps1`** вместо двух ручных зеркал (`Set-DataAcl`/
  `Protect-RuntimeFiles` в установщике и `Update-DataFileAcl` в мониторе), которые
  разошлись. Общий файл подключается dot-source из `AppArbiter.ps1` и
  `AppArbiterSetup.ps1`: `$ArbRuntimeFiles` (6 файлов — теперь с
  `AppArbiterShortcuts.ps1` и самим файлом схемы), `Get-ArbDataFolderRules` (эталонные
  правила Users: папка RX+создание файлов, файлы `Modify (OI)(IO)`, подпапки и файлы в них
  `RX (CI)(OI)`), `Protect-ArbScripts` (Deny записи/удаления для Users на все скрипты и
  лаунчер, идемпотентно), `Unprotect-ArbFile`, `Update-ArbLauncherScriptAcl` (RX + Deny
  лаунчера, находка 03), помощники сравнения правил. `Set-DataAcl`, `Protect-RuntimeFiles`,
  `Unprotect-RuntimeFile` и `Update-DataFileAcl` — тонкие обёртки.
- Монитор теперь защищает и `AppArbiterShortcuts.ps1` (раньше — только при полной
  установке через установщик); после тика Deny на нём восстанавливается.
- `Install-ShortcutBuilder` после копирования возвращает Deny (`Protect-RuntimeFiles`):
  при составе «только Gate + конструктор» скрипт оставался с наследуемым `Users: Modify`.
- `AppArbiter.Acl.ps1` входит в дистрибутив (LAYOUT) и в обязательный состав релиза.

### OpenSpec
- Заархивирован старый виток `service-policy-and-data-acl` (задачи выполнены с 1.12.0,
  дельты слиты в спеки CLI-архивом); «Data folder and ACL» переписана под единую схему
  (+14 сценариев), ADDED «Runtime scripts protection»; дельта `acl-single-schema`
  заархивирована. Незаархивированных витков: 6.

### Документация
- `docs/ARCHITECTURE.md` (дерево файлов, §права на папку данных), `USER_INSTRUCTIONS.md`
  (список защищённых скриптов, таблица «Состав проекта»), `docs/AGENT-GUIDE.md` (строка
  в §6), `README.md` (состав).

### Проверки
- `tools/acl-test.ps1` переписан: 25 проверок на Linux (статика схемы, списки и пути)
  + на Windows — разбор эталонных правил и живая проверка `Protect-ArbScripts`
  (Deny на `AppArbiterShortcuts.ps1` и лаунчере, идемпотентность, `Unprotect-ArbFile`),
  тик монитора возвращает Deny; `tools/docs-test.ps1` 165 → 171.

## [1.20.26] — 2026-12-14

### Документация
- `USER_INSTRUCTIONS.md`: новый раздел «Общие ядра VPN и неопознанные процессы» — как
  монитор различает `xray`/`sing-box`/… по уточнениям матчера; что происходит с «ничьим»
  ядром (вне конфликта — только `start:` в логе; при работающей рабочей группе —
  kill-first `[ambiguous, kill-first]` и вопрос трея; обратный порядок — рабочая программа
  закрывается как `[newcomer]` без вопроса); где хранится ответ (`learnedRules`,
  `learned-rules.txt`, действует после перезапуска монитора); про записи «Xray-core CLI»
  и «sing-box CLI» в каталоге. Описано окно «Статус приложений»: `Get-Process` по именам
  активных клиентов без атрибуции (чужой `xray` там виден, `learnedRules`/уточнения не
  учитываются).
- `docs/AGENT-GUIDE.md`: подраздел «Общие ядра и неопознанные процессы» (те же правила,
  формат логов `[ambiguous, kill-first]`/`[newcomer]`), исправлен устаревший пример строки
  `conflict:` на фактический формат, строка в таблице диагностики «Рабочая программа
  закрывается сразу, хотя личный VPN не запущен».
- `docs/ARCHITECTURE.md`: исправлено неверное «монитор перечитывает learned-rules.txt на
  каждом событии» — файл читается при старте (живое перечитывание — открытая находка 10).

### Проверки
- `tools/docs-test.ps1` 160 → 165 (новые разделы и исправленные формулировки).

## [1.20.25] — 2026-12-14

### Исправлено (находка 05, критично)
- **Карточка программы теряла уточнения матчеров.** `Set-Program` пересобирал `match` из
  имён процессов и писал его в `clientOverrides.<id>.match`: `xray {parentName: Happ}`
  становился «голым» `xray`, и после перезапуска монитора любой процесс xray (ядро
  v2rayN, Xray CLI) атрибутировался как Happ и гасился при работающей рабочей программе.
  Достаточно было изменить название.
- Теперь `Set-Program` сохраняет уточнения прежних эффективных матчеров
  (`Merge-ProgramMatchers`: override.match, иначе каталог/`customClients`); новые имена
  получают матчер только по `name`. `clientOverrides.<id>.match` записывается лишь если
  итоговый набор отличается от каталожного (`Test-MatchersSame`), иначе ключ `match`
  удаляется (меньше мусора в override). Для своих программ — тот же merge.
- Карточка: удаление уточнённого правила (parentName/pathContains/cmdlineContains) даёт
  предупреждение с подтверждением («OK» ещё раз); подсказка в поле процессов.

### Документация
- `USER_INSTRUCTIONS.md` (карточка: уточнения сохраняются, удаление — с предупреждением),
  `docs/ARCHITECTURE.md` (редактор, merge матчеров); OpenSpec `client-configuration`
  ADDED «Card edits keep matcher refinements».

### Проверки
- `tools/config-editor-test.ps1` 166 → 177: смена названия Happ → `match` не пишется,
  эффективные матчеры с `parentName`; добавление имени — старое с уточнением, новое без;
  удаление уточнённого xray — в списке предупреждения; merge тех же имён == каталог;
  своя программа с `pathContains` сохраняет уточнение.

## [1.20.24] — 2026-12-14

### Исправлено (находка 04, критично)
- **Правка карточки программы в редакторе молча включала политику служб «Вручную».**
  `Set-Program` для каталожной программы дописывал
  `clientOverrides.<id>.serviceStartup = 'manual'`, если ключа не было — достаточно было
  изменить название: монитор на следующем тике переводил службы программы в `Manual` и
  гасил их без GUI, а `serviceStartupOriginal` не заполнялся (после удаления тип не
  возвращался). Теперь карточка политику не задаёт: `serviceStartup` пишут только
  вкладка «Службы» (`Set-ClientServicePolicy`) и установщик (шаг согласия).
- `Set-ClientServicePolicy` с «не трогать» (`none`) удаляет ключ `serviceStartup`; если в
  override не осталось свойств — ключ программы удаляется из `clientOverrides` (и пустой
  объект не создаётся, если override не было).

### Документация
- `docs/ARCHITECTURE.md` (уточнение к `clientOverrides`); OpenSpec `service-sync` ADDED
  «Service startup policy is set only explicitly» (дельта `explicit-service-policy-only`).

### Проверки
- `tools/config-editor-test.ps1` 157 → 166: живой `Set-Program` (label меняется,
  `serviceStartup` не появляется), `Set-ClientServicePolicy` manual/none, удаление пустого
  override. Статическая проверка: `Set-Program` не назначает `serviceStartup`.

## [1.20.23] — 2026-12-14

### Исправлено (находка 03, критично)
- **Ярлыки «(проверка VPN)» могли перестать запускаться после первого тика монитора.**
  Правило `Users` для подпапок папки данных — `ReadAndExecute` с `ContainerInherit` +
  `InheritOnly` — не включало `ObjectInherit`, поэтому файлы в `launchers\` не
  наследовали `Users: RX`. После того как монитор на первом тике отключал наследование
  (`SetAccessRuleProtection($true,$true)`) и снимал все `Users`-Allow,
  `launchers\Start-WorkApp.ps1` оставался без прав для `Users`, и запуск ярлыка от
  обычного пользователя падал с `Access denied` при скрытом окне — «клик и ничего».
  Сразу после установки работало за счёт наследуемого `C:\ProgramData → Users (RX)`.
- Теперь оба зеркала (установщик `Set-DataAcl` и монитор `Update-DataFileAcl`) задают
  подпапкам `ReadAndExecute`, `ContainerInherit, ObjectInherit`, `None` (без `InheritOnly`):
  `launchers\` и файлы в ней наследуют `Users: RX`; `Modify` на файлы данных остаётся
  только в корне.
- `Update-DataFileAcl` каждый тик проверяет `launchers\Start-WorkApp.ps1`: `Users RX` и
  `Deny` записи/удаления, чинит оба ACE (существующие установки самолечатся на первом
  же тике без переустановки).
- Установщик: `Protect-RuntimeFiles` защищает лаунчер в `launchers\`; `Copy-LauncherRuntime`
  снимает запрет перед перезаписью (`Unprotect-RuntimeFile`) и защищает после.

### Документация и CI
- `docs/ARCHITECTURE.md` (§права на папку данных), OpenSpec `geo-launcher` ADDED
  «Launchers folder grants Users read access to the launcher script».
- Новый харнесс `tools/acl-test.ps1`: 10 статических проверок обоих зеркал (идут везде) +
  живая проверка `Update-DataFileAcl` через `Get-Acl` только на Windows. Подключён в
  `docs.yml` и `docs-test.ps1`.

### Проверки
- `tools/acl-test.ps1`: 10 ok, 0 FAIL (на Linux живая часть пропущена). `docs-test.ps1`
  158 → 160 (харнесс ACL и CI-шаг).

## [1.20.22] — 2026-12-14

### Исправлено (находка 65, macOS)
- **Мёртвая `gate_verdict` удалена.** `gate_main` вызывает `gate_verdict_code` (коды стран
  или `mixed`/`noanswer`), а `gate-test.sh` проверял старую функцию ru/nonru — зелёные
  тесты закрепляли не ту семантику. Матрица вердиктов теперь тестирует `gate_verdict_code`
  (`DE DE DE → DE`, `DE PL → mixed`, …) и проверяет, что `gate_main` использует именно её.
- **Личный VPN без сторожа получал проверку `страна RU` + `onFail = block`.** Если на
  вопрос установщика macOS ответить «нет» (или не указать хост), обёртка Happ/INCY
  блокировалась за границей и переопределить запрет было нельзя. Теперь личный VPN без
  сторожа создаётся вообще без проверок (`country.enabled = false`, `host.enabled = false`).
  Тест переименован в «личный VPN без сторожа: проверок нет» и проверяет запись
  `0|allow|RU|0|…|block`.

### Документация
- `macos/USER_INSTRUCTIONS.md` (поведение без сторожа), OpenSpec `geo-launcher` ADDED
  «Personal VPN without guard has no checks».

### Проверки
- `macos/tests/gate-test.sh` 159 → 161; `macos/tests/install-test.sh` 57 PASS.
- `openspec/specs/geo-launcher` +1 требование; `validate --all --strict` 14/14.

## [1.20.21] — 2026-12-14

### Исправлено (находка 12)
- **Аргументы командной строки ярлыка сохранялись, но не передавались программе.**
  `Start-WorkApp.ps1` запускал `Start-Process -FilePath $exePath` без `-ArgumentList`:
  ярлык с `args = "--profile=work"` молча запускал программу с профилем по умолчанию.
  Теперь `Get-LaunchArguments` читает `args` записи (строка передаётся целиком, кавычки
  пользователя не меняются, по пробелам не режется) и запускает с `-ArgumentList`;
  в `launcher.log` при этом добавляется `args=<длина>` (значения не пишутся).
- `Test-LaunchersFile` (установщик): предупреждение, если `args` задан, а `exePath` пуст.

### Документация
- OpenSpec: дельта `launcher-passes-args` заархивирована; `geo-launcher` ADDED «Launcher
  passes shortcut arguments»; `docs/ARCHITECTURE.md` §7.5 (формат `launcher.log`, поле
  `args=<длина>`).

### Проверки
- `tools/gate-test.ps1` 131 → 140: `Get-LaunchArguments` (пусто/строка/кавычки/hashtable/
  обрезка/null), исходник main (`$launchArgs = Get-LaunchArguments $entry`,
  `-ArgumentList $launchArgs`, `args=<длина>` в логе). `tools/docs-test.ps1` 157 → 158:
  валидатор предупреждает про `args` без `exePath`.

## [1.20.20] — 2026-12-14

### Исправлено (находка 56)
- **macOS HTTP-проверка хоста читала `.curlrc` и ходила через прокси:** `gate_host_probe http`
  теперь зовёт `curl -q … --noproxy '*' -L --max-redirs 5 -4` (`-q` первым аргументом;
  гео-пробы уже были исправлены в 1.20.13). Прокси больше не подменяет результат.
- **Windows `Test-HttpHost` шёл через системный/пользовательский прокси:** добавлено
  `$req.Proxy = $null`. Fallback гео-пробы без `curl.exe` (`Invoke-RestMethod`) на время
  запроса снимает `[System.Net.WebRequest]::DefaultWebProxy` и восстанавливает после.
- **`timeoutSec` сторожа расходился:** `New-GuardCheck` создавал 2 с при дефолте 3 с в
  лаунчере/карточке/обычных ярлыках. Теперь единый дефолт 3 с; карточка сохраняет
  `timeoutSec` существующей записи (новым — 3) вместо перезаписи на 3.

### Документация
- OpenSpec: дельта `probe-no-proxy-and-uniform-timeout` заархивирована; `geo-launcher`
  ADDED «Host probes bypass .curlrc and proxy» и «Uniform host probe timeout default».

### Проверки
- `tools/gate-test.ps1` 126 → 131: `Test-HttpHost` без прокси, fallback без прокси,
  `New-GuardCheck` timeoutSec = 3, установщик без `timeoutSec = 2`, карточка сохраняет
  таймаут записи. `macos/tests/gate-test.sh` 157 → 159: аргументы curl `-q` (первым) и
  `--noproxy '*'` у HTTP-пробы хоста.

## [1.20.19] — 2026-12-14

### Исправлено
- **HTTP-проверка хоста на macOS не шла по редиректам** (находка 15): `curl` без `-L`,
  успех только при коде 200 — health-URL с `302 → 200` давал «недоступен», тогда как
  Windows (`AllowAutoRedirect`) шёл по редиректу. Теперь `curl -s -L --max-redirs 5 -4`.
- **Сторож личного VPN fail-open на ответах 4xx/5xx:** портал за SSO отвечает 302→403/401
  при включённом рабочем VPN, а обе платформы считали это «хост недоступен» → ярлык личного
  VPN запускался при работающем рабочем. Теперь при ожидании `down` доступным считается
  любой полученный HTTP-ответ (4xx/5xx тоже), для ожидания `up` успех — 2xx/3xx,
  недоступен — только при отсутствии ответа/таймауте. Windows: `Test-HttpHost -ExpectDown`,
  `MaximumAutomaticRedirections = 5`, `Test-HostCheck` передаёт `expect`; macOS: probe
  получает 6-й аргумент `expect`.

### Документация
- OpenSpec: дельта `host-http-redirect-and-guard-answers` заархивирована; `geo-launcher`
  ADDED «Host check over HTTP»; `USER_INSTRUCTIONS.md`, `ARCHITECTURE.md`.

### Проверки
- `tools/gate-test.ps1` 115 → 126: мини-HTTP-сервер на loopback (302→200, 403, 500, нет
  соединения) — expect up/down, лимит редиректов 5, паритет с macOS.
- `macos/tests/gate-test.sh` 143 → 157: заглушка curl (аргументы `-L`, `--max-redirs 5`,
  `-4`), коды 200/204/302/401/403/500/000 для up и down, сквозной сторож по HTTP (403 →
  `cancel`).

## [1.20.18] — 2026-12-14

### Изменено
- **Отчёт о провале показывает результат всех включённых проверок.** Если включены страна
  и хост, выполняются обе, но в окне (блок, вопрос «Всё равно запустить?», ручная проверка,
  allow-отчёт) печаталась только провалившаяся. Теперь отчёт собирается из строк каждой
  проверки: пройденная страна — «Проверка страны пройдена: регион RU.» со значениями
  сервисов, пройденный хост — «Проверка хоста …: доступен (ожидалось — доступен) — пройдена.»,
  провал — как раньше (Windows: `$reportLines`, macOS: `_m_fail_lines`).
- Карточка ярлыка: горизонтальные линии-разделители между блоками (линия/программа/
  аргументы; проверка страны; проверка хоста; если не прошла; где создать ярлык);
  блоки ниже сдвинуты, окно 640x642.

### Документация
- OpenSpec: дельта `failure-report-lists-all-checks` заархивирована; `geo-launcher`
  ADDED «Failure report lists every enabled check»; `USER_INSTRUCTIONS.md`.

### Проверки
- `tools/gate-test.ps1` 110 → 115; `macos/tests/gate-test.sh` 139 → 143 (сквозной: страна RU
  пройдена + хост провален + block → в окне обе строки);`tools/launcher-guard-test.ps1`
  48 → 54 (разделители, сдвиги блоков, размер карточки).

## [1.20.17] — 2026-12-14

### Исправлено
- **В карточке ярлыка радиокнопки были одной группой.** «должна быть» / «должна быть НЕ»
  и «должен быть доступен» / «должен быть недоступен» добавлялись в одну форму, а WinForms
  взаимоисключает радиокнопки в пределах контейнера: при открытии карточки могли быть
  отмечены сразу «должна быть» и «должен быть доступен», а клик в одной паре сбрасывал
  выбор в другой (для записи личного VPN сохранение могло молча превратить `deny` в `allow`).
  Теперь каждая пара — в своём Panel (`$pnlCountry`, `$pnlHost`), группы независимы.
  Подпись «должен быть недоступен (личный VPN)» расширена до 340 px.
- **Конструктор ярлыков обрезал двухстрочный статус под кнопками.** Высота `lblStatus`
  была 20 px — вторая строка («Windows сохраняет дату создания файла…») обрезалась.
  Теперь 42 px, окно 860x472, минимальный размер 720x520.

### Проверки
- `tools/launcher-guard-test.ps1` 43 → 48: радио страны и хоста — в своих Panel, ни одно
  из четырёх не добавляется в форму напрямую; статус 42 px; ClientSize 860x472.

## [1.20.16] — 2026-12-14

### Исправлено
- **Ветка «неизвестно» обходила `onFail = block` при определённом провале хоста.**
  Если включены обе проверки, гео-сервисы молчат (`noanswer`/`mixed`), а проверка хоста
  дала определённый провал (хост недоступен при ожидании «доступен»; у сторожа — хост
  отвечает при ожидании «недоступен»), показывался вопрос «Всё равно запустить?» вместо
  запрета по `onFail`. Теперь решение принимает чистая функция `Get-GateAction`
  (Windows) / `gate_decide` (macOS): определённый провал любой проверки решает по `onFail`
  (`block` — запрет, `warn` — вопрос, `allow` — отчёт 3 с и `override`); вопрос о ручной
  проверке — только когда вердикт страны не определён и определённого провала нет.

### Документация
- `docs/ARCHITECTURE.md` §12.4 (таблица решений переписана под фактическую матрицу),
  `USER_INSTRUCTIONS.md` (абзац про приоритет определённого провала).
- OpenSpec: дельта `gate-decision-matrix` заархивирована; `geo-launcher` MODIFIED
  «Launch decision matrix» (6 сценариев); `validate --all --strict` 14/14.

### Проверки
- `tools/gate-test.ps1` 93 → 110: 15 строк матрицы `Get-GateAction` (страна/хост/onFail
  в разных сочетаниях) + проверка main. `macos/tests/gate-test.sh` 123 → 139:
  13 строк `gate_decide` + сквозной `gate_main` (noanswer + провал хоста + block →
  `cancel`, без вопроса «Всё равно запустить»).

## [1.20.15] — 2026-12-14

### Исправлено
- **Настройки ярлыка личного VPN нельзя было изменить.** Карточка конструктора с
  1.20.9 блокировала переключатель «должен быть доступен» и принудительно ставила
  `expect = down` при сохранении — правка настроек и пересоздание ярлыка ничего не
  меняли. Теперь карточка по-прежнему предлагает «должен быть недоступен (личный VPN)»
  и показывает подсказку, но переключатель доступен; при сохранении применяется выбор,
  а признак `guard` остаётся только пока проверка хоста включена и `expect = down` —
  иначе запись становится обычной (пометка «личный VPN» снимается).
- **Watch множил окна «Закрыто: …» на один конфликт.** Каждый убитый процесс (Happ,
  затем happd, xray) показывал своё окно. Теперь жертвы копятся ~0,7 с и показываются
  одним окном списком («Закрыто: Happ, happd, xray»); пока окно на экране, новых окон
  нет; повторные события по PID окно не дублируют.

### Документация
- `docs/ARCHITECTURE.md` §3.2 (окно конфликта), `USER_INSTRUCTIONS.md` (настройки
  записи личного VPN можно менять).
- OpenSpec: дельта `guard-editable-and-conflict-window` заархивирована; `geo-launcher`
  MODIFIED «Guard record is marked in launchers.json», `process-conflict-guard`
  MODIFIED «Kill the newcomer»; `validate --all --strict` 14/14.

### Проверки
- `tools/monitor-guard-test.ps1` 15 → 18 (ReportConflict/WarnLoop, нет ShowWarningAsync,
  все убийцы сообщают через ReportConflict). `tools/launcher-guard-test.ps1` 38 → 43
  (переключатель не заблокирован, expect не форсится, guard сбрасывается, подсказка).

## [1.20.14] — 2026-12-14

### Изменено
- **Отчёт о проверках перед запуском теперь показывается всегда.** Раньше окно на
  успехе было только при включённой проверке страны: если работала одна проверка хоста
  (сторож личного VPN), если проверок не было вовсе или при `onFail = allow` (провал,
  запускать всегда) программа запускалась молча. Теперь окно-отчёт на 3 секунды с
  автозакрытием показывается во всех случаях, затем программа запускается сама.
- Отчёт об успехе: «Проверка страны пройдена: регион RU.» + значения сервисов;
  «Проверка хоста <способ> <хост>:<порт>: <состояние> (ожидалось — <ожидание>) — пройдена.»;
  «Проверки не настроены: ни страна, ни хост не проверяются.»; завершает отчёт строка
  «Запускаю <программа>. Окно закроется через 3 секунды.» (Windows: `Format-SuccessReport`,
  macOS: `gate_success_text`).
- `onFail = allow` при провале: окно с отчётом о провале (3 с, предупреждение), затем запуск
  (`action=override`) — без тихого запуска.

### Документация
- `docs/ARCHITECTURE.md` §12.4 (таблица решений, актуальное описание диалогов: WinForms
  вместо WScript.Shell.Popup), `USER_INSTRUCTIONS.md`, `docs/TESTING-macOS.md`.
- OpenSpec: дельта `gate-always-report-on-launch` заархивирована; в `geo-launcher`
  MODIFIED «Success confirmation window» и ADDED «Allow policy reports before launch»;
  `validate --all --strict` 14/14.

### Проверки
- `tools/gate-test.ps1` 80 → 93: `Format-SuccessReport` (страна/только хост/обе/без проверок,
  ожидание up и down), исходник — успех и `onFail=allow` показывают окно 3 с.
- `macos/tests/gate-test.sh` 105 → 123 PASS: `gate_success_text` + сквозные `gate_main`
  (только хост → окно «Проверка хоста» и 3 с; `allow` → окно «Проверка не пройдена» и override).

## [1.20.13] — 2026-12-14

### Исправлено
- **Страна вне РФ превращалась в «mixed» и вместо блокировки показывала вопрос.**
  `Normalize-Country` (Windows) и `gate_normalize` (macOS) знали только `russia` /
  `russian federation`, а `api.ipapi.is` отдаёт полное имя (`Poland`, `Germany`,
  `United States`): другая страна становилась псевдо-кодом `POLAND` → два разных кода
  → `mixed` → вопрос «запустить?» вместо `onFail=block`. Теперь в обоих скриптах таблица
  ~335 английских имён ISO 3166-1 (плюс распространённые варианты: Russian Federation,
  United Kingdom, South Korea…) → ISO-код; всё нераспознанное (JSON ошибки, HTML,
  текст) → пусто = «нет ответа», а не страна. JSON: `country_code` предпочитается `country`.
- **Тело HTTP-ошибки считалось ответом.** curl в гео-пробе вызывался без `-f`:
  `ipinfo.io/country` отдаёт 429 с JSON, этот JSON уходил в «страну» и давал `mixed`
  даже в России. Теперь `curl -q -4 -s -S -f --noproxy '*' --max-time 2` (Windows и macOS):
  HTTP ≥ 400 → ошибка запроса → сервис пишется `none`, тело в лог не попадает.

### Документация
- `docs/ARCHITECTURE.md` §12.3 (транспорт и нормализация), `USER_INSTRUCTIONS.md`
  (таблица сервисов, HTTP-ошибка = нет ответа).
- OpenSpec: дельта `gate-country-names-and-http-errors` заархивирована; спека
  `geo-launcher` — требования «Country value normalization» и
  «Geo probe treats HTTP errors as no answer»; `validate --all --strict` 14/14.

### Проверки
- `tools/gate-test.ps1` 52 → 80: имена стран, мусор, вердикты (`DE,DE,DE` → `DE`,
  `DE,PL,DE` → `mixed`, три пустых → `noanswer`), стаб curl: флаги `-f -q --noproxy -4`,
  429 exit 22 → нет ответа, тело 429 с кодом 0 → не страна, `Poland`→`PL`, `Germany`→`DE`,
  `cf loc=DE`→`DE`.
- `macos/tests/gate-test.sh` 91 → 105 PASS (те же случаи + журнал аргументов curl).

## [1.20.12] — 2026-12-14

### Исправлено
- **Watch гасил уже работающий личный VPN вместо нового рабочего запуска.** При открытом
  Happ старт NGate убивал Happ: ветка `_workNames` в `OnProcessStart` звала
  `CheckInitialState`, который завершает личные процессы. Это противоречило спеке
  («убивать новичка») и сценарию «Citrix in work group». Теперь симметрично: уже
  работающая группа имеет приоритет — стартующий процесс противоположной группы
  закрывается через `taskkill /F /T` (`KillNewcomer`, лог `conflict: … [newcomer]`,
  `stats.log`, окно). `PersonalRunning()` не считает learned-ignore клиентом.
- **Служба после закрытия приложения останавливалась через ~12 с вместо 2 с.**
  `ServiceManager.PollLoop` перед каждой остановкой делал `Thread.Sleep(_graceSec)`
  (10 с) под общим `lock` — простой всех правил; `StartupGraceSec` должен действовать
  только первые секунды после старта монитора. Теперь в grace только наблюдение
  (`_startedAt` + `inStartupGrace`), остановка через `StopDelay` (2 с); после закрытия
  Happ служба `HappService` и её процесс `happd` завершаются штатно.
- **Окно конфликта** больше не советует «перезапустить рабочий клиент»: объясняет
  правило приоритета уже запущенной группы.

### Документация
- `docs/ARCHITECTURE.md` §3.2/3.3: убраны устаревшие «дебаунс 2 секунды» и «самый
  молодой процесс», описаны приоритет новичка и grace только на старте монитора.
- `USER_INSTRUCTIONS.md`: актуальные строки `monitor.log` для остановки службы
  (`service: Happ exited, will stop HappService in 2s` → `service: HappService stopped`),
  роль `happd.exe` как процесса службы.
- OpenSpec: дельта `newcomer-priority-and-service-grace` заархивирована;
  `process-conflict-guard` (Citrix — новичок-жертва, сценарий «Work newcomer is the victim»)
  и `service-sync` (grace приложения, «App close after grace»); `validate --all --strict` 14/14.

### Проверки
- Новый `tools/monitor-guard-test.ps1`: 15 проверок по исходнику `AppArbiter.ps1`
  (ветки `OnProcessStart`, `PersonalRunning`, `KillNewcomer`, отсутствие `Thread.Sleep(_graceSec)`,
  `inStartupGrace`, текст окна). `gate-test` 52, `config-editor-test` 157,
  `install-flow-test` 41, `docs-test` 157, `launcher-guard-test` 38, `service-policy-test` 78.

## [1.20.11] — 2026-12-14

### Исправлено
- **Сторож личного VPN всё равно терялся, если личный клиент найден один.** `Ensure-LauncherLists`
  присваивал `$script:PersonalLauncherApps = Build-PersonalLauncherList $catalog` без `@(...)`:
  PowerShell разворачивает массив из одного элемента (Happ) в голую хеш-таблицу, а
  `$PersonalLauncherApps[0]` для хеш-таблицы — это поиск ключа 0 → `$null`. В итоге `appId`
  сторожа был пустым: установщик не создавал запись сторожа, Happ получал обычный ярлык
  «проверка страны = RU» (строка `install.log` 1.20.10: «личный VPN= ping <хост>:443» — пустое
  имя программы). Теперь оба списка оборачиваются в `@(...)`; та же проблема закрыта для
  обычного списка ярлыков при единственном найденном приложении.

### Проверки
- `install-flow-test.ps1` 35 → 41: демо разворачивания одиночного результата функции,
  `Ensure-LauncherLists` на каталоге с одним личным клиентом (оба списка — массивы,
  индексация даёт `happ`). `gate-test` 52, `config-editor-test` 157, `docs-test` 157,
  `launcher-guard-test` 38. OpenSpec: дельта `launcher-lists-array-unroll` заархивирована,
  спека `geo-launcher` обновлена, `validate --all --strict` 14/14.

## [1.20.10] — 2026-12-14

### Исправлено
- **Шаг ярлыков молча терял сторожа личного VPN.** Галочка «Ярлык личного VPN» с пустым
  полем «Рабочий хост» показывала сообщение, но диалог всё равно закрывался: установка
  шла дальше, Happ получал обычный ярлык с проверкой страны RU (подтверждено
  `install.log` 1.20.9). Теперь окно сообщает об ошибке и возвращает диалог с
  сохранёнными отметками, пока хост не заполнен или галочка не снята. В консоли
  вопрос о хосте повторяется до трёх раз.
- **Диалог ярлыков не влезал в экран 1366×768** (высота 760 px + рамка): кнопка OK и
  подсказка обрезались. Диалог ограничен рабочей областью экрана и получил прокрутку.
- **Happ в списке обычных ярлыков путался со сторожем.** Подпись списка теперь
  «Обычные ярлыки — проверка страны = RU»; сторож в том же диалоге заменяет обычный
  ярлык той же программы ещё до записи (одна программа — один ярлык).
- **Диагностика шага ярлыков:** в `install.log` пишется строка «шаг ярлыков:
  обычные=[…] места=[…] конструктор=… личный VPN=…» (со способом и хостом сторожа).

### Проверки
- `install-flow-test.ps1` 29 → 35: переспрос хоста, AutoScroll/WorkingArea, замена
  обычного ярлыка сторожем, строка «шаг ярлыков:» в логе, подпись списка, консольный
  переспрос. `gate-test` 52, `config-editor-test` 157, `docs-test` 157,
  `launcher-guard-test` 38. OpenSpec: дельта `guard-dialog-required-host`
  заархивирована, спека `geo-launcher` обновлена, `validate --all --strict` 14/14.

## [1.20.9] — 2026-12-14

### Исправлено
- **Ярлык «Конструктор ярлыков» оставался после удаления.** Удаление снимало только
  ярлыки из `launchers.json`, а ярлык конструктора создаётся установщиком отдельно.
  Теперь `Remove-LauncherShortcuts` снимает `Конструктор ярлыков.lnk` с рабочего стола
  и из меню Пуск.
- **Вкладка «Службы» редактора: кнопки наезжали на поля.** Правка 1.20.8 подняла поля
  задержки и проверки служб на высоту ряда кнопок «Вручную»/«Не менять». Поля
  опущены под кнопки (408/410) — зазор 6 px, кромка страницы с запасом.
- **Сторож личного VPN не переживал правку в Конструкторе.** Запись сторожа не имела
  признака «это личный VPN», поэтому карточка конструктора показывала «хост должен
  быть доступен», и сохранение переворачивало смысл проверки (запуск при включённом
  рабочем VPN). Теперь установщик пишет `guard: true`, конструктор читает и сохраняет
  признак, у такой записи заголовок «(личный VPN)», переключатель «доступен» заблокирован,
  а `expect` принудительно `down`.
- **Установщик молча пропускал ярлык сторожа.** Если программа или exe не найдены,
  печатается ошибка «Ярлык личного VPN НЕ создан: …» с подсказкой про конструктор
  (и строка попадает в `install.log`).

### Изменено
- Сообщение «Создать ярлыки» в конструкторе показывает время перезаписи и поясняет,
  что Windows сохраняет дату создания `.lnk` (свежесть — по «Дате изменения»).

### Проверки
- `launcher-guard-test.ps1` 29 → 38: сквозной `Install-Launchers` с записью в
  `launchers.json` (guard, `expect=down`, страна off, старые записи целы) и проверка
  удаления ярлыка конструктора. `config-editor-test.ps1` 157 (раскладка «Служб»),
  `docs-test.ps1` 157, `install-flow-test.ps1` 29, `gate-test.ps1` 52.
- OpenSpec: дельты `personal-vpn-guard` (признак записи и отчёт об отказе) и
  `uninstall-builder-shortcut` заархивированы, спеки `geo-launcher` и
  `install-and-startup` обновлены; `validate --all --strict` 14/14.

## [1.20.8] — 2026-12-14

### Исправлено
- **Служебные числа в окнах Gate.** Пять вызовов `Show-Popup` в `Start-WorkApp.ps1`
  передавали аргументы через запятые — в PowerShell это один аргумент-массив, текст
  склеивался («Запуск Happ заблокирован. 0 AppArbiter — проверка VPN 16»), а
  заголовок окна оставался пустым. Исправлено на пробелы; в `gate-test.ps1` добавлена
  статическая проверка на такой шаблон вызова.
- **Кнопки редактора срезались нижней кромкой вкладок.** Ряд «Добавить программу…
  → В рабочее» и поля вкладки «Службы» стояли вплотную к границе страницы (запаса
  не было, на 125% — срез больше). Список укорочен до 384, кнопки и поля подняты.
- **Пункт «Конструктор ярлыков…» в трее при составе «только Watch».** Файл утилиты
  копируется при любом составе, поэтому пункт меню теперь проверяет и папку
  `launchers` (признак компонента Gate).
- **Ярлыки для CLI-ядер.** Поиск exe выдавал `xray.exe` и `sing-box.exe` из папки
  Happ за «программы»: список шага ярлыков и выпадающий список сторожа предлагали
  их, и ярлыки создавались для ядер без GUI. Каталог помечает их `noLauncher: true`,
  оба списка их исключают (монитор продолжает наблюдать их процессы).

### Добавлено
- **Лог установщика `install.log`.** Все шаги и сообщения установки/обновления/
  настройки пишутся в `C:\ProgramData\AppArbiter\install.log` (ротация при 1 МБ,
  `install.log.old`): выбранные клиенты, ярлыки и сторож, что создано. Появился по
  итогам проверки 1.20.7 — вывод консоли установки сохранить было нельзя.

### Проверки
- `gate-test.ps1` +1 (вызовы `Show-Popup` без массива аргументов);
  `config-editor-test.ps1` +3 (раскладка вкладок по исходнику);
  `install-flow-test.ps1` +5 (исключение CLI-ядер из обоих списков, запись в
  `install.log`); `docs-test.ps1` +4 (пункт трея по компоненту Gate, лог
  установщика, `noLauncher` в каталоге). Итог: 52/52, 156/156, 29 ok, 155/155.

## [1.20.7] — 2026-12-14

### Исправлено
- **Проверка хоста в Gate не работала никогда.** `Test-HostCheck` читал поля через
  `PSObject.Properties.Name -contains`, а основной поток `Start-WorkApp.ps1` передавал
  ему **хеш-таблицу**, у которой таким способом видны только служебные имена
  (`Count`, `Keys`, `Values`…): метод оставался `tcp`, хост — пустым, порт — 443,
  и любая проверка хоста возвращала `TCP :443:down`. Последствия: сторож личного VPN
  считал рабочий VPN выключенным и запускал личный при включённом рабочем (fail-open);
  ярлык с ожиданием «доступен» и `onFail=block` не запускал программу никогда.
  Поля теперь читает общий `Get-EntryValue` (Hashtable и PSCustomObject), тот же
  хелпер, что в установщике; сценарий «выбранный способ проверки используется» из
  витка `personal-vpn-guard` заработал как задан.

### Проверки
- `tools/gate-test.ps1` — 10 новых проверок (итого 51/51): открытый и закрытый TCP-порт
  на loopback, `ping`/`http` в `Detail`, эквивалентность Hashtable и PSCustomObject,
  умолчания пустой записи. До исправления открытый порт давал `Up=False, Detail='TCP :443'`
  (воспроизведено на вырезке функций).

## [1.20.6] — 2026-12-13

### Исправлено
- **Пауза без сообщений между окнами установки.** После выбора состава установщик молча
  обходил Program Files, Program Files (x86) и LocalAppData на глубину 4 — дважды за запуск,
  а при создании ярлыка личного VPN ещё несколько раз. Теперь:
  - каждая долгая операция начинается строкой в консоли, а при установке с окнами —
    карточкой «AppArbiter — установка» (закрывается сама);
  - поиск выполняется один раз за запуск и переиспользуется (`Get-ExeIndex` с кэшем);
  - списки программ строятся не после выбора состава, а непосредственно перед окном ярлыков
    (`Ensure-LauncherLists`); для состава «только Watch» поиск не выполняется вовсе;
  - в консоли печатается итог поиска и его длительность.

### Изменено
- Обход дисков переведён на средства .NET: без объекта PowerShell на каждый файл и без захода
  в junction и символьные ссылки. На синтетическом дереве из 6000 файлов время одного обхода
  не изменилось; выигрыш даёт только отказ от повторных обходов.
- Установщик сообщает перед копированием файлов, настройкой прав, регистрацией задачи
  и перед ожиданием запуска монитора (3 с).

### Проверки
- Новый харнесс `tools/exe-index-test.ps1` — 33 проверки: глубина 4 и отсечение глубины 5,
  папка без доступа, символьная ссылка, имена вида `name.exe1`, кэш и сброс, `Find-AnyExe`,
  однократный вызов `Ensure-LauncherLists`, сообщения и карточки по исходнику. Шаг в CI.
- Новый харнесс `tools/install-flow-test.ps1` — 24 проверки: порядок сообщений для составов
  «Watch + Gate», «только Watch», «только Gate» и для тихой установки; подтверждает, что
  поиск программ не выполняется без ярлыков. Шаг в CI.
- Карточка «подождите» на настоящей Windows визуально не проверялась: в среде без Windows Forms
  установщик переходит на сообщения только в консоли.


## [1.20.5] — 2026-12-13

### Исправлено
- **Ярлык личного VPN получал проверку страны вместо проверки хоста.** `Install-Launchers`
  определял выбор сторожа через `$sel.PSObject.Properties.Name`, а `$sel` — хеш-таблица,
  у которой так видны только служебные свойства. Условие всегда было ложным: сторож
  не создавался, а ярлык появлялся как обычный ярлык рабочего ПО с проверкой «страна = RU».
  Теперь выбор разбирает `Get-GuardSelection` через `Get-EntryValue`; работает и хеш-таблица,
  и `PSCustomObject`, проверяются `enabled`, `appId` и хост, приводятся способ и порт.
- **Личный VPN создавал несколько ярлыков.** Запись сторожа теперь всегда получает
  `locations = @('desktop')` и не зависит от отмеченных мест ярлыков; если тот же клиент
  выбран ещё и в списке рабочих, его обычная запись снимается — одна программа, один ярлык.
  Лишний ярлык, оставшийся от прошлой установки в другом месте, удаляется.
- Подсказка шага: программы из списка получают проверку страны, блок личного VPN —
  проверку хоста и один ярлык на рабочем столе.

### Проверки
- Новый харнесс `tools/launcher-guard-test.ps1` — 28 проверок (хеш-таблица и `PSCustomObject`,
  выключенный и неполный выбор, способ и порт по умолчанию, поля `New-GuardCheck`,
  места ярлыков и снятие дубликата по исходнику). Шаг в CI `docs.yml`.
- `docs-test` — 141 проверка.


## [1.20.4] — 2026-12-13

### Добавлено
- **macOS-архив: руководство для агента.** `AGENT-GUIDE.md` (самодостаточное, только
  про Gate: команды установки, `set-AppArbiterGateCheck.sh`, формат `launchers.conf`,
  разбор лога, диагностика, запреты, метка `UNKNOWN`) и `agent-manifest.json`
  с платформенными командами. В архиве теперь 10 файлов.
- Ссылки на агентское руководство из `QUICKSTART.md` и `USER_INSTRUCTIONS.md` (macOS).

### Проверки
- `docs-test` — 137 проверок: разделы macOS-руководства, длина ≤ 150 строк, ссылки
  из пользовательских документов, наличие обоих файлов в поставке.


## [1.20.3] — 2026-12-12

### Исправлено
- **«Последняя версия» в README вела на 1.10.0.** Ссылка `releases/latest` исправна,
  но с 1.10.0 ни один релиз не публиковался, поэтому GitHub открывал декабрьскую
  сборку. Формулировки заменены на «последний опубликованный релиз» с пояснением:
  если релиз старее текущей версии, сборка ещё не публиковалась (README, QUICKSTART,
  USER_INSTRUCTIONS, macOS-документация, AGENT-GUIDE, SECURITY).

### Добавлено
- **`tools/release-check.py`** — сверяет `$AppVersion` и `G_VERSION` с последним
  релизом на GitHub, печатает расхождение, подсказывает команду `git tag vX.Y.Z`,
  в CI выводит предупреждение-аннотацию; `--strict` — код 1, `--json` — машиночитаемо.
- CI `docs.yml`: шаг сверки с релизом (не блокирует сборку, но виден в аннотациях).


## [1.20.2] — 2026-12-12

### Исправлено
- **Список программ в блоке «Ярлык личного VPN» был жёстко задан** (Happ и INCY).
  Теперь он строится по каталогу: берутся клиенты с `defaultGroup = personal`,
  у которых найден исполняемый файл. Если не найдено ни одного — прежняя пара
  Happ/INCY, чтобы шаг остался рабочим.

### Изменено
- Подсказка шага объясняет источник списка: «установленные клиенты из каталога
  AppArbiter (личная группа)», и что делать, если программы нет. То же — в консоли,
  `docs/QUICKSTART.md` и `USER_INSTRUCTIONS.md`.


## [1.20.1] — 2026-12-12

### Изменено
- **Шаг «Ярлык личного VPN» объясняет себя.** В окне появился текст: что делает ярлык,
  что проверяется, что означает доступный и недоступный хост. Добавлена кнопка
  «Что это?» с подробным разбором и три подписи способов проверки
  («TCP host:port — надёжнее», «ping — часто режется файрволом», «HTTP 200 — ждёт код 200»).
- Консольный режим печатает то же объяснение до вопроса; после создания ярлыка
  выводится строка вида «проверка: tcp — не запустится, если corp.local:443 доступен».
- `docs/QUICKSTART.md`: короткий раздел про этот шаг и его смысл.


## [1.20.0] — 2026-12-12

### Исправлено
- **Шаг «личная группа — VPN-клиенты» без номера.** Заголовок окна теперь содержит
  «Шаг N из X» — раньше номер печатался только в консоли.
- **Подсказка на шаге выбора клиентов обрезалась.** Окно выросло (520×566): текст
  про пометку «не тестировался» и путь к своему клиенту помещается целиком.
- **Шаг ярлыков предлагал только три программы.** Теперь список строится по каталогу
  и найденным в системе exe: любой установленный клиент (Happ, INCY, FlClash,
  WireGuard и остальные), а не только NGate, IVA и Onyx.
- **Поле «Порт» больше не мешает.** В установщике оно неактивно для способа `ping`;
  в конструкторе ярлыка активно только для `tcp`.
- **Хост и URL в конструкторе больше не дублируются.** Для `http` активно только
  поле URL: хост и порт берутся из него; для `tcp` — хост и порт; для `ping` — хост.

### Изменено
- **Документация macOS разделена.** `QUICKSTART.md` — короткий старт (установка,
  проверки, удаление, ссылки); `USER_INSTRUCTIONS.md` — полное руководство
  (параметры, формат `launchers.conf`, поведение, ограничения, диагностика).
  Оба файла входят в macOS-архив.

### Примечание
- Текст «3 AppArbiter — проверка VPN 64» во всплывающем окне относится к старым
  сборкам с `WScript.Shell.Popup`. В текущей версии окно рисуется на WinForms и
  служебных чисел не содержит; харнесс `docs-test` следит, чтобы `WScript.Popup`
  не вернулся.


## [1.19.3] — 2026-12-12

### Изменено
- **`docs/TESTING-macOS.md` актуализирован:** версия линии `macos-1.8`, установка через
  `--app`, 15 пунктов проверки, проверки сторожа рабочего VPN на подставных адресах
  (`1.1.1.1` — включён, `192.0.2.1` — выключен), сохранение настроек при переустановке,
  что прислать и границы защиты.
- **macOS Gate:** подсказка «Похоже, рабочий VPN включён…» при провале проверки
  `expect=down`; версия 1.19.3, поставка пересобрана.

## [1.19.2] — 2026-12-12

### Добавлено
- **`tools/bump-version.py` — единая смена версии.** Один вызов обновляет
  `$AppVersion` в пяти PS-файлах, `G_VERSION` в macOS-скриптах, текущую версию и
  macOS-версию в README, версию в `docs/ARCHITECTURE.md`, заголовок
  `USER_INSTRUCTIONS.md`, пример строки лога в `docs/AGENT-GUIDE.md` и вставляет
  заготовку раздела в CHANGELOG. Ключи: `--dry-run`, `--macos`, `--date`,
  `--no-check`, `--self-test`; после правки сам запускает `docs-test`.
- CI `docs.yml`: шаг самотеста `bump-version.py --self-test`.
- `AGENTS.md`: как менять версию одной командой.

### Исправлено
- `USER_INSTRUCTIONS.md`: раздел «Ярлык для личного VPN» стоял выше заголовка
  документа; описание заголовка окна ссылалось на версию 1.15.0.

## [1.19.1] — 2026-12-12

### Исправлено
- **Устаревшие номера версий в документации.** `SECURITY.md` обещал поддержку
  «1.9.x и macos-1.0», шаблон issue просил «1.9.1», заголовок `USER_INSTRUCTIONS.md`
  остался на 1.15.0, README — на macos-1.0, `docs/ARCHITECTURE.md` — на macos-1.0
  в заголовках, `docs/TESTING-macOS.md` — на конкретном архиве 1.16.0.
  Теперь `SECURITY.md` и шаблон issue не содержат номеров вовсе, остальные файлы
  указывают текущую версию.

### Добавлено
- **Защита от дрейфа версий в `tools/docs-test.ps1`** (90 проверок): заголовки
  README/USER_INSTRUCTIONS/ARCHITECTURE сверяются с `$AppVersion`, macOS-версия —
  с `G_VERSION`, имена архивов в документах обязаны быть плейсхолдером или текущей
  версией, а скан всех `.md/.ps1/.sh/.yml/.json/.cmd` не находит старых `macos-N.M`.
- **CI-задание «Документация и версии»** (`.github/workflows/docs.yml`): на каждый
  push и pull request гоняет `docs-test`, `check-ps` и `check-sh`, поэтому дрейф
  версий и битые ссылки падают в сборке, а не находятся глазами.

## [1.19.0] — 2026-12-12

### Добавлено
- **`-Action Status -Json`** — состояние машиночитаемо: задача, компоненты, процессы,
  `config.schemaVersion`, активные клиенты, службы с типом запуска, ярлыки с разбором
  проверок (`personalVpnGuard`, `country`, `host`, `onFail`), пути к логам.
- **`-Action Validate [-Json]`** — одна команда проверки: `config.json` через валидатор
  редактора и `launchers.json` локально (JSON, дубликаты id, `exePath`, `host.method`,
  `host.expect`, `country.mode/code`, `onFail`). Код выхода 0/1.
- **`docs/agent-manifest.json`** — машинный манифест: платформы, команды, параметры,
  коды выхода, файлы, критерии проверки, запреты и список `unknown`.
- Указатель в `AGENTS.md`: агент пользователя отправляется в `docs/AGENT-GUIDE.md`.

### Изменено
- `docs/AGENT-GUIDE.md` переписан в стиле STE (одно действие на предложение, условие
  перед действием, явные МОЖЕТЕ / НЕ ДОЛЖНЫ, метки `UNKNOWN:`); добавлены новые команды
  и манифест.

### Проверки
- `tools/docs-test.ps1` — 56 проверок, включая валидатор `launchers.json`,
  сводку ярлыков и наличие манифеста в поставке.

## [1.18.0] — 2026-12-12

### Добавлено
- **Пункт «О программе» в меню трея.** Повторяет, что делают Watch и Gate, и даёт
  кликабельные ссылки: страница проекта, последняя версия, почта
  `apparbiterwg@gmail.com`; рядом — путь к папке данных.
- **Инструкция для агентов** `docs/AGENT-GUIDE.md` (входит в Windows-архив): команды
  установщика, форматы `config.json`/`launchers.json`, консольная проверка конфига
  `-Validate`, создание ярлыка без GUI, разбор логов, правила «что нельзя», диагностика.
- **Контакты и ссылки в документации:** README, USER_INSTRUCTIONS, QUICKSTART (Windows
  и macOS), TESTING-macOS — страница проекта, ссылка на последнюю версию, почта.

### Проверки
- Новый харнесс `tools/docs-test.ps1` (34 проверки): ссылки и почта во всех документах,
  пункт «О программе» и его константы, разделы агентской инструкции, совпадение
  версий во всех файлах, наличие AGENT-GUIDE в поставке.

## [1.17.0] — 2026-12-12

### Добавлено
- **Ярлык личного VPN со сторожем рабочего VPN (Windows и macOS).** Для программы
  из личного списка (Happ, INCY) установщик создаёт ярлык, который не запустится,
  если рабочий VPN включён. Проверка обратная обычной: рабочий хост, доступный
  только из-под рабочего VPN, должен быть **недоступен**; способ выбирает
  пользователь — `TCP host:port`, `ping` или `HTTP 200`, хост вводится вручную.
  Windows: галочка в окне шага ярлыков, вопрос в консоли или
  `-PersonalGuard happ|incy -GuardMethod tcp|ping|http -GuardHost <хост> [-GuardPort] [-GuardUrl]`.
  macOS: вопрос при установке из каталога или
  `--guard-host <хост> [--guard-method] [--guard-port] [--guard-url]`.
- **INCY в каталоге клиентов Windows** (`incy`, процессы `incy` и `incy-worker`,
  личная группа). Имена процессов сверены с официальным портативным архивом
  (`incy/incy.exe`, `incy/app/resources/bin/incy-worker.exe`) — запись помечена как
  непроверенная на практике.
- macOS-установщик знает Happ и INCY как личный VPN (для них и предлагается сторож).

### Изменено
- Текст отказа ярлыка при ожидании «хост недоступен» дополнен подсказкой:
  «Похоже, рабочий VPN включён… Закройте рабочий VPN перед запуском личного.»
- macOS: слияние конфига не перекрывает проверку, заданную пользователем в этом же
  запуске (`--guard-*` или ответ на вопрос), но по-прежнему сохраняет прежние
  настройки при обычной переустановке.

### Проверки
- Windows: `tools/gate-test.ps1` — 41 проверка (сторож, каталог INCY, наличие шага).
- macOS: `install-test.sh` — 57 проверок (личный VPN, сторож, `--guard-*`, отказы).
- Прочие наборы без изменений: 153/153, 78/78, macOS 91/91 и 30/30, линтер 0, openspec.

## [1.16.0] — 2026-12-11

### Добавлено (macOS)
- **Обёртка произвольной программы:** `sh install-AppArbiterGate.sh --app /Applications/Notes.app`
  (можно несколько `--app`, `--to desktop|userapps|both`, `--yes`). Раньше установщик
  знал только NGate и IVA Connect, и проверить Gate на обычном Mac было нечем.
  Идентификатор записи образуется из имени бандла: `Notes` → `notes`, `Google Chrome` → `google-chrome`.
- `install-AppArbiterGate.sh --help` с описанием режимов.

### Исправлено (macOS)
- Повторная установка больше не стирает настройки проверок: `gate_merge_conf` сохраняет
  поля 5–15 из существующей записи того же id и не удаляет записи, созданные вручную.
  Раньше `launchers.conf` перезаписывался целиком, и `--country deny` терялся при
  следующем запуске установщика.
- Дубликаты одного id внутри нового набора устраняются при слиянии (обёртка в двух
  местах — одна строка конфига).

### Проверки
- `macos/tests/install-test.sh` — 48 проверок: `--app` без каталога, путь с пробелом,
  слаг id, сохранение проверок и чужих записей, отказы `--app`/`--to`.

## CI и тесты — 2026-12-11 (версия не меняется)

### Исправлено
- CI на macOS (`macos-15-intel`) впервые зелёный: два дефекта в харнессах, невидимые
  на Linux. `mktemp -d` без шаблона BSD-версия отвергает — каталог для тестов теперь
  создаётся как `${TMPDIR:-/tmp}/apparbiter-*.XXXXXX`. Четыре проверки в `gate-test.sh`
  сравнивали строку через `$(case …)` и падали в bash 3.2 (`syntax error near
  unexpected token 'newline'`) — заменены обычными case-блоками.

### Добавлено
- `macos-smoke.sh` на живой macOS проверяет реальные `ping 127.0.0.1` (up),
  `tcp 127.0.0.1:1` (down) и решения `allow/deny`/`up/down`.
- В CI macOS и Linux добавлен прогон `check-cli-test.sh`; при падении харнесса
  первые строки `FAIL` выводятся аннотациями шага.

## [1.15.1] — 2026-12-11

### Добавлено
- **macOS Gate: те же проверки, что на Windows.** `launchers.conf` расширен до 15 полей:
  `id|label|bundleid|path|country_enabled|country_mode|country_code|host_enabled|
  host_method|host_host|host_port|host_url|host_expect|host_timeout|onFail`.
  Старые записи из 4 полей читаются, отсутствующие поля берут значения по умолчанию
  (страна RU, allow; хост выключен; `onFail=warn` — как вело себя прежнее окно).
- Проверка страны с направлением: `gate_verdict_code` возвращает код страны или
  `mixed`/`noanswer`, `gate_country_decision` применяет `allow`/`deny`; при разнобое
  сервисов решение принимает пользователь.
- Проверка хоста: `gate_host_probe` — `tcp` (`nc -z -G`), `ping` (`-c 1 -t`),
  `http` (`curl`, успех только на 200); `gate_host_decision` сравнивает с ожиданием.
- **`macos/set-AppArbiterGateCheck.sh`** — консольный конструктор проверок:
  `--country allow|deny|off`, `--code RU`, `--host off|tcp|ping|http`, `--host-name`,
  `--host-port`, `--host-url`, `--host-expect up|down`, `--host-timeout`, `--on-fail`.
  Без аргументов печатает список записей, с id — текущие проверки.
- Установщик macOS пишет полные строки с проверками по умолчанию.

### Проверки
- `macos/tests/gate-test.sh` — 91 проверка (решения, разбор конфига, старый формат, мусор в полях).
- `macos/tests/check-cli-test.sh` — 30 проверок консольного конструктора.
- `macos/tests/install-test.sh` — 37 проверок (включая 15 полей и наличие проверки хоста).

## [1.15.0] — 2026-12-11

### Добавлено
- **Проверка страны с выбором направления:** `check.country {enabled, mode: allow|deny,
  code}`. Список стран в конструкторе отсортирован по названию (ISO 3166-1 alpha-2,
  по умолчанию RU), переключатель «должна быть» / «должна быть НЕ». Вердикт Gate
  теперь возвращает код страны вместо ru/nonru; mixed и noanswer требуют ручного решения.
- **Проверка доступности хоста** — три способа: TCP `host:port`, `ping`, `HTTP 200`
  (`check.host {enabled, method, host, port, url, expect: up|down, timeoutSec}`).
  Успех/провал сравнивается с ожиданием; можно включить вместе с проверкой страны.
- `launchers.json` версии 3; старый формат (type/allow) читается без миграции.
- Установщик при пересборке ярлыков сохраняет проверки, аргументы и места из
  конструктора и не теряет записи, созданные вручную.

### Проверки
- Новый харнесс `tools/gate-test.ps1` (22 проверки): решения allow/deny/unknown,
  вердикт по ответам сервисов, сортировка списка стран, чтение старого формата,
  round-trip нового формата через `Save-Launchers`/`Read-Launchers`.

## [1.14.1] — 2026-12-11

### Изменено
- Тексты экрана знакомства: формулировка про личный/рабочий списки; отдельные строки
  про Watch (локально, без сетевых запросов) и Gate (3 HTTPS-запроса к geo-ip сервисам,
  данные не передаются).
- Экран «Что установить»: названия вариантов «Watch + Gate — всё вместе», «Только Watch —
  сторож процессов», «Только Gate — ярлыки с проверкой на VPN перед запуском»; подсказки
  в две строки, кнопки ниже текста (низ больше не обрезается).
- Нумерация шагов учитывает состав: тип запуска служб — отдельный последний шаг.
- Шаг выбора клиентов: подсказка про добавление своей программы после установки
  (меню трея → «Настройки» → «Редактор конфигурации…»); на шаге рабочей группы пометка
  «не тестировался» скрыта; текст отклика перефразирован с e-mail.
- «Выбрать все» на шаге ярлыков управляет только списком программ.
- «Установить Конструктор ярлыков» отмечено по умолчанию.

### Исправлено
- Редактор: нижняя панель кнопок срезалась при уменьшении окна — привязана к низу,
  минимальная высота увеличена.
- «Найти службы» сравнивал подстроку пути, из-за чего в список попадали чужие службы
  (например, BluetoothUserService для Happ); теперь сравнивается имя exe. В карточке
  появилось пояснение, что делает кнопка.

### Данные
- Каталог: `xray` и `singbox` переведены в `verified` по `docs/VPN_CLIENT_CATALOG.md` (✅).

## [1.14.0] — 2026-12-11

### Добавлено
- **Конструктор ярлыков — отдельная утилита `AppArbiterShortcuts.ps1`.** Список ярлыков
  с проверкой перед запуском: произвольный `.exe`, аргументы, проверка `country`/`none`,
  поведение при провале `block`/`warn`/`allow`, места ярлыков, кнопка «Создать ярлыки».
  Конфиг `launchers.json` версии 2 (версия 1 читается).
- Шаг 3 установщика: галочка «Установить Конструктор ярлыков» с описанием и ярлык
  «Конструктор ярлыков» на рабочем столе/в меню Пуск.
- Пункт «Конструктор ярлыков…» в подменю «Настройки» трея — если утилита установлена.

### Исправлено
- **Редактор конфигурации не запускался** (`Set-RawProp не распознано`): конфиг читался
  раньше объявления функций. Загрузка перенесена после всех определений.
- **Окно проверки перед запуском** показывало служебные числа («… 3 AppArbiter —
  проверка VPN 64»): WScript.Shell.Popup заменён на WinForms-диалог с таймером.
- `Start-WorkApp.ps1` учитывает `check.type` и `check.onFail` записи ярлыка.

### Изменено
- Шаг «Что установить»: «Ярлыки с проверкой на VPN перед запуском»; пояснение про
  включение VPN на роутере в процессе работы.
- Метка в списке клиентов — «(не тестировался)», с email apparbiterwg@gmail.com.

## [1.13.0] — 2026-12-10

### Изменено
- **Конфигуратор переделан вокруг списков, а не каталога.** Вкладки «Личное ПО» и
  «Рабочее ПО»: одна строка — одна программа, колонки «Программа / Процессы / Службы».
  Галочки «наблюдать» нет: `activeClients` вычисляется как объединение групп
  (`Sync-ActiveClients`), ручной рассинхрон списков больше невозможен.
- Карточка программы («Добавить программу» / «Изменить…» / двойной щелчок): название,
  процессы, службы (0..N), «Найти службы» по `Win32_Service.PathName`.
- «Из каталога…» — выбор поддерживаемого клиента с поиском, фильтр по группе вкладки
  и переключатель «показать все».
- «Убрать» и «Перенести в другую группу» вместо прежних галочек групп.
- Проверки при добавлении и изменении (`Test-ProgramConflict`): дубликат названия в любом
  списке, совпадение всех процессов, пересечение процессов с программой другой группы —
  ошибки; частичное пересечение внутри своей группы — предупреждение с подтверждением.

### Добавлено
- Служб у программы может быть несколько: `customClients[].services`,
  `clientOverrides[].services`; монитор строит правило на каждую пару «программа — служба».
- `ServiceManager` не гасит службу, пока её держит другая запущенная программа
  (`AnyOwnerRunning`) — для общих служб вроде `OpenVPNService`.
- `schemaVersion: 2`; установщик сохраняет `customClients` при пересборке конфига.

## [1.12.7] — 2026-12-10

### Изменено
- Пометка достоверности клиента в установщике: вместо `[уточнить]` — `(не проверялся)`,
  под списком пояснение «поддержка добавлена, но этого клиента мы ещё не проверяли
  на практике; работает он у вас или нет — напишите, и мы уточним поддержку».
  В консольном режиме — те же две строки перед вводом номеров. Легенда
  `docs/VPN_CLIENT_CATALOG.md` дополнена соответствием 🟡/⚠️ → «не проверялся».

## [1.12.6] — 2026-12-10

### Исправлено
- **«activeClients: пустой id» в редакторе.** `Select-Clients` возвращает результат через
  `,$g`, поэтому при пустом выборе в `activeClients`/`members` попадал вложенный пустой
  массив и в JSON — элемент без id. `Build-Config` теперь нормализует три списка
  (active/work/personal) в строки и выбрасывает пустые; редактор при загрузке
  вычищает пустые id из `activeClients` и `members` (`Remove-EmptyIds`) и пишет результат
  в `editor.log`. Сохранение больше не блокируется старой порчей конфига.

### Изменено
- Дефолтный набор личного VPN: только `happ` (было `happ`, `flclash`, `v2rayn`).

## [1.12.5] — 2026-12-10

### Исправлено
- **Редактор падал через секунду после открытия** (`powershell` → WER). Обработчики
  `ItemCheck` вызывали `Refresh-Ui` синхронно, а тот делает `Items.Clear()` и заново
  заполняет списки: очистка пересоздаёт элементы и повторно поднимает `ItemCheck`,
  обработчик запускается внутри себя — переполнение стека, которое CLR не ловит
  (поэтому в `editor.log` не было ни `НЕОБРАБОТАНО`, ни «окно закрыто»). Перерисовка
  теперь откладывается через `Queue-Refresh` + `Form.BeginInvoke` с защитой от повторной
  постановки; `$script:Refreshing` сбрасывается в `finally`; тело каждого `ItemCheck`
  обёрнуто в `try/catch` с записью в `editor.log`. Добавлен лог причины закрытия окна.

### Изменено
- Подпись на экране выбора клиентов: «Отметьте клиентов для мониторинга» → «Выберите программы».
- Окно согласия по типам запуска служб: `ListBox` заменён на `ListView` с колонками
  «Программа / Служба / Сейчас»; службы, которые предлагается перевести в «Вручную»,
  выделены цветом и жирным, ниже — пояснение.

## [1.12.4] — 2026-12-10

### Исправлено
- **Удаление падало с `Access to the path is denied`.** `Protect-RuntimeFiles` ставит
  явный `Deny` для `BUILTIN\Users` с правами `WriteData|AppendData|WriteAttributes|
  WriteExtendedAttributes|Delete`. Удаление выполняется под тем же пользователем,
  который входит в `Users`, поэтому запрет перебивал админские права и
  `Remove-Item -Recurse -Force` падал. Новая `Clear-DataFolderAcl` перед удалением
  снимает с файлов все `Deny`-правила `Users` (`RemoveAccessRuleSpecific`),
  сбрасывает атрибут `ReadOnly` и возвращает папке наследование
  (`SetAccessRuleProtection($false, $true)`), после чего появляется `FullControl`
  от `C:\ProgramData`. Удаление идёт через `Remove-PathWithRetry` (3 попытки),
  с понятным сообщением вместо голого текста исключения. Исправлены обе ветки:
  «удалить всё» и «сохранить конфиг и логи» (там тоже удалялись защищённые скрипты).

## [1.12.3] — 2026-12-10

### Исправлено
- **Редактор конфигурации не открывался.** `Start-Process powershell -WindowStyle Hidden`
  передаёт `SW_HIDE` в STARTUPINFO, и Windows применяет его к первому окну процесса —
  форма редактора создавалась невидимой: в `editor.log` были все контрольные точки,
  включая «показ окна начат», и дальше ничего. Трей больше не скрывает консоль,
  редактор скрывает свою консоль сам (`GetConsoleWindow` + `ShowWindow(SW_HIDE)`).
  Добавлены `$form.add_Shown` → `окно показано (видимо пользователю)` и перехват
  `Application.ThreadException` / `AppDomain.UnhandledException` с записью в `editor.log`.
- **`monitor.log` забивался строками `acl:` каждую минуту.** Условие «право записи»
  проверялось маской `FileSystemRights.Write`, в которую входит бит `CreateFiles`
  (0x2), поэтому собственное правило «Users: чтение/выполнение + создание файлов»
  снималось и добавлялось заново на каждом тике. Права на папку данных теперь сверяются
  с эталонным набором из трёх правил (`Test-AclRuleSame`): при совпадении ACL
  не переписывается, при расхождении — отключается наследование, снимаются все
  Allow-правила Users (`RemoveAccessRuleSpecific`) и добавляется эталон.
- **Лог «каталог загружен: 1 записей».** `@($script:Catalog)` вокруг хеш-таблицы даёт
  одноэлементный массив; теперь считается `$script:Catalog.Keys.Count`.

### Добавлено
- **Шаг 3 «Выбрать все»** — отмечает все программы списка и оба места ярлыков;
  повторное нажатие снимает все отметки.

## [1.12.2] — 2026-12-10

### Исправлено
- **Службы оставались «Автоматически» после установки.** `Invoke-Update` не выполнял
  шаг перевода служб в «Вручную», а политика `serviceStartup` не попадала в
  `config.json` — монитору было нечего применять. Теперь `Update` сверяет типы запуска
  служб выбранных клиентов, показывает окно согласия (уважая `-KeepServiceStartup`
  и `-Silent`) и дописывает политику в существующий конфиг через `Merge-ServicePolicy`,
  сохраняя `clientOverrides`, `serviceStartupOriginal` и остальные поля. Службы, уже
  стоящие в «Вручную» без политики, получают запись без изменения типа и без остановки.
- **Наследуемые права записи `Users` не снимались.** `RemoveAccessRule` не удаляет
  наследуемые ACE: monitor.log каждый тик писал «снято наследуемое право записи Users»,
  ничего не меняя. Монитор и установщик отключают наследование с копированием правил
  (`SetAccessRuleProtection($true, $true)`) и снимают права по фактическому результату.
- **Собственное правило ACL снималось каждый тик.** Условие снятия ловило любое правило
  `Users` с правом записи и флагом наследования — включая собственное
  `ObjectInherit + InheritOnly + Modify` для файлов данных. Оно удалялось и добавлялось
  заново на каждом watchdog-тике. Правила `InheritOnly` теперь исключены из снятия.

### Добавлено
- **`Status` показывает тип запуска службы** (`запуск: Автоматически/Вручную/…`)
  рядом с её состоянием; тип читается из реестра через `Get-ServiceStartType`.
- **Галочка «Выбрать все»** в окне выбора клиентов: включает все отметки, повторное
  нажатие снимает все; ручное снятие одной отметки снимает и галочку.
- **Контрольные точки запуска редактора** в `editor.log`: `каталог загружен`,
  `конфиг прочитан`, `окно построено`, `показ окна начат` — видно, где остановился запуск.

### Изменено
- **`Установить.cmd` → `INSTALL.cmd`.** Латинское имя входа установки; поведение обёртки
  прежнее. Обновлены поставка, README, QUICKSTART, USER_INSTRUCTIONS и release workflow.
- **Экран-знакомство:** из карточки сторожа убрано пояснение
  «на ПК нет ни процесса, ни адаптера».
- **Редактор конфигурации запускается с `-STA`** — WinForms требует STA-потока.

## [1.12.1] — 2026-12-10

### Исправлено
- **ACL папки данных в мониторе.** `Update-DataFileAcl` обращалась к `$DataDir`,
  которой в `AppArbiter.ps1` нет (папка данных называется `$LogDir`): на каждом
  watchdog-тике писалась `ERROR: acl папки данных … Path … пустой или NULL`,
  а защита рабочих скриптов от записи монитором не применялась. Теперь путь
  фактический, ошибка исчезла, запрет записи восстанавливается на тике.
- **Штатная остановка WMI-подписки.** Watchdog раз в минуту пересоздавал вотчер,
  не сняв обработчик `Stopped`: штатная остановка приходила как авария
  (`CallCanceled`), восстановление запускалось повторно и второй вотчер оставался
  в памяти. Обработчики снимаются до `Stop()`.
- **Редактор конфигурации «не открывается».** Отказ запуска дочернего процесса
  глотался (`$ErrorActionPreference = 'SilentlyContinue'` в трее) и был виден только
  в `tray.log`. Запуск логируется, `Start-Process` идёт с `-ErrorAction Stop`,
  отказ показывается окном с текстом ошибки. Сбой запуска GUI самого редактора
  пишется в `editor.log` и тоже показывается окном (`trap`), процесс выходит с кодом 1.

### Изменено
- **Экран-знакомство.** Заголовки карточек: «1. Watch — сторож процессов (монитор +
  значок в трее)», «2. Gate — проверка страны перед запуском (ярлыки)». GUI и консоль.
- **Шаг ярлыков.** Примечание «Панель задач не предлагается…» убрано из GUI и консоли.
- **Окно «Статистика».** Вместо `MessageBox` — своё окно с моноширинным шрифтом
  (Consolas, запасной Courier New): числа образуют одну колонку по правому краю.
  В `MessageBox` пропорциональный шрифт ломал выравнивание пробелами.
- `editor.log` добавлен в список файлов данных, которым монитор выдаёт `Users Modify`.

## [1.12.0] — 2026-12-10

### Добавлено
- **Политика типов запуска служб.** Установщик на шаге выбора служб переводит службы
  выбранных клиентов в «Вручную» (галка включена по умолчанию), запоминает исходный тип
  в `serviceStartupOriginal` и возвращает его при удалении, включая «Автоматически
  (отложенный запуск)». Отказ — галкой или ключом `-KeepServiceStartup`. Служба не
  останавливается, если её клиент запущен.
- **Сверка и самолечение в мониторе.** Тип запуска читается из реестра (`Start` +
  `DelayedAutostart`) и сверяется с политикой клиента при старте после grace, каждые
  `serviceCheckSec` секунд (default 60, `0` — только при старте и после остановки,
  диапазон 10–600) и сразу после остановки службы. Дрейф возвращается в `Manual`;
  служба с политикой `manual`, работающая без клиента, останавливается. Антифлап:
  не более 3 возвратов типа за 10 минут на службу, затем пауза до конца окна.
  Строки лога `service-policy:`, отдельное уведомление в трее.
- **Политика в редакторе конфигурации.** Вкладка «Службы»: поле «Тип запуска»
  (`manual` / `auto` / `none`, default `none`), в настройках — период сверки.
  Валидатор принимает новые ключи и типы `Automatic`, `AutomaticDelayed`, `Manual`,
  `Disabled`; значение политики нормализуется к нижнему регистру, недопустимое
  трактуется как `none`. Политика работает и для `customClients`.
- **Защита рабочих скриптов от подмены.** `AppArbiter.ps1`, `TrayIcon.ps1`,
  `AppArbiterConfig.ps1` и `clients.catalog.json` получают явный запрет записи для
  группы `Users`; смена ACL не запрещена, чтобы установщик мог обновлять файлы.
  Монитор проверяет и чинит права на watchdog-тике.
- **macOS-архив в релизе.** `tools/build-dist.py --macos-out --macos-tar` собирает
  `AppArbiter-<версия>-macos.tar.gz` (Gate, установщик, удаление, QUICKSTART, LICENSE)
  с сохранением прав на выполнение; workflow проверяет состав и `+x`, публикует
  архив и его `.sha256`, заметки релиза разделены на секции Windows и macOS.
- **Харнесс `tools/service-policy-test.ps1`** — 48 проверок чистой логики политики:
  типы запуска из реестра, антифлап, период сверки, политика клиента, сборка конфига
  установщиком, русские названия типов.

### Изменено
- **Права на папку данных.** `C:\ProgramData\AppArbiter`: `Users` — чтение/выполнение
  и создание файлов, файлы данных получают `Modify` по наследованию. Наследуемое
  `Users Modify` на саму папку, выданное до 1.12.0, снимается при установке/обновлении.
  Трей и атомарная запись конфига (`.tmp`/`.bak`) работают без админ-прав.
- Документация: `docs/ARCHITECTURE.md` (§3.3, §3.5, §6.2, §7.1), `USER_INSTRUCTIONS.md`
  (раздел о типе запуска службы, удаление), `docs/QUICKSTART.md`, `README.md`.

### Исправлено
- Возврат отложенного автозапуска службы при удалении: флаг `DelayedAutostart`
  учитывается и восстанавливается (`New-ItemProperty -PropertyType DWord` вместо
  `Set-ItemProperty -Type`, несовместимого с PowerShell 5.1).
- Пустые идентификаторы служб больше не попадают в список перевода и в конфиг.

## [1.11.0] — 2026-12-10

### Добавлено
- **Редактор конфигурации** `AppArbiterConfig.ps1` — отдельный процесс с вкладками
  «Программы», «Группы», «Службы». Состав наблюдаемых программ, обе группы и службы
  правятся мышкой; свои программы добавляются в `customClients`, правки каталожных —
  в `clientOverrides`, сам каталог не меняется. Запуск: трей → Настройки →
  «Редактор конфигурации…» либо напрямую.
- **Валидатор конфигурации** — общий для окна и консоли. Режим `-Validate` печатает
  ошибки и предупреждения и возвращает `0` или `1`. Проверяются битый JSON, неизвестные
  и повторные id, члены групп вне наблюдения, службы в группах, программа в двух группах,
  правила `customClients`, `clientOverrides` для несуществующей программы, диапазон паузы.
- **Атомарная запись** — прежний конфиг сохраняется в `config.json.bak`, запись идёт
  через временный файл; при ошибках валидации файл не меняется.
- **Применение из окна** — перезапуск задачи `AppArbiterMonitor` через UAC по кнопке
  «Сохранить и применить».

### Изменено
- Установщик копирует `AppArbiterConfig.ps1` в рабочую папку; файл включён в поставку.
- `USER_INSTRUCTIONS.md`: разделы про редактор, проверку из консоли и ручную правку JSON.

## [1.10.1] — 2026-12-09

### Изменено
- **Шаг ярлыков в установщике.** Блоки «Защищает» и «Не защищает» показаны списками:
  по одному пункту на строку, четыре границы защиты читаются по отдельности.
  Текст единый для GUI и консоли, формулировки совпадают с `USER_INSTRUCTIONS.md`.
  Окно шага стало выше на 50 px, чтобы список помещался без обрезки.

## [1.10.0] — 2026-12-03

### Добавлено
- **Установка двойным кликом.** В поставку добавлен `Установить.cmd`: сам запрашивает
  права администратора, снимает отметку «файл из интернета» и запускает установщик.
  Работает и ПКМ → «Запуск от имени администратора». Запуск `.ps1` из консоли сохранён.
- **Готовый архив в GitHub Releases.** По тегу `v*` CI собирает `AppArbiter-<версия>-win.zip`
  (13 файлов: скрипты, каталог, документация) и прикладывает к релизу вместе с `.sha256`.
  Сборщик — `tools/build-dist.py`, им же собирается локальная поставка.
- **Свои программы вне каталога.** Новый ключ `config.json` → `customClients`: массив
  определений (`id`, `label`, `group`, `match`, `service`). Порядок наложения —
  каталог → `customClients` → `clientOverrides`. Каталог остаётся read-only,
  а `customClients` переживает Update, так как живёт в конфиге.
- Невалидные записи (нет `id`, нет имён процессов, `id` вне формата `a-z0-9-` до 32
  символов, `id` совпадает с каталожным) пропускаются с записью в лог — монитор
  продолжает работу с остальными клиентами.

### Исправлено
- Окно статуса трея игнорировало `clientOverrides` и показывало каталожные имена
  процессов вместо переопределённых. Теперь трей строит список тем же порядком
  наложения, что и монитор.

### Пока не сделано
- Графического редактора конфигурации нет: `customClients` правится в `config.json`
  вручную (см. USER_INSTRUCTIONS.md). Редактор в трее и переработка шага выбора ПО
  в установщике — следующие изменения.
- Рабочая группа по-прежнему опознаётся только по имени процесса; матчеры по пути
  и родителю для `work` — отдельное изменение.

## [macos-1.0] — 2026-12-03

Первая версия для macOS. Реализован **только Gate** — проверка страны перед запуском
рабочего ПО. Версия macOS независима от версии Windows.

### Добавлено
- `macos/AppArbiterGate.sh` — ядро Gate на POSIX `sh`: проба трёх сервисов
  (`cloudflare.com/cdn-cgi/trace`, `api.ipapi.is`, `ipinfo.io/country`) через `curl -4 --max-time 2`,
  матрица вердиктов `ru` / `nonru` / `mixed` / `noanswer`, диалоги `osascript`, запуск через `open`.
  Разнобой и отсутствие ответа требуют явного подтверждения ручной проверки VPN — без него запуск не выполняется.
- `macos/install-AppArbiterGate.sh` — поиск NGate и IVA Connect в `/Applications` и `~/Applications`,
  сборка самодостаточных `.app`-обёрток (ядро внутри бандла, маркер `AppArbiterGate.marker`,
  bundle id `com.apparbiter.gate.*`, `LSUIElement`, иконка целевого приложения).
  Обёртки собираются локально, поэтому Gatekeeper их не блокирует; права администратора не нужны.
  Citrix под macOS не поддерживается и в список не включён.
- `macos/uninstall-AppArbiterGate.sh` — удаляет только свои обёртки (по маркеру или bundle id),
  `launchers.conf` и `launcher.log`. Исходные приложения не трогает.
- `macos/QUICKSTART.md` — требования, запуск из Terminal, границы защиты.
- `tools/check-sh.sh` — синтаксис `sh`/`bash`/`zsh` и запрет конструкций bash 4+ (на macOS bash 3.2).
- `macos/tests/gate-test.sh` (59 проверок) и `macos/tests/install-test.sh` (35 проверок) —
  логика гоняется на Linux с заглушками `curl`/`osascript`/`open` и фейковыми бандлами.
- `macos/tests/macos-smoke.sh` — проверки, требующие Darwin (наличие системных утилит,
  синтаксис в `zsh` и `bash 3.2`); на Linux пропускается.
- `.github/workflows/macos.yml` — CI на `macos-latest` и `ubuntu-latest`.

### Изменено
- Формат строки лога macOS совпадает с Windows: `[launcher] <дата> app=… verdict=… services=… action=…`,
  но файл — UTF-8 **без** BOM. `monitor.log` и `stats.log` на macOS не создаются.
- `README.md` — сценарий использования на удалёнке, раздел про macOS, границы защиты.
- `AGENTS.md` — проект описан как две платформы; добавлены правила для `sh` и строки таблицы
  для `AppArbiterSetup.ps1`, `Start-WorkApp.ps1`, каталога и файлов macOS.

### Известные ограничения
- Сторожа процессов на macOS нет: Endpoint Security требует подписи и notarization.
- Не проверено на реальной macOS: диалоги `osascript`, разбор JSON через JXA, `open -b/-a`,
  Gatekeeper, `plutil`, фактические bundle id NGate и IVA Connect. Проверка — в CI на macOS-раннере.
- VPN на роутере с российским выходом и split-routing гео-проверка не отличает.

## [1.9.1] — 2026-12-03

Вычитка русского текста и исправление подстановки в диалогах лаунчера. Поведение проверок не менялось.

### Исправлено
- **Имя программы пропадало из вопроса лаунчера.** В трёх диалогах `Start-WorkApp.ps1` (обход при не-RU, разные страны, нет ответа) писалось `$label?`: PowerShell читает `label?` как имя переменной, поэтому подставлялась пустота и вопрос выглядел как «Всё равно запустить ?». Заменено на `${label}?`.
- **Согласование с числительным в статистике трея.** «Чаще всего закрывалось: Happ (2 раз)» — добавлена `Get-RuPlural` (1 раз / 2 раза / 5 раз, включая 11–14 и 111–114).
- `tools/check-ps.ps1`: «Синтаксис (N файлов)» → «Синтаксис (файлов: N)» — метка не рассогласовывается при любом числе файлов.

### Изменено
- Установщик: «Можно выбрать отдельные программы или ничего» — добавлено существительное для ясности (программы неодушевлённые, поэтому «никого» здесь неверно); «трей запросит решение» (было «спросит решение» — неверное управление); «Какие VPN/прокси-клиенты мониторить?» (добавлен вопросительный знак).
- Диалоги лаунчера: «Проверил, VPN выключен» → «Проверено: VPN выключен» — безличная форма не предполагает род пользователя.
- `USER_INSTRUCTIONS.md`: те же падежи; «„Да“ — осознанный запуск» вместо «„Да“ запускает осознанно».
- `docs/QUICKSTART.md`: назначение продукта было описано наоборот («защищает VPN-клиенты от корпоративного ПО, которое убивает их процессы») — приведено к фактическому поведению и формулировкам установщика; названия пунктов меню трея приведены к коду («Показать лог», «Настройки», «Открыть папку лога»).
- `USER_INSTRUCTIONS.md`: устранены устаревшие места — «README.md — этот файл», «выбор клиентов в три шага» (с 1.9 шагов 1/2/3 по составу), заголовок трея 1.8, «`$AppVersion` в двух файлах» (с 1.9 в трёх), примеры и проверка версии на 1.4.

### Документация
- Нормативные спеки приведены в соответствие с кодом (OpenSpec change `spec-code-alignment`): проверка при старте завершает **все** процессы личной группы, а не «самый молодой»; дедупликация окон идёт по PID, а не дебаунсом 2 с; деинсталлятор не удаляет папку установщика и умеет сохранять данные (`-KeepData`); дефолтный набор клиентов включает v2rayN; конфиг читается только при старте монитора. **Поведение кода не менялось.**
- Во всех требованиях вместо безликого «The system» указан актор (монитор, трей, установщик, лаунчер); в Purpose спек добавлены определения терминов («ядро», «общее ядро», матчер, override) и расшифровки WMI/WQL/STA/SCM/UAC.
- `USER_INSTRUCTIONS.md`: раздел «Изменение конфигурации» переписан под `config.json` (`activeClients`, `groups`, `clientOverrides`) вместо удалённых в 1.4 `$Group1`/`$Group2`/`$ServiceRules`; пример строки запуска приведён к фактическому формату.
- `docs/ARCHITECTURE.md`: дефолтный набор при legacy-конфиге описан фактическим составом; в бэклог добавлен интервальный дебаунс предупреждений (§9.5).

## [1.9] — 2026-12-02

Только установщик: знакомство и выбор состава установки.

- Новый первый экран-знакомство (GUI и консоль, тексты из одного источника): что делает программа, два компонента, у каждого «что делает / защищает / не защищает».
- Выбор состава: «Всё вместе (рекомендуется)» / «Только сторож процессов» / «Только проверку страны». Параметр `-Components all|guard|launcher`.
- Нумерация шагов динамическая: 2 шага для `guard`, 1 для `launcher`, 3 для `all`.
- Установка «только проверка страны» не требует админ-прав, не регистрирует задачу монитора, не создаёт ярлык трея и не трогает ранее установленный сторож.
- `Update` обновляет только фактически установленные компоненты (по задаче Планировщика и папке `launchers\`); исправлен случай, когда `Update` поверх «только ярлыков» регистрировал задачу монитора.
- `Status` показывает состав компонентов.
- Тихий режим без `-Components` сохраняет прежнее поведение (`guard`); заданный `-Launchers` (кроме `none`) поднимает состав до `all`.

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
