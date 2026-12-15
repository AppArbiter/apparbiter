## ADDED Requirements

### Requirement: Editor uses live program-card paths only

В `AppArbiterConfig.ps1` SHALL NOT быть мёртвых функций старого диалога (`Show-ClientDialog`, `Set-ClientEdit`, `Set-ClientActive`, `Remove-FromGroups`, `Remove-CustomClient`, `Reset-Override`): правка программы идёт через `Show-ProgramCard`/`Set-Program`, удаление — через `Remove-Program` (убирает из групп, `activeClients`, `customClients`, `clientOverrides`). Харнесс `config-editor-test.ps1` SHALL проверять живые функции.

#### Scenario: Legacy dialog functions removed

- **WHEN** проверяется исходник `AppArbiterConfig.ps1`
- **THEN** определений `Show-ClientDialog`, `Set-ClientEdit`, `Set-ClientActive`, `Remove-FromGroups`, `Remove-CustomClient`, `Reset-Override` нет

#### Scenario: Remove-Program removes from activeClients too

- **WHEN** программа (своя или каталожная) удалена через `Remove-Program`
- **THEN** её нет в `groups`, `activeClients` (удаление идёт до `Sync-ActiveClients`, иначе id вернулся бы как «вне групп»), `customClients`, `clientOverrides`

#### Scenario: Set-Program restores catalog match

- **WHEN** у каталожной программы override.match возвращён к каталожным процессам через `Set-Program`
- **THEN** ключ `match` из override снимается, запись override остаётся с label/services

#### Scenario: Harness checks live functions

- **WHEN** запускается `tools/config-editor-test.ps1`
- **THEN** проверки правок состава идут через `Set-Program`/`Remove-Program`/`Set-ClientGroup`/`Sync-ActiveClients`
