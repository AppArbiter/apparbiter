# Почему

Находка 32 аудита (средняя). Install передавал в `Apply-ServiceStartup` все найденные
службы, включая уже стоящие «Вручную»: `Set-Service` для них — no-op, но
`$original[svc] = $s.start` писал `Manual` как «исходный», а работающая служба без
запущенного GUI останавливалась — без согласия (легенда окна помечает её «не
затрагивается»). Update такие службы фильтрует и записывает политику без остановки.
Ещё и Update для уже-Manual без политики писал `serviceStartupOriginal = 'Manual'`.

# Что меняется

- `Apply-ServiceStartup`: ветка `start -eq 'Manual'` до `Set-Service` — `continue`
  (id → `manual`, `Show-Info` «уже „Вручную": тип не меняется, будет управляться без GUI»,
  без `Stop-Service`, без записи в `original`).
- Install по-прежнему передаёт весь список `Get-ClientServices`, получает `manual` для
  всех (политика `manual` пишется и для уже-Manual) и `original` только для переведённых.
- Update: ветка «уже Manual без политики» больше не пишет `$recOrig[svc] = 'Manual'`.
- Тексты согласия: в легенде окна «Серые — уже „Вручную": тип не меняется, будут
  управляться без GUI»; консоль — дополнительная строка.
- ARCHITECTURE §6.1, USER_INSTRUCTIONS §«Тип запуска службы клиента».

# Тесты

`tools/service-policy-test.ps1` 97 → 116: Manual → ни `Set-Service`, ни `Stop-Service`,
`original` пуст, id в `manual`; Automatic → `Set-Service Manual`, `original=Automatic`,
остановка только без GUI; с GUI — без остановки; Install vs Update — одинаковый
`original`; статические проверки `Apply-ServiceStartup`, Update, текстов согласия.
