## ADDED Requirements

### Requirement: Distribution builder refuses dangerous output paths

Сборщик дистрибутива `tools/build-dist.py` SHALL отказывать для опасных `--out`/`--macos-out`: корень ФС, домашний каталог и его предки, репозиторий, путь внутри репозитория или его предок, точка монтирования. Существующий каталог SHALL пересоздаваться только при маркере `.apparbiter-dist` (или `--force`). Сборка SHALL идти во временный соседний каталог с атомарной заменой после успеха; при сбое прежний каталог не трогается, временный удаляется.

#### Scenario: Reject repository and ancestors

- **WHEN** `build-dist.py` запущен с `--out .` (репозиторий), путём внутри репозитория или его предком
- **THEN** сборщик отказывает с ненулевым кодом, файлы репозитория не изменяются

#### Scenario: Reject foreign existing directory

- **WHEN** `--out` или `--macos-out` указывает на существующий каталог без маркера `.apparbiter-dist`
- **THEN** сборщик отказывает, содержимое каталога не меняется; с `--force` каталог пересоздаётся

#### Scenario: Rebuild marked directory

- **WHEN** `--out` указывает на прошлую сборку с маркером `.apparbiter-dist`
- **THEN** она пересобирается, маркер остаётся в каталоге и не входит в zip/tar

#### Scenario: Failed build keeps previous

- **WHEN** сборка падает (например, нет файла из раскладки)
- **THEN** временный соседний каталог удалён, прежняя сборка на месте
