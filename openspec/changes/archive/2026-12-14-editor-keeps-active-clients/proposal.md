# Почему

Находка 18 аудита (высокая). `Sync-ActiveClients` вызывается при каждом `Refresh-Ui`
(в том числе при открытии окна) и пересчитывал `activeClients` только из `groups`. Если
`groups` нет (схема v1) или в `activeClients` есть id вне групп, они исчезали из памяти:
окно показывало пустые списки, любое сохранение (даже смена паузы) писало пустой/усечённый
`activeClients`. Две группы с одним `id` перезаписывали друг друга (`$personal = $mem`).

# Что меняется

- `Repair-ActiveClientsGroups($Raw, $Catalog)` — миграция при загрузке (до первого Sync и до
  снимка `OriginalJson`): id из `activeClients` вне групп получают группу
  (`customClients.group` → `defaultGroup` каталога → `personal`), неизвестный id остаётся в
  `activeClients` с записью в `editor.log`.
- `Sync-ActiveClients`: накапливает членов всех групп `work`/`personal` (`+=`, затем
  `Select-Object -Unique`), а `activeClients` = группы + id вне групп (сохраняются).
- Валидатор: дубль `id` группы — ошибка; `activeClients` вне групп — предупреждение.
- Документация: примеры `config.json` переведены на схему v2, абзацы про миграцию.

# Тесты

`tools/config-editor-test.ps1` 177 → 195: v1-конфиг → миграция + Sync; custom в `work`;
две `personal`-группы накапливаются; неизвестный id остаётся и валидатор даёт ошибку;
id вне групп сохраняется Sync; валидатор — дубль группы и предупреждение; статика вызова
миграции до снимка `OriginalJson`.
