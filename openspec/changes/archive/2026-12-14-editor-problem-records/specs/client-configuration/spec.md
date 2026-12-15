## ADDED Requirements

### Requirement: Problem records are visible and removable in editor

Редактор SHALL показывать записи, которые валидатор считает ошибкой, а `Get-EffectiveClients` пропускает: невалидные `customClients` (пустая, без/недопустимый `id`, `id` каталога, повтор, без имён процессов), `clientOverrides` неизвестных программ и пустые, неизвестные `activeClients` — `Get-ProblemRecords`. Кнопка «Проблемные (N)» SHALL быть активна только при их наличии, показывать список и по согласию удалять (`Remove-ProblemRecord`) с `Sync-ActiveClients`.

#### Scenario: Problem records found

- **WHEN** в конфиге `customClients[{id: "ngate"}]` и `clientOverrides.ghost` и неизвестный `activeClients`
- **THEN** `Get-ProblemRecords` возвращает все три (Kind `custom`/`override`/`active`), кнопка «Проблемные (3)» активна

#### Scenario: Remove problem records

- **WHEN** пользователь нажимает «Проблемные» и отвечает «Да»
- **THEN** записи удалены из конфига (`Remove-ProblemRecord`), `Sync-ActiveClients` пересчитан, валидатор больше не даёт этих ошибок

#### Scenario: Valid config has no problems

- **WHEN** конфиг корректен
- **THEN** `Get-ProblemRecords` пуст, кнопка неактивна

#### Scenario: Custom without process names

- **WHEN** `customClients` содержит запись без имён процессов, а `clientOverrides.happ` — пустую правку
- **THEN** обе записи видны в проблемных

#### Scenario: Problems removed one by one

- **WHEN** из списка удалена только часть записей
- **THEN** оставшиеся проблемные находятся повторным `Get-ProblemRecords`
