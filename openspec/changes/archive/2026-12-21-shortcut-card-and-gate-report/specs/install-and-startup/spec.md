## MODIFIED Requirements

### Requirement: Fields follow check method

Поля проверки хоста SHALL зависеть от способа: для `tcp` — хост и порт, для `ping` — только хост, для `http` — только URL; хост и порт для `http` SHALL извлекаться из URL. Подпись способа `http` SHALL быть «HTTP-ответ 2xx/3xx» в GUI-списке, консольном запросе и тексте помощи; формулировки «HTTP 200» и «ждёт код 200» SHALL NOT использоваться.

#### Scenario: HTTP check

- **WHEN** выбран способ «HTTP-ответ 2xx/3xx» и указан `https://corp.local/health`
- **THEN** поле хоста и порта недоступны, а в запись попадают `host=corp.local`, `port=443`, `url=https://corp.local/health`

#### Scenario: Ping has no port

- **WHEN** выбран способ «ping»
- **THEN** поле порта неактивно

#### Scenario: Method labels

- **WHEN** показывается GUI-список способов, консольный запрос «Способ проверки» или текст помощи шага сторожа
- **THEN** способ `http` подписан «HTTP-ответ 2xx/3xx» (в списке — с пояснением про редиректы), и ни в одной из подписей нет «HTTP 200» / «ждёт код 200»
