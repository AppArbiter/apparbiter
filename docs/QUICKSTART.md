# AppArbiter — коротко

Защищает VPN/прокси-клиенты от корпоративного ПО (NGate, IVA, Onyx, Citrix),
которое убивает их процессы и останавливает службы. Windows 10/11 x64, PowerShell 5.1.

## 1. Установка
Положите папку с файлами (например `C:\Tools\AppArbiter`), откройте PowerShell
**от администратора** в этой папке:
```powershell
.\AppArbiterSetup.ps1
```
В меню выберите **Install**. Два шага: сначала VPN-клиенты (личная группа),
затем рабочая группа (по умолчанию все; можно отдельные или ничего).
Тихо, дефолтный набор: `.\AppArbiterSetup.ps1 -Action Install -Clients default -Silent`.

## 2. Запуск и трей
Монитор стартует сам при входе (задача `AppArbiterMonitor`) и после установки.
Трей — зелёный круг у часов: ПКМ → «Статистика», «Лог», «Задержка перед защитой»,
«Открыть папку данных», «Выход». При конфликте всплывает уведомление.

## 3. Настройка
`C:\ProgramData\AppArbiter\config.json`: `activeClients` (кого мониторить),
`groups` (work/personal), `startupGraceSec` (задержка, сек). Сменить набор клиентов:
`.\AppArbiterSetup.ps1 -Action Configure`. Каталог клиентов — `clients.catalog.json`.

## 4. Конфликт с чужим exe
Общие ядра (`xray`, `sing-box`, `mihomo`) различаются по пути/родителю. Неопознанный
процесс сначала убивается, затем трей спрашивает: «мониторить этого клиента» или
«не реагировать». Ответ запоминается в `learned-rules.txt`.

## 5. Удаление / обновление / статус
```powershell
.\AppArbiterSetup.ps1 -Action Uninstall   # снять задачу, ярлык, процессы (опция: сохранить логи)
.\AppArbiterSetup.ps1 -Action Update      # обновить файлы, перезапустить
.\AppArbiterSetup.ps1 -Action Status      # задача, процессы, службы, активные клиенты
```

## 6. Логи
`C:\ProgramData\AppArbiter\`: `monitor.log`, `stats.log`, `tray.log`.
Подробности: [USER_INSTRUCTIONS.md](../USER_INSTRUCTIONS.md), [ARCHITECTURE.md](ARCHITECTURE.md).