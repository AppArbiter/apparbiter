# Задачи

- [x] 1.1 `Get-ElevatedCommand`: start/stop/restart, `-ne $PID`, `-File*AppArbiter.ps1*`, ожидание мьютекса
- [x] 1.2 `Invoke-Elevated`: try/catch с MessageBox при отказе UAC
- [x] 1.3 `tools/tray-test.ps1` (16 проверок) + шаг в `docs.yml`; `docs-test` 214 → 216
- [x] 1.4 ARCHITECTURE (трей), USER_INSTRUCTIONS (UAC); OpenSpec ADDED «Elevated monitor helper excludes itself»
- [ ] 1.5 Живая проверка на Windows: «Перезапустить монитор» → через ≤ 15 с новая строка
      `AppArbiter … started` в `monitor.log`, процесс монитора жив; «Остановить» → мьютекс свободен
      (`Test-MonitorRunning` = false); отказ UAC → сообщение в окне
