## ADDED Requirements

### Requirement: Feedback docs stay in sync

Руководства SHALL описывать фактическое меню трея («Открыть папку программы», «Открыть QUICKSTART.md»), разделы «Статус приложений», автора и MIT в «О программе», копирование `QUICKSTART.md`/`docs/` в папку программы и поведение поля страны Конструктора ярлыков; `clients.catalog.json` SHALL помечать `happd` как `serviceOnly`, а `docs-test` SHALL проверять это соответствие.

#### Scenario: Docs match UI and catalog

- **WHEN** запущен `docs-test`
- **THEN** проверяются новые пункты меню, разделы статуса, автор/MIT, блок документации в QUICKSTART, копирование документации установщиком и `serviceOnly` для `happd`
