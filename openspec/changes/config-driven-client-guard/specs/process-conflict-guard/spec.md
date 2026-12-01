# process-conflict-guard Delta

## MODIFIED Requirements

### Requirement: Group definitions

The system SHALL определять две взаимоисключающие группы из `config.json` (см. `client-configuration`); состав групп — активные клиенты с их матчерами, а не жёсткий список имён. Имена — имена процессов без `.exe`. Программы внутри одной группы MAY работать параллельно; ограничение действует только между группами. Службы SHALL NOT дублироваться в группах.

#### Scenario: Default group membership

- **WHEN** конфиг не задаёт группы явно
- **THEN** work-группа = `IVA Connect`, `ngateclient`, `Onyx`, `Citrix.DesktopViewer.App`, `Citrix.EngineUI.App`; personal-группа = `Happ`, `FlClash` и их ядра

#### Scenario: Same-group parallel

- **WHEN** клиенты одной группы работают одновременно
- **THEN** все продолжают работать, конфликт не срабатывает

#### Scenario: Cross-group conflict

- **WHEN** `ngateclient` работает и стартует `Happ`
- **THEN** `Happ` определяется как жертва конфликта

#### Scenario: Citrix in work group

- **WHEN** стартует `Citrix.DesktopViewer.App` или `Citrix.EngineUI.App`, а личный VPN активен
- **THEN** процесс личного VPN определяется как жертва конфликта

### Requirement: Event-driven detection

The system SHALL подписаться на `Win32_ProcessStartTrace` через `ManagementEventWatcher` только по именам процессов **активных** клиентов и реагировать в потоке WMI-события; при имя-совпадении SHALL до-запросить `Win32_Process` (путь, командная строка, родитель) и применить полный матчер клиента, прежде чем считать процесс принадлежащим клиенту.

#### Scenario: Process start event

- **WHEN** стартует процесс, чьё имя входит в активные матчеры
- **THEN** guard разрешает его через путь/родителя/командную строку и проверяет против запущенных процессов противоположной группы

#### Scenario: Shared core disambiguation

- **WHEN** стартует `xray.exe`, запущенный клиентом `Happ` (родитель `Happ`)
- **THEN** он относится к `Happ`; `xray.exe` с другим родителем/путём не относится ни к одному активному клиенту и не вызывает конфликт

## ADDED Requirements

### Requirement: Process matcher

The system SHALL определять принадлежность процесса клиенту матчером — конъюнкцией полей `name` (обязательно), `pathContains`, `parentName`, `cmdlineContains` (все заданные должны совпасть, case-insensitive); для неоднозначных общих ядер без надёжного признака SHALL применять fail-safe (не считать процесс активным клиентом).

#### Scenario: Matcher conjunction

- **WHEN** матчер задан как `name=xray` + `parentName=Happ`
- **THEN** процесс `xray.exe` считается клиентом Happ только если его родитель — `Happ`

#### Scenario: Ambiguous core fail-safe

- **WHEN** общее ядро запущено без признака, привязывающего его к активному клиенту
- **THEN** процесс не считается клиентом и не участвует в конфликте