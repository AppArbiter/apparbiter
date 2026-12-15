# Почему

Находка 53 аудита (средняя). `Get-ActiveProcessNames` в трее:
(1) не учитывал `learnedRules` — правило `monitor`, сохранённое самим треем, монитор
применял, а окно статуса процесс не показывало; `ignore` не исключалось;
(2) при отсутствии каталога брал захардкоженный список без custom/overrides/activeClients;
(3) ядра перечислялись по имени без `parentName`/`pathContains`, по которым монитор их
атрибутирует.

# Что меняется

- `TrayIcon.ps1`: `Get-EmbeddedCatalog` (читает here-string `fallback-catalog` из
  `AppArbiter.ps1` — та же копия, что у монитора); `Get-TrackedMatchers` (каталог →
  customClients → clientOverrides → activeClients; явный `[]` — ничего, без ключа —
  дефолтный набор); `Get-TrackedLearned`; `Select-TrackedProcesses` (ignore → скрыть,
  monitor → показать, иначе матчер: имя + pathContains/parentName/cmdlineContains);
  `Get-RunningProcesses` (`Win32_Process`: имя без .exe, путь, родитель по ParentProcessId,
  командная строка); `Get-StatusProcesses` — конвейер для окна статуса.
- Меню «Статус приложений» вызывает `Get-StatusProcesses`; `Get-ActiveProcessNames` удалён.
- ARCHITECTURE §3.1/§9.2.1а, AGENT-GUIDE, USER_INSTRUCTIONS («Статус приложений»).

# Тесты

`tools/tray-test.ps1` 50 → 66: `Get-EmbeddedCatalog` (40 клиентов, v2rayn),
`Get-TrackedMatchers` (Happ/xray parentName, `[]` → пусто, без ключа → дефолт, custom +
override), `Get-TrackedLearned`, `Select-TrackedProcesses` (свой/чужой xray, learned
monitor/ignore, pathContains, cmdlineContains, регистр), статика `Get-StatusProcesses`,
`Get-RunningProcesses`, меню. `docs-test` 220 → 222.
