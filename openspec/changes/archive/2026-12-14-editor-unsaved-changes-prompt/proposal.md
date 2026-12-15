# Почему

Находка 47 аудита (средняя). Кнопка «Закрыть» и крестик закрывали форму без проверки
несохранённых изменений; `FormClosing` только писал строку в лог. Добавить/перенести
программы, закрыть окно — работа терялась без вопроса. Снимок `$script:OriginalJson` уже
вёлся для кнопки «Сохранить».

# Что меняется

- `Test-Dirty($Raw, $OriginalJson)` — чистая функция сравнения JSON (общая для кнопки и
  закрытия).
- `FormClosing`: если `Test-Dirty` → MessageBox Yes/No/Cancel: Cancel → `$_.Cancel = $true`;
  Yes → `$btnSave.PerformClick()` (он сам спрашивает подтверждение, показывает
  предупреждения, пишет `.bak`), если после этого всё ещё грязно (ошибки валидатора или
  отказ) — окно остаётся открытым; No → закрыть без сохранения.
- Загрузка: `Sync-ActiveClients` перед снимком `OriginalJson` — `Refresh-Ui` больше не
  делает конфиг «грязным» сразу после открытия (иначе ложный вопрос при закрытии).
- USER_INSTRUCTIONS (кнопки редактора), ARCHITECTURE §6.3 (строка `Test-Dirty`).

# Тесты

`tools/config-editor-test.ps1` 232 → 241: `Test-Dirty` без правок/после правки/после
возврата; Sync в Refresh-Ui не помечает изменённым; статика `FormClosing`
(YesNoCancel, Cancel, PerformClick, Test-Dirty) и порядка `Sync` до `OriginalJson`.
