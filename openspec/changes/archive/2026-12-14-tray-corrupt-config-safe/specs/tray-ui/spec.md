## ADDED Requirements

### Requirement: Corrupt config is never overwritten by tray

Трей SHALL различать отсутствие `config.json` (пустой объект, файл можно создать) и ошибку разбора (`$null` + строка в `tray.log`). При `$null` трей SHALL NOT записывать `config.json`: `Set-ConfigGrace` показывает MessageBox «config.json не разобран…»; `Resolve-PendingDecision` не сохраняет правило, возвращает `pending-decision.json`, пауза 30 с. Запись SHALL идти только через `Save-RawConfig`: `.tmp` → `File.Replace(tmp, config.json, config.json.bak)` (или `Move-Item`, если файла нет).

#### Scenario: Missing file is creatable

- **WHEN** `config.json` отсутствует
- **THEN** `Get-RawConfig` возвращает объект с `StartupGraceSec=10`, `Save-RawConfig` создаёт файл

#### Scenario: Broken JSON is not overwritten

- **WHEN** `config.json` не разбирается как JSON
- **THEN** `Get-RawConfig` возвращает `$null` и пишет в `tray.log`; `Save-RawConfig $null` возвращает `$false`, файл не изменён (байты те же)

#### Scenario: Valid save keeps everything

- **WHEN** валидный конфиг изменён (`startupGraceSec=20`) и сохранён
- **THEN** все ключи (включая `customClients`, `groups`, неизвестные) на месте; создан `config.json.bak` с прежним содержимым; `.tmp` не остался

#### Scenario: Broken config blocks grace save

- **WHEN** пользователь меняет grace, а `config.json` битый
- **THEN** MessageBox «config.json не разобран», файл не тронут

#### Scenario: Broken config blocks learned rule

- **WHEN** пользователь отвечает на вопрос о неоднозначном ядре, а `config.json` битый
- **THEN** правило не сохраняется, `pending-decision.json` возвращается, пауза 30 с
