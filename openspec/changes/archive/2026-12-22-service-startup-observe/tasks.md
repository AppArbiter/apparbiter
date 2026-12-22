# Tasks

- [x] 1.1 Виток: proposal, design, tasks; дельты `service-sync` (ADDED Startup observation window) и `tray-ui` (MODIFIED Balloon notifications); `openspec validate --strict`, `openspec-check.py`
- [x] 1.2 Решения пользователя по развилкам 1 (окно старта) и 2 (состав балунов): 1A/2A; зафиксировано в `# Решения (согласованы с пользователем)`, маркеры убраны
- [x] 1.3 Spec Verification → PASS; раздел `## Spec Verification` обновлён, команды перезапущены
- [x] 2.1 RED `tools/monitor-guard-test.ps1`: `ServiceManager.Start` — нет `PendingStart = running`, есть `PendingStart = adopt`, `OldestStartUtc(`, `_startupWindowSec = 60`, обе строки судьбы правила; тело `OldestStartUtc` — `StartTime`, `SessionId == 0`
- [x] 2.2 RED `tools/tray-test.ps1`: юнит `Get-NewLogEvents` — `service: … started/stopped` → `svc`, `AppArbiter <v> started (` → `monitor`, отрицательные строки; статика `Update-State` — «Служба … запущена», «Монитор запущен (»
- [x] 3.1 `AppArbiter.ps1`: `_startupWindowSec`, `OldestStartUtc`, `PendingStart = adopt`, строка `service rule:` с судьбой правила (четыре варианта скобок)
- [x] 3.2 `TrayIcon.ps1`: `Get-NewLogEvents` — виды `svc`/`monitor`; `Update-State` — балуны
- [x] 4.1 Доки: `docs/ARCHITECTURE.md` §3 (окно старта), §4.4 (балуны), §7 (`service rule:`), §8.4, §10 (строка Grace period + строка «Окно старта»), §11.5; `USER_INSTRUCTIONS.md` (меню трея, grace, устранение неполадок «падает сеть», ServiceManager); `docs/AGENT-GUIDE.md` (пример `monitor.log`); `docs/agent-manifest.json` (критерий проверки); закреплено 9 проверками в `tools/docs-test.ps1`
- [x] 5.1 GREEN: `monitor-guard-test.ps1` 85/85, `tray-test.ps1` 112/112, `check-ps.ps1` чисто, `docs-test.ps1`, `openspec validate --all --strict`, `openspec-check.py --self-test`
- [x] 5.2 `bump-version.py 1.20.92` (macOS `macos-1.101`), CHANGELOG (Исправлено — окно старта; Добавлено — балуны), archive витка `2026-12-22-service-startup-observe`, в `## Purpose` `service-sync` добавлен термин «окно старта», `release-check --fail-on-pending`
- [ ] 6.1 Живая проверка на Windows: NGate запущен, VPN отключён → «Перезапустить монитор» → нет `service: ngatetunservice started`, есть `service rule: … observe only, service untouched`, Wi-Fi жив, балун «Монитор запущен»; клиент запущен < 60 с назад → `service start pending after grace` → `service: … started` и балун «Служба … запущена»
