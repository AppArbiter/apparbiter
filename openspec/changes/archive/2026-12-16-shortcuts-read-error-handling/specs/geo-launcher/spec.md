## ADDED Requirements

### Requirement: Shortcut builder reports read errors

Конструктор ярлыков SHALL перехватывать ошибки чтения и разбора `launchers.json`: `Read-Launchers` при битом или пустом JSON SHALL бросать управляемую ошибку с упоминанием `launchers.json`; старт GUI SHALL показывать MessageBox «Не удалось прочитать launchers.json: …», писать строку в `shortcuts.log` и выходить с кодом 1; `-Validate` при ошибке чтения SHALL писать в stderr и выходить с кодом 1. Необработанные ошибки SHALL ловиться `trap`.

#### Scenario: Broken JSON is a controlled error

- **WHEN** `Read-Launchers` читает файл с битым или пустым JSON
- **THEN** бросается управляемая ошибка с упоминанием `launchers.json`, а не сырое исключение `ConvertFrom-Json`

#### Scenario: GUI startup reports the read error

- **WHEN** пользователь запускает конструктор, а `launchers.json` битый
- **THEN** показывается MessageBox «Не удалось прочитать launchers.json: …», в `shortcuts.log` есть строка, выход с кодом 1

#### Scenario: Validate reports the read error

- **WHEN** конструктор запущен с `-Validate` и файл не читается
- **THEN** сообщение пишется в stderr, строка — в `shortcuts.log`, код выхода 1

#### Scenario: Unhandled error falls back to trap

- **WHEN** возникает необработанная ошибка вне основного `try`
- **THEN** `trap` пишет строку в `shortcuts.log`, пытается показать MessageBox и выходит с кодом 1

#### Scenario: Record without id is visibly marked

- **WHEN** в `launchers.json` есть запись без `id`
- **THEN** в списке конструктора она показывается как «… (без id)» и не удаляется
