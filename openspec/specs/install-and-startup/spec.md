# install-and-startup Specification

## Purpose

Установка задачи Планировщика и автозапуска трея, обновление и удаление; сохранение кодировки UTF-8 BOM для PowerShell 5.1.

## Requirements

### Requirement: Data folder and ACL

The system SHALL создавать `C:\ProgramData\AppArbiter\` и выдавать группе `Users` право `Modify`, чтобы трей без админ-прав мог писать `config.json` и `stats.log`.

#### Scenario: Install folder

- **WHEN** `Install-AppArbiter.ps1` запущен от админа
- **THEN** папка существует, у `Users` есть `Modify`

### Requirement: Scheduled task

The system SHALL регистрировать задачу `AppArbiterMonitor` со скрытым запуском `powershell.exe`, `-AtLogOn` для текущего пользователя, `-LogonType Interactive -RunLevel Highest`, без лимита времени и с автоперезапуском, затем запустить её. Перед регистрацией SHALL остановить прежнюю задачу, убить прежние процессы монитора и скопировать `AppArbiter.ps1` в `ProgramData`.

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

The system SHALL создавать ярлык `AppArbiter Tray.lnk` в папке Startup: target `powershell.exe`, arguments `-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "<TrayIcon.ps1>"`, WindowStyle Minimized.

#### Scenario: Install tray

- **WHEN** `Install-Tray.ps1` запущен
- **THEN** ярлык существует в Startup

### Requirement: Update

The system SHALL поддерживать обновление повторным запуском `Install-AppArbiter.ps1` (от админа) и перезапуском трея (убить процессы `*TrayIcon.ps1*`, запустить заново).

#### Scenario: Update

- **WHEN** установщик запущен повторно
- **THEN** монитор и задача обновлены

### Requirement: Uninstall

The system SHALL поддерживать удаление: удалить ярлык Startup и убить процессы трея; остановить и удалить задачу `AppArbiterMonitor`, убить процессы монитора (от админа); удалить `C:\ProgramData\AppArbiter` и `C:\Tools\AppArbiter`.

#### Scenario: Uninstall

- **WHEN** выполнены шаги удаления
- **THEN** задача, ярлыки, процессы и папки удалены

### Requirement: UTF-8 BOM encoding

The system SHALL хранить все `.ps1` в UTF-8 with BOM (первые три байта `EF BB BF`); без BOM PowerShell 5.1 читает файл как ANSI и ломает кириллицу.

#### Scenario: BOM check

- **WHEN** `.ps1` отредактирован
- **THEN** первые три байта остаются `EF BB BF`

### Requirement: Unified setup script

The system SHALL предоставлять единый скрипт `AppArbiterSetup.ps1` с действиями `Install`, `Uninstall`, `Update`, `Status`, `Configure` (параметры `-Action/-Clients/-Silent` и интерактивное меню); действия SHALL наследовать поведение установки/обновления/удаления, описанное в этой спеке; `Install-AppArbiter.ps1` и `Install-Tray.ps1` SHALL сохраняться как обёртки.

#### Scenario: Single entry point

- **WHEN** пользователь запускает `AppArbiterSetup.ps1` без параметров
- **THEN** отображается меню Install/Uninstall/Update/Status/Configure

#### Scenario: Silent install

- **WHEN** запуск `AppArbiterSetup.ps1 -Action Install -Clients default -Silent` от админа
- **THEN** установка выполняется неинтерактивно с дефолтным набором клиентов

### Requirement: Install-time client selection

The system SHALL при установке показывать два шага выбора из каталога: шаг 1 — VPN-клиенты личной группы, шаг 2 — ПО/службы рабочей группы (по умолчанию выбраны все; можно отдельные или ничего); результат SHALL записываться в `config.json.groups` и `activeClients`; выбор «ничего» SHALL NOT блокировать установку.

#### Scenario: Step 1 VPN clients

- **WHEN** выполняется шаг 1
- **THEN** выбираются клиенты личной группы (все / отдельные / выбрать потом), записываются в personal-группу и `activeClients`

#### Scenario: Step 2 default all

- **WHEN** шаг 2 оставлен без изменений
- **THEN** все элементы рабочей группы (NGate, IVA, Onyx, Citrix) выбраны и записаны в work-группу и `activeClients`

#### Scenario: Step 2 individual or none

- **WHEN** на шаге 2 выбраны отдельные элементы или «ничего»
- **THEN** work-группа содержит только выбранное (или пуста), установка завершается успешно, свой конфиг можно загрузить позже

### Requirement: Quick start guide

The system SHALL поставлять краткое руководство `docs/QUICKSTART.md` (цель ≤ ~60 строк), покрывающее установку, выбор клиентов, запуск, настройку, удаление и расположение логов, со ссылками на полные документы.

#### Scenario: Guide present

- **WHEN** пользователь открывает `docs/QUICKSTART.md`
- **THEN** доступны сжатые шаги установки/запуска/удаления и пути логов/конфига
