# Задачи

- [x] 1.1 Ссылки и контакты в README, USER_INSTRUCTIONS, QUICKSTART (Windows, macOS), TESTING-macOS
- [x] 1.2 Пункт трея «О программе» с пояснением и тремя ссылками
- [x] 1.3 `docs/AGENT-GUIDE.md` и включение в поставку
- [x] 1.4 `tools/docs-test.ps1` (40 проверок)
- [ ] 1.5 Живая проверка: пункт «О программе» на Windows и переход по ссылкам

## 2. Машиночитаемый интерфейс для агентов

- [x] 2.1 `-Action Status -Json` (задача, компоненты, процессы, службы, ярлыки, логи)
- [x] 2.2 `-Action Validate [-Json]`: config.json через валидатор, launchers.json локально, код выхода 0/1
- [x] 2.3 `docs/agent-manifest.json` (платформы, команды, параметры, коды выхода, `unknown`)
- [x] 2.4 Указатель в AGENTS.md на AGENT-GUIDE
- [x] 2.5 AGENT-GUIDE в стиле STE-80 (правила применены вручную: линтер проверяет только английский)
- [x] 2.6 docs-test: 77 проверок, включая разбор манифеста
- [ ] 2.7 Живая проверка JSON-вывода на Windows

## 3. Защита от дрейфа версий (1.19.1)

- [x] 3.1 Убраны устаревшие номера: SECURITY.md, шаблон issue, USER_INSTRUCTIONS, README, ARCHITECTURE, TESTING-macOS
- [x] 3.2 docs-test: сверка заголовков с `$AppVersion` и `G_VERSION`, имена архивов, скан старых `macos-N.M`
- [x] 3.3 CI `docs.yml`: docs-test + check-ps + check-sh на каждый push и pull request
- [ ] 3.4 Живой прогон задания «Документация и версии» на GitHub

