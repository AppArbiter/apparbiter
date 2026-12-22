# Why

Окно отчёта Gate при успешной проверке закрывается само через 5 секунд и затем
запускает программу. Пользователь, который уже знает интерфейс и уверен в результате,
всё равно ждёт 5 секунд; кнопки «Запустить» в этом окне нет. Обратного отсчёта тоже
нет — по статичной строке «через 5 секунд» не видно, сколько осталось.

На macOS окно-отчёт при успехе показывает единственную кнопку «OK», которая не
поясняет, что после нажатия программа запустится сразу.

# What Changes

- **Windows (`Start-WorkApp.ps1`)**: окно отчёта с автозакрытием (`Show-Report` с
  `-AutoCloseSec`) получает кнопку «Запустить» — она закрывает окно и запускает
  программу немедленно, не дожидаясь таймаута. Хвост окна обновляется раз в секунду
  обратным отсчётом (5 → 4 → 3 → 2 → 1) чистой функцией `Format-ReportCountdown`.
  Меняется и окно успеха (`onSuccess = launch`), и окно `onFail = allow`: оба —
  автозапуск через 5 секунд.
- **macOS (`macos/AppArbiterGate.sh`)**: в окнах автозапуска (успех и `onFail = allow`)
  кнопка «OK» заменяется на «Запустить»: нажатие закрывает диалог и запускает
  программу сразу. `giving up after 5` и автозапуск по таймауту сохраняются.
  Живой обратный отсчёт в `osascript display dialog` невозможен (текст диалога не
  обновляется) — на macOS остаётся статичная строка «Окно закроется через 5 секунд.».
- Логи, формат `launchers.json`/`launchers.conf`, коды выхода и матрица решений не
  меняются: `action` остаётся `launch`/`override`, `onSuccess = ask` не затрагивается.

# Decisions

- Кнопка и отсчёт действуют во всех окнах с автозапуском через 5 секунд (успех и
  `onFail = allow`): это одна и та же ветка `Show-Report -AutoCloseSec`.
- На macOS делаем кнопку «Запустить»; живой отсчёт не переносим, потому что
  `osascript display dialog` не умеет менять текст открытого диалога без перерисовки
  окна, а перерисовка раз в секунду хуже статичной строки.

# Out of Scope

- `onSuccess = ask` (вопрос Да/Нет) и окна блокировки/предупреждений/ручной проверки.
- `onFail = warn` на macOS (по-прежнему `osascript`-вопрос с кнопками «Отмена» /
  «Всё равно запустить»).
- Настраиваемая длительность ожидания (остаётся 5 секунд).

# Risks

- WinForms-обработчики (`Timer.Tick`, клик кнопки) в Linux-ВМ не исполняются:
  проверяются чистая функция отсчёта, статические инварианты исходника и
  macOS-заглушка `osascript`; вид окна и клик проверяются на Windows.
- Клик «Запустить» и таймаут ведут к одному запуску; двойного запуска нет — после
  `$dlg.Close()` таймер останавливается и освобождается.

## Spec Verification

Дата: 2026-12-22. Вердикт: PASS.

Команды:

- `npx --yes @fission-ai/openspec@2.4.1 validate gate-run-now-countdown --strict` — valid.
- `python3 tools/openspec-check.py --self-test` — ok (4 проверок).
- `python3 tools/openspec-check.py` — ошибок 0, предупреждений 0.

Сверка с кодом:

- `Start-WorkApp.ps1:26` — `$ReportSeconds = 5`; `:643` — `Get-SecondsWord`;
  `:758` — `Show-Report` (параметры `-Lines/-Tail/-Title/-AutoCloseSec/-Question/-Icon`);
  `:840` — ветка без кнопок при `-AutoCloseSec`; `:851` — таймер автозакрытия;
  `:996-999` — ветка успеха (`onSuccess = launch`), `:1007-1010` — ветка `override`.
- `macos/AppArbiterGate.sh:35` — `G_REPORT_SEC=5`; `:751-773` — `gate_dialog`
  (`giving up after`); `:903` — диалог успеха с `'OK' 'OK'`; `:919` — диалог `override`
  с `'OK' 'OK'`.
- Документы, подлежащие обновлению: `docs/ARCHITECTURE.md` §12.4 (`:837-847`),
  `USER_INSTRUCTIONS.md` (`:188-195`), `macos/USER_INSTRUCTIONS.md` (`:20`),
  `docs/TESTING-macOS.md` (`:106`), `docs/AGENT-GUIDE.md` (раздел про `launcher.log`).
- Новые имена: `Format-ReportCountdown` (Windows) — помечено как новое.

Карта сценарий → проверка:

- `Success report content`, `Run now button`, `Dialog implementation` (geo-launcher) →
  `tools/gate-test.ps1`: юнит `Format-ReportCountdown` + статики `Show-Report`
  (кнопка «Запустить», `ReportAnswer = 'launch'`, таймер 1 с, шаблоны хвоста).
- `Check failed with onFail allow` → `tools/gate-test.ps1` (шаблон хвоста в ветке
  `override`, тот же `Show-Report`).
- `Success auto-close`, `Launch button runs immediately` (macos-gate) →
  `macos/tests/gate-test.sh`: `buttons {"Запустить"}` / `default button "Запустить"`,
  `giving up after 5`; живая проверка macOS — CI-раннер.
- Вид окна и клик на Windows — ручная проверка (WinForms в Linux-ВМ не исполняется).

Открытых решений нет: кнопка и отсчёт — во всех окнах с автозакрытием через 5 секунд;
на macOS — кнопка «Запустить», живой отсчёт не переносится из-за ограничения
`osascript display dialog`.
