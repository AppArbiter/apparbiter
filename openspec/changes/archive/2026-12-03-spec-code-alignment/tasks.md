# Tasks

## 1. Дельты (планирование)

- [x] 1.1 Перепроверить находки аудита чтением кода: `CheckInitialState`, `ShowWarningAsync`, `_reportInProgress`, `Invoke-Uninstall`, `$DefaultActive`, чтение конфига при старте
- [x] 1.2 MODIFIED-дельты по 7 спекам: актор в каждом из 51 требования, заголовки существующих сценариев сохранены дословно
- [x] 1.3 Правки по существу: Initial state check, Kill the newcomer (дебаунс → PID), Uninstall (`C:\Tools`, Keep data), Legacy config, Active client selection
- [x] 1.4 Читаемость: определение ядра/общего ядра, глоссы WMI/WQL/STA/SCM/UAC, «presence», «top victim», «разрешает», «шаг 3»
- [x] 1.5 `openspec validate spec-code-alignment --strict` — зелёный
- [x] 1.6 Коммит дельт и tasks до синхронизации

## 2. Синхронизация living specs

- [x] 2.1 Слить дельты в `openspec/specs/`, сохранив неупомянутое содержимое
- [x] 2.2 В Purpose каждой спеки добавить блок «Термины и акторы»: монитор = Watch, лаунчер = Gate; определения «ядро», «общее ядро», WMI, WQL, STA, SCM, UAC
- [x] 2.3 `service-sync` Purpose: «независимо от `ProcessGuard`» → «независимо от сторожа процессов»
- [x] 2.4 Проверить грепом, что в living specs не осталось «The system SHALL», «самый молодой», «дебаунсом 2», `C:\Tools`, «v1.3 + Citrix», «presence», «top victim»
- [x] 2.5 `openspec validate --all --strict` — зелёный; EOL файлов сохранить как в базе (LF)

## 3. Документы вне спек

- [x] 3.1 `USER_INSTRUCTIONS.md`: раздел «Изменение конфигурации» переписать под `config.json` (`activeClients`, `groups`, `clientOverrides`, `startupGraceSec`) со ссылкой на спеку
- [x] 3.2 `USER_INSTRUCTIONS.md`: убрать `$Group1/$Group2` из остальных упоминаний, обновить пример строки лога на фактический (`AppArbiter <версия> started (event-driven; active: …)`)
- [x] 3.3 `docs/ARCHITECTURE.md`: заменить «эквивалент v1.3 + Citrix» на фактический дефолтный набор
- [x] 3.4 CHANGELOG: запись о выравнивании документации (без bump версии — поведение не менялось)

## 4. Бэклог (не входит в change)

- [x] 4.1 Записать в `docs/ARCHITECTURE.md` новый §9.5: интервальный дебаунс предупреждений не реализован (дедуп только по PID); если он нужен — отдельный change на код с bump версии и регрессом на Windows