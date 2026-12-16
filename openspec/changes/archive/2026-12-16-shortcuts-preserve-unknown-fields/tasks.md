# Tasks

- [x] 1.1 `ConvertTo-OrderedMap`; `Read-Launchers`: запись без id сохраняется + лог, `_raw`
- [x] 1.2 `Save-Launchers`: слияние известных полей, неизвестные поля и `version`, атомарная запись `.bak`/`.tmp`/Move
- [x] 1.3 Кнопка «Создать ярлыки» пропускает записи без `id`
- [x] 1.4 `tools/launcher-guard-test.ps1` 113 → 127 (неизвестные поля, id-less, `.bak`, сбой записи, правка по id)
- [x] 1.5 Документация; OpenSpec ADDED «Shortcut builder preserves unknown fields and writes atomically»
- [ ] 1.6 Живая проверка на Windows: правка записи в конструкторе сохраняет `note`/`workDir`; после сохранения есть `.bak`; обрыв записи не портит `launchers.json`
