# install-and-startup Specification

## Purpose

Установка задачи Планировщика и автозапуска трея, обновление и удаление; сохранение кодировки UTF-8 BOM для PowerShell 5.1.

**Термины и акторы.**

- **Установщик** — актор всех требований этой спеки; в коде — `AppArbiterSetup.ps1` (обёртка `Install-AppArbiter.ps1`).
- **Сторож процессов** и **проверка страны перед запуском** — два компонента продукта, выбираемые при установке (`guard` и `launcher`).
- **Папка данных** — `C:\ProgramData\AppArbiter`; **папка установщика** — каталог, из которого запускался установщик (удаление её не автоматизировано).
- **UAC** — запрос повышения прав Windows; **ACL** — список прав доступа к папке.

## Requirements

### Requirement: Data folder and ACL

Установщик SHALL создавать `C:\ProgramData\AppArbiter\` и выдавать группе `Users` право `Modify`, чтобы трей без админ-прав мог писать `config.json` и `stats.log`.

#### Scenario: Install folder

- **WHEN** `Install-AppArbiter.ps1` запущен от админа
- **THEN** папка существует, у `Users` есть `Modify`

### Requirement: Scheduled task

Установщик SHALL регистрировать задачу `AppArbiterMonitor` со скрытым запуском `powershell.exe`, `-AtLogOn` для текущего пользователя, `-LogonType Interactive -RunLevel Highest`, без лимита времени и с автоперезапуском, затем запустить её. Перед регистрацией SHALL остановить прежнюю задачу, убить прежние процессы монитора и скопировать `AppArbiter.ps1` в `ProgramData`.

#### Scenario: Install task

- **WHEN** установщик запущен
- **THEN** задача зарегистрирована с `RunLevel Highest` и запущена

#### Scenario: Task parameters

- **WHEN** задача зарегистрирована
- **THEN** используются параметры:
  ```
  -Execute 'powershell.exe'
  -Argument '-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "...AppArbiter.ps1"'
  -AtLogOn -User "$env:USERDOMAIN\$env:USERNAME"
  -LogonType Interactive -RunLevel Highest
  -ExecutionTimeLimit ([TimeSpan]::Zero) -RestartCount 3 -RestartInterval 1 min
  ```

### Requirement: Tray startup shortcut

Установщик SHALL создавать ярлык `AppArbiter Tray.lnk` в папке Startup: target `powershell.exe`, arguments `-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "<TrayIcon.ps1>"`, WindowStyle Minimized.

#### Scenario: Install tray

- **WHEN** `Install-Tray.ps1` запущен
- **THEN** ярлык существует в Startup

### Requirement: Update

Установщик SHALL поддерживать обновление повторным запуском `Install-AppArbiter.ps1` (от админа) и перезапуском трея (убить процессы `*TrayIcon.ps1*`, запустить заново).

#### Scenario: Update

- **WHEN** установщик запущен повторно
- **THEN** монитор и задача обновлены

### Requirement: Uninstall

Установщик SHALL поддерживать удаление: удалить ярлык Startup и завершить процессы трея; остановить и удалить задачу `AppArbiterMonitor`, завершить процессы монитора (от админа); удалить созданные ярлыки лаунчеров с рабочего стола и из меню Пуск; удалить папку данных `C:\ProgramData\AppArbiter`. Папку, из которой запускался установщик, SHALL NOT удалять автоматически — только сообщить, что её можно удалить вручную.

#### Scenario: Uninstall

- **WHEN** выполнены шаги удаления без сохранения данных
- **THEN** задача, ярлыки и процессы удалены, папка данных удалена целиком

#### Scenario: Launcher shortcuts removed

- **WHEN** выполняется удаление
- **THEN** ярлыки лаунчеров, созданные установщиком, удалены с рабочего стола и из меню Пуск; ярлыки пользователя, созданные не установщиком, не затрагиваются

#### Scenario: Keep data

- **WHEN** удаление запущено с `-KeepData` или пользователь ответил «да» на вопрос «Сохранить конфиг и логи (config.json, *.log)?»
- **THEN** `config.json` и файлы `*.log` остаются в папке данных, рабочие скрипты и папка `launchers\` удаляются

#### Scenario: Installer folder kept

- **WHEN** удаление завершено
- **THEN** папка установщика остаётся на месте, выводится сообщение о возможности удалить её вручную

### Requirement: UTF-8 BOM encoding

Скрипты `.ps1` SHALL храниться в UTF-8 with BOM (первые три байта `EF BB BF`); без BOM PowerShell 5.1 читает файл как ANSI и ломает кириллицу.

#### Scenario: BOM check

- **WHEN** `.ps1` отредактирован
- **THEN** первые три байта остаются `EF BB BF`

### Requirement: Unified setup script

Установщик SHALL предоставлять единый скрипт `AppArbiterSetup.ps1` с действиями `Install`, `Uninstall`, `Update`, `Status`, `Configure` (параметры `-Action/-Clients/-Silent/-Launchers/-LauncherLocations/-Components` и интерактивное меню); действия SHALL наследовать поведение установки/обновления/удаления, описанное в этой спеке; `Install-AppArbiter.ps1` и `Install-Tray.ps1` SHALL сохраняться как обёртки.

#### Scenario: Single entry point

- **WHEN** пользователь запускает `AppArbiterSetup.ps1` без параметров
- **THEN** отображается меню Install/Uninstall/Update/Status/Configure

#### Scenario: Silent install

- **WHEN** запуск `AppArbiterSetup.ps1 -Action Install -Clients default -Silent` от админа
- **THEN** установка выполняется неинтерактивно с дефолтным набором клиентов и без ярлыков-лаунчеров

#### Scenario: Silent install with launchers

- **WHEN** запуск `AppArbiterSetup.ps1 -Action Install -Clients default -Silent -Launchers all -LauncherLocations desktop,startmenu` от админа
- **THEN** создаются ярлыки для всех доступных программ в обоих местах, без интерактивных вопросов

#### Scenario: Silent launcher-only install

- **WHEN** запуск `AppArbiterSetup.ps1 -Action Install -Silent -Components launcher -Launchers all -LauncherLocations desktop`
- **THEN** создаются только ярлыки-лаунчеры, без вопросов, без задачи монитора и без ярлыка трея

### Requirement: Install-time client selection

Установщик SHALL показывать шаги только для выбранных компонентов: сторож — VPN-клиенты личной группы и рабочая группа (по умолчанию все; можно отдельные или ничего), проверка страны — ярлыки-лаунчеры (по умолчанию ничего). Нумерация «Шаг N из M» SHALL соответствовать числу шагов (2 для `guard`, 1 для `launcher`, 3 для `all`); результат шагов сторожа SHALL писаться в `config.json.groups` и `activeClients`; «ничего» SHALL NOT блокировать установку.

#### Scenario: Step 1 VPN clients

- **WHEN** выполняется шаг выбора VPN-клиентов
- **THEN** выбираются клиенты личной группы (все / отдельные / выбрать потом), записываются в personal-группу и `activeClients`

#### Scenario: Step 2 default all

- **WHEN** шаг рабочей группы оставлен без изменений
- **THEN** все элементы рабочей группы (NGate, IVA, Onyx, Citrix) выбраны и записаны в work-группу и `activeClients`

#### Scenario: Step 2 individual or none

- **WHEN** на шаге рабочей группы выбраны отдельные элементы или «ничего»
- **THEN** work-группа содержит только выбранное (или пуста), установка завершается успешно, свой конфиг можно загрузить позже

#### Scenario: Step 3 optional and off by default

- **WHEN** выполняется шаг ярлыков-лаунчеров
- **THEN** ни одна программа не отмечена по умолчанию, шаг можно пропустить, установка завершается успешно

#### Scenario: Step 3 explains boundaries

- **WHEN** показывается шаг ярлыков-лаунчеров
- **THEN** кратко объяснено, что за ярлыки, как проверяется страна выходного IP, от чего защита есть (запуск при уже включённом VPN на роутере) и от чего нет (включение VPN во время работы, запуск в обход ярлыка, VPN с RU-выходом, split-routing), и показана схема `Ярлык -> 3 сервиса -> RU? -> запуск/стоп`

#### Scenario: Step 3 selection and locations

- **WHEN** пользователь отмечает программы и места ярлыков
- **THEN** создаются ярлыки только для выбранных программ в выбранных местах (рабочий стол по умолчанию, меню Пуск опционально)

#### Scenario: Step 3 warns about old shortcuts

- **WHEN** показывается шаг ярлыков-лаунчеров
- **THEN** предупреждение сообщает, что прежние ярлыки и прямой запуск exe обходят проверку

#### Scenario: Dynamic step numbering

- **WHEN** выбран состав `launcher`
- **THEN** шаг ярлыков показан как «Шаг 1 из 1», а не «Шаг 3 из 3»

#### Scenario: Select all toggle

- **WHEN** пользователь отмечает «Выбрать все» на шаге выбора программ в GUI
- **THEN** отмечаются все элементы списка; повторное нажатие снимает отметки со всех; ручное снятие одной отметки снимает и «Выбрать все»

### Requirement: Quick start guide

Установщик SHALL поставлять краткое руководство `docs/QUICKSTART.md` (цель ≤ ~60 строк), покрывающее установку, выбор клиентов, запуск, настройку, удаление и расположение логов, со ссылками на полные документы.

#### Scenario: Guide present

- **WHEN** пользователь открывает `docs/QUICKSTART.md`
- **THEN** доступны сжатые шаги установки/запуска/удаления и пути логов/конфига

### Requirement: Intro screen

Установщик SHALL перед любыми шагами установки в интерактивном режиме показывать экран-знакомство: краткое назначение программы и описание двух компонентов, у каждого — «что делает», «от чего защищает», «от чего не защищает». В заголовках карточек SHALL указываться имя модуля: Watch для сторожа процессов, Gate для проверки страны. Тексты SHALL быть одинаковыми в GUI и консольном варианте и SHALL NOT расходиться с `docs/USER_INSTRUCTIONS.md`. В режиме `-Silent` экран SHALL NOT показываться.

#### Scenario: Intro shown before selection

- **WHEN** пользователь запускает `AppArbiterSetup.ps1 -Action Install` без `-Silent`
- **THEN** первым показывается экран-знакомство, и только после него — выбор состава и шаги

#### Scenario: Intro states boundaries

- **WHEN** показывается экран-знакомство
- **THEN** для сторожа процессов указано, что он не видит VPN на роутере, а для проверки страны — что она не ловит включение VPN во время работы и запуск в обход ярлыка

#### Scenario: Component names shown

- **WHEN** показывается экран-знакомство в GUI или в консоли
- **THEN** заголовок карточки сторожа процессов содержит «Watch», а карточки проверки страны — «Gate», и формулировки совпадают в обоих режимах

#### Scenario: Card text without redundant explanation
- **WHEN** показывается карточка сторожа процессов
- **THEN** строка «от чего не защищает» содержит только «Не видит VPN на роутере», без пояснения про отсутствие процесса и адаптера

#### Scenario: Intro cancel

- **WHEN** пользователь отменяет экран-знакомство
- **THEN** установка прерывается, изменения в систему не вносятся

#### Scenario: Silent skips intro

- **WHEN** установка выполняется с `-Silent`
- **THEN** экран-знакомство не показывается и вопросов не задаётся

### Requirement: Component selection

Установщик SHALL предоставлять выбор состава установки из трёх вариантов: `all` (сторож процессов и проверка страны перед запуском), `guard` (только сторож процессов), `launcher` (только проверка страны перед запуском); в интерактивном режиме по умолчанию SHALL быть выбран `all`. Параметр `-Components` SHALL принимать те же значения; неизвестное значение SHALL приводить к ошибке с перечислением допустимых и ненулевому коду выхода.

#### Scenario: Interactive default

- **WHEN** показывается экран выбора состава
- **THEN** предложен вариант «всё вместе», и каждый вариант подписан тем, какой случай он закрывает

#### Scenario: Guard only

- **WHEN** выбран состав `guard`
- **THEN** регистрируются задача монитора и ярлык трея, ярлыки-лаунчеры не создаются и `launchers.json` не создаётся

#### Scenario: Launcher only

- **WHEN** выбран состав `launcher`
- **THEN** создаются только ярлыки-лаунчеры и `launchers.json`; задача `AppArbiterMonitor` не регистрируется, ярлык трея в Startup не создаётся, ранее установленный сторож процессов не останавливается и не удаляется

#### Scenario: Launcher only without admin

- **WHEN** состав `launcher` выбран без админ-прав
- **THEN** установка выполняется; при невозможности записи в папку данных выводится понятная ошибка с советом запустить от администратора

#### Scenario: Silent default preserves behaviour

- **WHEN** запуск `AppArbiterSetup.ps1 -Action Install -Clients default -Silent` без `-Components`
- **THEN** ставится только сторож процессов, как в версиях до 1.9

#### Scenario: Silent launchers imply all

- **WHEN** запуск с `-Silent -Launchers all` без `-Components`
- **THEN** состав определяется как `all`

#### Scenario: Invalid components value

- **WHEN** передано `-Components bogus`
- **THEN** выводится ошибка со списком допустимых значений, выход ненулевой

### Requirement: Component-aware update

Установщик SHALL при `Update` обновлять только фактически установленные компоненты: сторож — если зарегистрирована задача `AppArbiterMonitor`, проверка страны — если существует папка `launchers\` в папке данных. Если признаков установки нет, SHALL обновляться оба компонента.

#### Scenario: Update launcher-only install

- **WHEN** выполняется `Update` на установке, где стоит только проверка страны
- **THEN** обновляется лаунчер, задача монитора не регистрируется и ярлык трея не создаётся

#### Scenario: Update full install

- **WHEN** выполняется `Update` на полной установке
- **THEN** обновляются оба компонента, монитор перезапущен

### Requirement: Status shows components

Установщик SHALL в `Status` показывать, какие компоненты установлены: сторож процессов и проверка страны перед запуском.

#### Scenario: Status composition

- **WHEN** пользователь запускает `-Action Status`
- **THEN** для каждого компонента указано, установлен он или нет

### Requirement: Double-click install entry point

Поставка SHALL содержать `INSTALL.cmd`, запускающий установщик по двойному клику с самостоятельным запросом прав администратора; запуск `AppArbiterSetup.ps1` из консоли SHALL оставаться работоспособным.

#### Scenario: Double click without elevation
- **WHEN** пользователь дважды кликает `INSTALL.cmd` без прав администратора
- **THEN** обёртка перезапускает себя с запросом UAC и после подтверждения запускает установщик из своей папки

#### Scenario: Run as administrator from context menu
- **WHEN** пользователь выбирает ПКМ → «Запуск от имени администратора»
- **THEN** обёртка сразу запускает установщик, без повторного запроса прав

#### Scenario: Missing script next to wrapper
- **WHEN** рядом с `INSTALL.cmd` нет `AppArbiterSetup.ps1`
- **THEN** обёртка сообщает, что архив нужно распаковать целиком, и не запускает ничего

#### Scenario: Latin entry point name
- **WHEN** пользователь распаковывает архив
- **THEN** файл входа называется `INSTALL.cmd` (латиница), файла `Установить.cmd` в поставке нет

#### Scenario: Elevation declined
- **WHEN** пользователь отказывает в запросе UAC
- **THEN** обёртка сообщает о возможности запуска через ПКМ и завершается без изменений в системе

### Requirement: Release archive

Релиз SHALL публиковать готовый к установке архив `AppArbiter-<версия>-win.zip` с поставочной раскладкой и контрольной суммой; автоархив «Source code» SHALL NOT считаться способом установки.

#### Scenario: Tagged release
- **WHEN** в репозиторий отправлен тег `v<версия>`
- **THEN** CI сверяет версию с `$AppVersion`, собирает архив и публикует его вместе с `.sha256` и инструкцией по распаковке

#### Scenario: Tag mismatch
- **WHEN** тег не совпадает с `$AppVersion` в `AppArbiter.ps1`
- **THEN** сборка релиза завершается ошибкой и ничего не публикуется

#### Scenario: Archive contents
- **WHEN** пользователь распаковывает архив релиза
- **THEN** внутри ровно поставочные файлы (скрипты, каталог клиентов, `INSTALL.cmd`, QUICKSTART, LICENSE и `docs/`), без `openspec/`, `tools/` и прочих файлов разработки

### Requirement: Launcher step protection boundaries

Шаг ярлыков установщика SHALL показывать границы защиты списком: заголовок
«Защищает» и заголовок «Не защищает», под каждым — отдельный пункт на строку.
Перечень ограничений SHALL совпадать с `USER_INSTRUCTIONS.md` и SHALL NOT
сокращаться. Текст SHALL быть единым для GUI и консольного режима. Примечание про панель задач
SHALL NOT показываться на шаге ярлыков: места ярлыков ограничены рабочим столом
и меню Пуск, отдельное пояснение про панель задач избыточно.

#### Scenario: Boundaries shown as a list
- **WHEN** пользователь доходит до шага ярлыков в GUI или в консоли
- **THEN** «Не защищает» показан четырьмя отдельными пунктами: VPN включили во время работы; запуск в обход ярлыка; VPN с российским выходным IP; split-routing на роутере

#### Scenario: Same text in both modes
- **WHEN** шаг показан в окне и в консольном режиме
- **THEN** формулировки и порядок пунктов совпадают, расхождений между ветками нет

#### Scenario: Select all button
- **WHEN** на шаге ярлыков нажата «Выбрать все»
- **THEN** отмечены все программы списка и оба места ярлыков; повторное нажатие снимает все отметки

#### Scenario: Taskbar note absent
- **WHEN** шаг ярлыков показан в GUI или в консоли
- **THEN** строки «Панель задач не предлагается…» нет ни в списке, ни под ним

#### Scenario: List fits the window
- **WHEN** шаг открыт в GUI
- **THEN** все пункты видны без обрезки, список программ и кнопки не перекрывают текст

### Requirement: About dialog and contacts

Программа SHALL показывать в меню трея пункт «О программе» с описанием компонентов, путём к папке данных и ссылками на страницу проекта, последнюю версию и почту. Документация SHALL содержать те же ссылки.

#### Scenario: Open About

- **WHEN** пользователь выбирает «О программе» в меню трея
- **THEN** открывается окно с описанием Watch и Gate и тремя кликабельными ссылками

#### Scenario: Latest version link

- **WHEN** пользователь нажимает «Последняя версия»
- **THEN** открывается страница релизов проекта в браузере по умолчанию

### Requirement: Agent guide

Поставка SHALL содержать инструкцию для ИИ-агента с командами установки, форматами файлов, проверкой конфига и правилами безопасности, чтобы настройка выполнялась без GUI.

#### Scenario: Agent installs silently

- **WHEN** агент читает `docs/AGENT-GUIDE.md` и выполняет команду установки с `-Silent`
- **THEN** в инструкции есть команда проверки состояния и критерии успеха (задача, компоненты, процессы)

### Requirement: Machine-readable status

Установщик SHALL отдавать состояние машине при `-Action Status -Json`: задача, компоненты, процессы, версия схемы конфига, активные клиенты, службы с типом запуска, ярлыки с разбором проверок и пути к логам.

#### Scenario: Agent reads status

- **WHEN** агент выполняет `AppArbiterSetup.ps1 -Action Status -Json`
- **THEN** он получает JSON с полем `components.guard`, `task.state`, `processes.monitor` и массивом `launchers`

### Requirement: Single validation command

Установщик SHALL проверять `config.json` и `launchers.json` одной командой `-Action Validate` и SHALL возвращать код 0 при отсутствии ошибок и 1 при ошибках.

#### Scenario: Broken launcher entry

- **WHEN** в `launchers.json` указан `host.method = "dig"`
- **THEN** `-Action Validate -Json` возвращает `ok = false` и ошибку с именем записи, код выхода 1

### Requirement: Agent manifest

Поставка SHALL содержать `docs/agent-manifest.json` с платформенными командами, параметрами, кодами выхода, путями и критериями проверки.

#### Scenario: Manifest matches docs

- **WHEN** харнесс `tools/docs-test.ps1` разбирает манифест
- **THEN** все документы, на которые он ссылается, существуют, а ссылки совпадают с README

### Requirement: Step titles and hints

Окно выбора клиентов SHALL показывать в заголовке «Шаг N из X» и SHALL отображать подсказки целиком, без обрезки.

#### Scenario: Personal group window

- **WHEN** пользователь открывает шаг выбора клиентов личной группы
- **THEN** в заголовке окна есть «Шаг 2 из 4», а текст про «не тестировался» и про добавление своего клиента виден полностью

### Requirement: Launcher list from catalog

Шаг ярлыков SHALL предлагать всех клиентов каталога, у которых найден исполняемый файл, и SHALL сохранять прежний список из трёх рабочих приложений, если поиск ничего не нашёл.

#### Scenario: Installed VPN client

- **WHEN** в системе установлен Happ, а каталог содержит `happ`
- **THEN** шаг ярлыков показывает Happ и позволяет создать для него ярлык

### Requirement: Fields follow check method

Поля проверки хоста SHALL зависеть от способа: для `tcp` — хост и порт, для `ping` — только хост, для `http` — только URL; хост и порт для `http` SHALL извлекаться из URL.

#### Scenario: HTTP check

- **WHEN** в конструкторе выбран способ «HTTP 200» и указан `https://corp.local/health`
- **THEN** поле хоста и порта недоступны, а в запись попадают `host=corp.local`, `port=443`, `url=https://corp.local/health`

#### Scenario: Ping has no port

- **WHEN** выбран способ «ping»
- **THEN** поле порта неактивно

### Requirement: Uninstall removes the shortcut builder link

Удаление SHALL снимать ярлык «Конструктор ярлыков» с рабочего стола и из меню Пуск вместе с остальными ярлыками AppArbiter.

#### Scenario: Builder link was created by the installer

- **WHEN** пользователь удаляет AppArbiter, а установщик создавал ярлык «Конструктор ярлыков»
- **THEN** ярлык удалён с рабочего стола и из меню Пуск; пустая папка меню Пуск удалена
