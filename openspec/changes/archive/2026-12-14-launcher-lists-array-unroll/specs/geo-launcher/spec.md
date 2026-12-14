## ADDED Requirements

### Requirement: Launcher lists stay arrays with a single match

Списки шага ярлыков SHALL быть массивами и при одном найденном элементе: результат функции SHALL оборачиваться в `@(...)`, чтобы PowerShell не разворачивал его в хеш-таблицу.

#### Scenario: Only one personal client is installed

- **WHEN** из личных клиентов найден только Happ, пользователь отметил ярлык личного VPN и указал хост
- **THEN** `appId` сторожа равен `happ` (не пустой), запись пишется с `guard: true` и проверкой хоста

#### Scenario: Only one regular launcher app is installed

- **WHEN** из обычных программ для ярлыков найдена одна
- **THEN** её id попадает в выбор шага, ярлык создаётся
