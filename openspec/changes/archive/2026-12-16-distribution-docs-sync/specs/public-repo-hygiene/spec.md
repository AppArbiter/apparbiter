## ADDED Requirements

### Requirement: Distribution layout and docs stay in sync

`README.md` SHALL перечислять точный состав архивов, совпадающий с `LAYOUT` (18 файлов) и `MACOS_LAYOUT` (10 файлов); `docs/agent-manifest.json` SHALL локализоваться при сборке так, чтобы все пути `docs` существовали внутри архива; `AGENTS.md` SHALL перечислять все корневые `.ps1`; `CHANGELOG.md` не содержит заглушек «(опишите изменение)»; macOS-документы и шаблон issue SHALL не ссылаться на отсутствующие в архиве пути.

#### Scenario: README composition matches builder

- **WHEN** `docs-test` сравнивает перечни состава архивов в `README.md` с `LAYOUT` и `MACOS_LAYOUT`
- **THEN** множества имён совпадают (18 и 10 файлов)

#### Scenario: Agent-facing docs have no dead paths

- **WHEN** проверяются AGENTS, macOS-руководства и шаблон issue
- **THEN** AGENTS перечисляет все корневые `.ps1`, `macos/USER_INSTRUCTIONS.md` не содержит команд из отсутствующего `macos/tests/`, пример Gate — `host=tcp:…`, а версия macOS берётся через `grep G_VERSION`

#### Scenario: Manifest paths exist in archives

- **WHEN** собираются zip и tar.gz
- **THEN** `localize_manifest` приводит `docs` манифеста к раскладке архива, `build-dist-test.py` подтверждает существование каждого пути
