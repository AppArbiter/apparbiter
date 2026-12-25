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

Установщик SHALL создавать `C:\ProgramData\AppArbiter\` и выдавать группе `Users` права по единой схеме из `AppArbiter.Acl.ps1` (общий файл монитора и установщика): папка — `ReadAndExecute` + `CreateFiles`; файлы данных — `Modify (ObjectInherit, InheritOnly)`; подпапки и файлы в них — `ReadAndExecute (ContainerInherit, ObjectInherit)` — так `launchers\Start-WorkApp.ps1` наследует `Users: RX`. Монитор SHALL на каждом тике сверять права с эталоном (`Get-ArbDataFolderRules`) и чинить расхождения.

#### Scenario: Install folder

- **WHEN** установка запущена от админа
- **THEN** папка существует, у `Users` есть `ReadAndExecute` + `CreateFiles` на папку, наследуемый `Modify` на файлы данных и наследуемый `ReadAndExecute` на `launchers\` и её файлы

#### Scenario: New data file

- **WHEN** в папке данных появился новый файл данных
- **THEN** он наследует `Users Modify`; монитор на watchdog-тике выдаёт `Modify` явно, если наследование отключено

#### Scenario: ACL tick without errors
- **WHEN** монитор выполняет watchdog-тик и папка данных существует
- **THEN** права проверяются по фактическому пути папки данных, строка `ERROR: acl` в `monitor.log` не появляется

#### Scenario: Consent highlights services to switch
- **WHEN** показано окно согласия по типам запуска служб
- **THEN** таблица содержит колонки «Программа», «Служба», «Сейчас», а строки служб, которые предлагается перевести в «Вручную», выделены цветом и жирным шрифтом с пояснением под таблицей

#### Scenario: Uninstall removes protected files
- **WHEN** пользователь удаляет программу и отвечает «нет» или «да» на вопрос о конфиге и логах
- **THEN** установщик сначала снимает запрет записи `Users` и возвращает наследование папке, затем удаляет файлы; ошибки `Access to the path is denied` не возникает

#### Scenario: ACL compared with reference set
- **WHEN** права на папку данных совпадают с эталоном: `Users` — чтение/выполнение и создание файлов, файлы данных — `Modify` по наследованию, подпапки — чтение/выполнение
- **THEN** монитор не переписывает ACL и не пишет строки `acl:` на каждом тике

#### Scenario: Inherited write actually removed
- **WHEN** на папке данных есть наследуемое право записи для `Users`
- **THEN** наследование отключается с копированием правил, наследуемое право записи снимается фактически и не появляется снова на следующем тике

#### Scenario: Quiet tick when nothing changed
- **WHEN** права папки и файлов уже соответствуют политике
- **THEN** watchdog-тик не пишет строк `acl:` в `monitor.log`

#### Scenario: Script tampering denied

- **WHEN** обычный пользователь пытается перезаписать или удалить `AppArbiter.ps1` в папке данных
- **THEN** операция завершается отказом в доступе

#### Scenario: Tray writes config

- **WHEN** трей без админ-прав сохраняет `config.json` (копия `.bak`, временный файл, перенос) или пишет лог
- **THEN** запись успешна

#### Scenario: Migration of old ACL

- **WHEN** установка выполняется поверх версии, выдававшей `Users Modify` на папку с наследованием
- **THEN** это право снято, права на файлы данных выданы, скрипты защищены запретом записи

#### Scenario: Update replaces scripts

- **WHEN** установщик обновляет рабочие скрипты
- **THEN** запрет записи снимается перед копированием и возвращается после; запрет не включает смену ACL, поэтому установщик с админ-правами может его снять

#### Scenario: Monitor repairs ACL on tick

- **WHEN** на watchdog-тике права папки данных отличаются от эталона
- **THEN** монитор приводит их к эталону и пишет строку в `monitor.log`; при отсутствии расхождений ACL не трогается

#### Scenario: Single source of truth

- **WHEN** в монитор или установщик добавляется новый защищаемый скрипт
- **THEN** он добавляется только в `$ArbRuntimeFiles` (`AppArbiter.Acl.ps1`), а оба модуля продолжают брать список и правила из общего файла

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

Установщик SHALL поддерживать обновление повторным запуском `Install-AppArbiter.ps1` (от админа). При обновлении с компонентом Watch установщик SHALL запоминать, был ли запущен трей (`*TrayIcon.ps1*`), останавливать его и после обновления SHALL запускать трей, если он был запущен, даже при `-Silent`; без `-Silent` трей SHALL запускаться как прежде.

#### Scenario: Update

- **WHEN** установщик запущен повторно
- **THEN** монитор и задача обновлены

#### Scenario: Silent update restores running tray

- **WHEN** трей `TrayIcon.ps1` запущен, выполняется `-Action Update -Silent`
- **THEN** трей остановлен на время обновления и снова запущен после него

#### Scenario: Silent update without tray

- **WHEN** трей не запущен, выполняется `-Action Update -Silent`
- **THEN** трей не запускается

### Requirement: Uninstall

Установщик SHALL поддерживать удаление: удалить ярлык Startup и завершить процессы трея; остановить и удалить задачу `AppArbiterMonitor`, завершить процессы монитора (от админа); удалить созданные ярлыки лаунчеров с рабочего стола и из меню Пуск; вернуть службам исходный тип запуска из `serviceStartupOriginal`; удалить папку данных `C:\ProgramData\AppArbiter`. Папку, из которой запускался установщик, SHALL NOT удалять автоматически — только сообщить, что её можно удалить вручную.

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

#### Scenario: Service startup types restored

- **WHEN** удаление выполняется и в конфиге есть `serviceStartupOriginal`
- **THEN** каждой службе из карты возвращён записанный исходный тип запуска, результат пишется в вывод установщика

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

Установщик SHALL показывать шаги только для выбранных компонентов: сторож — VPN-клиенты личной группы и рабочая группа (по умолчанию все; можно отдельные/ничего), проверка страны — ярлыки-лаунчеры (по умолчанию все найденные; можно отдельные/ничего). Нумерация «Шаг N из M» SHALL соответствовать числу шагов (2 для `guard`, 1 для `launcher`, 3 для `all`); результат шагов сторожа SHALL писаться в `config.json.groups` и `activeClients`; «ничего» SHALL NOT блокировать установку.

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
- **THEN** все найденные программы списка отмечены по умолчанию и в GUI, и в консольном режиме; отмеченные можно снять, шаг можно пропустить, установка завершается успешно

#### Scenario: Step 3 console default all

- **WHEN** шаг ярлыков показан в консольном режиме и пользователь нажимает Enter, не вводя номера
- **THEN** выбираются все программы списка; ввод `0` или `none` означает «ничего»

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

- **WHEN** состав `launcher` выбран без админ-прав (или без админ-прав запущен `Update` любого состава)
- **THEN** установщик отказывает до диалогов и копирования сообщением «Действие 'Install' требует запуска от администратора…»; файлы и ярлыки не создаются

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

Установщик SHALL при `Update` обновлять только фактически установленные компоненты: сторож — если зарегистрирована задача `AppArbiterMonitor`, проверка страны — если существует папка `launchers\` в папке данных. Если признаков установки нет, SHALL обновляться оба компонента. При обновлении сторожа SHALL выполняться шаг типов запуска служб с согласием пользователя, а результат SHALL дописываться в существующий `config.json`, не перезаписывая остальные поля.

#### Scenario: Update launcher-only install

- **WHEN** выполняется `Update` на установке, где стоит только проверка страны
- **THEN** обновляется лаунчер, задача монитора не регистрируется и ярлык трея не создаётся

#### Scenario: Update full install

- **WHEN** выполняется `Update` на полной установке
- **THEN** обновляются оба компонента, монитор перезапущен

#### Scenario: Update reconciles service startup

- **WHEN** выполняется `Update` на установке, где служба активного клиента имеет тип «Автоматически», а политики `manual` в конфиге нет
- **THEN** показывается шаг типов запуска с согласием; после согласия служба переведена в «Вручную», в `config.json` появились `clientOverrides.<id>.serviceStartup = manual` и исходный тип в `serviceStartupOriginal`

#### Scenario: Update keeps existing config

- **WHEN** шаг служб при `Update` выполнен или пропущен
- **THEN** остальные поля `config.json` (группы, activeClients, обученные правила, периоды) сохранены без изменений

#### Scenario: Update requires administrator

- **WHEN** выполняется `Update` на установке «только проверка страны» без админ-прав
- **THEN** отказ «Действие 'Update' требует запуска от администратора…» до любых изменений файлов и ACL

### Requirement: Status shows components

Установщик SHALL в `Status` показывать, какие компоненты установлены: сторож процессов и проверка страны перед запуском. Для служб активных клиентов SHALL показываться тип запуска («Автоматически», «Вручную», «Отключена») и состояние.

#### Scenario: Status composition

- **WHEN** пользователь запускает `-Action Status`
- **THEN** для каждого компонента указано, установлен он или нет

#### Scenario: Status shows startup type

- **WHEN** пользователь запускает `-Action Status`
- **THEN** для каждой службы активного клиента показаны тип запуска и состояние, чтобы расхождение с политикой «Вручную» было видно без реестра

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

Программа SHALL показывать в меню трея пункт «О программе» с описанием компонентов, автором `Emvylton`, лицензией MIT (файл `LICENSE` в папке программы), путём к папке данных и ссылками на проект, последнюю версию и почту. Документация SHALL содержать те же ссылки.

#### Scenario: Open About

- **WHEN** пользователь выбирает «О программе» в меню трея
- **THEN** открывается окно с описанием Watch и Gate, автором, лицензией MIT и тремя кликабельными ссылками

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

Установщик SHALL проверять `config.json` и `launchers.json` одной командой `-Action Validate` и SHALL возвращать код 0 при отсутствии ошибок и 1 при ошибках. Отсутствие `launchers.json` (установка «только Watch») SHALL NOT считаться ошибкой: `ok = true`, `launchers.present = false`, код выхода 0.

#### Scenario: Broken launcher entry

- **WHEN** в `launchers.json` указан `host.method = "dig"`
- **THEN** `-Action Validate -Json` возвращает `ok = false` и ошибку с именем записи, код выхода 1

#### Scenario: Guard-only install without launchers file

- **WHEN** установка «только Watch»: `launchers.json` отсутствует, `config.json` корректен
- **THEN** `-Action Validate -Json` возвращает `ok = true`, `launchers.present = false`, ошибок в `launchers.issues` нет, код выхода 0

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

Поля проверки хоста SHALL зависеть от способа: для `tcp` — хост и порт, для `ping` — только хост, для `http` — только URL; хост и порт для `http` SHALL извлекаться из URL. Подпись способа `http` SHALL быть «HTTP-ответ 2xx/3xx» в GUI-списке, консольном запросе и тексте помощи; формулировки «HTTP 200» и «ждёт код 200» SHALL NOT использоваться.

#### Scenario: HTTP check

- **WHEN** выбран способ «HTTP-ответ 2xx/3xx» и указан `https://corp.local/health`
- **THEN** поле хоста и порта недоступны, а в запись попадают `host=corp.local`, `port=443`, `url=https://corp.local/health`

#### Scenario: Ping has no port

- **WHEN** выбран способ «ping»
- **THEN** поле порта неактивно

#### Scenario: Method labels

- **WHEN** показывается GUI-список способов, консольный запрос «Способ проверки» или текст помощи шага сторожа
- **THEN** способ `http` подписан «HTTP-ответ 2xx/3xx» (в списке — с пояснением про редиректы), и ни в одной из подписей нет «HTTP 200» / «ждёт код 200»

### Requirement: Uninstall removes the shortcut builder link

Удаление SHALL снимать ярлык «Конструктор ярлыков» с рабочего стола и из меню Пуск вместе с остальными ярлыками AppArbiter.

#### Scenario: Builder link was created by the installer

- **WHEN** пользователь удаляет AppArbiter, а установщик создавал ярлык «Конструктор ярлыков»
- **THEN** ярлык удалён с рабочего стола и из меню Пуск; пустая папка меню Пуск удалена

### Requirement: Service startup step

Установщик SHALL после выбора клиентов предложить перевести найденные службы выбранных клиентов в «Вручную» с явного согласия пользователя. При согласии SHALL записываться исходный тип запуска и применяться политика `manual`.

#### Scenario: Interactive consent

- **WHEN** пользователь оставляет галку включённой и нажимает OK
- **THEN** службы переведены в «Вручную», исходные типы записаны в `serviceStartupOriginal`, служба без запущенного клиента остановлена

#### Scenario: Consent form

- **WHEN** установка интерактивная
- **THEN** показан список найденных служб с текущим типом запуска и галка, включённая по умолчанию; в консольном режиме задаётся вопрос y/N

#### Scenario: User declines

- **WHEN** пользователь снимает галку
- **THEN** типы запуска не меняются, политика служб остаётся `none`

#### Scenario: Silent install

- **WHEN** установка запущена с `-Silent` без `-KeepServiceStartup`
- **THEN** найденные службы выбранных клиентов переведены в «Вручную» с записью исходных типов; `-KeepServiceStartup` отключает перевод

#### Scenario: Service not found

- **WHEN** служба клиента отсутствует в системе
- **THEN** установщик сообщает об этом и продолжает установку без ошибки

### Requirement: macOS release asset

Релиз SHALL публиковать отдельный ассет `AppArbiter-<версия>-macos.tar.gz` с контрольной суммой `.sha256` наряду с Windows-архивом; архив SHALL сохранять права на выполнение скриптов и содержать только поставочные файлы macOS (без тестов и служебных папок репозитория). Заметки релиза SHALL содержать раздельные секции установки для Windows и macOS.

#### Scenario: Two assets

- **WHEN** релиз опубликован по тегу
- **THEN** доступны win-zip и macos-tar.gz, каждый со своей контрольной суммой

#### Scenario: Executable bits preserved

- **WHEN** macOS-архив распакован
- **THEN** `AppArbiterGate.sh` и установочные скрипты имеют право на выполнение

#### Scenario: No dev files

- **WHEN** проверяется состав macOS-архива
- **THEN** в нём нет `tests/`, `tools/`, `openspec/`, `.github/`

#### Scenario: Client selection caption

- **WHEN** показан экран выбора клиентов
- **THEN** подпись под списком гласит «Выберите программы»

#### Scenario: Default personal selection

- **WHEN** установка идёт без готового конфига и пользователь не меняет отметки
- **THEN** в личной группе отмечен только `Happ`, остальные VPN-клиенты сняты

### Requirement: Runtime scripts protection

Рабочие скрипты (`AppArbiter.ps1`, `AppArbiter.Acl.ps1`, `TrayIcon.ps1`, `AppArbiterConfig.ps1`, `AppArbiterShortcuts.ps1`, `clients.catalog.json`) и лаунчер `launchers\Start-WorkApp.ps1` SHALL быть защищены явным `Deny` записи/удаления для `Users` (`Protect-ArbScripts`, идемпотентно) — и установщиком после копирования (в том числе `Install-ShortcutBuilder`), и монитором на каждом тике; смена ACL (`WriteDAC`) НЕ запрещается. Монитор SHALL восстанавливать у лаунчера `Users: RX` и `Deny`.

#### Scenario: Shortcut builder protects script

- **WHEN** установщик скопировал `AppArbiterShortcuts.ps1` (в том числе при составе «только Gate + конструктор»)
- **THEN** на файле есть явный `Deny` записи для `Users`, а не только наследуемый `Modify`

#### Scenario: Monitor restores Deny and launcher RX

- **WHEN** на тике у `AppArbiterShortcuts.ps1` нет `Deny` или у `launchers\Start-WorkApp.ps1` нет `Users: RX`
- **THEN** монитор добавляет пропавшие правила и пишет строку в `monitor.log`

### Requirement: Effective client services in installer and Status

`Get-ClientServices` установщика SHALL вычислять службы активных клиентов так же, как `Resolve-AppConfig` монитора: каталог (`service`/`services`), затем `customClients` из `config.json`, затем `clientOverrides.<id>` (`services`/`service` заменяют список; пустое значение — служб нет). Этот список SHALL использовать Install (согласие, `serviceStartupOriginal`), Update, `Status` и `Status -Json`; неустановленные службы в Status SHALL попадать с `installed: false`.

#### Scenario: Override replaces catalog service

- **WHEN** у `happ` в `clientOverrides` задано `services: ["OtherSvc"]`
- **THEN** установщик предлагает `OtherSvc`, а `HappService` не переводит и не записывает в `serviceStartupOriginal`

#### Scenario: Custom client service

- **WHEN** активна своя программа из `customClients` с полем `service`
- **THEN** её служба есть в списке согласия и в `Status`; `customClients` с id, совпадающим с каталожным, игнорируется

#### Scenario: Installer matches monitor

- **WHEN** в конфиге есть `clientOverrides` или `customClients`
- **THEN** множество имён служб из `Get-ClientServices` равно `ServiceNames` у `Resolve-AppConfig` монитора для того же `activeClients`

#### Scenario: Status shows effective services

- **WHEN** override заменил службу клиента
- **THEN** `Status` и `Status -Json` перечисляют эффективную службу; службы, отсутствующей в системе, соответствует запись с `installed: false`

### Requirement: Already-manual services keep type and are not stopped

Службы клиентов, уже стоящие в типе «Вручную» (`Manual`), `Apply-ServiceStartup` SHALL пропускать до `Set-Service`: тип не меняется, `Stop-Service` не вызывается, в `serviceStartupOriginal` такая служба не записывается; её идентификатор SHALL попадать в список политики `manual`. Install и Update SHALL трактовать уже-Manual службы одинаково.

#### Scenario: Manual service skipped

- **WHEN** согласие дано, а служба клиента уже имеет тип `Manual`
- **THEN** `Set-Service` и `Stop-Service` для неё не вызываются, в `serviceStartupOriginal` её нет, но политика `manual` записана

#### Scenario: Automatic service converted

- **WHEN** служба имеет тип `Automatic`
- **THEN** `Set-Service Manual` вызван, в `serviceStartupOriginal` записан `Automatic`, служба остановлена, только если её GUI-процесс не запущен

#### Scenario: Install and Update agree

- **WHEN** один и тот же набор служб проходит Install (весь список) и Update (фильтр `start -ne Manual`)
- **THEN** `serviceStartupOriginal` у обоих содержит только переведённые службы; уже-Manual попадают только в список политики

#### Scenario: Consent texts explain manual services

- **WHEN** показано окно или консольный вопрос о переводе служб
- **THEN** есть пояснение, что серые строки (уже «Вручную») тип не меняют и будут управляться без GUI

### Requirement: Shared service is not stopped while any owner runs

Если одной службой владеют несколько клиентов (общий `service` у разных записей каталога, `customClients` или `clientOverrides`), `Get-ClientServices` SHALL возвращать в `guis` GUI-имена всех владельцев, а `Apply-ServiceStartup` SHALL останавливать службу только если не запущен GUI ни одного из них — как `ServiceManager.AnyOwnerRunning` монитора. Тип запуска при этом переводится как обычно.

#### Scenario: Other owner GUI running

- **WHEN** службу `S` делят клиенты A и B, GUI B запущен, а GUI A — нет
- **THEN** `Stop-Service S` не вызывается (туннель B не рвётся), тип службы переводится в `Manual`

#### Scenario: No owner GUI running

- **WHEN** ни один из GUI-владельцев службы `S` не запущен
- **THEN** `Stop-Service S` вызывается

#### Scenario: Single owner regression

- **WHEN** у службы один владелец, его GUI не запущен
- **THEN** служба останавливается; если GUI запущен — не останавливается

#### Scenario: Owners resolved through overrides and custom clients

- **WHEN** `clientOverrides` или `customClients` меняют набор служб клиентов
- **THEN** `guis` содержит GUI-имена всех эффективных владельцев этой службы

### Requirement: Shortcut builder installs without selected apps

Выбор только «Установить Конструктор ярлыков» (без программ и без мест) SHALL устанавливать `AppArbiterShortcuts.ps1` и ярлык конструктора: `Install-Launchers` SHALL NOT выходить раньше `Install-ShortcutBuilder` из-за пустых `locations`. Если программы выбраны, а места не выбраны, SHALL выводиться предупреждение, ярлыки программ SHALL NOT создаваться, а конструктор (если отмечен) SHALL устанавливаться.

#### Scenario: Builder only

- **WHEN** `ids = []`, `locations = []`, `ctor = $true`
- **THEN** `Install-ShortcutBuilder` вызван (сам подставляет `desktop`), предупреждения «программы выбраны, но места ярлыков не выбраны» нет, ярлыков программ нет

#### Scenario: Apps without locations with builder

- **WHEN** `ids = ['ngate']`, `locations = []`, `ctor = $true`
- **THEN** выведено предупреждение про места, ярлыки программ не созданы, `Install-ShortcutBuilder` вызван, лишнего «Ни один exe не найден» нет

#### Scenario: Apps with locations unchanged

- **WHEN** `ids = ['ngate']`, `locations = ['desktop']`, `ctor = $true`
- **THEN** ярлык программы создан и конструктор установлен — как раньше

#### Scenario: Apps without locations and without builder

- **WHEN** `ids = ['ngate']`, `locations = []`, `ctor = $false`
- **THEN** только предупреждение про места, без «Ни один exe не найден»

### Requirement: Installer keeps custom client programs in active set

`Build-Config` установщика SHALL сохранять активные свои программы: id из `customClients`, присутствующие в существующих `activeClients` или в `members` групп, SHALL оставаться в `activeClients` и в своей группе (старая группа → `customClients[].group` → `personal`), даже если выбор установщика их не содержит. Неактивные свои программы SHALL NOT добавляться. Каталожные id SHALL определяться выбором установщика.

#### Scenario: Active custom program survives Configure

- **WHEN** existing: `customClients=[{id: myvpn, group: personal}]`, `activeClients=[ngate, myvpn]`; выбор: work=`[ngate]`, personal=`[happ]`
- **THEN** `activeClients` содержит `myvpn` и `happ` и `ngate`; `groups.personal.members` содержит `myvpn` и `happ`

#### Scenario: Custom program from work group

- **WHEN** `customClients=[{id: mycorp, group: work}]`, активна, в старой группе `work`
- **THEN** `mycorp` остаётся в `work` и `activeClients`

#### Scenario: Inactive custom program is not added

- **WHEN** `customClients` содержит `myvpn`, но он не активен (нет ни в `activeClients`, ни в группах)
- **THEN** после `Build-Config` его нет в `activeClients`

#### Scenario: No existing config

- **WHEN** `Build-Config` вызывается с `$existing = $null`
- **THEN** результат как раньше: только выбор установщика

#### Scenario: Save-Config reports custom count

- **WHEN** конфиг записан через `Save-Config`
- **THEN** сообщение содержит «своих программ: N»

### Requirement: GUI cancel stops selection

Отмена (`Cancel`/Esc/крестик) в GUI-окнах выбора состава и клиентов SHALL бросать управляемую отмену с сообщением «Установка отменена.» и кодом выхода 0, SHALL NOT запускать консольный `Read-Host` и SHALL NOT вносить изменения. `$null` от GUI-функции SHALL означать только недоступность WinForms и SHALL переключать на консольный выбор.

#### Scenario: Cancel component selection

- **WHEN** пользователь нажимает «Отмена» в окне выбора состава
- **THEN** установка отменяется сообщением «Установка отменена.» с кодом выхода 0, `Read-Host` не вызывается, изменения не вносятся

#### Scenario: Cancel client selection

- **WHEN** пользователь нажимает «Отмена» в окне выбора VPN-клиентов или рабочей группы
- **THEN** действие отменяется сообщением «Установка отменена.», `Read-Host` не вызывается

#### Scenario: WinForms unavailable falls back to console

- **WHEN** GUI-функция вернула `$null` (WinForms не загрузился)
- **THEN** установщик предупреждает «GUI недоступен» и переключается на консольный выбор

### Requirement: Step notice pumps messages during index scan

Во время долгого обхода диска (`Get-ExeIndex`) карточка шага установки (`Start-StepNotice`) SHALL оставаться отзывчивой: `Get-ExeIndex` SHALL принимать `$Pump` (по умолчанию `$script:StepPump` карточки) и вызывать его каждые 50 посещённых папок; карточка SHALL создаваться без кнопки закрытия (`ControlBox = $false`).

#### Scenario: Pump called during long scan

- **WHEN** `Get-ExeIndex` обходит дерево из 60 и более папок
- **THEN** переданный `$Pump` (или `$script:StepPump` карточки) вызван не менее одного раза на 50 папок

#### Scenario: Card has no close button

- **WHEN** интерактивная установка показывает карточку шага
- **THEN** у окна нет кнопки закрытия (`ControlBox = $false`), а `Stop-StepNotice` сбрасывает `$script:StepPump`

#### Scenario: Card pump is optional

- **WHEN** установка идёт без GUI или карточка не создана
- **THEN** `$Pump` пуст и обход диска выполняется без вызова `DoEvents`

### Requirement: Distribution builder refuses dangerous output paths

Сборщик дистрибутива `tools/build-dist.py` SHALL отказывать для опасных `--out`/`--macos-out`: корень ФС, домашний каталог и его предки, репозиторий, путь внутри репозитория или его предок, точка монтирования. Существующий каталог SHALL пересоздаваться только при маркере `.apparbiter-dist` (или `--force`). Сборка SHALL идти во временный соседний каталог с атомарной заменой после успеха; при сбое прежний каталог не трогается, временный удаляется.

#### Scenario: Reject repository and ancestors

- **WHEN** `build-dist.py` запущен с `--out .` (репозиторий), путём внутри репозитория или его предком
- **THEN** сборщик отказывает с ненулевым кодом, файлы репозитория не изменяются

#### Scenario: Reject foreign existing directory

- **WHEN** `--out` или `--macos-out` указывает на существующий каталог без маркера `.apparbiter-dist`
- **THEN** сборщик отказывает, содержимое каталога не меняется; с `--force` каталог пересоздаётся

#### Scenario: Rebuild marked directory

- **WHEN** `--out` указывает на прошлую сборку с маркером `.apparbiter-dist`
- **THEN** она пересобирается, маркер остаётся в каталоге и не входит в zip/tar

#### Scenario: Failed build keeps previous

- **WHEN** сборка падает (например, нет файла из раскладки)
- **THEN** временный соседний каталог удалён, прежняя сборка на месте

### Requirement: Update refuses on clean machine

`Get-InstalledComponents` SHALL различать четыре состояния: `none` (нет ни задачи сторожа, ни каталога `launchers`), `guard`, `launcher`, `all`. `-Action Update` на состоянии `none` SHALL отказывать с кодом 1 и сообщением «AppArbiter не установлен — выполните -Action Install.» до запроса прав и любых изменений файлов или задач; ложное сообщение «Файлы обновлены; config.json сохранён» не выводится.

#### Scenario: Four installed states

- **WHEN** `Get-InstalledComponents` проверяет задачу и `launchers`
- **THEN** без обоих — `none`, только задача — `guard`, только `launchers` — `launcher`, оба — `all`

#### Scenario: Update on clean machine fails

- **WHEN** `-Action Update` запущен при состоянии `none`
- **THEN** ошибка «AppArbiter не установлен — выполните -Action Install.», код 1, права не запрашиваются, файлы и задачи не меняются, строки про сохранённый `config.json` нет

#### Scenario: Partial install still updates

- **WHEN** установлен только сторож, только ярлыки или оба компонента
- **THEN** обновляются только установленные компоненты, как раньше

### Requirement: Setup parameters and safe path initialization

Установщик `AppArbiterSetup.ps1` SHALL не иметь неиспользуемого параметра `-Gui`; интерактивный режим (`Test-InteractiveInstall`) SHALL включаться только без `-Silent`, `-Clients` и `-Components`. `Assert-Admin` для `Install` SHALL вызываться до `Show-Intro` и `Select-Components`. `$DataDir` и лог SHALL инициализироваться внутри `try` с проверкой `$env:ProgramData` и понятной ошибкой; шапка и `Show-Menu` SHALL упоминать `Validate`.

#### Scenario: Explicit components skip dialogs

- **WHEN** запущен `-Action Install -Components launcher` без `-Silent` и `-Clients`
- **THEN** `Test-InteractiveInstall` возвращает false, знакомство и выбор состава не показываются

#### Scenario: Admin check before dialogs

- **WHEN** выполняется интерактивная установка
- **THEN** `Assert-Admin 'Install'` вызывается раньше `Show-Intro` и `Select-Components`

#### Scenario: Empty ProgramData is reported clearly

- **WHEN** `$env:ProgramData` пуст и действие требует папку данных
- **THEN** выводится понятная ошибка «Переменная окружения ProgramData не задана», а не исключение `Join-Path` до `try`

#### Scenario: Menus mention Validate

- **WHEN** открыто меню установщика или его шапка
- **THEN** `Validate` и список действий с требованием админа указаны точно

### Requirement: CI validates distribution and Windows harnesses

CI `docs.yml` SHALL запускать `gate-test.ps1`, `config-editor-test.ps1`, `service-policy-test.ps1`, `monitor-guard-test.ps1`, собирать `tools/build-dist.py` для Windows и macOS и проверять `broken links: NONE`, состав архивов по LAYOUT/MACOS_LAYOUT и существование путей `docs` из `agent-manifest.json` внутри архивов. Версии actions SHALL быть зафиксированы по SHA, PSScriptAnalyzer — по `RequiredVersion`; сбои `macos.yml` SHALL давать `::error::`-аннотации.

#### Scenario: Windows harnesses run on push and PR

- **WHEN** выполняется `docs.yml` на push/PR
- **THEN** запускаются gate-test, config-editor-test, service-policy-test, monitor-guard-test

#### Scenario: Distribution built and validated in CI

- **WHEN** выполняется `docs.yml`
- **THEN** `build-dist.py` собирает Windows и macOS вне репозитория, проверяются `broken links: NONE`, состав по LAYOUT/MACOS_LAYOUT и пути `docs` манифеста внутри архивов

#### Scenario: Actions pinned and analyzer version fixed

- **WHEN** читаются workflow
- **THEN** actions используют SHA коммитов, Install-Module PSScriptAnalyzer содержит -RequiredVersion

#### Scenario: macOS job failures annotated

- **WHEN** smoke или linux-джоба `macos.yml` падает
- **THEN** в логе есть `::error::`-аннотации

### Requirement: Installer batch entry handles quotes and missing PowerShell

`INSTALL.cmd` SHALL запускать установку из пути с апострофом (пути в `-Command` экранируются удвоением `'`), SHALL до `fltmc` проверять наличие `powershell` (`where powershell`) с понятным сообщением и кодом 1, а обёртки `Install-AppArbiter.ps1`/`Install-Tray.ps1` SHALL возвращать `$LASTEXITCODE` внутреннего установщика.

#### Scenario: Path with apostrophe

- **WHEN** `INSTALL.cmd` лежит в папке с `'` в пути (`C:\Users\O'Neil\AppArbiter`)
- **THEN** запуск от имени администратора и `Unblock-File` получают путь с удвоенным `''` и установка стартует

#### Scenario: PowerShell missing

- **WHEN** `where powershell` не находит PowerShell
- **THEN** выводится «PowerShell не найден. Установка невозможна.» и код возврата 1

#### Scenario: Wrapper propagates exit code

- **WHEN** внутренний установщик завершился с кодом 3
- **THEN** `Install-AppArbiter.ps1` / `Install-Tray.ps1` выходит с тем же кодом 3

### Requirement: Config editor shipped

Поставка и установка SHALL включать `AppArbiterConfig.ps1`; обновление SHALL перезаписывать его вместе с остальными исполняемыми файлами.

#### Scenario: Install copies editor
- **WHEN** выполняется Install или Update
- **THEN** `AppArbiterConfig.ps1` копируется в рабочий каталог вместе с монитором и треем

#### Scenario: Archive contains editor
- **WHEN** пользователь распаковывает архив релиза
- **THEN** `AppArbiterConfig.ps1` лежит рядом с установщиком

### Requirement: Installer copies documentation

Установщик SHALL копировать в `$DataDir` `QUICKSTART.md`, `LICENSE` и содержимое `docs/` (USER_INSTRUCTIONS, ARCHITECTURE, VPN_CLIENT_CATALOG, AGENT-GUIDE, agent-manifest) при `Install` и `Update`, чтобы трей открывал руководство и папку с документацией из папки программы.

#### Scenario: Documentation in program folder

- **WHEN** установка или обновление завершены
- **THEN** в `C:\ProgramData\AppArbiter` есть `QUICKSTART.md`, `LICENSE` и `docs\USER_INSTRUCTIONS.md`, `docs\ARCHITECTURE.md` и остальные поставочные документы

#### Scenario: Update refreshes docs

- **WHEN** выполнен `-Action Update`
- **THEN** скопированные документы обновлены вместе со скриптами

### Requirement: Service startup hint is fully visible

Окно согласия на перевод служб SHALL показывать легенду под списком целиком (две строки, высота не меньше 36), не обрезая текст.

#### Scenario: Legend fits in dialog

- **WHEN** открыто окно «тип запуска служб»
- **THEN** легенда «Выделено то, что будет переведено…» видна полностью, галка и кнопки не перекрывают её

### Requirement: Antivirus notice in user guides

`USER_INSTRUCTIONS.md` и `docs/QUICKSTART.md` SHALL предупреждать, что антивирус может считать установщик подозрительным из-за особенностей решаемой задачи компонентом Watch (задача Планировщика, автозапуск, управление службами и завершение процессов), объяснять, что это ложное срабатывание, и SHALL явно писать, что использование программы — вопрос доверия автору и самостоятельной проверки открытого кода, в том числе с помощью ИИ.

#### Scenario: User instructions explain the antivirus warning

- **WHEN** пользователь читает `USER_INSTRUCTIONS.md`
- **THEN** там есть объяснение про антивирус (в том числе про Watch), что это ложное срабатывание, что делать при срабатывании и что использование программы — вопрос доверия автору и самостоятельной проверки открытого кода

#### Scenario: Quick start has the short notice

- **WHEN** пользователь читает `docs/QUICKSTART.md`
- **THEN** там есть короткая врезка про антивирус, ложное срабатывание из-за особенностей Watch и доверие автору/проверку открытого кода
