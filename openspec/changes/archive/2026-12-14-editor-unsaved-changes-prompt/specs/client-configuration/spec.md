## ADDED Requirements

### Requirement: Editor asks before closing with unsaved changes

При закрытии окна редактора (крестик или «Закрыть») с несохранёнными изменениями (`Test-Dirty`: JSON конфига отличается от снимка `OriginalJson`) редактор SHALL спросить «Сохранить изменения?» (Да/Нет/Отмена): Отмена — окно остаётся; Да — сохранение через кнопку «Сохранить», при неудаче окно остаётся; Нет — закрыть без сохранения. Снимок `OriginalJson` SHALL браться после миграции и `Sync-ActiveClients`.

#### Scenario: No changes — quiet close

- **WHEN** окно закрывают без правок
- **THEN** вопрос не задаётся, окно закрывается

#### Scenario: Changes — yes saves

- **WHEN** есть несохранённые изменения и пользователь отвечает «Да»
- **THEN** выполняется то же сохранение, что кнопкой «Сохранить» (проверка, предупреждения, `.bak`), после успеха окно закрывается

#### Scenario: Changes — cancel keeps window

- **WHEN** пользователь отвечает «Отмена» (или сохранение не прошло из-за ошибок валидатора)
- **THEN** `FormClosing` отменяется, окно остаётся открытым

#### Scenario: Changes — no closes without saving

- **WHEN** пользователь отвечает «Нет»
- **THEN** окно закрывается, `config.json` не меняется

#### Scenario: Refresh does not look dirty

- **WHEN** конфиг имеет неканонический порядок групп
- **THEN** после загрузки (миграция + Sync до снимка) `Test-Dirty` = false; повторный Sync в `Refresh-Ui` его не меняет
