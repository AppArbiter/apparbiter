# Tasks

- [x] 1.1 `Install-Launchers`: `source='installer'` для новых записей; удаление снятых записей установщика и их ярлыков с предупреждением
- [x] 1.2 Слияние при `wantCtor` и пустом выборе; записи конструктора и legacy без `source` сохраняются
- [x] 1.3 `AppArbiterShortcuts.ps1`: чтение/сохранение `source`, `ctor` новым, сохранение при правке
- [x] 1.4 `tools/launcher-guard-test.ps1` 101 → 113; `gate-test` 140 → 143; `docs-test` 235 → 237
- [x] 1.5 Документация; OpenSpec ADDED «Installer removes deselected installer shortcuts»
- [ ] 1.6 Живая проверка на Windows: установить ярлык программы, переустановить со снятой галочкой → ярлык исчез; запись конструктора осталась
