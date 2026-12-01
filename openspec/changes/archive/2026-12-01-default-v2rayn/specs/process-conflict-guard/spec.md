## MODIFIED Requirements

### Requirement: Group definitions

The system SHALL определять две взаимоисключающие группы из `config.json` (см. `client-configuration`); состав групп — активные клиенты с их матчерами, а не жёсткий список имён. Имена — имена процессов без `.exe`. Программы внутри одной группы MAY работать параллельно; ограничение действует только между группами. Службы SHALL NOT дублироваться в группах.

#### Scenario: Default group membership

- **WHEN** конфиг не задаёт группы явно
- **THEN** work-группа = `IVA Connect`, `ngateclient`, `Onyx`, `Citrix.DesktopViewer.App`, `Citrix.EngineUI.App`; personal-группа = `Happ`, `FlClash`, `v2rayN` и их ядра

#### Scenario: Same-group parallel

- **WHEN** клиенты одной группы работают одновременно
- **THEN** все продолжают работать, конфликт не срабатывает

#### Scenario: Cross-group conflict

- **WHEN** `ngateclient` работает и стартует `Happ`
- **THEN** `Happ` определяется как жертва конфликта

#### Scenario: Citrix in work group

- **WHEN** стартует `Citrix.DesktopViewer.App` или `Citrix.EngineUI.App`, а личный VPN активен
- **THEN** процесс личного VPN определяется как жертва конфликта
