## ADDED Requirements

### Requirement: Application status shows monitor-attributed processes

Трей (`Get-StatusProcesses`) SHALL показывать в «Статус приложений» только процессы, которые монитор считает наблюдаемыми: клиенты из `activeClients` по слоям каталог (или встроенная копия `AppArbiter.ps1`) → `customClients` → `clientOverrides`, с уточнениями `pathContains`/`parentName`/`cmdlineContains` по `Win32_Process` и `learnedRules` (`monitor` — показать, `ignore` — скрыть). Явный `[]` SHALL давать пустой список; без ключа — дефолтный набор.

#### Scenario: Learned monitor is visible

- **WHEN** пользователь ответил «Да» на вопрос о ядре (`learnedRules: action=monitor`)
- **THEN** процесс с подходящим путём показан в «Статус приложений»

#### Scenario: Learned ignore is hidden

- **WHEN** есть правило `ignore` для `xray` из `C:\Happ`
- **THEN** такой процесс скрыт, даже если подходит под матчер

#### Scenario: Foreign core hidden, own core shown

- **WHEN** запущены `xray` с родителем `Happ` и «голый» `xray` с родителем `cmd`
- **THEN** в списке только первый

#### Scenario: Refinements and work matchers respected

- **WHEN** рабочая программа имеет матчер `generic` с `pathContains: "CorpApp"`
- **THEN** показан только `generic` из `CorpApp`

#### Scenario: Missing catalog uses monitor embedded copy

- **WHEN** `clients.catalog.json` отсутствует
- **THEN** трей берёт встроенную копию из `AppArbiter.ps1` (`fallback-catalog`)

#### Scenario: Empty active list means empty status

- **WHEN** `activeClients: []`
- **THEN** матчеров нет, список пуст (режим ожидания, как у монитора)
