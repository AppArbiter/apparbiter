# geo-launcher Specification

## Purpose

Предзапусковая проверка страны выходного IP для рабочего ПО — костыль против VPN на роутере, который монитор не видит: на ПК нет ни процесса, ни сетевого адаптера, ни маршрута, а реакция `process-conflict-guard` (< 5 мс по WMI-событию) несовместима с сетевой пробой.

Ярлыки-лаунчеры опрашивают три внешних сервиса гео-IP и запускают программу только при российском выходе; при не-RU, разнобое стран или отсутствии ответов решение принимается явно пользователем, а не молча.

Границы: защищает только от запуска при **уже включённом** VPN на роутере — не от включения VPN во время работы, не от запуска в обход ярлыка, не от VPN с российским выходом и не от split-routing.

**Термины и акторы.**

- **Лаунчер** — актор требований о проверке и запуске. Другие имена того же компонента: проверка страны перед запуском, Gate; в коде — `Start-WorkApp.ps1`. На macOS тот же компонент называется AppArbiterGate.
- **Установщик** — актор требований о ярлыках, поиске exe и файле `launchers.json`; в коде — `AppArbiterSetup.ps1`.
- **Ярлык-лаунчер** — ярлык с пометкой в имени, который запускает не программу напрямую, а лаунчер с параметром `-App <id>`.
- **Выходной IP** — адрес, который видят внешние сервисы; при VPN на роутере он отличается от российского, хотя на ПК нет ни процесса, ни адаптера VPN.
- **Split-routing** — режим VPN, при котором через туннель идёт только часть трафика; гео-проба его не отличает.

## Requirements

### Requirement: Pre-launch geo probe

Лаунчер SHALL перед запуском рабочего ПО опрашивать три независимых сервиса гео-IP с форсом IPv4 и таймаутом 2 с на запрос, последовательно, и нормализовать страну к ISO-коду.

#### Scenario: Service set

- **WHEN** выполняется проверка
- **THEN** используются сервисы:
  ```
  https://cloudflare.com/cdn-cgi/trace   -> строка loc=RU (текст key=value)
  https://api.ipapi.is/                  -> JSON, поле country (полное имя, напр. Russia)
  https://ipinfo.io/country              -> plain-text ISO-код (RU)
  ```

#### Scenario: IPv4 forcing

- **WHEN** запрос выполняется
- **THEN** используется IPv4 (`curl.exe -4`); при отсутствии `curl.exe` — fallback на `Invoke-RestMethod` с записью в лог, что форс IPv4 недоступен

#### Scenario: Timeout

- **WHEN** сервис не ответил за 2 с
- **THEN** его результат считается «нет ответа», опрос остальных продолжается

#### Scenario: Country normalization

- **WHEN** сервис вернул полное имя страны (`Russia`)
- **THEN** оно нормализуется к `RU`; нераспознанное значение SHALL NOT считаться RU

### Requirement: Launch decision matrix

Лаунчер SHALL решать по матрице: все включённые проверки пройдены — по `onSuccess` (`launch` или поле отсутствует — отчёт 5 с и запуск; `ask` — отчёт и вопрос «Запустить <программа>?»); определённый провал любой проверки (страна не соответствует allow/deny или хост не в ожидаемом состоянии) решает по `onFail` — block запрещает, warn спрашивает, allow показывает отчёт 5 с и запускает. Неопределённый вердикт страны (mixed/noanswer) без определённого провала SHALL давать вопрос о ручной проверке.

#### Scenario: All RU

- **WHEN** страна allow RU и сервисы вернули RU (хост включён и прошёл либо выключен), `onSuccess = launch`
- **THEN** `action=launch`, отчёт 5 с, программа запускается

#### Scenario: Success asks before launch

- **WHEN** все включённые проверки пройдены, а в ярлыке `onSuccess = ask`
- **THEN** показывается отчёт с вопросом «Запустить <программа>?» без автозакрытия: Да — `action=launch` и запуск, Нет — `action=cancel`, программа не запускается

#### Scenario: All non-RU

- **WHEN** страна не соответствует проверке (allow RU + вердикт DE или deny RU + RU), хост не включён
- **THEN** решение по `onFail`: block — окно «Запуск … отменён: проверка не пройдена.» (`action=cancel`), warn — вопрос «Всё равно запустить?», allow — отчёт 5 с и `override`

#### Scenario: Mixed countries

- **WHEN** вердикт страны `mixed` и определённого провала нет (хост выключен или прошёл)
- **THEN** вопрос о ручной проверке (`action=manual`), `onFail` не применяется

#### Scenario: No answers

- **WHEN** ни один сервис не ответил и определённого провала нет
- **THEN** вопрос о ручной проверке (`action=manual`)

#### Scenario: Definite host failure beats unknown

- **WHEN** включены обе проверки, гео-сервисы не ответили (`noanswer`/`mixed`), а хост провален определённо (ожидался `up` — недоступен; сторож: ожидался `down` — отвечает)
- **THEN** решение по `onFail` без вопроса о ручной проверке: block — `action=cancel` (окно «Запуск … отменён: проверка не пройдена.»), warn — вопрос, allow — отчёт 5 с и `override`

#### Scenario: Host passes with unknown country

- **WHEN** вердикт страны `mixed`/`noanswer`, а хост прошёл (или выключен)
- **THEN** вопрос о ручной проверке (`action=manual`)

### Requirement: Success confirmation window

Лаунчер SHALL перед запуском показывать отчёт о проверках в окне: при `onSuccess = launch` — с автозакрытием через 5 секунд, обратным отсчётом и кнопкой «Запустить» (запуск по таймауту или кнопке, таймаут не отменяет запуск); при `onSuccess = ask` — с кнопками Да/Нет, без автозакрытия. Отчёт показывается всегда, тихий запуск запрещён. Строка проверки начинается со знака «✔» (зелёный) или «✘» (красный); на macOS — знак в тексте.

#### Scenario: Success report content

- **WHEN** все проверки пройдены и `onSuccess = launch`
- **THEN** окно содержит по строке на каждую включённую проверку (для страны — «✔ Проверка страны пройдена: регион <код>.» и значения сервисов; для хоста — «✔ Проверка хоста <способ> <хост>:<порт>: <состояние> (ожидалось — <ожидание>) — пройдена.») зелёным цветом, строку «Запускаю <программа>. Окно закроется через <N> <секунды>» с обратным отсчётом (на Windows число обновляется раз в секунду: 5 → 4 → … → 1; на macOS статично «через 5 секунд») и кнопку «Запустить»

#### Scenario: Success question

- **WHEN** все проверки пройдены и `onSuccess = ask`
- **THEN** окно содержит те же строки без строки про автозакрытие и вопрос «Запустить <программа>?» с кнопками Да/Нет; Да запускает программу, Нет пишет `action=cancel` и не запускает

#### Scenario: Host-only guard report

- **WHEN** включена только проверка хоста (сторож личного VPN) и она пройдена
- **THEN** отчёт показывается (5 с) с кнопкой «Запустить» и программа запускается; тихого запуска нет

#### Scenario: No checks configured

- **WHEN** ни страна, ни хост не проверяются
- **THEN** окно «Проверки не настроены: ни страна, ни хост не проверяются.» на 5 с нейтральным цветом с кнопкой «Запустить», затем запуск

#### Scenario: Auto-close continues

- **WHEN** окно отчёта закрылось по таймауту (автозакрытие 5 с)
- **THEN** программа запускается

#### Scenario: Run now button

- **WHEN** открыто окно отчёта с автозакрытием (успех или `onFail = allow`) и пользователь нажал «Запустить»
- **THEN** окно закрывается сразу, программа запускается без ожидания 5 секунд, в `launcher.log` — `action=launch` (или `override` для `onFail = allow`)

#### Scenario: Colored lines

- **WHEN** в отчёте есть и пройденная, и проваленная проверки
- **THEN** строка пройденной начинается с «✔» и зелёная, проваленной — с «✘» и красная, значения сервисов — серые (Windows — цвет метки; macOS — только знак)

#### Scenario: Dialog implementation

- **WHEN** показывается любое окно лаунчера
- **THEN** на Windows используется WinForms (`Show-Popup`: MessageBox для вопросов; `Show-Report` — форма с цветными метками, таймером 1 с для обратного отсчёта и кнопкой «Запустить» в окнах с автозакрытием); на macOS — `osascript display dialog` с кнопкой «Запустить» и `giving up after 5` (живой отсчёт — только на Windows)

### Requirement: Warning dialogs show service values

Лаунчер SHALL показывать фактические значения всех трёх сервисов (страна и IP либо «нет ответа») в любом предупреждающем диалоге, и SHALL NOT запускать программу при отказе пользователя.

#### Scenario: Values displayed

- **WHEN** вердикт `nonru`, `mixed` или `noanswer`
- **THEN** в тексте диалога перечислены все три сервиса с их значениями

#### Scenario: Manual check question

- **WHEN** вердикт `mixed` или `noanswer`
- **THEN** текст содержит требование вручную убедиться, что VPN на роутере выключен, и вопрос «Проверил, VPN выключен — запустить <программа>?» с кнопками Да/Нет (`WScript.Shell.Popup` не позволяет переименовать кнопки, поэтому смысл кнопок передаётся текстом)

#### Scenario: Override is logged

- **WHEN** пользователь выбрал «Всё равно запустить» при вердикте `nonru`
- **THEN** программа запускается, а в лог пишется `action=override`

#### Scenario: Cancel

- **WHEN** пользователь отказался в любом предупреждающем диалоге
- **THEN** программа не запускается, в лог пишется `action=cancel`

### Requirement: Launcher shortcuts

Установщик SHALL создавать ярлыки лаунчеров с пометкой в имени и иконкой целевой программы, target `powershell.exe` со скрытым окном и `-File <Start-WorkApp.ps1> -App <id>`; SHALL NOT изменять или удалять существующие ярлыки пользователя и SHALL NOT предлагать закрепление на панели задач.

#### Scenario: Shortcut target

- **WHEN** ярлык создан
- **THEN** используются параметры:
  ```
  TargetPath      = %SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe
  Arguments       = -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "<...>\launchers\Start-WorkApp.ps1" -App <id>
  IconLocation    = <exePath>,0
  WindowStyle     = 7 (minimized)
  ```

#### Scenario: Locations

- **WHEN** пользователь выбирает места ярлыков
- **THEN** доступны рабочий стол (по умолчанию) и меню Пуск; панель задач не предлагается

#### Scenario: Existing shortcuts untouched

- **WHEN** ярлыки лаунчеров созданы
- **THEN** прежние ярлыки программ остаются на месте и не изменены

### Requirement: Executable discovery

Установщик SHALL искать исполняемый файл по имени процесса из каталога внутри заданной папки программы; если файл не найден, SHALL сообщить об этом и пропустить программу, не прерывая установку.

#### Scenario: Found

- **WHEN** в папке программы найден `<proc>.exe`
- **THEN** его путь записывается в `launchers.json` и используется для ярлыка и иконки

#### Scenario: Not found

- **WHEN** папка отсутствует или exe не найден
- **THEN** выводится сообщение, программа пропускается, установка завершается успешно

#### Scenario: Work apps only

- **WHEN** формируется список программ для лаунчеров
- **THEN** предлагаются NGate, IVA Connect и Onyx; Citrix исключён

### Requirement: Launcher configuration file

Установщик SHALL хранить выбранные программы в `%ProgramData%\AppArbiter\launchers.json` (записи `id`, `label`, `exePath`) и SHALL NOT изменять `config.json` монитора.

#### Scenario: Config written

- **WHEN** шаг выбора ярлыков-лаунчеров завершён с выбранными программами
- **THEN** `launchers.json` содержит только выбранные записи, `config.json` не затронут

### Requirement: Separate launcher log

Лаунчер SHALL писать результат каждого запуска в `%ProgramData%\AppArbiter\launcher.log` в UTF-8 BOM и SHALL NOT писать в `monitor.log` или `stats.log`.

#### Scenario: Log line format

- **WHEN** лаунчер завершил работу
- **THEN** строка имеет формат:
  ```
  [launcher] yyyy-MM-dd HH:mm:ss app=<id> verdict=<ru|nonru|mixed|noanswer|error|noexe> services=<cf:RU|ipapi:RU|ipinfo:RU> action=<launch|override|cancel|manual|noexe|error>
  ```

#### Scenario: Monitor log untouched

- **WHEN** лаунчер отработал
- **THEN** `monitor.log` и `stats.log` не изменились, парсер трея не затронут

### Requirement: Personal VPN guard

Установщик SHALL создавать ярлык для программы из личного списка со сторожем рабочего VPN: перед запуском проверяется рабочий хост, доступный только из-под рабочего VPN, и запуск выполняется только если хост НЕдоступен.

#### Scenario: Work VPN is on

- **WHEN** ярлык личного VPN настроен на `tcp corp.local:443`, ожидание «недоступен», а хост отвечает
- **THEN** запуск блокируется и пользователь видит подсказку закрыть рабочий VPN

#### Scenario: Work VPN is off

- **WHEN** тот же ярлык запускается, а `corp.local:443` не отвечает
- **THEN** личный VPN запускается

#### Scenario: Method chosen by user

- **WHEN** пользователь выбирает `ping` или `http` и указывает хост
- **THEN** сторожевая проверка использует выбранный способ, а не TCP по умолчанию

#### Scenario: Reinstall keeps user's guard

- **WHEN** установщик запускается повторно с теми же `--guard-*`, а в конфиге уже есть запись
- **THEN** проверка соответствует параметрам запуска, остальные записи сохраняются

### Requirement: Guard record is marked in launchers.json

Запись ярлыка личного VPN SHALL хранить признак `guard = true`, чтобы карточка конструктора предлагала обратную проверку (хост НЕдоступен) по умолчанию. Признак SHALL сохраняться, только пока запись остаётся сторожем: проверка хоста включена и `host.expect = down`; при переключении ожидания на `up` или выключении проверки хоста признак сбрасывается.

#### Scenario: Installer writes the flag

- **WHEN** установщик создаёт ярлык личного VPN для программы из личного списка
- **THEN** запись в `launchers.json` содержит `guard: true`, `host.enabled: true`, `host.expect: down`, `country.enabled: false`

#### Scenario: Constructor keeps the semantics

- **WHEN** пользователь открывает в Конструкторе ярлыков запись с `guard: true`
- **THEN** заголовок карточки содержит «(личный VPN)», выбран переключатель «должен быть недоступен (личный VPN)», подсказка объясняет смысл, но переключатель «должен быть доступен» доступен для выбора

#### Scenario: Guard can be changed

- **WHEN** пользователь переключил проверку на «доступен» (или выключил проверку хоста, или включил проверку страны) и сохранил
- **THEN** сохранение применяет выбранные настройки; признак `guard` сбрасывается, список показывает запись как обычную, при следующем открытии карточки «(личный VPN)» нет

#### Scenario: Guard remains when unchanged

- **WHEN** запись с `guard: true` сохранена без смены смысла (проверка хоста включена, ожидание «недоступен»)
- **THEN** `guard` остаётся `true`

#### Scenario: Guard survives the launcher step

- **WHEN** установщик запускается повторно с выбранным ярлыком личного VPN, а запись уже есть
- **THEN** запись получает проверку сторожа и признак `guard`, остальные записи и их проверки сохраняются

### Requirement: Guard failure is reported

Установщик SHALL сообщать об ошибке, если ярлык личного VPN не удалось создать, а не пропускать шаг молча.

#### Scenario: Program or exe not found

- **WHEN** выбран ярлык личного VPN, а программа отсутствует в каталоге или её exe не найден
- **THEN** установщик печатает «Ярлык личного VPN НЕ создан: …» с подсказкой про Конструктор ярлыков, и строка попадает в `install.log`

### Requirement: Guard selection is not lost in the launcher step

Шаг ярлыков SHALL не терять выбор сторожа личного VPN: при отмеченной галочке с пустым рабочим хостом диалог SHALL возвращаться к вводу, а выбор шага SHALL фиксироваться в `install.log`.

#### Scenario: Guard checked but host is empty

- **WHEN** пользователь в окне шага отметил «Ярлык личного VPN», но поле «Рабочий хост» пустое, и нажал «Создать выбранные»
- **THEN** окно сообщает «Укажите рабочий хост или снимите галочку», диалог открывается снова с сохранёнными отметками, установка не продолжается

#### Scenario: Guard replaces the regular shortcut of the same app

- **WHEN** программа отмечена и в списке обычных ярлыков, и выбрана сторожем
- **THEN** в итог шага она входит только как запись сторожа; обычный ярлык с проверкой страны для неё не создаётся

#### Scenario: Launcher step choice is logged

- **WHEN** шаг ярлыков завершён
- **THEN** в `install.log` есть строка «шаг ярлыков: обычные=[…] места=[…] конструктор=… личный VPN=…» с способом и хостом сторожа или «нет»

#### Scenario: Dialog fits the screen

- **WHEN** высота рабочей области экрана меньше 820 px
- **THEN** диалог ограничен рабочей областью и показывает вертикальную прокрутку вместо обрезки кнопок

### Requirement: Launcher lists stay arrays with a single match

Списки шага ярлыков SHALL быть массивами и при одном найденном элементе: результат функции SHALL оборачиваться в `@(...)`, чтобы PowerShell не разворачивал его в хеш-таблицу.

#### Scenario: Only one personal client is installed

- **WHEN** из личных клиентов найден только Happ, пользователь отметил ярлык личного VPN и указал хост
- **THEN** `appId` сторожа равен `happ` (не пустой), запись пишется с `guard: true` и проверкой хоста

#### Scenario: Only one regular launcher app is installed

- **WHEN** из обычных программ для ярлыков найдена одна
- **THEN** её id попадает в выбор шага, ярлык создаётся

### Requirement: Country value normalization

Лаунчер SHALL нормализовать значение страны к ISO 3166-1 alpha-2: две латинские буквы → верхний регистр; полное английское имя из встроенной таблицы (одинаковой на Windows и macOS) → ISO-код; нераспознанное значение SHALL трактоваться как «нет ответа», а не страна.

#### Scenario: Full country names

- **WHEN** `ipapi` вернул `Poland`, `Germany`, `United States`, `Russian Federation`
- **THEN** нормализуется в `PL`, `DE`, `US`, `RU`; пробелы по краям и двойные пробелы внутри срезаются/схлопываются

#### Scenario: ISO codes and lowercase

- **WHEN** сервис вернул `de` или `RU`
- **THEN** результат `DE` или `RU` (две буквы — это всегда ISO-код)

#### Scenario: Garbage is not a country

- **WHEN** в ответе тело HTTP-ошибки (`{"status":429,…}`), HTML или текст (`Rate limit exceeded`), либо слово не из таблицы (`Somewhere`)
- **THEN** нормализованное значение пустое → сервис считается «нет ответа»; три таких ответа дают `noanswer`, а не `mixed`

#### Scenario: All non-RU by name

- **WHEN** `cf=DE`, `ipapi=Germany`, `ipinfo=DE`
- **THEN** вердикт `DE` (не `mixed`); при `allow RU` и `onFail=block` запуск блокируется

#### Scenario: country_code preferred

- **WHEN** JSON-ответ содержит и `country_code`, и `country`
- **THEN** используется `country_code`, если он не пуст

### Requirement: Geo probe treats HTTP errors as no answer

Запрос к гео-сервису SHALL выполняться curl с `-f`: HTTP-статус ≥ 400 — ошибка запроса, тело ответа ошибки SHALL NOT разбираться как страна и SHALL считаться «нет ответа».

#### Scenario: Rate limit 429

- **WHEN** `ipinfo.io/country` отвечает 429 с JSON-телом
- **THEN** curl завершается с ошибкой (`-f`), сервис пишется как `none`, тело JSON в лог и в вердикт не попадает

#### Scenario: Transport flags

- **WHEN** выполняется гео-проба
- **THEN** curl вызывается с `-q` (не читать `.curlrc`), `-4` (IPv4), `-s -S`, `-f`, `--noproxy '*' --max-time <секунды>` — и на Windows, и на macOS

#### Scenario: Success unchanged

- **WHEN** сервис ответил 200
- **THEN** тело разбирается как раньше (`trace`: `loc=`/`ip=`; `json`: `country_code`/`country`, `ip`; `text`: код или имя)

### Requirement: Allow policy reports before launch

При провале проверки и `onFail = allow` лаунчер SHALL показать отчёт о провале в окне с автозакрытием через 5 секунд, кнопкой «Запустить» и обратным отсчётом (как в окне успеха) и затем запустить программу с действием `override`; тихий запуск без окна SHALL NOT использоваться. Конструктор новый `allow` не создаёт, но записи с `allow` SHALL продолжать работать.

#### Scenario: Check failed with onFail allow

- **WHEN** проверка не пройдена, а в ярлыке `onFail = allow`
- **THEN** окно с отчётом о провале (5 с, знак ✘ и красный цвет у проваленной строки, кнопка «Запустить», обратный отсчёт на Windows), затем запуск программы; в `launcher.log` — `action=override`

### Requirement: Failure report lists every enabled check

Любое окно с отчётом о провале (блокировка, вопрос, ручная проверка, allow-отчёт) SHALL содержать результат каждой включённой проверки: пройденная страна — «✔ Проверка страны пройдена: регион <код>.» и значения сервисов, пройденный хост — «✔ Проверка хоста … (ожидалось — …) — пройдена.», проваленная — со знаком «✘», фактическим и ожидаемым значением; SHALL NOT ограничиваться только провалившейся. Цвет строки — зелёный (пройдена) или красный (провалена).

#### Scenario: Country passed, host failed

- **WHEN** включены обе проверки, страна прошла (RU), хост провален (ожидался «доступен», недоступен), `onFail=block`
- **THEN** окно «Запуск … отменён: проверка не пройдена.» содержит «✔ Проверка страны пройдена: регион RU.» со значениями сервисов (зелёным) и «✘ Проверка хоста <способ> <хост>:<порт>: недоступен, ожидалось — доступен.» (красным)

#### Scenario: Guard host passed, country failed or unknown

- **WHEN** сторож (`deny RU`, ожидание «недоступен»): хост недоступен (прошёл), страна не прошла или не определена
- **THEN** в окне есть «✔ Проверка хоста … (ожидалось — недоступен) — пройдена.» (зелёным) вместе с сообщением о стране

#### Scenario: Single check failed

- **WHEN** включена только одна проверка и она провалена
- **THEN** окно содержит строку этой проверки со знаком «✘»; строк о выключенных проверках нет

### Requirement: Host check over HTTP

HTTP-проверка хоста SHALL следовать редиректам (до 5 переходов: Windows — `AllowAutoRedirect`, macOS — `curl -L --max-redirs 5 -4`). Хост SHALL считаться доступным при коде 2xx/3xx; при ожидании `down` (сторож личного VPN) доступным SHALL считаться любой полученный HTTP-ответ (4xx/5xx тоже), недоступным — только отсутствие ответа. Семантика SHALL быть одинаковой на Windows и macOS.

#### Scenario: Redirect followed

- **WHEN** URL отвечает `302` на страницу с `200`
- **THEN** проверка следует по редиректу (до 5 переходов) и хост считается доступным

#### Scenario: Guard treats error answer as alive

- **WHEN** `expect = down` (сторож) и URL отвечает `401`, `403` или `5xx`
- **THEN** хост считается доступным (жив), проверка сторожа не проходит и срабатывает `onFail` (при `block` — запрет запуска)

#### Scenario: Up check requires success answer

- **WHEN** `expect = up` и URL отвечает `403` (или `5xx`)
- **THEN** хост считается недоступным

#### Scenario: No answer

- **WHEN** соединение отклонено или таймаут (код `000`)
- **THEN** хост считается недоступным при любом ожидании

#### Scenario: Platform parity

- **WHEN** одинаковый URL и ожидание проверяются на Windows и macOS
- **THEN** вердикт одинаковый (паритетные тесты в обоих харнессах)

### Requirement: Host probes bypass .curlrc and proxy

Проверки хоста и гео-пробы SHALL идти мимо пользовательских настроек прокси: `curl` SHALL вызываться с `-q` (первым аргументом — не читать `.curlrc`) и `--noproxy '*'`; Windows `HttpWebRequest` — с `Proxy = $null`; fallback гео-пробы без curl SHALL выполняться при снятом `DefaultWebProxy` с восстановлением после запроса.

#### Scenario: macOS HTTP host probe flags

- **WHEN** `gate_host_probe http` вызывает curl
- **THEN** первым аргументом передан `-q`, присутствуют `--noproxy '*'`, `-L`, `--max-redirs 5`, `-4`

#### Scenario: Windows HttpWebRequest without proxy

- **WHEN** `Test-HttpHost` создаёт запрос
- **THEN** у запроса `Proxy = $null` (системный прокси не подменяет результат)

#### Scenario: Geo fallback without curl

- **WHEN** `curl.exe` недоступен и гео-проба идёт через `Invoke-RestMethod`
- **THEN** на время запроса `DefaultWebProxy` снят, после запроса восстанавливается

### Requirement: Uniform host probe timeout default

Таймаут проверки хоста по умолчанию SHALL быть единым — 3 секунды: в лаунчере, установщике (`New-GuardCheck` и обычные ярлыки) и карточке конструктора. Карточка SHALL сохранять `timeoutSec` существующей записи, а не переписывать его.

#### Scenario: Installer guard default

- **WHEN** установщик создаёт сторож через `New-GuardCheck`
- **THEN** `host.timeoutSec = 3`

#### Scenario: Card keeps entry timeout

- **WHEN** карточка сохраняет существующую запись с `timeoutSec = 2` или `4`
- **THEN** значение записи сохраняется; для новой записи — 3

### Requirement: Launcher passes shortcut arguments

Лаунчер SHALL передавать программе поле `args` записи ярлыка: строка передаётся в `Start-Process -ArgumentList` целиком, без разбиения по пробелам и без изменения кавычек; пустое поле — запуск без аргументов. Факт передачи SHALL фиксироваться в `launcher.log` как `args=<длина>` (без значений).

#### Scenario: Arguments passed

- **WHEN** запись ярлыка содержит `args = "--profile=work"`
- **THEN** программа запускается с этим аргументом (`Start-Process -ArgumentList`)

#### Scenario: Quotes preserved

- **WHEN** `args = '"C:\путь с пробелом" -x'`
- **THEN** аргументы передаются как есть, кавычки пользователя не меняются

#### Scenario: No arguments

- **WHEN** поле `args` пустое или отсутствует
- **THEN** запуск без `-ArgumentList` (как раньше)

#### Scenario: Logged length only

- **WHEN** запуск с аргументами
- **THEN** в `launcher.log` добавляется `args=<длина>` (значения не пишутся)

#### Scenario: Validator warns on args without exe

- **WHEN** `Test-LaunchersFile` встречает запись с `args`, но пустым `exePath`
- **THEN** выдаётся предупреждение

### Requirement: Personal VPN without guard has no checks

Установщик macOS SHALL создавать обёртку личного VPN, для которой сторож не выбран отказом пользователя, без проверок: `country.enabled = false` и `host.enabled = false` (проверка RU и `onFail = block` личному VPN не назначаются). Если сторож выбран, а хост пуст, установщик SHALL переспрашивать хост трижды; после третьей пустой попытки SHALL NOT создавать обёртку (печатает «Хост не указан — ярлык личного VPN не создаётся.»), а в диалоге «другая программа» показывает выбор типа проверки заново.

#### Scenario: User declines guard

- **WHEN** пользователь отвечает «нет» на вопрос сторожа для Happ или INCY
- **THEN** запись в `launchers.conf` — `…|0|allow|RU|0|tcp||443||up|3|block` (страна и хост выключены), обёртка запускает программу после обычного отчёта

#### Scenario: Guard selected

- **WHEN** сторож выбран (ответ «да» с хостом или ключи `--guard-host`)
- **THEN** `country.enabled = false`, `host.enabled = true`, `host.expect = down`, `onFail = block`

#### Scenario: Empty host does not create wrapper

- **WHEN** сторож выбран, но на вопрос о хосте трижды введён пустой ввод (или ввод закрыт)
- **THEN** печатается «Хост не указан — ярлык личного VPN не создаётся.», обёртка для этой программы не создаётся, запись в `launchers.conf` не появляется; в диалоге «другая программа» меню выбора типа проверки показывается заново

#### Scenario: Empty host re-asks

- **WHEN** на вопрос о хосте первый ввод пустой, второй — `corp.local`
- **THEN** печатается предупреждение «Внимание: хост обязателен для сторожа: введите имя или IP», вопрос повторяется и с `corp.local` создаётся обёртка сторожа

### Requirement: Launchers folder grants Users read access to the launcher script

Правила `Users` на папку данных SHALL включать наследование чтения/выполнения и на файлы подпапок (`ContainerInherit, ObjectInherit`, без `InheritOnly`), чтобы после любого тика `Update-DataFileAcl` скрипт `launchers\Start-WorkApp.ps1` был доступен `Users` на чтение и выполнение. Лаунчер SHALL быть защищён явным запретом записи для `Users`; монитор SHALL проверять и восстанавливать оба ACE на каждом тике.

#### Scenario: Both mirrors use the fixed rule

- **WHEN** установщик (`Set-DataAcl`) или монитор (`Update-DataFileAcl`) задают эталонные правила
- **THEN** правило подпапок — `ReadAndExecute` с `ContainerInherit, ObjectInherit` и Propagation `None` (без `InheritOnly`)

#### Scenario: Monitor tick preserves launcher access

- **WHEN** монитор отработал тик на установленной системе, в том числе обновлённой с версии, где ACE лаунчера были потеряны
- **THEN** у `launchers\Start-WorkApp.ps1` есть `Users` Allow RX (наследуемый или явный) и `Users` Deny записи/удаления; папка `launchers` доступна `Users` на чтение

#### Scenario: Launcher is protected from Users writes

- **WHEN** установщик или `Update` копирует лаунчер в `launchers\`
- **THEN** он снимает старый `Deny` перед перезаписью и после копирования ставит `Deny` записи/удаления для `Users`

#### Scenario: Idempotent tick

- **WHEN** тик монитора не нашёл расхождений в ACL
- **THEN** права не изменяются, в `monitor.log` строк `acl:` нет

### Requirement: Installer merge respects check type chosen

Слияние `check` при переустановке (`Get-MergedLauncherCheck`) SHALL учитывать тип проверки, выбранный на шаге установки: сторож → обычный собирает обычный check (страна RU, хост выключен) и наследует только `onFail`; обычный/новая запись → сторож берёт guard-check (`New-GuardCheck`) с прежним `onFail`; сторож → сторож дополнительно наследует `country` и `host.timeoutSec`; обычный → обычный сохраняет прежний check целиком. Прежний сторож — `guard: true` или `host.enabled` с `expect = down`.

#### Scenario: Guard reinstalled as ordinary shortcut

- **WHEN** прежняя запись — сторож (`host.enabled`, `expect=down`, `onFail='warn'`), переустановка без галочки личного VPN
- **THEN** у новой записи `check.country.enabled=true`, `check.host.enabled=false`, `onFail='warn'`, признака `guard` нет

#### Scenario: Ordinary reinstalled as guard

- **WHEN** прежняя обычная запись (`onFail='warn'`, `country.code='DE'`) и выбран сторож
- **THEN** guard-check из выбора (`host.expect=down`), `onFail='warn'`; страна — как у сторожа (выключена)

#### Scenario: Ordinary stays ordinary

- **WHEN** обычный ярлык переустанавливается обычным
- **THEN** прежний check сохранён целиком (`onFail`, `country`, `timeoutSec`)

#### Scenario: Guard to guard keeps edits

- **WHEN** оба раза сторож, у прежнего `country` включена/`DE` и `timeoutSec=7`
- **THEN** новый guard-check наследует `country` и `timeoutSec=7`, `onFail` прежний

#### Scenario: Legacy guard record without flag

- **WHEN** прежняя запись без `guard: true`, но с `host.enabled` и `expect=down`
- **THEN** она считается сторожем при слиянии

### Requirement: Launcher locations chosen this run override previous

Места ярлыков при переустановке (`Get-MergedLauncherLocations`) SHALL иметь приоритет: собственные места записи (сторож — рабочий стол) → места, выбранные в этом запуске (непустые) → прежние `locations` из `launchers.json` (только если в этом запуске места не заданы). Создание ярлыков и удаление устаревших SHALL идти по фактическим местам записи (`$recLocs`), поэтому смена desktop → startmenu переносит ярлык, а не оставляет старый.

#### Scenario: Move shortcut from desktop to start menu

- **WHEN** прежняя запись `ngate` имела `locations: ["desktop"]`, переустановка с `locations: ["startmenu"]`
- **THEN** новая запись `locations: ["startmenu"]`, ярлык создан в startmenu, старый desktop-ярлык удалён

#### Scenario: Move back

- **WHEN** прежняя запись `locations: ["startmenu"]`, запуск с `desktop`
- **THEN** запись получает `desktop`, ярлык Пуска удалён

#### Scenario: Empty current keeps previous

- **WHEN** в этом запуске места не заданы (`@()`)
- **THEN** используются прежние `locations` записи

#### Scenario: Guard keeps own location

- **WHEN** запись сторожа (собственные `locations: ["desktop"]`), в запуске выбрано `startmenu`
- **THEN** у сторожа остаётся рабочий стол (регрессия)

#### Scenario: Default when nothing previous

- **WHEN** прежней записи нет и места не заданы
- **THEN** список мест пуст

### Requirement: Installer removes deselected installer shortcuts

Установщик SHALL помечать создаваемые записи `launchers.json` полем `source = "installer"`. При переустановке записи установщика, не вошедшие в новый выбор, SHALL удаляться из `launchers.json` вместе со своими ярлыками (с предупреждением), а записи конструктора (`source = "ctor"` или без поля) SHALL сохраняться. Конструктор SHALL сохранять поле `source` при правке записи.

#### Scenario: Deselect drops installer entry

- **WHEN** в `launchers.json` есть записи `a` (`source: installer`) и `b` (`source: ctor`), повторный запуск установщика не выбрал ни одной программы
- **THEN** `a` удалена из `launchers.json`, её ярлыки сняты; `b` и её ярлык сохранены

#### Scenario: Legacy entries without source survive

- **WHEN** запись в `launchers.json` не содержит `source` (файл прежней версии) и не выбрана заново
- **THEN** запись и её ярлык сохраняются как раньше

#### Scenario: Selected entry becomes installer-managed

- **WHEN** установщик записывает выбранную программу
- **THEN** запись получает `source: installer`

#### Scenario: Constructor preserves source

- **WHEN** Конструктор ярлыков сохраняет существующую запись
- **THEN** её поле `source` остаётся прежним; новая запись конструктора получает `source: ctor`

### Requirement: Shortcut builder preserves unknown fields and writes atomically

Конструктор ярлыков (`Read-Launchers`/`Save-Launchers`) SHALL сохранять неизвестные поля записей, вложенных `check`/`country`/`host` и верхнего уровня, а также `version` (не ниже 3). Записи без `id` SHALL сохраняться с предупреждением в `shortcuts.log`, а не отбрасываться. Запись `launchers.json` SHALL быть атомарной: копия в `.bak`, запись в `.tmp`, `Move-Item -Force`; при сбое исходный файл SHALL оставаться неизменным.

#### Scenario: Unknown fields survive read and save

- **WHEN** запись содержит `note`, `workDir`, `check.customFlag`, неизвестные поля `country`/`host` и верхнее поле
- **THEN** после `Read-Launchers` и `Save-Launchers` все они на месте, а `version` не понижается ниже 3

#### Scenario: Record without id is preserved

- **WHEN** в `launchers.json` есть запись без `id`
- **THEN** `Read-Launchers` не отбрасывает её, пишет предупреждение в `shortcuts.log`, а `Save-Launchers` сохраняет запись

#### Scenario: Atomic save keeps backup

- **WHEN** `Save-Launchers` сохраняет существующий файл
- **THEN** создаётся `.bak`, запись идёт через `.tmp` и `Move-Item -Force`

#### Scenario: Failed write leaves original untouched

- **WHEN** запись во временный файл падает с исключением
- **THEN** исходный `launchers.json` не изменился, `.tmp` удалён, ошибка записана в `shortcuts.log`

#### Scenario: Edit by id preserves unknown fields

- **WHEN** запись правится карточкой (новый объект без `_raw`) и сохраняется с тем же `id`
- **THEN** неизвестные поля из прежней версии записи сохраняются

### Requirement: Launcher port and timeout ranges

Конструктор ярлыков SHALL проверять диапазоны при чтении записи: `host.port` 1..65535 (иначе 443), `host.timeoutSec` 1..30 (иначе 3), включая нечисловые значения, с предупреждением в `shortcuts.log`; карточка SHALL ограничивать `port` перед присвоением `NumericUpDown`. Валидатор `Test-LaunchersFile` SHALL считать ошибкой `host.port` вне 1..65535 и `host.timeoutSec` вне 1..30.

#### Scenario: Out-of-range port is clamped on read

- **WHEN** в `launchers.json` указан `host.port = 70000` (или нечисловое значение)
- **THEN** `Read-Launchers` возвращает `port = 443`, не падает, а в `shortcuts.log` пишется предупреждение

#### Scenario: Out-of-range timeout is clamped on read

- **WHEN** в `launchers.json` указан `host.timeoutSec = 99`
- **THEN** `Read-Launchers` возвращает `timeoutSec = 3` и пишет предупреждение в `shortcuts.log`

#### Scenario: Valid ranges are preserved

- **WHEN** `port` в 1..65535 и `timeoutSec` в 1..30
- **THEN** значения читаются и сохраняются как есть

#### Scenario: Card clamps port

- **WHEN** карточка конструктора открывает запись с портом вне диапазона
- **THEN** в `NumericUpDown` попадает допустимое значение (443), исключения нет

#### Scenario: Validator rejects ranges

- **WHEN** `Test-LaunchersFile` проверяет `host.port = 70000` или `host.timeoutSec = 99`
- **THEN** `ok = false` и в `issues` есть ошибка с именем записи и полем

### Requirement: Unique ids for custom macOS app wrappers

Установщик macOS (`install-AppArbiterGate.sh --app`) SHALL назначать уникальный `id` каждой записи: ASCII-слаг имени (как раньше), при пустом слаге (не-ASCII имя) — `app-<8 hex md5(label)>`; при коллизии с другим приложением в этом запуске или `launchers.conf` — суффикс `-<8 hex md5>` с предупреждением; неустранимая коллизия — отказ с кодом 2. Установщик SHALL печатать `id` в выводе.

#### Scenario: Non-ASCII app names get hashed ids

- **WHEN** установщик запускается с `--app "/Applications/Заметки.app"` и `--app "/Applications/Сбербанк.app"`
- **THEN** в `launchers.conf` две записи с разными id вида `app-<8 hex>`, каждая со своим путём

#### Scenario: ASCII slugs unchanged

- **WHEN** устанавливаются `Notes.app` и `Big App.app` без коллизий
- **THEN** id остаются `notes` и `big-app`

#### Scenario: Slug collision gets hash suffix

- **WHEN** устанавливаются `A B.app` и `A-B.app` (оба дают слаг `a-b`)
- **THEN** второй получает id `a-b-<8 hex>`, в выводе предупреждение, записи не сливаются

#### Scenario: Unresolvable collision fails

- **WHEN** уникальный id подобрать невозможно
- **THEN** установщик отказывает с кодом выхода 2

### Requirement: Shortcut builder reports read errors

Конструктор ярлыков SHALL перехватывать ошибки чтения и разбора `launchers.json`: `Read-Launchers` при битом или пустом JSON SHALL бросать управляемую ошибку с упоминанием `launchers.json`; старт GUI SHALL показывать MessageBox «Не удалось прочитать launchers.json: …», писать строку в `shortcuts.log` и выходить с кодом 1; `-Validate` при ошибке чтения SHALL писать в stderr и выходить с кодом 1. Необработанные ошибки SHALL ловиться `trap`.

#### Scenario: Broken JSON is a controlled error

- **WHEN** `Read-Launchers` читает файл с битым или пустым JSON
- **THEN** бросается управляемая ошибка с упоминанием `launchers.json`, а не сырое исключение `ConvertFrom-Json`

#### Scenario: GUI startup reports the read error

- **WHEN** пользователь запускает конструктор, а `launchers.json` битый
- **THEN** показывается MessageBox «Не удалось прочитать launchers.json: …», в `shortcuts.log` есть строка, выход с кодом 1

#### Scenario: Validate reports the read error

- **WHEN** конструктор запущен с `-Validate` и файл не читается
- **THEN** сообщение пишется в stderr, строка — в `shortcuts.log`, код выхода 1

#### Scenario: Unhandled error falls back to trap

- **WHEN** возникает необработанная ошибка вне основного `try`
- **THEN** `trap` пишет строку в `shortcuts.log`, пытается показать MessageBox и выходит с кодом 1

#### Scenario: Record without id is visibly marked

- **WHEN** в `launchers.json` есть запись без `id`
- **THEN** в списке конструктора она показывается как «… (без id)» и не удаляется

### Requirement: Shortcut builder validates launchers.json

Режим `AppArbiterShortcuts.ps1 -Validate` SHALL проверять `launchers.json` (`Test-LaunchersIssues`) и выходить с кодом 0 только при отсутствии ошибок, 1 — при ошибках, отсутствии файла или нечитаемом/битом JSON. Проверяются дубли и пустые `id`/`label`/`exePath`, `check.type`, `country.mode`/`code`, `host.method`/`host`/`expect`, порт 1..65535, `timeoutSec` 1..30, `onFail`, `locations` ⊆ {desktop,startmenu}; отсутствующий exe — предупреждение.

#### Scenario: Valid config exits zero

- **WHEN** `-Validate` запущен на валидном `launchers.json` версии 3
- **THEN** замечаний нет, код выхода 0

#### Scenario: Invalid fields exit one

- **WHEN** в файле дубль `id`, пустой `exePath`, `method = ftp`, `code = RUS`, порт 70000, `timeoutSec = 99`, `onFail = maybe` или `locations = downloads`
- **THEN** ошибка с именем записи и полем, код выхода 1, строка в `shortcuts.log` и stderr

#### Scenario: Missing or broken file exits one

- **WHEN** файл отсутствует, пуст или JSON не разбирается
- **THEN** ошибка, код выхода 1

#### Scenario: Missing exe is a warning

- **WHEN** `exePath` не существует на диске
- **THEN** предупреждение, ошибок нет, код выхода 0

#### Scenario: Manifest describes the flag

- **WHEN** агент читает `docs/agent-manifest.json`
- **THEN** там есть команда `AppArbiterShortcuts.ps1 -Validate` с кодами 0/1

### Requirement: macOS Info.plist XML escaping

Установщик macOS (`install-AppArbiterGate.sh`) SHALL экранировать текстовые значения (`&`, `<`, `>`, `"`, `'`) через `gate_xml_escape` перед подстановкой в XML `Info.plist`, чтобы имена приложений с `&` или `<` давали валидный plist, а `CFBundleName`/`CFBundleDisplayName` после разбора совпадали с исходным именем обёртки.

#### Scenario: Ampersand in app name

- **WHEN** устанавливается `Tom & Jerry.app`
- **THEN** в Info.plist записано `Tom &amp; Jerry`, plist валиден, CFBundleName равен «AppArbiter Gate — Tom & Jerry»

#### Scenario: Angle brackets in app name

- **WHEN** устанавливается `A <B> & C.app`
- **THEN** `&lt;`/`&gt;`/`&amp;` экранированы, plist валиден, имя декодируется обратно

### Requirement: macOS launchers.conf field validation

Установщик macOS и `set-AppArbiterGateCheck.sh` SHALL отклонять символ `|` и переводы строки в текстовых полях записи `launchers.conf` (`label`, `path`, `bundle id`, `host`, `url`, `port`) с понятным сообщением и кодом 2, не изменяя конфиг. `AppArbiterGate.sh` при чтении SHALL пропускать записи с числом полей больше 15 или меньше 4 и писать предупреждение с id в `launcher.log`.

#### Scenario: Installer rejects pipe and newline

- **WHEN** `--guard-host 'a|b'`, `--app` с `|` в имени или host с переводом строки
- **THEN** установщик выходит с кодом 2, сообщает о недопустимом поле, `launchers.conf` не изменён

#### Scenario: Check CLI rejects pipe

- **WHEN** `set-AppArbiterGateCheck.sh corp --host-url 'http://x|y'` или `--host-name 'a|b'`
- **THEN** код 2, сообщение, конфиг не изменён

#### Scenario: Gate skips corrupted record

- **WHEN** в `launchers.conf` запись имеет 16 полей
- **THEN** Gate пропускает её, пишет предупреждение с id и «вместо 15» в `launcher.log`; запись из 4–15 полей читается как раньше

### Requirement: set-AppArbiterGateCheck help before config

`set-AppArbiterGateCheck.sh` SHALL обрабатывать `-h`/`--help` до `conf_read_all`: без установленного конфига и с ним справка SHALL выводиться с кодом 0; вывод справки SHALL содержать раздел «Использование» и не содержать строк кода (`G_DATA_DIR=`, `G_CONF=`).

#### Scenario: Help without installed config

- **WHEN** `set-AppArbiterGateCheck.sh --help` или `-h` запущен без `launchers.conf`
- **THEN** код 0, справка с «Использование», нет `G_DATA_DIR=`/`G_CONF=`

#### Scenario: Help with config

- **WHEN** справка запрошена при существующем `launchers.conf`
- **THEN** код 0, тот же текст без строк кода и без изменения конфига

### Requirement: Show legacy onFail as warn

`set-AppArbiterGateCheck.sh show` для legacy-записи с пустым `onFail` SHALL показывать `onFail=warn`, совпадая с `apply_one` и `AppArbiterGate.sh` (умолчание `warn`); просмотр SHALL не изменять `launchers.conf`.

#### Scenario: Legacy record without onFail

- **WHEN** `set-AppArbiterGateCheck.sh ngate` показывает запись из 4 полей
- **THEN** в выводе `onFail=warn`, файл не изменяется

### Requirement: macOS port and timeout validation

`set-AppArbiterGateCheck.sh` и установщик macOS SHALL проверять `host port`/`guard-port` как целое 1..65535 и `host timeout` как целое 1..30, отклоняя остальное с кодом 2 и не изменяя конфиг. `AppArbiterGate.sh` при чтении SHALL заменять недопустимые port/timeout на 443/3, чтобы `nc` не падал и сторож не получал fail-open.

#### Scenario: Invalid port or timeout rejected

- **WHEN** `set-AppArbiterGateCheck.sh` получает `--host-port abc/70000/0` или `--host-timeout 0/31/abc`, либо установщик `--guard-port abc/70000/0`
- **THEN** код 2, сообщение, конфиг не изменён

#### Scenario: Valid ranges accepted

- **WHEN** порт 443/65535 и timeout 30
- **THEN** значения сохранены в `launchers.conf`

#### Scenario: Gate sanitizes bad values

- **WHEN** в существующей записи port не число или вне 1..65535, timeout вне 1..30
- **THEN** Gate использует 443 и 3 соответственно

### Requirement: macOS launch fallback by config path

Запасной запуск приложения в `AppArbiterGate.sh` (`gate_launch`) SHALL после неудачи `open -b <bundle id>` открывать путь из конфига (`open <путь>`), а поиск по имени (`open -a <basename>`) SHALL использоваться только третьим уровнем, если открыть путь не удалось.

#### Scenario: Bundle id failed

- **WHEN** `open -b <id>` завершился ошибкой
- **THEN** второй вызов — `open <путь из конфига>`, не `open -a <имя>`

#### Scenario: Path failed

- **WHEN** не сработали и `-b`, и путь
- **THEN** только тогда вызывается `open -a <basename>`

### Requirement: macOS scripts honor APPARBITER_CONF

Установщик macOS (`install-AppArbiterGate.sh`) и скрипт удаления (`uninstall-AppArbiterGate.sh`) SHALL использовать путь конфига из `APPARBITER_CONF`, если переменная задана, иначе `$G_DATA_DIR/launchers.conf` — как `AppArbiterGate.sh` и `set-AppArbiterGateCheck.sh`; установщик SHALL создавать каталог для `APPARBITER_CONF` при необходимости.

#### Scenario: Install honors custom config path

- **WHEN** `APPARBITER_CONF=/path/x.conf` задан и запущен `install-AppArbiterGate.sh`
- **THEN** запись появляется в `/path/x.conf`, каталог создаётся при необходимости

#### Scenario: Uninstall honors custom config path

- **WHEN** `APPARBITER_CONF=/path/x.conf` задан и запущен `uninstall-AppArbiterGate.sh`
- **THEN** удаляется `/path/x.conf`, основной `launchers.conf` не тронут

### Requirement: Country direction

Проверка страны SHALL поддерживать два направления: страна выхода должна совпадать с выбранной (`allow`) или отличаться от неё (`deny`). Код страны SHALL соответствовать ISO 3166-1 alpha-2.

#### Scenario: Allow own country

- **WHEN** в ярлыке задано `mode: allow`, `code: RU`, а все geo-сервисы ответили `RU`
- **THEN** программа запускается

#### Scenario: Deny own country

- **WHEN** в ярлыке задано `mode: deny`, `code: NL`, а сервисы ответили `NL`
- **THEN** запуск блокируется согласно `onFail`

#### Scenario: Undefined direction result

- **WHEN** сервисы ответили разными странами или не ответили вовсе
- **THEN** ярлык предлагает решение вручную, запуск не выполняется автоматически

### Requirement: Host availability check

Ярлык SHALL уметь проверять доступность хоста одним из трёх способов: TCP-соединение `host:port`, ICMP ping или HTTP-ответ с кодом 2xx/3xx (после редиректов; в интерфейсе способ называется «HTTP-ответ 2xx/3xx», а не «HTTP 200»). Ожидание SHALL задаваться явно: хост должен быть доступен или недоступен.

#### Scenario: TCP port open

- **WHEN** задано `method: tcp`, `host: corp.local`, `port: 443`, `expect: up` и порт принимает соединения
- **THEN** проверка считается пройденной

#### Scenario: Ping expected down

- **WHEN** задано `method: ping`, `expect: down`, а хост отвечает на ICMP
- **THEN** проверка считается непройденной и применяется `onFail`

#### Scenario: HTTP expects 200

- **WHEN** задано `method: http`, `url: https://corp.local/health`, `expect: up`, а сервер вернул `503` или `403`
- **THEN** проверка считается непройденной

#### Scenario: HTTP accepts any success code

- **WHEN** задано `method: http`, `expect: up`, а сервер вернул `201` или после редиректа `200`
- **THEN** проверка считается пройденной

#### Scenario: Both checks enabled

- **WHEN** включены и проверка страны, и проверка хоста
- **THEN** запуск выполняется только если пройдены обе

#### Scenario: Unknown country plus host failure

- **WHEN** вердикт страны `mixed` или `noanswer`, проверка хоста провалена, `onFail: block`
- **THEN** запуск отменён без вопроса о ручной проверке: определённый провал хоста важнее неизвестной страны (находка 13)

### Requirement: Shortcut builder

Утилита SHALL позволять добавлять, изменять и удалять ярлыки с проверкой перед запуском (`launchers.json` версии 3). Карточка начинается с выбора типа: «Рабочее ПО» — всегда проверка страны (блок хоста скрыт), «Личное ПО» — всегда проверка хоста (блок страны скрыт); выключить проверку невозможно, «без проверки» SHALL NOT создаваться. Действия: `check.onSuccess` (`launch`/`ask`), `check.onFail` (`block`/`warn`; `allow` — только если уже есть в записи).

#### Scenario: Add own program shortcut

- **WHEN** пользователь выбирает «Рабочее ПО», указывает `.exe` и оставляет «страна должна быть RU»
- **THEN** запись сохраняется в `launchers.json` версии 3 с `source: "ctor"`, `country.enabled = true`, `host.enabled = false`, `onSuccess = launch`, `onFail = block`; ярлык создаётся в выбранном месте и при запуске проверяет страну

#### Scenario: Add personal program shortcut

- **WHEN** пользователь выбирает «Личное ПО», указывает `.exe`, способ `tcp`, хост и оставляет «хост должен быть недоступен (рабочий VPN выключен)»
- **THEN** запись сохраняется с `host.enabled = true`, `expect = down`, `country.enabled = false`; при запуске проверяется только хост

#### Scenario: Legacy record with both checks

- **WHEN** открывается запись, у которой включены и страна, и хост
- **THEN** карточка открывается как «Личное ПО» с подсказкой «В записи включены обе проверки. Для личнего ПО проверка страны при сохранении отключается.», и при сохранении `country.enabled` становится `false`

#### Scenario: Legacy allow keeps its value

- **WHEN** открывается запись с `onFail = allow`
- **THEN** в списке «Если проверка не пройдена» выбран пункт «Запустить всё равно», который присутствует в списке только у такой записи; сохранение без изменений оставляет `allow`

#### Scenario: Success asks

- **WHEN** выбрано «Если проверка пройдена: Спросить, запускать ли»
- **THEN** в записи пишется `onSuccess = ask`

#### Scenario: No check

- **WHEN** в `launchers.json` у записи выключены `check.country` и `check.host` (старая или правленная вручную запись)
- **THEN** `Start-WorkApp.ps1` запускает программу без гео-запросов и показывает отчёт; карточка открывает такую запись как «Рабочее ПО» и при сохранении включает проверку страны

#### Scenario: Block on failure

- **WHEN** проверка вернула не-RU, а `onFail = block`
- **THEN** показывается окно «Запуск … отменён: проверка не пройдена.» с кнопкой OK, программа не запускается

#### Scenario: Allow on failure

- **WHEN** `onFail = allow`
- **THEN** программа запускается после отчёта о провале, факт пишется в `launcher.log`

### Requirement: Shortcut builder host input

Карточка SHALL принимать адрес в одном поле «Хост или URL» с примером `mob22.example.com`; отдельного поля «URL для HTTP 200» SHALL NOT быть. Поле «Порт» остаётся отдельным: `tcp` — 1..65535 (по умолчанию 443), `ping` — неактивно, `http` — только если во введённом адресе порта нет. Разбор SHALL выполнять чистая функция `Resolve-HostInput` (tcp/ping — имя или IP; http — URL, голый хост или `хост:порт/путь`). Ошибка SHALL показываться в карточке и SHALL NOT допускать сохранение.

#### Scenario: Bare host with TCP

- **WHEN** способ `tcp`, поле `mob22.example.com`, порт 443
- **THEN** `host = mob22.example.com`, `port = 443`, `url` пуст

#### Scenario: Bare host with HTTP

- **WHEN** способ `http`, поле `mob22.example.com`, порт 8443
- **THEN** `url = http://mob22.example.com:8443/`, `host = mob22.example.com`, `port = 8443`

#### Scenario: Full URL with HTTP

- **WHEN** способ `http`, поле `https://mob22.example.com/health`
- **THEN** `url` — как введено, `host = mob22.example.com`, `port = 443`

#### Scenario: Host with port and path without scheme

- **WHEN** способ `http`, поле `mob22.example.com:8080/health`
- **THEN** `url = http://mob22.example.com:8080/health`, `port = 8080`

#### Scenario: Scheme rejected for TCP

- **WHEN** способ `tcp`, поле `https://mob22.example.com`
- **THEN** ошибка с просьбой указать только имя или IP, запись не сохраняется

#### Scenario: Ping ignores port

- **WHEN** выбран способ `ping`
- **THEN** поле порта неактивно, в запись пишется только хост

### Requirement: Shortcut creation report

После «Создать ярлыки» конструктор SHALL показывать разбивку по местам: «Ярлыки созданы — перезаписаны в HH:mm:ss.», «Рабочий стол: N», «Меню Пуск: M», «Всего: K» (K = N + M — по ярлыку на каждое место записи); при сбое — «Не удалось создать: <место> (<число>)». В `shortcuts.log` строка создания SHALL содержать разбивку `desktop=D startmenu=S`.

#### Scenario: Five records nine shortcuts

- **WHEN** в списке 5 записей, у четырёх отмечены «Рабочий стол» и «Меню Пуск», у одной — только «Рабочий стол», нажато «Создать ярлыки»
- **THEN** окно: «Рабочий стол: 5», «Меню Пуск: 4», «Всего: 9»; в логе `создано ярлыков: 9 (desktop=5, startmenu=4)`

#### Scenario: Partial failure

- **WHEN** один ярлык создать не удалось
- **THEN** к отчёту добавляется «Не удалось создать: Меню Пуск (1)», счётчики успешных не меняются

### Requirement: Shortcut list shows locations

Строка состояния конструктора SHALL считать записи и файлы раздельно: «Записей: N · ярлыков: K (рабочий стол D, Пуск S)» по текущим отметкам мест. Список SHALL показывать колонку «Где» с местами записи («Рабочий стол», «Меню Пуск», «Рабочий стол, Меню Пуск»), а колонка «Если не прошла» SHALL называться «Если не пройдена».

#### Scenario: Five records nine shortcuts

- **WHEN** в списке 5 записей, у четырёх отмечены оба места, у одной — только «Рабочий стол»
- **THEN** статус: «Записей: 5 · ярлыков: 9 (рабочий стол 5, Пуск 4)»; в строке записи с обоими местами колонка «Где» показывает «Рабочий стол, Меню Пуск»
