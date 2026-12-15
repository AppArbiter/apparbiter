# Почему

Находка 52 аудита (низкая). Установщик пишет `groups` с `label` («Рабочие»/«Личные»,
`AppArbiterSetup.ps1`), а `Sync-ActiveClients` и `Set-ClientGroup` пересобирали группы из
`id/members` — любое сохранение редактора (и даже открытие+сохранение, т.к. Sync работает в
`Refresh-Ui`) удаляло `label`. `label` никем не читается (монитор берёт только `id` и
`members`), но это потеря пользовательских данных из «официального» примера конфига.

# Что меняется

- `Get-GroupLabel($Raw, $gid)` (первая непустая подпись группы), `New-GroupCanonical`
  (`id, [label], members`), `New-GroupsCanonical` — канонические [work, personal] с подписью.
- Четыре места пересборки групп (`Sync-ActiveClients`, `Set-ClientGroup`,
  `Repair-ActiveClientsGroups`, `Remove-Program`) используют `New-GroupsCanonical`.
- USER_INSTRUCTIONS (groups), ARCHITECTURE §3.5.

# Тесты

`tools/config-editor-test.ps1` 255 → 262: Sync сохраняет обе подписи и порядок ключей
`id, label, members`; `Set-ClientGroup`/`Remove-Program` — сохраняют; `Repair` — сохраняет
`label` при добавлении id; без `label` подпись не выдумывается.
