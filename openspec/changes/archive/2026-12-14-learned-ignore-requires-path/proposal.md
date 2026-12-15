# Почему

Находка 55 аудита (низкая, крайний случай). Если монитор не смог прочитать
`ExecutablePath` (pending-decision с пустым path/folder), трей сохранял правило с
`pathContains = ''`. `FieldMatch` с пустым ограничением матчит любой процесс: ответ
«Нет» игнорировал ВСЕ процессы с таким именем (включая настоящее ядро VPN), «Да» —
мониторил любые чужие exe; предупреждения не было.

# Что меняется

- `TrayIcon.ps1`: `Test-LearnedRuleAllowed($action, $folder)` — `ignore` с пустым путём
  запрещён; в диалоге при пустом `folder` — предупреждение и кнопка по умолчанию «Отмена»;
  ответ «Нет» при пустом пути не сохраняется (лог, балун, возврат pending, пауза 30 с).
- `AppArbiter.ps1`: `Resolve-AppConfig` пропускает `ignore` без `pathContains` (лог);
  C# `Attribute()` не применяет `ignore` с пустым `PathContains`.
- ARCHITECTURE §3.2, USER_INSTRUCTIONS («Общие ядра VPN»).

# Тесты

`tools/tray-test.ps1` 80 → 89: `Test-LearnedRuleAllowed` (4 случая), предупреждение,
кнопка по умолчанию, отказ + возврат pending + балун. `tools/monitor-guard-test.ps1`
63 → 65: `Attribute` пропускает ignore без пути, Resolve-AppConfig не передаёт.
`tools/service-policy-test.ps1` 164 → 168: ignore без пути не в `LearnedSpecs` (лог),
ignore с путём и monitor без пути — переданы. `docs-test` 223 → 225.
