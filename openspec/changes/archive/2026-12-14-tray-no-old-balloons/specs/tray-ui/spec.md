## ADDED Requirements

### Requirement: Tray announces only fresh log events

Трей SHALL показывать балуны только по новым строкам `monitor.log`: первый проход Update-State (`$script:firstLogPass`) только запоминает строки без балунов; разбор и дедупликацию делает `Get-NewLogEvents($Lines, $Seen, $FirstPass)` с одним `HashSet` (`seenLogEvents`). При >500 записей набор SHALL сжиматься до текущего хвоста, а не очищаться. Балун конфликта SHALL показывать жертву, PID и время, не сырую строку. `Get-LogTail` SHALL читать последние 64 КБ, `Get-MonitorTaskState` — кэш 15 с.

#### Scenario: Startup does not replay old conflicts

- **WHEN** в `monitor.log` есть строки `conflict:` за прошлые дни, трей стартует
- **THEN** первый проход заполняет `seenLogEvents` без единого балуна; повторный проход по тем же строкам — 0 событий

#### Scenario: Fresh conflict is announced with victim and time

- **WHEN** в хвосте лога появилась новая строка `conflict: victim='xray' (pid=777)`
- **THEN** `Get-NewLogEvents` возвращает событие `Kind=conflict`, `Victim=xray`, `Pid=777`, `Time=...`; балун — «xray (PID 777) — 2026-12-15 09:00:01»

#### Scenario: Fresh service-policy line is announced

- **WHEN** появилась новая строка `service-policy: HappService остановлена …`
- **THEN** событие `Kind=service` с текстом после `service-policy:`

#### Scenario: Set pruning does not re-announce

- **WHEN** набор `seenLogEvents` превысил 500 записей
- **THEN** он сжимается до текущего хвоста лога; строки, уже показанные, не всплывают повторно

#### Scenario: Log tail read is capped

- **WHEN** `monitor.log` больше 64 КБ
- **THEN** `Get-LogTail` читает только последние 64 КБ (Seek с конца), первая усечённая строка отбрасывается
