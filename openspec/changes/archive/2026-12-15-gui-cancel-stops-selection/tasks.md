# Tasks

- [x] 1.1 `Select-ClientsGui` / `Select-ComponentsGui`: отмена → `@{ cancelled = $true }`
- [x] 1.2 `Test-GuiCancelled`; `Select-Clients` / `Select-Components` → `OperationCanceledException`
- [x] 1.3 Верхний `catch`: «Установка отменена.», код 0
- [x] 1.4 `tools/install-flow-test.ps1`: отмена/`$null`/выбор для обоих диалогов + статические проверки
- [x] 1.5 OpenSpec ADDED «GUI cancel stops selection»
- [ ] 1.6 Живая проверка на Windows: «Отмена» в окне выбора состава/клиентов → сообщение «Установка отменена.», консольного вопроса нет
