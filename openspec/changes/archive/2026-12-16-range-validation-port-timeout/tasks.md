# Tasks

- [x] 1.1 `ConvertTo-RangeInt`; `Read-Launchers`: port 1..65535, timeoutSec 1..30, нечисловое значение не роняет чтение, лог
- [x] 1.2 `Show-EntryCard`: clamp порта перед `NumericUpDown.Value`
- [x] 1.3 `Test-LaunchersFile`: ошибки `host.port` и `host.timeoutSec` вне диапазонов
- [x] 1.4 `tools/launcher-guard-test.ps1` 127 → 133; `install-flow-test` 86 → 89
- [x] 1.5 Документация; OpenSpec ADDED «Launcher port and timeout ranges»
- [ ] 1.6 Живая проверка на Windows: запись с `timeoutSec = 2` после «Изменить…» остаётся 2; порт 70000 не роняет карточку
