# tray-ui Delta

## ADDED Requirements

### Requirement: Ambiguous process decision prompt

The system SHALL при появлении `pending-decision.json` показывать уведомление и диалог с двумя вариантами — «мониторить этого клиента» и «не реагировать на чужой exe» (с именем exe, путём и родителем); выбор SHALL записываться в `config.json.learnedRules`, файл решения SHALL удаляться; при нескольких ожидающих решениях SHALL обрабатывать их по одному.

#### Scenario: Prompt shown

- **WHEN** монитор записал `pending-decision.json`, трей запущен
- **THEN** трей показывает уведомление и диалог «мониторить клиента / не реагировать на чужой exe» с деталями процесса

#### Scenario: Decision recorded

- **WHEN** пользователь выбрал вариант в диалоге
- **THEN** правило сохраняется в `config.json.learnedRules`, `pending-decision.json` удаляется, диалог закрывается