# Why

Заявленный в шапке `AppArbiterShortcuts.ps1` режим `-Validate` печатал записи и
всегда возвращал 0: дубли `id`, пустой `exePath`, неверные `method`/`expect`/код
страны/порт/`locations` считались валидными, отсутствующий файл — «записей: 0»,
код 0. Агент и скрипты не могли отличить валидный конфиг от битого (находка 17 /
H10 часть 2).

# What Changes

- `AppArbiterShortcuts.ps1`: `Test-LaunchersIssues($Path)` — проверки структуры и
  значений `launchers.json` с уровнями `error`/`warn`; `-Validate` вызывает её,
  печатает записи и замечания, ошибки дублирует в stderr и `shortcuts.log`, выходит
  1 при ошибках/отсутствии файла/битом JSON и 0 без ошибок. Комментарий шапки —
  «версии 1–3».
- `docs/agent-manifest.json`: блок `shortcutsValidate` с командой и кодами 0/1,
  строка в `verification.windows`.
- `docs/AGENT-GUIDE.md`: команда `AppArbiterShortcuts.ps1 -Validate` и что она
  проверяет; `docs/ARCHITECTURE.md`.

# Risks

- Файлы с отсутствующим `exePath` или несуществующим файлом остаются валидными с
  предупреждением (как в `Test-LaunchersFile` установщика), чтобы не ломать
  переносимые конфиги.
