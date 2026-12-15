# Почему

Находка 54 аудита (низкая). При старте множества `seen*` пусты, а первый `Update-State`
выполняется до `Application.Run()` и сканирует последние 100 строк `monitor.log`: любая
строка `conflict:`/`service-policy:` за прошедшие дни давала балун «AppArbiter: конфликт»
при каждом входе. После `Count > 500 → Clear()` те же строки объявлялись повторно. Балун
показывал сырую строку лога с датой.

# Что меняется

- `TrayIcon.ps1`: чистая `Get-NewLogEvents($Lines, $Seen, $FirstPass)`; один `HashSet`
  `$script:seenLogEvents` + `$script:firstLogPass = $true`; первый проход только заполняет
  набор. Прунинг при >500 — `Clear()` + перезаполнение текущим хвостом (вместо простого
  `Clear()`). Балун конфликта — «жертва (PID N) — время».
- `Get-LogTail`: читает последние 64 КБ (Seek с конца), первая усечённая строка
  отбрасывается. `Get-MonitorTaskState`: кэш 15 с.
- ARCHITECTURE §4.4.

# Тесты

`tools/tray-test.ps1` 66 → 80: `Get-NewLogEvents` (первый проход → 0 и набор заполнен;
повтор → 0; новая строка конфликта → жертва/PID/время; служба → текст; без даты → Time пуст;
прочие строки не события); статика Update-State (firstLogPass, формат балуна, прунинг,
нет старых seen*), `Get-LogTail` (64 КБ + Seek), кэш `Get-MonitorTaskState`.
`docs-test` 222 → 223.
