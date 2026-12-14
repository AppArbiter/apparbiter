## ADDED Requirements

### Requirement: Host check over HTTP

HTTP-проверка хоста SHALL следовать редиректам (до 5 переходов: Windows — `AllowAutoRedirect`, macOS — `curl -L --max-redirs 5 -4`). Хост SHALL считаться доступным при коде 2xx/3xx; при ожидании `down` (сторож личного VPN) доступным SHALL считаться любой полученный HTTP-ответ (4xx/5xx тоже), недоступным — только отсутствие ответа. Семантика SHALL быть одинаковой на Windows и macOS.

#### Scenario: Redirect followed

- **WHEN** URL отвечает `302` на страницу с `200`
- **THEN** проверка следует по редиректу (до 5 переходов) и хост считается доступным

#### Scenario: Guard treats error answer as alive

- **WHEN** `expect = down` (сторож) и URL отвечает `401`, `403` или `5xx`
- **THEN** хост считается доступным (жив), проверка сторожа не проходит и срабатывает `onFail` (при `block` — запрет запуска)

#### Scenario: Up check requires success answer

- **WHEN** `expect = up` и URL отвечает `403` (или `5xx`)
- **THEN** хост считается недоступным

#### Scenario: No answer

- **WHEN** соединение отклонено или таймаут (код `000`)
- **THEN** хост считается недоступным при любом ожидании

#### Scenario: Platform parity

- **WHEN** одинаковый URL и ожидание проверяются на Windows и macOS
- **THEN** вердикт одинаковый (паритетные тесты в обоих харнессах)
