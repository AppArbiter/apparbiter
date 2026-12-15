# Задачи

- [x] 1.1 `Get-ServiceList`; `customClients` читает `services` (fallback `service`)
- [x] 1.2 Основной цикл: службы каталога/custom/override через `Get-ServiceList`; пустые отброшены
- [x] 1.3 `tools/service-policy-test.ps1` 142 → 151; `docs-test` 198 → 200
- [x] 1.4 ARCHITECTURE §3.1/§3.3/§3.4, USER_INSTRUCTIONS; OpenSpec ADDED «Monitor reads services list of custom clients»
- [ ] 1.5 Живая проверка на Windows: своя программа с `services: ["MyVpnSvc","MyVpnHelper"]`
      → обе службы в `monitor.log` (`service rule: myvpn -> ...`), политика manual/auto применяется
