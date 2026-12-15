## ADDED Requirements

### Requirement: Validator reports cross-group process overlap and group bookkeeping errors

`Test-ConfigIssues` SHALL считать ошибкой пересечение имён матчеров активных клиентов рабочей и личной групп (монитор проверяет work-имена первыми и без уточнений, поэтому личная проверка для такого имени не срабатывает), дубль `id` группы; известный `activeClients` вне групп SHALL давать предупреждение. Сообщение об пересечении SHALL называть процесс и обе программы.

#### Scenario: Override creates overlap

- **WHEN** `ngate` (work) получил `clientOverrides.match = [{name: "Happ"}]`, а `happ` активна в личной группе
- **THEN** валидатор возвращает ошибку «указан и в рабочей … и в личной … группе», `-Validate` завершается с кодом 1

#### Scenario: Refined personal core still overlaps work

- **WHEN** у активной личной Happ уточнённый матчер `xray (parentName: Happ)`, а своя рабочая программа имеет имя `xray`
- **THEN** это тоже ошибка: в рабочей группе уточнения не учитываются

#### Scenario: Same group is not an overlap

- **WHEN** оба клиента с одинаковым именем процесса находятся в рабочей группе
- **THEN** ошибки пересечения нет

#### Scenario: Duplicate group and ungrouped active client

- **WHEN** в конфиге две группы `personal` или `activeClients` содержит id вне групп
- **THEN** первое — ошибка «группа указана дважды», второе — предупреждение «не входит ни в одну группу»
