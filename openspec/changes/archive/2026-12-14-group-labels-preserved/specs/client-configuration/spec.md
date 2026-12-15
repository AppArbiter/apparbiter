## ADDED Requirements

### Requirement: Group labels preserved by editor rewrite

Пересборка `groups` редактором (`Sync-ActiveClients`, `Set-ClientGroup`, `Repair-ActiveClientsGroups`, `Remove-Program`) SHALL сохранять подпись `label` существующей группы с тем же `id` (первая непустая) и порядок ключей `id, label, members`; если подписи не было — SHALL NOT её добавлять.

#### Scenario: Sync keeps labels

- **WHEN** конфиг содержит `groups: [{id: work, label: "Рабочие"}, {id: personal, label: "Личные"}]`
- **THEN** после `Sync-ActiveClients` обе подписи на месте, ключи идут `id, label, members`

#### Scenario: Group edits keep labels

- **WHEN** программа переведена в группу (`Set-ClientGroup`) или удалена (`Remove-Program`)
- **THEN** `label` обеих групп сохранены

#### Scenario: Migration keeps label

- **WHEN** `Repair-ActiveClientsGroups` дополняет группу `personal` из `activeClients`
- **THEN** `label: "Личные"` сохраняется

#### Scenario: No inventing labels

- **WHEN** в исходных группах `label` не было
- **THEN** после пересборки `label` не появляется
