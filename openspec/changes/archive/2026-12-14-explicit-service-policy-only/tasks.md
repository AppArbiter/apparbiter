# Задачи

- [x] 1.1 `Set-Program`: удалён авто-`serviceStartup = 'manual'`
- [x] 1.2 `Set-ClientServicePolicy`: `none` убирает пустой override и не создаёт новый
- [x] 1.3 `tools/config-editor-test.ps1` 157 → 166 (живой Set-Program, политика, none)
- [x] 1.4 Спека `service-sync` ADDED, `docs/ARCHITECTURE.md`
- [ ] 1.5 Живая проверка на Windows: изменить название Happ → в `config.json` нет
      `serviceStartup`; `Get-Service HappService` StartType не меняется
