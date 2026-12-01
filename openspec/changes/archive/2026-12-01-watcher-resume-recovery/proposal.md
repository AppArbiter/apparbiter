## Why

После выхода Windows из сна/гибернации WMI-подписка `ManagementEventWatcher` — известная проблема: соединение с WMI рвётся, `EventArrived` перестаёт доставляться, при этом процесс монитора остаётся жив. Аудит v1.6 показал, что компенсации нет:

- `_watcher` создаётся однократно (`AppArbiter.ps1`, `ProcessGuard.Start`), обработчика `Stopped` нет;
- главный цикл — `while($true){ Start-Sleep 60 }`, без проверки здоровья подписки;
- `SystemEvents.PowerModeChanged` не используется;
- задача планировщика перезапускается только при завершении процесса (`RestartCount 3`), триггер — `AtLogOn`; после сна процесс жив, поэтому перезапуска нет;
- трей определяет «монитор работает» по мьютексу (`Test-MonitorRunning`), который после сна всё ещё удерживается.

Итог: тихий отказ основной функции — конфликты не пресекаются до ручного перезапуска или перелогина, а трей показывает «работает».

## What Changes

- `ProcessGuard.RestartWatcher()`: остановка и `Dispose` прежнего вотчера, пересборка WQL из текущих активных имён, повторный `Start()`.
- Обработчик `_watcher.Stopped` → лог + `RestartWatcher()`.
- `Microsoft.Win32.SystemEvents.PowerModeChanged`: на `Resume` — `RestartWatcher()` + `CheckInitialState()` (закрытие окна конфликта, возникшего пока подписка не работала).
- Watchdog: периодическая (60 с) защитная переподписка — страховка от тихой смерти подписки без события `Stopped` и без `PowerModeChanged` (например, при отключении/перезапуске WMI-сервиса).
- Версия 1.7.

## Impact

- Affected specs: process-conflict-guard (новое требование Subscription resilience).
- Affected code: `AppArbiter.ps1` (embedded C# `ProcessGuard`, главный цикл).
- Формат логов не меняется: новые строки идут через существующий `Log()` (`[arb]`), трей-парсер не затрагивается.
- Поведение `CheckInitialState` не меняется (он уже вызывается при каждом старте клиента).
