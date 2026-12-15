## ADDED Requirements

### Requirement: Pending decision dialog is single

Трей SHALL показывать вопрос по `pending-decision.json` не более одного раза одновременно: вход через `Enter-Modal`, выход через `Exit-Modal` в `finally` (повторный вход при открытом диалоге → `$false`, тик 2 с второе окно не открывает). Файл SHALL удаляться до показа («прочитал — удалил»); «Отмена»/ошибка сохранения восстанавливают его (если монитор не записал свежий) с паузой 30 с. Исключения UI SHALL писаться в `tray.log`, VisualStyles — до контролов.

#### Scenario: Timer tick while dialog is open

- **WHEN** пользователь читает вопрос, а таймер трея тикает каждые 2 с
- **THEN** `Enter-Modal` возвращает `$false`, второй диалог не открывается

#### Scenario: Pending file removed before showing

- **WHEN** диалог открыт
- **THEN** `pending-decision.json` уже удалён; повторный тик не видит файл

#### Scenario: Cancel restores the question

- **WHEN** пользователь нажал «Отмена» (или правило не сохранилось)
- **THEN** файл восстановлен из прочитанного текста (если монитор не записал новый), вопрос повторится через 30 с

#### Scenario: UI exceptions are logged

- **WHEN** обработчик UI бросает необработанное исключение
- **THEN** в `tray.log` строка `исключение UI: …`
