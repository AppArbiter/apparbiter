# Почему

Находка 07 аудита (высокая). Редактор пишет `customClients[].services` (массив), а
`Resolve-AppConfig` читал только `cc.service` — службы своих программ не попадали ни в
`ServiceApps`/`ServiceNames`, ни в политику `serviceStartup`. Фича 1.13.0 «N служб у своей
программы» в мониторе не работала; установщик и валидатор её видели.

# Что меняется

- `Get-ServiceList($Obj)` в `AppArbiter.ps1`: `services` (массив, пустые отбрасываются) →
  откат к `service`; явный `services: []` — служб нет. Применён к каталогу, `customClients`
  и `clientOverrides.<id>`.
- `customClients`: читаются `services` (и `service` как fallback); внутренний объект
  получает `services` только когда список непуст.
- `clientOverrides`: если есть `services` или `service` — список заменяется через
  `Get-ServiceList` (явный пустой список очищает службы и у каталожного клиента).
- ARCHITECTURE §3.1/§3.3/§3.4 (формат `customClients`, таблица конфига, `ServiceManager`),
  USER_INSTRUCTIONS (пример `customClients` → `services`).

# Тесты

`tools/service-policy-test.ps1` 142 → 151: custom `services[]` (обе службы, GUI в парах,
клиент наблюдается), legacy `service`, `override.services` заменяет список, `services: []`
(служб нет, клиент наблюдается), пустые значения отброшены, политика `manual` на службе
своей программы, `override.services = []` у каталожного клиента убирает службу.
