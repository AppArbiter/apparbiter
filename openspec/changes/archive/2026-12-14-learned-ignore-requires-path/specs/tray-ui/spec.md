## ADDED Requirements

### Requirement: Empty folder warns and blocks ignore in tray

Если `pending-decision.json` пришёл с пустым `folder` (путь неизвестен), диалог трея SHALL предупреждать, что правило будет действовать по одному имени для всех процессов с ним, кнопка по умолчанию SHALL быть «Отмена» (`Button3`), а ответ «Нет» (`ignore`) SHALL NOT сохраняться: `Test-LearnedRuleAllowed` возвращает `$false`, трей пишет в `tray.log`, показывает балун-предупреждение, возвращает `pending-decision.json` и ставит паузу 30 с. Ответ «Да» (`monitor` по имени) SHALL сохраняться.

#### Scenario: Empty folder shows warning

- **WHEN** `pending-decision.json` с пустым `folder`
- **THEN** текст диалога содержит «путь процесса неизвестен… для ВСЕХ процессов с именем N», по умолчанию — «Отмена»

#### Scenario: Ignore without path is rejected

- **WHEN** пользователь нажал «Нет» при пустом пути
- **THEN** правило не сохранено, `tray.log` — «не сохранено «не реагировать» без пути», балун-предупреждение, pending возвращён, пауза 30 с

#### Scenario: Monitor without path is saved

- **WHEN** пользователь нажал «Да» при пустом пути
- **THEN** правило `monitor` сохраняется как обычно

#### Scenario: Rule gate helper

- **WHEN** `Test-LearnedRuleAllowed 'ignore' ''` / `'monitor' ''` / `'ignore' 'C:\\Happ'`
- **THEN** `$false` / `$true` / `$true`
