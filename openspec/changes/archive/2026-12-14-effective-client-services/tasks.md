# Задачи

- [x] 1.1 `Get-ClientServices`: catalog → customClients → clientOverrides; `-IncludeMissing`; `$cfg` по умолчанию
- [x] 1.2 Install/Update: эффективный список (Update передаёт `$cfg0`)
- [x] 1.3 `Get-StatusReport` и `Invoke-Status`: `Get-ClientServices ... -IncludeMissing`
- [x] 1.4 `tools/service-policy-test.ps1` 78 → 97 (включая сверку с `Resolve-AppConfig`)
- [x] 1.5 Спека ADDED «Effective client services in installer and Status»; ARCHITECTURE §6.1; docs-test
- [ ] 1.6 Живая проверка на Windows: override.services для happ → окно согласия и `Status` показывают OtherSvc
