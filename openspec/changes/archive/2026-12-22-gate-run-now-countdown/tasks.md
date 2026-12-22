# Tasks

- [x] 1.1 Виток: proposal, design, tasks; дельты `geo-launcher` (MODIFIED Success confirmation window, MODIFIED Allow policy reports before launch) и `macos-gate` (MODIFIED Native dialogs); `openspec validate --strict`, `openspec-check.py`
- [x] 1.2 Spec Verification (PASS) и раздел `## Spec Verification` в proposal
- [x] 2.1 RED `tools/gate-test.ps1`: юнит `Format-ReportCountdown` (5/4/1 секунд), статики `Show-Report` (кнопка «Запустить», `ReportAnswer = 'launch'`, шаг таймера 1 с, шаблон хвоста в вызовах успеха и allow)
- [x] 2.2 RED `macos/tests/gate-test.sh`: окно успеха и allow с `buttons {"Запустить"}` / `default button "Запустить"`, `giving up after 5` сохранён
- [x] 3.1 `Start-WorkApp.ps1`: `Format-ReportCountdown`, кнопка «Запустить» и обратный отсчёт в `Show-Report` с `-AutoCloseSec`, шаблоны хвоста в ветках успеха и `override`
- [x] 3.2 `macos/AppArbiterGate.sh`: кнопка «Запустить» в окнах успеха и `override`
- [x] 4.1 Доки: `docs/ARCHITECTURE.md` §12.4 и §11.10/§11.12, `USER_INSTRUCTIONS.md`, `macos/USER_INSTRUCTIONS.md`, `docs/TESTING-macOS.md`, `docs/AGENT-GUIDE.md`; закрепить факты проверками в `tools/docs-test.ps1`
- [x] 5.1 GREEN: `gate-test.ps1`, `gate-test.sh`, `check-sh.sh`, `check-ps.ps1`, `docs-test`, `openspec validate --all --strict`, `openspec-check.py --self-test`
- [x] 5.2 `bump-version.py`, CHANGELOG, archive витка, Purpose, `release-check --fail-on-pending`
- [ ] 6.1 Живая проверка на Windows: окно успеха — кнопка «Запустить» запускает сразу, отсчёт 5→4→…→1, таймаут запускает; macOS — CI-харнесс и живая проверка на Mac (нет в ВМ)
