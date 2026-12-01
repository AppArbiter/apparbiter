# Tasks: unified-installer-and-guide

## 1. Единый скрипт
- [ ] 1.1 `AppArbiterSetup.ps1`: параметры `-Action/-Clients/-Silent` + интерактивное цветное меню; проверка админа для Install/Uninstall/Update.
- [ ] 1.2 Install: папка+ACL, копирование, задача, ярлык, выбор клиентов → config.json, запуск (наследовать install-and-startup).
- [ ] 1.3 Uninstall: стоп/удаление задачи, процессы, ярлык, папки; подтверждение + опция сохранить логи/конфиг.
- [ ] 1.4 Update: файлы + перезапуск, конфиг сохраняется. Status: задача/процессы/службы/активные клиенты. Configure: выбор клиентов.
- [ ] 1.5 `Install-AppArbiter.ps1`/`Install-Tray.ps1` → тонкие обёртки над Setup (обратная совместимость).

## 2. Выбор клиентов
- [ ] 2.1 Режимы all / default / custom из `clients.catalog.json`; запись `activeClients`.
- [ ] 2.2 Предупреждение для «все» (общие ядра); «выбрать потом» не блокирует установку.
- [ ] 2.3 Опциональный WinForms-пикер (CheckedListBox) без зависимостей.

## 3. Руководство и документы
- [ ] 3.1 `docs/QUICKSTART.md` ≤ ~60 строк (установка/выбор/запуск/настройка/удаление/логи).
- [ ] 3.2 Ссылки из README/USER_INSTRUCTIONS; обновить CHANGELOG; bump версии синхронно с core change.

## 4. Проверка
- [ ] 4.1 BOM всех `.ps1`; `pwsh tools/check-ps.ps1` чисто; `openspec validate unified-installer-and-guide`.
- [ ] 4.2 Regression на Windows: Install/Uninstall/Update/Status/Configure, выбор клиентов, обёртки.
- [ ] 4.3 archive/sync в том же коммите, что bump + CHANGELOG.