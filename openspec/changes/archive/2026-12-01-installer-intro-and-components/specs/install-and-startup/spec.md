# install-and-startup (delta)

## ADDED Requirements

### Requirement: Intro screen

The system SHALL перед любыми шагами установки в интерактивном режиме показывать экран-знакомство: краткое назначение программы и описание двух компонентов, у каждого — «что делает», «от чего защищает», «от чего не защищает». Тексты SHALL быть одинаковыми в GUI и консольном варианте и SHALL NOT расходиться с `docs/USER_INSTRUCTIONS.md`. В режиме `-Silent` экран SHALL NOT показываться.

#### Scenario: Intro shown before selection

- **WHEN** пользователь запускает `AppArbiterSetup.ps1 -Action Install` без `-Silent`
- **THEN** первым показывается экран-знакомство, и только после него — выбор состава и шаги

#### Scenario: Intro states boundaries

- **WHEN** показывается экран-знакомство
- **THEN** для сторожа процессов указано, что он не видит VPN на роутере, а для проверки страны — что она не ловит включение VPN во время работы и запуск в обход ярлыка

#### Scenario: Intro cancel

- **WHEN** пользователь отменяет экран-знакомство
- **THEN** установка прерывается, изменения в систему не вносятся

#### Scenario: Silent skips intro

- **WHEN** установка выполняется с `-Silent`
- **THEN** экран-знакомство не показывается и вопросов не задаётся

### Requirement: Component selection

The system SHALL предоставлять выбор состава установки из трёх вариантов: `all` (сторож процессов и проверка страны перед запуском), `guard` (только сторож процессов), `launcher` (только проверка страны перед запуском); в интерактивном режиме по умолчанию SHALL быть выбран `all`. Параметр `-Components` SHALL принимать те же значения; неизвестное значение SHALL приводить к ошибке с перечислением допустимых и ненулевому коду выхода.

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

The system SHALL при `Update` обновлять только фактически установленные компоненты: сторож — если зарегистрирована задача `AppArbiterMonitor`, проверка страны — если существует папка `launchers\` в папке данных. Если признаков установки нет, SHALL обновляться оба компонента.

#### Scenario: Update launcher-only install

- **WHEN** выполняется `Update` на установке, где стоит только проверка страны
- **THEN** обновляется лаунчер, задача монитора не регистрируется и ярлык трея не создаётся

#### Scenario: Update full install

- **WHEN** выполняется `Update` на полной установке
- **THEN** обновляются оба компонента, монитор перезапущен

### Requirement: Status shows components

The system SHALL в `Status` показывать, какие компоненты установлены: сторож процессов и проверка страны перед запуском.

#### Scenario: Status composition

- **WHEN** пользователь запускает `-Action Status`
- **THEN** для каждого компонента указано, установлен он или нет

## MODIFIED Requirements

### Requirement: Unified setup script

The system SHALL предоставлять единый скрипт `AppArbiterSetup.ps1` с действиями `Install`, `Uninstall`, `Update`, `Status`, `Configure` (параметры `-Action/-Clients/-Silent/-Launchers/-LauncherLocations/-Components` и интерактивное меню); действия SHALL наследовать поведение установки/обновления/удаления, описанное в этой спеке; `Install-AppArbiter.ps1` и `Install-Tray.ps1` SHALL сохраняться как обёртки.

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

The system SHALL показывать шаги только для выбранных компонентов: сторож — VPN-клиенты личной группы и рабочая группа (по умолчанию все; можно отдельные или ничего), проверка страны — ярлыки-лаунчеры (по умолчанию ничего). Нумерация «Шаг N из M» SHALL соответствовать числу шагов (2 для `guard`, 1 для `launcher`, 3 для `all`); результат шагов сторожа SHALL писаться в `config.json.groups` и `activeClients`; «ничего» SHALL NOT блокировать установку.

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