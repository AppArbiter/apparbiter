## MODIFIED Requirements

### Requirement: Launch decision matrix

Лаунчер SHALL решать по матрице: определённый провал любой проверки (страна не соответствует allow/deny или хост не в ожидаемом состоянии) решает по `onFail` — block запрещает, warn спрашивает, allow показывает отчёт 3 с и запускает. Неопределённый вердикт страны (mixed/noanswer) без определённого провала SHALL давать вопрос о ручной проверке.

#### Scenario: All RU

- **WHEN** страна allow RU и сервисы вернули RU (хост включён и прошёл либо выключен)
- **THEN** `action=launch`, отчёт 3 с, программа запускается

#### Scenario: All non-RU

- **WHEN** страна не соответствует проверке (allow RU + вердикт DE или deny RU + RU), хост не включён
- **THEN** решение по `onFail`: block — запуск заблокирован (`action=cancel`), warn — вопрос «Всё равно запустить?», allow — отчёт 3 с и `override`

#### Scenario: Mixed countries

- **WHEN** вердикт страны `mixed` и определённого провала нет (хост выключен или прошёл)
- **THEN** вопрос о ручной проверке (`action=manual`), `onFail` не применяется

#### Scenario: No answers

- **WHEN** ни один сервис не ответил и определённого провала нет
- **THEN** вопрос о ручной проверке (`action=manual`)

#### Scenario: Definite host failure beats unknown

- **WHEN** включены обе проверки, гео-сервисы не ответили (`noanswer`/`mixed`), а хост провален определённо (ожидался `up` — недоступен; сторож: ожидался `down` — отвечает)
- **THEN** решение по `onFail` без вопроса о ручной проверке: block — `action=cancel` (окно «Запуск … заблокирован»), warn — вопрос, allow — отчёт 3 с и `override`

#### Scenario: Host passes with unknown country

- **WHEN** вердикт страны `mixed`/`noanswer`, а хост прошёл (или выключен)
- **THEN** вопрос о ручной проверке (`action=manual`)
