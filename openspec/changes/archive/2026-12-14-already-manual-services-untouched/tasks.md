# Задачи

- [x] 1.1 `Apply-ServiceStartup`: Manual — skip до Set-Service, без Stop-Service и original
- [x] 1.2 Update: уже-Manual без политики не пишет original='Manual'
- [x] 1.3 Тексты согласия (GUI-легенда, консоль)
- [x] 1.4 `service-policy-test.ps1` 97 → 116; `docs-test` 175 → 177
- [x] 1.5 Спека ADDED «Already-manual services keep type and are not stopped»; ARCHITECTURE, USER_INSTRUCTIONS
- [ ] 1.6 Живая проверка на Windows: клиент со службой уже Manual → установка не останавливает
      её и не пишет в serviceStartupOriginal; Automatic переводится как раньше
