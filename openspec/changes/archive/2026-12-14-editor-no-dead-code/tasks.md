# Задачи

- [x] 1.1 Удалены `Show-ClientDialog`, `Set-ClientEdit`, `Set-ClientActive`, `Remove-FromGroups`,
      `Remove-CustomClient`, `Reset-Override`
- [x] 1.2 `Remove-Program`: убирает id из `activeClients` до `Sync-ActiveClients`
- [x] 1.3 `tools/config-editor-test.ps1` 232 → 243 (живые пути + статика отсутствия мёртвых функций)
- [x] 1.4 ARCHITECTURE §6.3 (таблица), OpenSpec ADDED «Editor uses live program-card paths only»
- [ ] 1.5 Живая проверка на Windows: открыть редактор — «Программы», «Группы», карточка работают
      (используемые функции — живые; удалённых не вызывают)
