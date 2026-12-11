# Tasks — macos-gate

## 1. Каркас и ядро (проверяемо на Linux)

- [x] 1.1 Создать поддерево `macos/` с версией `macos-1.0` и README-заглушкой; имена скриптов содержат бренд: `AppArbiterGate.sh`, `install-AppArbiterGate.sh`, `uninstall-AppArbiterGate.sh`
- [x] 1.2 `macos/AppArbiterGate.sh`: опрос трёх сервисов через `/usr/bin/curl -4 --max-time 2`, последовательно
- [x] 1.3 Нормализация страны к ISO: `loc=` из trace, plain-text ipinfo, JSON ipapi через JXA с текстовым fallback
- [x] 1.4 Матрица вердиктов `ru/nonru/mixed/noanswer` — семантика как в `geo-launcher`
- [x] 1.5 Плоский конфиг `launchers.conf`: чтение, запись, игнор `#` и пустых строк
- [x] 1.6 Лог `~/Library/Logs/AppArbiter/launcher.log`, UTF-8 без BOM, формат строк как на Windows
- [x] 1.7 Харнесс `macos/tests/gate-test.sh` + `tools/check-sh.sh`: проба, матрица, конфиг, лог — прогон на Linux

## 2. macOS-обвязка (проверяемо только на macOS)

- [ ] 2.1 Диалоги через `osascript display dialog`: успех с `giving up after 3`, предупреждения со значениями трёх сервисов, вопрос ручной проверки, отмена
- [ ] 2.2 Запуск `open -b <bundle id>` с fallback `open -a "<имя>"`, логирование результата
- [x] 2.3 Генерация `.app`-обёртки: `Info.plist`, скрипт в `Contents/MacOS/`, `LSUIElement`, иконка целевого приложения (структура бандла проверена харнессом на фейковых `.app`; валидность на macOS не проверена)
- [ ] 2.4 Проверить отсутствие `com.apple.quarantine` у созданной обёртки и отсутствие промпта Gatekeeper

## 3. Установка и удаление

- [x] 3.1 `macos/install-AppArbiterGate.sh`: поиск NGate и IVA Connect в `/Applications` и `~/Applications`, пропуск ненайденного, Citrix исключён
- [x] 3.2 Выбор мест размещения: рабочий стол по умолчанию, `~/Applications` опционально; существующие файлы не перезаписывать
- [x] 3.3 `macos/uninstall-AppArbiterGate.sh`: удаление только собственных обёрток, конфига и лога
- [x] 3.4 Подтвердить: установка и удаление без `sudo`

## 4. Проверка на macOS-раннере

- [x] 4.1 Workflow GitHub Actions `macos-latest`: харнесс логики + смоук обвязки (`.github/workflows/macos.yml`, jobs `macos` и `linux`; `display dialog` в смоук не вызывается — модальный диалог заблокировал бы раннер)
- [ ] 4.2 Прогнать и приложить вывод; непроверенное явно перечислить
- [ ] 4.3 Проверить JXA-разбор JSON на раннере

## 5. Документация и выпуск

- [x] 5.1 `macos/QUICKSTART.md` по-русски: запуск из Terminal, не двойным кликом
- [x] 5.2 Обновить `AGENTS.md`: область проекта — Windows + macOS (только Gate); заодно исправлено устаревшее «четыре `.ps1`» (их 6) и `$Group1/$Group2` (удалены)
- [x] 5.3 `CHANGELOG.md`: секция `## [macos-1.0]`; Windows-версия остаётся `1.9.1`
- [x] 5.4 `README.md`: раздел о macOS-версии и её границах; добавлен сценарий использования на удалёнке
- [x] 5.5 `docs/ARCHITECTURE.md`: §13 о macOS, §11.12 regression checklist, разделение проверки
- [x] 5.6 `openspec validate macos-gate --strict` — зелёный
- [ ] 5.7 Archive/sync дельты в `openspec/specs/macos-gate/`

## 6. Публикация (отдельное подтверждение, вне реализации)

- [ ] 6.1 Проверить содержимое репозитория перед публикацией: имена рабочего ПО, внутренние пути, каталог клиентов
- [ ] 6.2 Получить явное подтверждение пользователя на публикацию
- [ ] 6.3 Создать публичный репозиторий и запушить; macOS-раннеры становятся бесплатными
- [ ] 6.4 Дистрибутив `apparbiter-macos-dist` (скрипты + QUICKSTART) для передачи пользователям

## 7. Паритет проверок с Windows (1.15.1)

- [x] 7.1 Формат `launchers.conf` из 15 полей, старые записи читаются
- [x] 7.2 Код страны, направления allow/deny, mixed/noanswer → решение пользователя
- [x] 7.3 Проверка хоста: tcp (nc), ping, http 200
- [x] 7.4 Консольный конструктор `set-AppArbiterGateCheck.sh`
- [x] 7.5 Харнессы: gate 91, CLI 30, install 37
- [x] 7.6 Живая проверка на macOS через CI `macos-15-intel`: gate 91/91, конструктор 30/30,
      install 37/37, smoke с реальными `ping`/`nc` (run 48893097049, зелёный)
- [ ] 7.7 Ручная проверка на живом Mac: `.app`-обёртка, диалоги `osascript`, Gatekeeper

## 8. Произвольная программа (1.16.0)

- [x] 8.1 `--app <путь>` без поиска по каталогу, несколько `--app`, `--to`, `--yes`, `--help`
- [x] 8.2 id из имени бандла (слаг), путь с пробелами
- [x] 8.3 Слияние конфига: проверки и ручные записи сохраняются при переустановке
- [x] 8.4 Харнесс install-test 48 проверок
- [ ] 8.5 Живая проверка на Mac: обёртка заметок/Safari, диалоги, Gatekeeper

