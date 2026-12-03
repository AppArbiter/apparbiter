# macos-gate

## Why

Gate (предзапусковая проверка страны выходного IP) нужен пользователям с личными Mac.
Watch на macOS не переносится: перехват запуска требует managed entitlement Apple либо
root + Full Disk Access, а остановка VPN на Network Extension не сводится к убийству процесса.
Gate не требует ни привилегий, ни перехвата — только исходящие HTTPS-запросы.

## What Changes

Новая возможность `macos-gate`: POSIX-скрипт `AppArbiterGate.sh` и установщик `install-AppArbiterGate.sh`,
создающий `.app`-обёртки локально на машине пользователя.

- Те же три сервиса гео-IP, форс IPv4, таймаут 2 с, та же матрица вердиктов.
- Диалоги через `osascript display dialog` вместо `WScript.Shell.Popup`.
- Конфиг плоский (`launchers.conf`) вместо JSON: `jq` в системе нет.
- Лог в `~/Library/Logs/AppArbiter/launcher.log`, UTF-8 без BOM, формат строк прежний.
- Распространение скриптом из Terminal: подпись и нотаризация не нужны, $99/год не нужны.
- Установка и удаление без прав администратора.

Windows-поведение не меняется, версия Windows остаётся `1.9`.

## Impact

- Affected specs: `macos-gate` (новая возможность).
- Affected code: новое поддерево `macos/`; `AGENTS.md`, `CHANGELOG.md`, `README.md`.
- Нормативная семантика пробы и матрицы остаётся в `geo-launcher` и не дублируется.

## Out of scope

- Watch на macOS (сторож процессов) — сознательно не делается.
- Изменение Windows-версии и её спеки.
- Публикация репозитория на GitHub — отдельный шаг с отдельным подтверждением.
- Подпись кода и нотаризация.
- Клиент Onyx под macOS — наличие не подтверждено.