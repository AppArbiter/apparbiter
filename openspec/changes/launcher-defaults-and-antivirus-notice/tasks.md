# Tasks

- [x] 1.1 Виток: proposal, tasks, дельта `install-and-startup` (MODIFIED «Install-time client selection», ADDED «Antivirus notice in user guides»); `openspec validate --strict`, `openspec-check.py`
- [x] 2.1 RED: `tools/install-flow-test.ps1` — проверки умолчания GUI, консольной функции и подписи; `tools/docs-test.ps1` — антивирусная врезка в `USER_INSTRUCTIONS.md` и `docs/QUICKSTART.md`, «по умолчанию отмечены все»
- [x] 3.1 Код: `AppArbiterSetup.ps1` — `Select-LaunchersGui` (все отмечены по умолчанию, подпись), восстановить `Select-LaunchersConsole` (Enter — все, 0/none — пропуск)
- [x] 4.1 Доки: `USER_INSTRUCTIONS.md` (раздел про антивирус, умолчание шага ярлыков), `docs/QUICKSTART.md` (врезка про антивирус), `docs/ARCHITECTURE.md` §11
- [x] 5.1 GREEN: `install-flow-test`, `docs-test`, `check-ps.ps1`, `openspec validate --all --strict`, `openspec-check.py`, `leak-check.py --tracked`; bump 1.20.96 + CHANGELOG; archive; `build-dist`; commit
- [ ] 6.1 Ручная проверка на Windows (пользователь): на шаге ярлыков при Watch + Gate все программы отмечены сразу; консольный режим без GUI спрашивает номера (Enter — все)
