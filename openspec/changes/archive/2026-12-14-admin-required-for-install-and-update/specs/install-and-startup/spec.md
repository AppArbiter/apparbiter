## MODIFIED Requirements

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
