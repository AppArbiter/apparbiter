# Tasks — macos-gate

## 1. Каркас и ядро (проверяемо на Linux)

- [ ] 1.1 Создать поддерево `macos/` с версией `macos-1.0` и README-заглушкой; имена скриптов содержат бренд: `AppArbiterGate.sh`, `install-AppArbiterGate.sh`, `uninstall-AppArbiterGate.sh`
- [ ] 1.2 `macos/AppArbiterGate.sh`: опрос трёх сервисов через `/usr/bin/curl -4 --max-time 2`, последовательно
- [ ] 1.3 Нормализация страны к ISO: `loc=` из trace, plain-text ipinfo, JSON ipapi через JXA с текстовым fallback
- [ ] 1.4 Матрица вердиктов `ru/nonru/mixed/noanswer` — семантика как в `geo-launcher`
- [ ] 1.5 Плоский конфиг `launchers.conf`: чтение, запись, игнор `#` и пустых строк
- [ ] 1.6 Лог `~/Library/Logs/AppArbiter/launcher.log`, UTF-8 без BOM, формат строк как на Windows
- [ ] 1.7 Харнесс `macos/tests/gate-test.sh` + `tools/check-sh.sh`: проба, матрица, конфиг, лог — прогон на Linux

## 2. macOS-обвязка (проверяемо только на macOS)

- [ ] 2.1 Диалоги через `osascript display dialog`: успех с `giving up after 3`, предупреждения со значениями трёх сервисов, вопрос ручной проверки, отмена
- [ ] 2.2 Запуск `open -b <bundle id>` с fallback `open -a "<имя>"`, логирование результата
- [ ] 2.3 Генерация `.app`-обёртки: `Info.plist`, скрипт в `Contents/MacOS/`, `LSUIElement`, иконка целевого приложения
- [ ] 2.4 Проверить отсутствие `com.apple.quarantine` у созданной обёртки и отсутствие промпта Gatekeeper

## 3. Установка и удаление

- [ ] 3.1 `macos/install-AppArbiterGate.sh`: поиск NGate и IVA Connect в `/Applications` и `~/Applications`, пропуск ненайденного, Citrix исключён
- [ ] 3.2 Выбор мест размещения: рабочий стол по умолчанию, `~/Applications` опционально; существующие файлы не перезаписывать
- [ ] 3.3 `macos/uninstall-AppArbiterGate.sh`: удаление только собственных обёрток, конфига и лога
- [ ] 3.4 Подтвердить: установка и удаление без `sudo`

## 4. Проверка на macOS-раннере

- [ ] 4.1 Workflow GitHub Actions `macos-latest`: харнесс логики + смоук обвязки (диалоги в headless не проверить — зафиксировать, что именно покрыто)
- [ ] 4.2 Прогнать и приложить вывод; непроверенное явно перечислить
- [ ] 4.3 Проверить JXA-разбор JSON на раннере

## 5. Документация и выпуск

- [ ] 5.1 `macos/QUICKSTART.md` по-русски: запуск из Terminal, не двойным кликом
- [ ] 5.2 Обновить `AGENTS.md`: область проекта — Windows + macOS (только Gate)
- [ ] 5.3 `CHANGELOG.md`: секция `## [macos-1.0]`; Windows-версия остаётся `1.9`
- [ ] 5.4 `README.md`: раздел о macOS-версии и её границах
- [ ] 5.5 `docs/ARCHITECTURE.md`: раздел о macOS, разделение проверки, regression checklist
- [ ] 5.6 `openspec validate macos-gate --strict` — зелёный
- [ ] 5.7 Archive/sync дельты в `openspec/specs/macos-gate/`

## 6. Публикация (отдельное подтверждение, вне реализации)

- [ ] 6.1 Проверить содержимое репозитория перед публикацией: имена рабочего ПО, внутренние пути, каталог клиентов
- [ ] 6.2 Получить явное подтверждение пользователя на публикацию
- [ ] 6.3 Создать публичный репозиторий и запушить; macOS-раннеры становятся бесплатными
- [ ] 6.4 Дистрибутив `apparbiter-macos-dist` в общую папку с QUICKSTART