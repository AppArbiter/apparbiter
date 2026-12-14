## MODIFIED Requirements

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

## ADDED Requirements

### Requirement: Runtime scripts protection

Рабочие скрипты (`AppArbiter.ps1`, `AppArbiter.Acl.ps1`, `TrayIcon.ps1`, `AppArbiterConfig.ps1`, `AppArbiterShortcuts.ps1`, `clients.catalog.json`) и лаунчер `launchers\Start-WorkApp.ps1` SHALL быть защищены явным `Deny` записи/удаления для `Users` (`Protect-ArbScripts`, идемпотентно) — и установщиком после копирования (в том числе `Install-ShortcutBuilder`), и монитором на каждом тике; смена ACL (`WriteDAC`) НЕ запрещается. Монитор SHALL восстанавливать у лаунчера `Users: RX` и `Deny`.

#### Scenario: Shortcut builder protects script

- **WHEN** установщик скопировал `AppArbiterShortcuts.ps1` (в том числе при составе «только Gate + конструктор»)
- **THEN** на файле есть явный `Deny` записи для `Users`, а не только наследуемый `Modify`

#### Scenario: Monitor restores Deny and launcher RX

- **WHEN** на тике у `AppArbiterShortcuts.ps1` нет `Deny` или у `launchers\Start-WorkApp.ps1` нет `Users: RX`
- **THEN** монитор добавляет пропавшие правила и пишет строку в `monitor.log`
