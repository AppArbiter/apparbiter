## ADDED Requirements

### Requirement: Editor keeps active clients on load and sync

Редактор конфигурации SHALL при загрузке дополнять `groups` id из `activeClients`, которых нет в группах: по `customClients[].group`, иначе по `defaultGroup` каталога, иначе `personal`; неизвестный id SHALL оставаться в `activeClients` (лог). `Sync-ActiveClients` SHALL накапливать членов всех групп (`work`/`personal`), а не перезаписывать, и сохранять `activeClients` вне групп. Валидатор: дубль id группы — ошибка, `activeClients` вне групп — предупреждение.

#### Scenario: V1 config without groups

- **WHEN** открыт конфиг `schemaVersion 1` с `activeClients: [ngate, happ]` и без `groups`
- **THEN** после миграции и Sync `activeClients` = `[ngate, happ]`, `ngate` в `work`, `happ` в `personal`; повторная миграция ничего не добавляет

#### Scenario: Custom client gets its group

- **WHEN** `activeClients: [myvpn]`, `customClients: [{id: myvpn, group: work}]`, групп нет
- **THEN** `myvpn` попадает в `work`

#### Scenario: Duplicate groups accumulate

- **WHEN** в конфиге две группы `personal` с членами `[a]` и `[b]`
- **THEN** после Sync в `personal` оба члена, `activeClients` содержит оба

#### Scenario: Unknown id survives

- **WHEN** в `activeClients` есть `ghost`, которого нет ни в каталоге, ни в `customClients`
- **THEN** он остаётся в `activeClients` (в группы не добавляется), в `editor.log` есть строка, валидатор выдаёт ошибку «неизвестная программа»

#### Scenario: Active client outside groups

- **WHEN** известный id из `activeClients` не входит ни в одну группу
- **THEN** Sync его не выбрасывает, валидатор выдаёт предупреждение; дубль id группы — ошибка
