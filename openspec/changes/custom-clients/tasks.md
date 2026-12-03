## 1. Слой customClients

- [x] 1.1 `AppArbiter.ps1` `Resolve-AppConfig`: слияние каталог → customClients, валидация id/match, лог пропусков
- [x] 1.2 `TrayIcon.ps1` `Get-ActiveProcessNames`: тот же словарь + clientOverrides
- [x] 1.3 AST-харнесс: активация custom, коллизия id, невалидная запись, отсутствие ключа, override в трее
- [ ] 1.4 `tools/check-ps.ps1` — 0 находок; BOM/CRLF всех `.ps1`

## 2. Версия и документы

- [x] 2.1 Bump 1.9.1 → 1.10.0 в трёх `.ps1` и в README/USER_INSTRUCTIONS/ARCHITECTURE/QUICKSTART
- [x] 2.2 `CHANGELOG.md`: секция 1.10.0
- [x] 2.3 `docs/ARCHITECTURE.md` §3.5: порядок наложения и формат customClients
- [x] 2.4 `USER_INSTRUCTIONS.md`: как добавить свою программу правкой конфига (до появления редактора)

## 3. Проверка на Windows (пользователь)

- [ ] 3.1 Добавить свою программу в customClients, убедиться в наблюдении и конфликте
- [ ] 3.2 Коллизия id и невалидная запись — пропуск с логом, монитор работает
- [ ] 3.3 Update сохраняет customClients
