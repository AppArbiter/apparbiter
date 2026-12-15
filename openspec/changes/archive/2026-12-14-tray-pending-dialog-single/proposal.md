# Почему

Находка 11 аудита (высокая). `Resolve-PendingDecision` вызывался из `Update-State` (таймер
2 с). WinForms Timer — это WM_TIMER, а модальный MessageBox продолжает прокачивать
сообщения: пока пользователь читал вопрос, каждые 2 с открывался новый такой же диалог.
Каждый накопившийся диалог после ответа дописывал правило → дубли в `learnedRules`/
`learned-rules.txt`; при разных ответах побеждал `ignore` (монитор проверяет `ignore`
первым).

# Что меняется

- `TrayIcon.ps1`: `Enter-Modal`/`Exit-Modal` (флаг `$script:inModal`), `Resolve-PendingDecision`
  входит через `Enter-Modal`, тело обёрнуто в `try/finally { Exit-Modal }`.
- `pending-decision.json` удаляется ДО показа диалога («прочитал — удалил», `$pRaw`
  сохраняется); «Отмена» и ошибка сохранения восстанавливают файл (если монитор не записал
  свежий) и ставят паузу 30 с.
- `Application.EnableVisualStyles()`, `SetCompatibleTextRenderingDefault($false)`,
  `add_ThreadException` → `Write-TrayLog "исключение UI: …"` — до создания контролов.
- ARCHITECTURE §3.2, USER_INSTRUCTIONS («Общие ядра VPN»).

# Тесты

`tools/tray-test.ps1` 16 → 32: `Enter-Modal`/`Exit-Modal` (первый вход true, вложенный
false, после Exit снова true); статика `Resolve-PendingDecision` (Enter/finally, удаление
до Show, `$pRaw`, восстановление при Отмене/ошибке), порядок WinForms-инициализации до
`NotifyIcon`, ThreadException. `docs-test` 216 → 218.
