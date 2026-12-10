## ADDED Requirements

### Requirement: Config editor menu entry

Меню трея SHALL содержать пункт запуска редактора конфигурации отдельным процессом; пункт «Открыть config.json» SHALL сохраняться.

#### Scenario: Open editor from tray
- **WHEN** пользователь выбирает «Настройки» → «Редактор конфигурации…»
- **THEN** запускается `AppArbiterConfig.ps1` отдельным процессом, трей продолжает работать

#### Scenario: Editor missing
- **WHEN** файл редактора отсутствует рядом с треем
- **THEN** трей сообщает об этом и не падает
