# macos-gate Specification

## Purpose

Gate для macOS: проверка страны выходного IP и доступности хоста перед запуском программы через `.app`-обёртку; POSIX `sh`, без прав администратора, подписи и нотаризации. Сторожа процессов на macOS нет.

## Requirements

### Requirement: Platform and runtime

The system SHALL работать на macOS как POSIX-скрипт `/bin/sh`, используя только встроенные средства системы, и SHALL NOT требовать прав администратора, подписи кода, нотаризации или установки зависимостей.

#### Scenario: Stock macOS

- **WHEN** запуск на macOS 13 и новее
- **THEN** используются `/bin/sh` и `/usr/bin/curl`; `jq`, `python3`, Homebrew и Xcode Command Line Tools не требуются

#### Scenario: No admin rights

- **WHEN** установка, запуск или удаление
- **THEN** `sudo` не запрашивается и права администратора не нужны

#### Scenario: Shell compatibility

- **WHEN** скрипт выполняется
- **THEN** не используются возможности bash 4+ (ассоциативные массивы, `mapfile`), а все URL и аргументы с `?`, `*`, `[` закавычены — иначе zsh завершается с `no matches found`

### Requirement: Geo probe on macOS

The system SHALL опрашивать те же три сервиса гео-IP, что и `geo-launcher`, последовательно, с форсом IPv4 и таймаутом 2 с на запрос, и разбирать ответы без внешних JSON-зависимостей.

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
- **THEN** используется `/usr/bin/curl -4 --max-time 2`; IPv6 не используется

#### Scenario: Timeout

- **WHEN** сервис не ответил за 2 с или вернул ошибку
- **THEN** этот сервис считается «нет ответа», опрос продолжается

#### Scenario: JSON without jq

- **WHEN** разбирается JSON-ответ `api.ipapi.is`
- **THEN** страна извлекается встроенным `osascript -l JavaScript`; при его недоступности применяется текстовый разбор, а при неудаче разбора сервис считается «нет ответа»

#### Scenario: Full country name mapping

- **WHEN** `api.ipapi.is` вернул `country: "Poland"` или `"Russian Federation"`
- **THEN** значение нормализуется к ISO-коду `PL`/`RU` по встроенной таблице; нераспознанный текст считается «нет ответа»

### Requirement: Shared decision matrix

The system SHALL применять матрицу вердиктов `geo-launcher` (`ru`, `nonru`, `mixed`, `noanswer`) без изменения семантики.

#### Scenario: Verdicts identical

- **WHEN** вычисляется вердикт
- **THEN** все ответившие RU → `ru` и запуск; все не-RU → `nonru` и блокировка; разнобой → `mixed`; ни одного ответа → `noanswer`

#### Scenario: Fail-closed

- **WHEN** вердикт `mixed` или `noanswer`
- **THEN** показывается явный вопрос о ручной проверке выключенного VPN на роутере, и программа не запускается без явного подтверждения пользователя

### Requirement: Native dialogs

The system SHALL показывать диалоги через `osascript display dialog`, перечисляя значения всех трёх сервисов в предупреждениях, и SHALL NOT запускать программу при отказе пользователя. Окно-отчёт при успехе и `onFail = allow` SHALL иметь кнопку «Запустить» для немедленного запуска и закрываться само через 5 секунд (`giving up after 5`); живой отсчёт недоступен, текст остаётся «Окно закроется через 5 секунд.». Проверки SHALL быть отмечены знаками «✔»/«✘».

#### Scenario: Success auto-close

- **WHEN** вердикт `ru` и проверки пройдены
- **THEN** показывается отчёт со строками «✔ Проверка страны пройдена: регион RU.» и значениями сервисов, хвостом «Запускаю %name%. Окно закроется через 5 секунд.», кнопкой «Запустить» (`default button "Запустить"`) и `giving up after 5`; по истечении 5 с или по нажатию «Запустить» программа запускается

#### Scenario: Launch button runs immediately

- **WHEN** показано окно-отчёт успеха (или `onFail = allow`) и пользователь нажал «Запустить»
- **THEN** диалог закрывается сразу, программа запускается без ожидания 5 секунд, в `launcher.log` пишется `action=launch` (или `action=override`)

#### Scenario: Failure lines carry marks

- **WHEN** показывается любое окно с результатами проверок (блокировка, вопрос, allow-отчёт на 5 с)
- **THEN** строки пройденных проверок начинаются с «✔», проваленных — с «✘»

#### Scenario: Warning shows all values

- **WHEN** вердикт `nonru`, `mixed` или `noanswer`
- **THEN** в тексте перечислены значения всех трёх сервисов, включая «нет ответа»

#### Scenario: Manual check question

- **WHEN** вердикт `mixed` или `noanswer`
- **THEN** диалог содержит текст «Нет ответа от сервисов проверки гео-IP.» и вопрос «Перед запуском '%name%' проверьте вручную, что VPN на роутере выключен. Проверено: VPN выключен — запустить %name%?» с кнопками запуска и отмены

#### Scenario: Refusal blocks launch

- **WHEN** пользователь выбрал отмену в любом диалоге
- **THEN** программа не запускается, в лог пишется `action=cancel`

### Requirement: Program launch

The system SHALL запускать целевое приложение через `open -b <bundle id>` с fallback на `open -a "<имя>"`, и SHALL NOT запускать его при вердикте, не разрешающем запуск.

#### Scenario: Launch by bundle id

- **WHEN** запуск разрешён и bundle id известен
- **THEN** выполняется `open -b <bundle id>`

#### Scenario: Fallback by name

- **WHEN** bundle id неизвестен или `open -b` завершился ошибкой
- **THEN** выполняется `open -a "<имя>"`, результат пишется в лог

### Requirement: Local app wrappers

The system SHALL создавать `.app`-обёртки локально на машине пользователя, чтобы они не получали атрибут `com.apple.quarantine`, и SHALL NOT снимать атрибут quarantine с загруженных файлов.

#### Scenario: Created locally

- **WHEN** `install-AppArbiterGate.sh` создаёт обёртку
- **THEN** бандл собран на месте, атрибут `com.apple.quarantine` отсутствует, Gatekeeper при запуске не вызывается

#### Scenario: No quarantine stripping

- **WHEN** распространение и установка
- **THEN** команда `xattr -dr com.apple.quarantine` к загруженной сборке не применяется

#### Scenario: Wrapper content

- **WHEN** обёртка создана
- **THEN** бандл содержит `Contents/Info.plist`, исполняемый скрипт в `Contents/MacOS/`, вызывающий `AppArbiterGate.sh` с идентификатором приложения, иконку целевой программы в `Contents/Resources/` и `LSUIElement` для скрытия из Dock

#### Scenario: Locations

- **WHEN** выбираются места размещения
- **THEN** по умолчанию только рабочий стол; дополнительно доступен `~/Applications`

#### Scenario: Existing files untouched

- **WHEN** файл с таким именем уже существует в месте размещения
- **THEN** он не перезаписывается без согласия пользователя

### Requirement: Work app discovery

The system SHALL искать программы каталога в `/Applications` и `~/Applications` по имени бандла без учёта регистра (подстрока), печатать списки искомого рабочего ПО (CryptoPro NGate, IVA Connect, Onyx) и личного VPN (Happ, INCY, Pepper VPN, HitVPN), исключать Citrix, находить все подходящие бандлы и пропускать ненайденное без прерывания установки.

#### Scenario: Found

- **WHEN** приложение каталога найдено
- **THEN** при единственном совпадении печатается его путь и предлагается создать обёртку вопросом «Создать обёртку для …? [Y/n]»

#### Scenario: Not found

- **WHEN** приложение не найдено
- **THEN** выводится сообщение «… — не найдено, пропускаю», установка продолжается

#### Scenario: Work apps only

- **WHEN** формируется список кандидатов
- **THEN** рабочее ПО (CryptoPro NGate, IVA Connect, Onyx) получает проверку страны RU, личные VPN (Happ, INCY, Pepper VPN, HitVPN) — вопрос про сторож рабочего VPN; Citrix исключён, списки рабочего ПО и личного VPN печатаются перед поиском

#### Scenario: Multiple matches choose app

- **WHEN** по шаблону найдено несколько `.app` (например, Happ в `/Applications` и `~/Applications`)
- **THEN** выводится нумерованный список найденных путей и отдельный вопрос, какое приложение обернуть; 0 — пропустить, пустой ввод — первое, неверный номер переспрашивается

### Requirement: Configuration file

Настройки SHALL храниться в `~/Library/Application Support/AppArbiter/launchers.conf` — плоский построчный формат из 15 полей через `|` (`id|label|bundleid|path|…|host_expect|host_timeout|onFail`), без JSON. Записи из 4 полей SHALL читаться со значениями по умолчанию (RU/allow, хост выключен, `warn`). Повторная установка SHALL сливать конфиг по `id`: сохранять проверки и ручные записи, устранять дубликаты, не перезаписывать файл целиком.

#### Scenario: Config merged by id

- **WHEN** установщик или `set-AppArbiterGateCheck.sh` сохраняет запись
- **THEN** обновляется только запись своего `id`, остальные записи и настройки проверок сохраняются, дубликаты одного `id` устраняются

#### Scenario: Format

- **WHEN** читается конфиг
- **THEN** каждая строка — 15 полей или устаревшие 4 поля (`id|label|bundleid|path`); пустые строки и строки с `#` игнорируются; старые записи получают RU/allow, хост выключен, `onFail=warn`

#### Scenario: Explicit guard options force guard check

- **WHEN** установщик запущен с `--app` и `--guard-host corp.local --guard-method tcp --guard-port 443`
- **THEN** для записи включается проверка хоста с `host_expect=down`, страна выключена, `onFail=block`, даже если запись уже существовала

### Requirement: Launcher log

The system SHALL писать результат каждого запуска в `~/Library/Logs/AppArbiter/launcher.log` в UTF-8 без BOM, в формате строк `geo-launcher`.

#### Scenario: Log line format

- **WHEN** запуск завершён (успех, блокировка, override, отмена)
- **THEN** дописана строка формата:
  ```
  [launcher] 2026-12-01 14:30:12 app=ngate verdict=ru services=cf:RU|ipapi:RU|ipinfo:RU action=launch
  ```

#### Scenario: Action values

- **WHEN** пишется результат
- **THEN** `action` принимает те же значения, что и Windows-лаунчер: `launch` (вердикт `ru`), `override` (пользователь запустил при `nonru`), `manual` (подтверждена ручная проверка при `mixed`/`noanswer`), `cancel` (отказ), `error` (ошибка запуска или чтения конфига), `noexe` (приложение не найдено)

#### Scenario: No BOM

- **WHEN** лог создаётся
- **THEN** файл в UTF-8 без BOM; формат строк совпадает с Windows-версией

#### Scenario: Monitor log absent

- **WHEN** работает macOS-версия
- **THEN** `monitor.log` и `stats.log` не создаются — сторож процессов на macOS отсутствует

### Requirement: Install and uninstall

The system SHALL распространяться как скрипт, запускаемый из Terminal, устанавливать обёртки без прав администратора и удалять только собственные артефакты.

#### Scenario: Run from Terminal

- **WHEN** пользователь следует инструкции
- **THEN** предлагается запуск `sh install-AppArbiterGate.sh` из Terminal; двойной клик по скрипту в Finder не предлагается, так как этот путь вызывает Gatekeeper

#### Scenario: Uninstall scope

- **WHEN** выполняется удаление
- **THEN** удаляются только обёртки с идентификатором AppArbiter, конфиг и лог; сторонние приложения и их файлы не затрагиваются

### Requirement: Gate checks parity

Обёртка Gate на macOS SHALL поддерживать те же проверки перед запуском, что и Windows: страну выхода с направлением `allow`/`deny` и доступность хоста одним из способов `tcp`, `ping`, `http`. Настройки SHALL храниться в `launchers.conf` и SHALL иметь значения по умолчанию, чтобы записи прежнего формата продолжали работать.

#### Scenario: Legacy launcher keeps working

- **WHEN** в `launchers.conf` запись содержит только четыре поля `id|label|bundleid|path`
- **THEN** Gate проверяет страну RU (allow), не проверяет хост и при провале спрашивает пользователя

#### Scenario: Country denied

- **WHEN** задано `country_mode=deny`, `country_code=NL`, а geo-сервисы ответили `NL`
- **THEN** запуск блокируется согласно `onFail` или решается пользователем

#### Scenario: Host must be down

- **WHEN** задано `host_method=tcp`, `host_host=corp.local`, `host_port=443`, `host_expect=down`, но порт принимает соединения
- **THEN** проверка считается непройденной и применяется `onFail`

#### Scenario: Configuration without GUI

- **WHEN** пользователь запускает `set-AppArbiterGateCheck.sh <id> --country deny --code RU --host off`
- **THEN** запись в `launchers.conf` перезаписывается с новыми значениями, остальные записи не меняются

### Requirement: Guard installer options

Установщик macOS SHALL принимать `--guard-host`, `--guard-method tcp|ping|http`, `--guard-port 1..65535` и `--guard-url`, записывая для создаваемой записи сторож рабочего VPN (`host_enabled=1`, `host_expect=down`, страна выключена, `onFail=block`); id с явными `--guard-*` SHALL считаться заданными в этом запуске и не сбрасываться слиянием.

#### Scenario: Guard options create personal VPN guard

- **WHEN** выполняется `install-AppArbiterGate.sh --app /Applications/Happ.app --guard-host corp.local --guard-method tcp --guard-port 443 --yes`
- **THEN** запись `happ` получает `host_method=tcp`, `host_host=corp.local`, `host_port=443`, `host_expect=down`, `country_enabled=0`, `onFail=block`

#### Scenario: Guard flag beat previous check

- **WHEN** запись уже была с обычной проверкой страны, а установщик запущен с `--guard-host`
- **THEN** проверка страны выключается, включается сторож хоста с `expect=down`

### Requirement: Arbitrary application wrapper

Установщик macOS SHALL создавать обёртку Gate для любой программы, указанной путём к `.app`, без поиска по каталогу, и SHALL сохранять настройки проверок при повторной установке.

#### Scenario: Wrap arbitrary app

- **WHEN** пользователь запускает `install-AppArbiterGate.sh --app /Applications/Notes.app`
- **THEN** создаётся обёртка «AppArbiter Gate — Notes», а в `launchers.conf` появляется запись `notes` с проверкой страны RU и выключенной проверкой хоста

#### Scenario: Reinstall keeps checks

- **WHEN** для записи задано `--country deny --code NL`, после чего установщик запускается снова с тем же `--app`
- **THEN** запись сохраняет `deny`/`NL`, а записи других программ не удаляются

#### Scenario: Wrapper in two places

- **WHEN** обёртка создаётся и на рабочем столе, и в `~/Applications`
- **THEN** в `launchers.conf` остаётся одна строка с этим id

### Requirement: Interactive arbitrary app wrapper

Установщик macOS без `--app` SHALL после обхода каталога предлагать в диалоге создать ярлык для любой другой программы: нумерованный список `.app` из каталогов поиска или ручной ввод пути, выбор проверки (страна RU, сторож рабочего VPN или без проверок), место размещения и id по правилам `--app`.

#### Scenario: Choose from list

- **WHEN** пользователь отвечает `y` на вопрос «Создать ярлык для другой программы?» и выбирает номер из списка
- **THEN** создаётся обёртка «AppArbiter Gate — <имя>» с проверкой страны RU, в `launchers.conf` появляется запись с id-слагом имени и путём выбранного `.app`

#### Scenario: Manual path

- **WHEN** пользователь выбирает пункт 0 и вводит путь к `.app` (в том числе с пробелами или перетаскиванием из Finder)
- **THEN** обёртка создаётся для указанного бандла; несуществующий путь и не-.app отклоняются с сообщением

#### Scenario: Guard check chosen

- **WHEN** пользователь выбирает проверку «сторож рабочего VPN» и указывает хост
- **THEN** запись получает `country_enabled=0`, `host_enabled=1`, `host_expect=down`, `onFail=block`, как при `--app --guard-host`

#### Scenario: No checks chosen

- **WHEN** пользователь выбирает «без проверок»
- **THEN** запись получает `country_enabled=0` и `host_enabled=0`

#### Scenario: Declined

- **WHEN** пользователь отказался или пропустил выбор
- **THEN** установка продолжается без лишних обёрток, остальные записи конфига не меняются
