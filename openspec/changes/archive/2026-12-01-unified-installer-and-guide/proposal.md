# Proposal: unified-installer-and-guide

## Why

Сейчас установка разнесена по `Install-AppArbiter.ps1` и `Install-Tray.ps1`, удаление описано только в доках, нет удобного выбора клиентов. Пользователь хочет один понятный скрипт «установить / удалить / обновить / настроить» и короткое руководство.

## What Changes

- **Единый скрипт `AppArbiterSetup.ps1`** (item 1): меню + параметры `Install`, `Uninstall`, `Update`, `Status`, `Configure`. Инкапсулирует шаги текущих установщиков; `Install-AppArbiter.ps1`/`Install-Tray.ps1` сохраняются как тонкие обёртки (обратная совместимость).
- **Выбор клиентов при установке** (item 3): три режима — «все», «выбрать потом» (дефолтный минимальный набор), «выбрать отдельные» (список из каталога). Результат пишется в `config.json` (`activeClients`).
- **Короткое руководство** (item 7): `docs/QUICKSTART.md` — максимально сжато: установка, выбор клиентов, запуск, удаление, где логи/конфиг.

## Impact

- Affected specs: `install-and-startup`.
- Affected code: новый `AppArbiterSetup.ps1`; обёртки `Install-AppArbiter.ps1`/`Install-Tray.ps1`; `docs/QUICKSTART.md`; README/USER_INSTRUCTIONS ссылки.
- Зависит от change `config-driven-client-guard` (каталог + `activeClients`).
- Версия: в рамках того же minor bump 1.4 (или отдельный коммит с bump). Поведение установки по умолчанию сохраняется.
- Ограничения: PowerShell 5.1, UTF-8 BOM, только Windows; «красивый» = цветной консольный меню + опциональный WinForms-пикер клиентов, без внешних зависимостей.