## ADDED Requirements

### Requirement: Step titles and hints

Окно выбора клиентов SHALL показывать в заголовке «Шаг N из X» и SHALL отображать подсказки целиком, без обрезки.

#### Scenario: Personal group window

- **WHEN** пользователь открывает шаг выбора клиентов личной группы
- **THEN** в заголовке окна есть «Шаг 2 из 4», а текст про «не тестировался» и про добавление своего клиента виден полностью

### Requirement: Launcher list from catalog

Шаг ярлыков SHALL предлагать всех клиентов каталога, у которых найден исполняемый файл, и SHALL сохранять прежний список из трёх рабочих приложений, если поиск ничего не нашёл.

#### Scenario: Installed VPN client

- **WHEN** в системе установлен Happ, а каталог содержит `happ`
- **THEN** шаг ярлыков показывает Happ и позволяет создать для него ярлык

### Requirement: Fields follow check method

Поля проверки хоста SHALL зависеть от способа: для `tcp` — хост и порт, для `ping` — только хост, для `http` — только URL; хост и порт для `http` SHALL извлекаться из URL.

#### Scenario: HTTP check

- **WHEN** в конструкторе выбран способ «HTTP 200» и указан `https://corp.local/health`
- **THEN** поле хоста и порта недоступны, а в запись попадают `host=corp.local`, `port=443`, `url=https://corp.local/health`

#### Scenario: Ping has no port

- **WHEN** выбран способ «ping»
- **THEN** поле порта неактивно
