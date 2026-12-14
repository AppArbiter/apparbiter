# Задачи

- [x] 1.1 `OnProcessStart`: рабочий старт при работающем личном -> `KillNewcomer`
- [x] 1.2 `PersonalRunning()`: личные процессы, кроме learned-ignore
- [x] 1.3 `KillNewcomer`: taskkill-дерево, лог `[newcomer]`, stats, окно
- [x] 1.4 Окно конфликта: правило приоритета вместо «перезапустите рабочий клиент»
- [x] 1.5 `ServiceManager`: startup grace через `_startedAt` (только наблюдение)
- [x] 1.6 Убран `Thread.Sleep(_graceSec)` из остановки службы (стоп через `StopDelay`)
- [x] 1.7 `tools/monitor-guard-test.ps1`: 15 проверок по исходнику
- [x] 1.8 Спеки и доки: process-conflict-guard, service-sync, ARCHITECTURE §3.2/3.3, USER_INSTRUCTIONS
- [ ] 1.9 Живая проверка на Windows: Happ открыт -> запуск NGate -> закрыт NGate; закрытие Happ -> happd исчезает через ~2 с
