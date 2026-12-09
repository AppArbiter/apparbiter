## ADDED Requirements

### Requirement: Double-click install entry point

Поставка SHALL содержать `Установить.cmd`, запускающий установщик по двойному клику с самостоятельным запросом прав администратора; запуск `AppArbiterSetup.ps1` из консоли SHALL оставаться работоспособным.

#### Scenario: Double click without elevation
- **WHEN** пользователь дважды кликает `Установить.cmd` без прав администратора
- **THEN** обёртка перезапускает себя с запросом UAC и после подтверждения запускает установщик из своей папки

#### Scenario: Run as administrator from context menu
- **WHEN** пользователь выбирает ПКМ → «Запуск от имени администратора»
- **THEN** обёртка сразу запускает установщик, без повторного запроса прав

#### Scenario: Missing script next to wrapper
- **WHEN** рядом с `Установить.cmd` нет `AppArbiterSetup.ps1`
- **THEN** обёртка сообщает, что архив нужно распаковать целиком, и не запускает ничего

#### Scenario: Elevation declined
- **WHEN** пользователь отказывает в запросе UAC
- **THEN** обёртка сообщает о возможности запуска через ПКМ и завершается без изменений в системе

### Requirement: Release archive

Релиз SHALL публиковать готовый к установке архив `AppArbiter-<версия>-win.zip` с поставочной раскладкой и контрольной суммой; автоархив «Source code» SHALL NOT считаться способом установки.

#### Scenario: Tagged release
- **WHEN** в репозиторий отправлен тег `v<версия>`
- **THEN** CI сверяет версию с `$AppVersion`, собирает архив и публикует его вместе с `.sha256` и инструкцией по распаковке

#### Scenario: Tag mismatch
- **WHEN** тег не совпадает с `$AppVersion` в `AppArbiter.ps1`
- **THEN** сборка релиза завершается ошибкой и ничего не публикуется

#### Scenario: Archive contents
- **WHEN** пользователь распаковывает архив релиза
- **THEN** внутри ровно поставочные файлы (скрипты, каталог клиентов, `Установить.cmd`, QUICKSTART, LICENSE и `docs/`), без `openspec/`, `tools/` и прочих файлов разработки
