## ADDED Requirements

### Requirement: History leak scan is batched and memoized

`tools/leak-check.py --history` SHALL читать blob'ы одним процессом `git cat-file --batch`, кэшировать результат `check_line` по строке и использовать быстрые префильтры (ASCII-нормализация, суффиксный поиск в allowlist, маркеры токенов); результаты SHALL совпадать с построчной проверкой, а `--self-test`, `--staged`, `--tracked` и `--history` SHALL сохранять прежние правила и вывод.

#### Scenario: Faster history scan preserves findings

- **WHEN** выполняется `python3 tools/leak-check.py --history`
- **THEN** полный проход читает объекты через один `git cat-file --batch`, повторяющиеся строки проверяются один раз, а находки в старых blob'ах, сообщениях коммитов и тегов те же, что у построчного сканера

#### Scenario: Fast path keeps all rules

- **WHEN** строка содержит URL/email/домен/приватный IP/токен/слово из словаря
- **THEN** `--self-test` и `check_line` возвращают те же правила, что и до оптимизации; вывод не раскрывает совпадение
