## ADDED Requirements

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
