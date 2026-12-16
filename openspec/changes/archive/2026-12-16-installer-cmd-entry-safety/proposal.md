# Why

Находка 69 (§7): `INSTALL.cmd` подставлял `%HERE%` в одинарные кавычки PowerShell
команд (`-Command "… '%HERE%…' …"`) — путь с апострофом (`C:\Users\O'Neil\…`) рвал
команду; без `powershell` ветка самоподъёма давала 9009 и неверный текст «Запуск
отменён»; `setlocal` без явного `DisableDelayedExpansion`. Обёртки `-File` возвращали 0
при `exit 3` внутреннего установщика — код терялся.

# What Changes

- `INSTALL.cmd`: `setlocal EnableExtensions DisableDelayedExpansion`; `HERE_Q`/`SELF_Q`
  с удвоением апострофа (`%HERE:'=''%`, `%SELF:'=''%`) для `Start-Process` (RunAs) и
  `Unblock-File`; перед `fltmc` — `where powershell >nul 2>&1` с сообщением
  «PowerShell не найден. Установка невозможна.» и кодом 1.
- `Install-AppArbiter.ps1`, `Install-Tray.ps1`: `exit $LASTEXITCODE` после вызова
  установщика; снят двойной BOM (один UTF-8 BOM, CRLF).
- Тесты: `install-flow-test` 104 → 111; `docs-test` 288 → 290.

# Risks

- Поведение установки не меняется; на Windows с обычным путём и с апострофом
  команды PowerShell получают корректно экранированные пути.
