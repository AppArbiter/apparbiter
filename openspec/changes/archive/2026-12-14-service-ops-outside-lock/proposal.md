# Почему

Находка 27 аудита (средняя). (1) `PollLoop` держал `lock (_lock)` на всей итерации,
включая `ControlService` с `WaitForStatus` до 15 с (исторический `Thread.Sleep(_graceSec)`
уже убран); `ReconcileIdle` тоже держал блокировку во время `sc.Stop()`/`WaitForStatus` —
одна операция службы замораживала ReconcileIdle, watchdog-цикл (ACL, policy-sweep) и
остальные правила. (2) `startupGraceSec` в `ReconcileIdle` использовался как окно после
последнего перехода (`LastChangeTime`) — то есть как пауза перед остановкой, хотя по
документации это только пауза после старта монитора.

# Что меняется

- `PollLoop`: под `lock (_lock)` только решения (и `kept`), действия копятся в
  `toStart`/`toStop`; `ControlService` вызывается после выхода из блокировки.
- `ReconcileIdle`: под `lock` собираются кандидаты, остановка — вне блокировки, с
  повторной проверкой `IsProcessRunning`/`AnyOwnerRunning`; `ServiceMissing` пишется под
  `lock` только при исключении.
- `ReconcileIdle`: стартовый grace считается от `_startedAt` (`inStartupGrace`), окно после
  перехода — `_stopDelaySec` (2 с); `_graceSec` в idle-пути больше не используется.
- ARCHITECTURE §3.3 (политика manual, блокировка).

# Тесты

`tools/monitor-guard-test.ps1` 40 → 54: `PollLoop` — в `lock` нет `ControlService(`/
`WaitForStatus`, решения в `toStart`/`toStop`, `ControlService` после `lock`, лог
`kept by another owner`; `ReconcileIdle` — в `lock` нет `sc.Stop()`/`WaitForStatus`,
кандидаты под `lock`, остановка вне, стартовый grace от `_startedAt`, окно
`_stopDelaySec`, повторная проверка.
