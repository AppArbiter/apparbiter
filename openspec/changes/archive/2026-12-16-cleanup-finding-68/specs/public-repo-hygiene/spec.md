## ADDED Requirements

### Requirement: Catalog matches reference table

`clients.catalog.json` и `docs/VPN_CLIENT_CATALOG.md` SHALL быть согласованы: `confidence` соответствует маркеру таблицы (`⚠️` → `varies`, `🟡` → `check`, только `✅` → `verified`), служба AmneziaVPN указана как `AmneziaVPN-service`.

#### Scenario: Confidence matches markers

- **WHEN** сверяются `clients.catalog.json` и таблица `docs/VPN_CLIENT_CATALOG.md`
- **THEN** `Hiddify` (✅/⚠️) имеет `varies`, остальные строки соответствуют своим маркерам

#### Scenario: AmneziaVPN service name

- **WHEN** читается строка AmneziaVPN
- **THEN** служба указана как `AmneziaVPN-service`
