## ADDED Requirements

### Requirement: User instructions match shipped behavior

`USER_INSTRUCTIONS.md` SHALL соответствовать фактическому поведению: примеры `config.json` — `schemaVersion: 2`, пункты меню трея и вкладки редактора совпадают с кодом, примеры строк `monitor.log`/`stats.log` — с форматами `ProcessGuard.Log`/`LogStat`, ручное удаление — через `-Action Uninstall`, dev-ссылки (`openspec/`, `tools/`, `macos/tests/`) и устаревшая история версий отсутствуют.

#### Scenario: Menu and editor documented

- **WHEN** `docs-test` сверяет статические пункты меню `TrayIcon.ps1`
- **THEN** каждый пункт (включая «Редактор конфигурации…», «Конструктор ярлыков…», «О программе») найден в `USER_INSTRUCTIONS.md`, а вкладки «Личное ПО»/«Рабочее ПО»/«Службы» описаны без старой галочки «наблюдать»

#### Scenario: Logs and removal are real

- **WHEN** проверяются примеры логов и удаления
- **THEN** `stats.log` показан как `yyyy-MM-dd HH:mm:ss  <victim>` (≈0,95 МБ в год), примеры служб существуют в `AppArbiter.ps1`, ручное удаление — через `-Action Uninstall` (не `Remove-Item` по папке с Deny), dev-ссылки отсутствуют

#### Scenario: No self links in distribution

- **WHEN** собирается Windows-архив
- **THEN** `fix_links` не переписывает ссылку на сам файл, `build-dist-test.py` проверяет отсутствие само-ссылок
