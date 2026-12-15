# Why

`Select-ClientsGui` и `Select-ComponentsGui` возвращали `$null` и при
недоступном WinForms, и при «Отмена»/Esc/крестике. `Select-Clients` и
`Select-Components` считали `$null` признаком недоступности GUI и уходили в
консольный `Read-Host`: отмена превращалась в вопрос, а при скрытой консоли
установка зависала (находка 40).

# What Changes

- `Select-ClientsGui` и `Select-ComponentsGui` при не-OK результате `ShowDialog`
  возвращают `@{ cancelled = $true }`; `$null` остаётся только для
  недоступного WinForms (`Add-Type`/`Test-GuiAvailable`).
- `Test-GuiCancelled` распознаёт сигнал; `Select-Clients` и `Select-Components`
  при отмене бросают `System.OperationCanceledException`, не вызывая
  консольный fallback.
- Верхний `catch` ловит `OperationCanceledException`: печатает «Установка
  отменена.» и выходит с кодом 0.
- `Select-ComponentsGui` по умолчанию возвращает `all`, если ни один
  радиокнопка не отмечена (вместо `$null`).

# Risks

- Прямые вызовы `Select-Clients` в `Invoke-Configure` тоже прерывают действие
  по отмене — это ожидаемое поведение для интерактивного выбора.
