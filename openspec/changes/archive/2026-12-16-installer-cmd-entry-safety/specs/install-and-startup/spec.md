## ADDED Requirements

### Requirement: Installer batch entry handles quotes and missing PowerShell

`INSTALL.cmd` SHALL запускать установку из пути с апострофом (пути в `-Command` экранируются удвоением `'`), SHALL до `fltmc` проверять наличие `powershell` (`where powershell`) с понятным сообщением и кодом 1, а обёртки `Install-AppArbiter.ps1`/`Install-Tray.ps1` SHALL возвращать `$LASTEXITCODE` внутреннего установщика.

#### Scenario: Path with apostrophe

- **WHEN** `INSTALL.cmd` лежит в папке с `'` в пути (`C:\Users\O'Neil\AppArbiter`)
- **THEN** запуск от имени администратора и `Unblock-File` получают путь с удвоенным `''` и установка стартует

#### Scenario: PowerShell missing

- **WHEN** `where powershell` не находит PowerShell
- **THEN** выводится «PowerShell не найден. Установка невозможна.» и код возврата 1

#### Scenario: Wrapper propagates exit code

- **WHEN** внутренний установщик завершился с кодом 3
- **THEN** `Install-AppArbiter.ps1` / `Install-Tray.ps1` выходит с тем же кодом 3
