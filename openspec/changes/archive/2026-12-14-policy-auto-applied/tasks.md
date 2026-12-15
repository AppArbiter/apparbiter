# Задачи

- [x] 1.1 `Get-ServicePolicyTarget` (чистая таблица решений)
- [x] 1.2 `Invoke-ServicePolicySweep`: manual и auto, лог, антифлап, `${target}` в ошибке
- [x] 1.3 `tools/service-policy-test.ps1` 128 → 142; `docs-test` 196 → 198
- [x] 1.4 ARCHITECTURE §3.4, USER_INSTRUCTIONS; OpenSpec MODIFIED «Service startup type policy»
- [ ] 1.5 Живая проверка на Windows: служба с `serviceStartup: "auto"` в «Вручную» → монитор
      возвращает «Автоматически» (строка в `monitor.log`); с «Автоматически» — не трогает;
      без клиента не останавливает
