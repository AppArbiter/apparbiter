# Why

Карточка шага (`Start-StepNotice`) показывается modeless, а долгий обход
Program Files и LocalAppData (`Get-ExeIndex`, глубина 4) выполняется в том же
потоке без выборки сообщений. Через ~5 секунд Windows помечает окно «Не
отвечает» и может убить процесс установки; кнопка закрытия карточки тоже
лишняя (находка 41).

# What Changes

- `Start-StepNotice`: `$form.ControlBox = $false`; после `Show()` выставляет
  `$script:StepPump = { Application.DoEvents() }`; `Stop-StepNotice` сбрасывает
  `$script:StepPump`.
- `Get-ExeIndex`: параметр `$Pump` (если не задан — берёт `$script:StepPump`),
  вызов `& $Pump` каждые 50 посещённых папок во время BFS.
- `tools/exe-index-test.ps1`: проверка вызова pump на дереве из 60 папок
  (явный параметр и `$script:StepPump`) + статические проверки.

# Risks

- `DoEvents` во время обхода может обработать клики/закрытие окна; карточка без
  кнопки закрытия, а закрытие формы не отменяет установку. `DoEvents` обёрнут
  в try/catch, чтобы сбой перерисовки не ломал поиск.
