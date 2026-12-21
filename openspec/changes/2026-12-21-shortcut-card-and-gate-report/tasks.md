# Tasks

- [x] 1.1 Виток: proposal, design, tasks; дельты geo-launcher (MODIFIED/REMOVED/ADDED), install-and-startup, macos-gate; `openspec validate --strict`
- [ ] 2.1 RED `tools/launcher-guard-test.ps1`: статики карточки под новый макет (тип, без галок, один инпут, «Действия», размеры), колонка «Где», уведомление и статус с разбивкой
- [ ] 2.2 RED `tools/gate-test.ps1`, `macos/tests/gate-test.sh`: «через 5 секунд», ✔/✘ в строках, `onSuccess = ask`
- [ ] 2.3 Юнит `Resolve-HostInput`: голый хост (tcp/http), `host:port/path`, полный URL, `https://` для tcp → ошибка, ping без порта
- [ ] 3.1 `AppArbiterShortcuts.ps1`: карточка (тип, скрытие блоков, один инпут, «Действия», `onSuccess`), `Resolve-HostInput`, список («Где», «Если не пройдена»), уведомление и статус, лог, `Test-LaunchersIssues` (`onSuccess`)
- [ ] 3.2 `Start-WorkApp.ps1`: `Format-ReportLines` / `Show-Report` (цвет, ✔/✘, 5 с), `onSuccess = ask`, allow-отчёт 5 с
- [ ] 3.3 `macos/AppArbiterGate.sh`: 5 с, ✔/✘; `macos/install-AppArbiterGate.sh` — подпись способа
- [ ] 3.4 `AppArbiterSetup.ps1`: подписи способа (GUI-список, консоль, помощь)
- [ ] 4.1 Доки: `USER_INSTRUCTIONS.md`, `QUICKSTART.md`, `docs/ARCHITECTURE.md` §12.4 и §11, `macos/USER_INSTRUCTIONS.md`, `macos/AGENT-GUIDE.md`, `docs/TESTING-macOS.md`, `docs/AGENT-GUIDE.md` (`onSuccess`, формат записи)
- [ ] 5.1 GREEN: `launcher-guard-test`, `gate-test.ps1`, `gate-test.sh`, `install-test.sh`, `check-cli-test.sh`, `check-ps.ps1`, `check-sh.sh`, `docs-test`, `openspec validate --all --strict`, `tools/openspec-check.py`
- [ ] 5.2 `bump-version.py 1.20.89` + CHANGELOG; archive витка, Purpose; `build-dist`; commit; push
- [ ] 6.1 Живая проверка на Windows: карточка (оба типа, запись Happ с двумя проверками, запись с `allow`), уведомление 9 = 4 + 5, окно 5 с с ✔/✘, `onSuccess = ask`, `-Validate`
