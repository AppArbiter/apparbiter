# Tasks

- [x] 1.1 Виток: proposal, tasks, дельта geo-launcher (требование «Shortcut builder host input»); `openspec validate --strict`, `openspec-check.py`
- [ ] 2.1 RED: `macos/tests/install-test.sh` — вопрос хоста содержит «например mob22.example.com»; `tools/launcher-guard-test.ps1` — подсказка карточки с `mob22`, фикстуры `Resolve-HostInput` на `mob22`; `tools/install-flow-test.ps1` — консольный вопрос, подсказка и «Что это?» окна; `tools/docs-test.ps1` — пример в `USER_INSTRUCTIONS.md`
- [ ] 3.1 Код: `macos/install-AppArbiterGate.sh` (вопрос хоста); `AppArbiterSetup.ps1` (консоль: вводный текст и `Read-Host`; окно: подсказка и «Что это?»); `AppArbiterShortcuts.ps1` (подсказка «Например: …»)
- [ ] 4.1 Доки: `USER_INSTRUCTIONS.md`, `docs/ARCHITECTURE.md` §11
- [ ] 5.1 GREEN: `install-test.sh`, `check-sh.sh`, `check-ps.ps1`, `launcher-guard-test`, `install-flow-test`, `docs-test`, `openspec validate --all --strict`, `openspec-check.py`, `leak-check.py --tracked`; bump 1.20.93 + CHANGELOG; archive; `build-dist`; commit
- [ ] 6.1 Ручная проверка на Windows (пользователь): окно шага ярлыков и консоль показывают пример `mob22.example.com`, Конструктор — подсказку «Например: mob22.example.com …»
