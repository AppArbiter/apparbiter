# Почему

Находка 36 аудита (средняя). Для существующих записей `$prev.locations` безусловно
заменяли места, выбранные пользователем в этом запуске: NGate был на рабочем столе,
переустановка с `-LauncherLocations startmenu` оставляла ярлык на рабочем столе и не
создавала в Пуске; блок очистки ориентировался на те же места. Явный ввод пользователя
отбрасывался молча.

# Что меняется

- `AppArbiterSetup.ps1`: `Get-MergedLauncherLocations($HasOwn, $OwnLocs, $Current, $Prev)`
  (собственные → текущие непустые → прежние → пусто); `$recLocs` — фактические места
  записей после слияния; создание ярлыков и очистка устаревших используют `$recLocs`
  (то есть разность «прежние − новые» реально удаляется).
- ARCHITECTURE §11 (launchers.json), USER_INSTRUCTIONS (создание ярлыков).

# Тесты

`tools/launcher-guard-test.ps1` 85 → 94: unit `Get-MergedLauncherLocations` (4 случая);
интеграция: переезд desktop→startmenu (запись = startmenu, создан ярлык startmenu, старый
desktop-ярлык удалён) и обратно startmenu→desktop (ярлык Пуска удалён). `docs-test`
227 → 229.
