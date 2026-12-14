# Задачи

- [x] 1.1 `Invoke-Install`: безусловный `Assert-Admin 'Install'` до диалогов; старый условный вызов удалён;
      комментарий «Без сторожа админ не нужен» заменён
- [x] 1.2 `Invoke-Update`: безусловный `Assert-Admin 'Update'` до остановки монитора и копирования
- [x] 1.3 `tools/install-flow-test.ps1`: ожидание админ-прав для «только Gate» + 8 статических проверок порядка
- [x] 1.4 Документация: `USER_INSTRUCTIONS.md`, `docs/QUICKSTART.md`, чек-лист `docs/ARCHITECTURE.md`; `docs-test`
- [x] 1.5 Спека `install-and-startup`: MODIFIED «Component selection», «Component-aware update»; дельта заархивирована
- [ ] 1.6 Живая проверка на Windows: запуск `-Action Install -Components launcher` и `-Action Update` без админа
      (ранний отказ, файлы не тронуты); от админа — установка проходит
