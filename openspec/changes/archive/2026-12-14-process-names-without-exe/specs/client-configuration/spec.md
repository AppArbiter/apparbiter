## ADDED Requirements

### Requirement: Process names are normalized without .exe

Имена процессов в редакторе SHALL нормализоваться (`Get-NormalizedProcesses`: `Trim()`, срез завершающего `.exe` без учёта регистра, дубли без учёта регистра убираются) в карточке (разбор поля, `add_Leave`, «Найти службы»), в `Test-ProgramConflict` и `Set-Program`. Валидатор SHALL предупреждать об именах с `.exe` в `customClients[].match` и `clientOverrides.<id>.match`.

#### Scenario: Set-Program strips .exe

- **WHEN** `Set-Program` получает `('happ.exe','Happ.EXE',' foo ')`
- **THEN** `match` содержит `happ` и `foo`, без дублей и пустых

#### Scenario: Card normalizes input

- **WHEN** в поле процессов введено `happ.exe` и фокус ушёл с поля или нажато «OK»
- **THEN** в поле и в матчерах — `happ`; «Найти службы» ищет по `happ`

#### Scenario: Conflict check sees normalized name

- **WHEN** в карточке вводят `xray.exe` при активном Happ (ядро `xray` с parentName)
- **THEN** это то же, что `xray`: предупреждение об уточнённом ядре, а не тихий пропуск

#### Scenario: Validator warns about .exe in existing config

- **WHEN** в `config.json` вручную вписано имя `xray.exe` в `clientOverrides`/`customClients`
- **THEN** валидатор выдаёт предупреждение «с расширением .exe — монитор сравнивает имена без .exe»

#### Scenario: Suffix only at the end

- **WHEN** имя содержит `.exe` не в конце (`my.exe.tool`)
- **THEN** оно остаётся как есть
