# Why

После случая с Happ (`happd`) нужно общее правило: ни один процесс Windows-службы
не должен убиваться монитором как конфликтующий личный/рабочий процесс. Убийство
процесса службы SCM воспринимает как сбой и при recovery перезапускает службу —
возникает цикл «конфликт → taskkill → рестарт через минуту → статистика/ошибка».
Точечный `serviceOnly` у `happd` закрывал только один клиент.

# What Changes

- `ProcessGuard` в `AppArbiter.ps1`: `IsServiceSession(pid)` (SessionId == 0),
  пропуск процессов служб в `OnProcessStart`/`HandlePersonal`/`KillNewcomer`/
  `KillAndWarn`/`KillFirstAmbiguous`/`CheckInitialState`; `PersonalRunning`/
  `WorkRunning`/`IsRunning` не считают их запущенными GUI; лог `service-process: пропуск`.
- `clients.catalog.json` + fallback: `ivpn-service` → `serviceOnly: true` (6 матчеров).
- Документация, спеки и тесты; поведение конфликтов GUI и `ServiceManager` сохранено.
