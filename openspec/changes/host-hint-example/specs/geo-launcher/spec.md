## MODIFIED Requirements

### Requirement: Shortcut builder host input

Карточка SHALL принимать адрес в одном поле «Хост или URL» с примером `mob22.example.com`; отдельного поля «URL для HTTP 200» SHALL NOT быть. Поле «Порт» остаётся отдельным: `tcp` — 1..65535 (по умолчанию 443), `ping` — неактивно, `http` — только если во введённом адресе порта нет. Разбор SHALL выполнять чистая функция `Resolve-HostInput` (tcp/ping — имя или IP; http — URL, голый хост или `хост:порт/путь`). Ошибка SHALL показываться в карточке и SHALL NOT допускать сохранение.

#### Scenario: Bare host with TCP

- **WHEN** способ `tcp`, поле `mob22.example.com`, порт 443
- **THEN** `host = mob22.example.com`, `port = 443`, `url` пуст

#### Scenario: Bare host with HTTP

- **WHEN** способ `http`, поле `mob22.example.com`, порт 8443
- **THEN** `url = http://mob22.example.com:8443/`, `host = mob22.example.com`, `port = 8443`

#### Scenario: Full URL with HTTP

- **WHEN** способ `http`, поле `https://mob22.example.com/health`
- **THEN** `url` — как введено, `host = mob22.example.com`, `port = 443`

#### Scenario: Host with port and path without scheme

- **WHEN** способ `http`, поле `mob22.example.com:8080/health`
- **THEN** `url = http://mob22.example.com:8080/health`, `port = 8080`

#### Scenario: Scheme rejected for TCP

- **WHEN** способ `tcp`, поле `https://mob22.example.com`
- **THEN** ошибка с просьбой указать только имя или IP, запись не сохраняется

#### Scenario: Ping ignores port

- **WHEN** выбран способ `ping`
- **THEN** поле порта неактивно, в запись пишется только хост
