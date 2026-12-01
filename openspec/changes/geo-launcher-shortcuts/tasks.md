## 1. Лаунчер

- [ ] 1.1 `Start-WorkApp.ps1`: параметр `-App`, чтение `launchers.json`, поиск записи и exe.
- [ ] 1.2 Опрос трёх сервисов: `curl.exe -4 --max-time 2`, fallback `Invoke-RestMethod` с логом; парсинг trace/JSON/plain-text; нормализация страны.
- [ ] 1.3 Матрица вердиктов `ru / nonru / mixed / noanswer`.
- [ ] 1.4 Диалоги `WScript.Shell.Popup`: окно 3 с на успехе, блок с обходом на `nonru`, вопрос о ручной проверке на `mixed`/`noanswer`; значения сервисов в тексте.
- [ ] 1.5 Запуск exe и лог `launcher.log` (UTF-8 BOM, формат из дельты).

## 2. Установщик

- [ ] 2.1 Параметры `-Launchers`, `-LauncherLocations`; список программ NGate/IVA/Onyx с путями.
- [ ] 2.2 Поиск exe по имени процесса в заданной папке; не найден — сообщение и пропуск.
- [ ] 2.3 Шаг 3 из 3: GUI (CheckedListBox + места + объяснение + схема) и консольный fallback; по умолчанию ничего не выбрано.
- [ ] 2.4 Запись `launchers.json`, копирование `Start-WorkApp.ps1` в `launchers\`, создание ярлыков (рабочий стол / Пуск) с иконкой exe.
- [ ] 2.5 Тихий режим `-Launchers`/`-LauncherLocations`; удаление снимает ярлыки лаунчеров.

## 3. Документация и версия

- [ ] 3.1 `USER_INSTRUCTIONS.md`: раздел про ярлыки, границы защиты, что делать при предупреждении.
- [ ] 3.2 `docs/QUICKSTART.md`: упоминание опционального шага 3.
- [ ] 3.3 `docs/ARCHITECTURE.md`: раздел про лаунчер + пункты regression checklist.
- [ ] 3.4 Bump 1.8 (код + README/USER_INSTRUCTIONS/ARCHITECTURE) + CHANGELOG.

## 4. Проверка

- [ ] 4.1 `tools/check-ps.ps1` — 0 находок; BOM у всех `.ps1`.
- [ ] 4.2 `openspec validate --all` — зелёный; архивировать change.
- [ ] 4.3 Windows-регресс на хосте пользователя: ярлык при выключенном VPN (окно 3 с → запуск), при включённом (блок), при недоступных сервисах (вопрос).

## 5. Дистрибутив

- [ ] 5.1 Пересобрать `apparbiter-dist` с `Start-WorkApp.ps1` в корне; обновить навык `apparbiter-distribution`.
