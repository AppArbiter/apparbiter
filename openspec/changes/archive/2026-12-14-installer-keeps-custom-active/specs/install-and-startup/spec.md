## ADDED Requirements

### Requirement: Installer keeps custom client programs in active set

`Build-Config` установщика SHALL сохранять активные свои программы: id из `customClients`, присутствующие в существующих `activeClients` или в `members` групп, SHALL оставаться в `activeClients` и в своей группе (старая группа → `customClients[].group` → `personal`), даже если выбор установщика их не содержит. Неактивные свои программы SHALL NOT добавляться. Каталожные id SHALL определяться выбором установщика.

#### Scenario: Active custom program survives Configure

- **WHEN** existing: `customClients=[{id: myvpn, group: personal}]`, `activeClients=[ngate, myvpn]`; выбор: work=`[ngate]`, personal=`[happ]`
- **THEN** `activeClients` содержит `myvpn` и `happ` и `ngate`; `groups.personal.members` содержит `myvpn` и `happ`

#### Scenario: Custom program from work group

- **WHEN** `customClients=[{id: mycorp, group: work}]`, активна, в старой группе `work`
- **THEN** `mycorp` остаётся в `work` и `activeClients`

#### Scenario: Inactive custom program is not added

- **WHEN** `customClients` содержит `myvpn`, но он не активен (нет ни в `activeClients`, ни в группах)
- **THEN** после `Build-Config` его нет в `activeClients`

#### Scenario: No existing config

- **WHEN** `Build-Config` вызывается с `$existing = $null`
- **THEN** результат как раньше: только выбор установщика

#### Scenario: Save-Config reports custom count

- **WHEN** конфиг записан через `Save-Config`
- **THEN** сообщение содержит «своих программ: N»
