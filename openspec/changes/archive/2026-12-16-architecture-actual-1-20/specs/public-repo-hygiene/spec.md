## ADDED Requirements

### Requirement: Architecture document matches code

`docs/ARCHITECTURE.md` SHALL описывать фактическое поведение текущей версии: `schemaVersion` 2, актуальные вкладки редактора («Личное ПО»/«Рабочее ПО»/«Службы») и запуск его без `-WindowStyle Hidden` с `-STA`, фактические строки `monitor.log`/`stats.log`, стартовую проверку всех личных процессов, реализованные `customClients` и редактор, `macos-15-intel` в CI; устаревшие числа проверок и термины (`WScript.Shell.Popup`, дебаунс, `macos-latest`) отсутствуют.

#### Scenario: No stale architecture facts

- **WHEN** `docs-test` читает `docs/ARCHITECTURE.md`
- **THEN** в нём нет `schemaVersion": 1`, `WScript.Shell.Popup`, «дебаунс», «самый молодой», `macos-latest`, старых вкладок и чисел проверок; есть `schemaVersion: 2`, новые вкладки, `macos-15-intel`, реальные примеры логов и дефолт personal = Happ, FlClash, v2rayN

#### Scenario: Editor and ACL described as implemented

- **WHEN** проверяются разделы про редактор и ACL
- **THEN** описаны запуск с `-STA` без `-WindowStyle Hidden`, `editor.log` в `$DataDir`, пять защищённых скриптов, реализованные `customClients` и редактор
