# Почему

Находка 28 аудита (средняя). Редактор и установщик принимают `serviceStartup: "auto"`,
`Resolve-AppConfig` пробрасывает его в `ServicePolicies`, но `Invoke-ServicePolicySweep`
проверял только `manual`: значение `auto` не делало ничего (ни тип запуска, ни idle). При
этом документация обещала «разрешить автозапуск».

# Что меняется

- `Get-ServicePolicyTarget(Policy, CurrentType)` — чистое решение: `manual` → `Manual`
  (уже Manual — ничего), `auto` → `Automatic` (Automatic и AutomaticDelayed — ничего,
  Missing — ничего), прочее — ничего.
- `Invoke-ServicePolicySweep`: обрабатывает `manual` и `auto`, целевой тип из
  `Get-ServicePolicyTarget`, `Set-Service -StartupType $target`, лог
  `service-policy: <name> тип запуска <type> -> <target>`, антифлап и предупреждение —
  общие (текст «удержать тип «Вручную»/«Автоматически»»). Исправлена опечатка
  `$target:` → `${target}:` в строке ошибки.
- `SetIdlePolicy` по-прежнему получает только `manual` — служба с `auto` не гасится без
  клиента.
- ARCHITECTURE §3.4 (`serviceStartup`), USER_INSTRUCTIONS (вкладка «Службы»).

# Тесты

`tools/service-policy-test.ps1` 128 → 142: таблица `Get-ServicePolicyTarget` (manual/auto/
none × Manual/Automatic/AutomaticDelayed/Disabled/Missing), статика sweep (manual+auto,
`Get-ServicePolicyTarget`, `Set-Service` по `$target`) и `SetIdlePolicy` только для manual.
