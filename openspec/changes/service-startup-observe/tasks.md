# Tasks

- [x] 1.1 Виток: proposal, design, tasks; дельты `service-sync` (ADDED Startup observation window) и `tray-ui` (MODIFIED Balloon notifications); `openspec validate --strict`, `openspec-check.py`
- [ ] 1.2 Решения пользователя по развилкам 1 (окно старта) и 2 (состав балунов); зафиксировать в `# Decisions`, убрать маркеры из proposal
- [ ] 1.3 Spec Verification → PASS; раздел `## Spec Verification` обновлён, команды перезапущены
- [ ] 2.1 RED `tools/monitor-guard-test.ps1`: `ServiceManager.Start` — нет `PendingStart = running`, есть `PendingStart = adopt`, `OldestStartUtc(`, `_startupWindowSec = 60`, обе строки судьбы правила; тело `OldestStartUtc` — `StartTime`, `SessionId == 0`
- [ ] 2.2 RED `tools/tray-test.ps1`: юнит `Get-NewLogEvents` — `service: … started/stopped` → `svc`, `AppArbiter <v> started (` → `monitor`, отрицательные строки; статика `Update-State` — «Служба … запущена», «Монитор запущен (»
- [ ] 3.1 `AppArbiter.ps1`: `_startupWindowSec`, `OldestStartUtc`, `PendingStart = adopt`, строка `service rule:` с судьбой правила (четыре варианта скобок)
- [ ] 3.2 `TrayIcon.ps1`: `Get-NewLogEvents` — виды `svc`/`monitor`; `Update-State` — балуны
- [ ] 4.1 Доки: `docs/ARCHITECTURE.md` §3 (окно старта), §7 (`service rule:`, балуны), §8.4, §10 (строка Grace period), §11.5; `USER_INSTRUCTIONS.md` (grace, устранение неполадок «падает Wi-Fi», ServiceManager, балуны трея); `docs/AGENT-GUIDE.md` (пример `monitor.log`); `docs/agent-manifest.json` (критерий проверки); закрепить факты проверками в `tools/docs-test.ps1`
- [ ] 5.1 GREEN: `monitor-guard-test.ps1`, `tray-test.ps1`, `check-ps.ps1`, `docs-test.ps1`, `openspec validate --all --strict`, `openspec-check.py --self-test`
- [ ] 5.2 `bump-version.py 1.20.92`, CHANGELOG (Исправлено — окно старта; Добавлено — балуны), archive витка (в `## Purpose` `service-sync` добавить термин «окно старта»), `release-check --fail-on-pending`
- [ ] 6.1 Живая проверка на Windows: NGate запущен, VPN отключён → «Перезапустить монитор» → нет `service: ngatetunservice started`, есть `service rule: … observe only, service untouched`, Wi-Fi жив, балун «Монитор запущен»; клиент запущен < 60 с назад → `service start pending after grace` → `service: … started` и балун «Служба … запущена»
