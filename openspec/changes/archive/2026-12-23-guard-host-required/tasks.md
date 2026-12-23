# Tasks

- [x] 1.1 Виток: proposal, tasks, дельта geo-launcher («Personal VPN without guard has no checks»); `openspec validate --strict`, `openspec-check.py`
- [x] 2.1 RED: `macos/tests/install-test.sh` — три пустых хоста → обёртки нет и записи нет; пустой + `corp.local` → обёртка сторожа; тип 2 три пустых → меню типа заново, тип 3 → без проверок; `tools/install-flow-test.ps1` и `tools/docs-test.ps1` — формулировки «список поддерживаемых личных VPN (например, Happ)»
- [x] 3.1 Код macOS: `ask_guard_questions` (3 попытки, предупреждение, код 1), каталог `personal` (`continue`), диалог «другая программа» (цикл меню типа)
- [x] 3.2 Код/доки Windows: `AppArbiterSetup.ps1` (консоль, «Что это?», подсказка), `USER_INSTRUCTIONS.md`, `docs/QUICKSTART.md`, `macos/USER_INSTRUCTIONS.md`
- [x] 4.1 GREEN: `install-test.sh`, `check-sh.sh`, `check-ps.ps1`, `install-flow-test`, `docs-test`, `openspec validate --all --strict`, `openspec-check.py`, `leak-check.py --tracked`; bump 1.20.95 + CHANGELOG; archive; `build-dist`; commit
- [ ] 5.1 Ручная проверка на Windows (пользователь): пустой хост — переспрос 3 раза, «Что это?» и консоль называют «список поддерживаемых личных VPN (например, Happ)»
