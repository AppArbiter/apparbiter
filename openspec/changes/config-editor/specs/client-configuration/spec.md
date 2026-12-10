## ADDED Requirements

### Requirement: Config editor process

Конфигурация SHALL редактироваться отдельным процессом `AppArbiterConfig.ps1` с графическим интерфейсом; сбой редактора SHALL NOT затрагить трей и монитор. Сбой запуска графического интерфейса SHALL записываться в `editor.log` в папке данных и показываться окном с текстом ошибки. Каталог клиентов SHALL оставаться read-only.

#### Scenario: Edit catalog client
- **WHEN** пользователь меняет имена процессов или службу каталожного клиента
- **THEN** правка сохраняется в `clientOverrides`, а `clients.catalog.json` не изменяется

#### Scenario: Add own program
- **WHEN** пользователь добавляет свою программу
- **THEN** запись сохраняется в `customClients` с проверкой id и наличием имён процессов, и программа становится доступной для наблюдения и выбора группы

#### Scenario: Remove own program
- **WHEN** пользователь удаляет свою программу
- **THEN** запись исчезает из `customClients`, а ссылки на неё в `activeClients` и `groups[].members` удаляются вместе с ней

#### Scenario: Editor startup failure logged
- **WHEN** графический интерфейс редактора не смог запуститься (исключение до показа окна)
- **THEN** текст ошибки пишется в `editor.log` и показывается окном, процесс завершается с ненулевым кодом

### Requirement: Config validation command

Проверка конфигурации SHALL быть доступна без графического интерфейса и SHALL сообщать о нарушении связей между ключами; результат SHALL выражаться кодом возврата.

#### Scenario: Valid config
- **WHEN** запущен `AppArbiterConfig.ps1 -Validate` и конфигурация корректна
- **THEN** выводится отчёт без ошибок и код возврата равен 0

#### Scenario: Group member not observed
- **WHEN** в `groups[].members` указан id, отсутствующий в `activeClients`
- **THEN** валидатор сообщает об ошибке с указанием id и группы, код возврата равен 1

#### Scenario: Service listed as group member
- **WHEN** имя службы указано членом группы
- **THEN** валидатор сообщает, что службами управляет только ServiceManager, код возврата равен 1

#### Scenario: Broken JSON
- **WHEN** `config.json` не разбирается как JSON
- **THEN** валидатор сообщает текст ошибки разбора и код возврата равен 1

### Requirement: Atomic config write

Сохранение конфигурации SHALL быть атомарным и SHALL оставлять резервную копию предыдущего содержимого.

#### Scenario: Save with backup
- **WHEN** редактор сохраняет изменения
- **THEN** предыдущий `config.json` копируется в `config.json.bak`, а новый пишется во временный файл и переносится на место одной операцией

#### Scenario: Save blocked by validation
- **WHEN** валидатор нашёл ошибки
- **THEN** файл не перезаписывается, а пользователю показан список ошибок

#### Scenario: Interaction does not rebuild lists inside the event

- **WHEN** пользователь переключает галочку программы или группы
- **THEN** списки перестраиваются после завершения обработчика (отложенно), процесс редактора не падает, исключение обработчика попадает в `editor.log`

#### Scenario: Empty ids cleaned on load

- **WHEN** в `activeClients` или `members` есть пустые или вложенные пустые значения
- **THEN** редактор вычищает их при загрузке, пишет в `editor.log` «пустые id вычищены=True» и позволяет сохранить конфиг
