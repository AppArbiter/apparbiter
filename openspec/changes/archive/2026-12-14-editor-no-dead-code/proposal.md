# Почему

Находка 48 аудита (средняя, ложное покрытие). `Show-ClientDialog`, `Set-ClientEdit`,
`Set-ClientActive`, `Remove-CustomClient`, `Reset-Override` (и `Remove-FromGroups` через них)
не вызывались ни из одного обработчика — живые пути `Show-ProgramCard`/`Set-Program`/
`Remove-Program`. При этом харнесс проверял именно мёртвые функции, создавая ложное
чувство покрытия; мёртвый диалог — единственное место с полями `pathContains/parentName`.

# Что меняется

- Удалены мёртвые функции (6 штук) из `AppArbiterConfig.ps1`.
- Найденная при переносе тестов проблема: `Remove-Program` после `Sync-ActiveClients`
  оставлял удалённый id в `activeClients` (Sync сохраняет id вне групп, находка 18) —
  теперь id убирается из `activeClients` до `Sync`.
- `config-editor-test.ps1`: блок «правки групп и состава» переписан на живые
  `Set-ClientGroup`/`Sync-ActiveClients`/`Remove-Program`/`Set-Program`; добавлена проверка
  отсутствия мёртвых определений.
- ARCHITECTURE §6.3: строки таблицы про функции редактора переведены на живые.

# Тесты

`tools/config-editor-test.ps1` 232 → 243: перевод в группу/из группы через
`Set-ClientGroup` + Sync; удаление через `Remove-Program` (группы, `activeClients`,
custom, override); `Set-Program` снимает `match` из override при возврате каталожных
процессов; статика — мёртвых функций нет.
