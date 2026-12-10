## ADDED Requirements

### Requirement: editor.log

Редактор конфигурации SHALL писать в `%ProgramData%\AppArbiter\editor.log` строки формата `YYYY-MM-DD HH:mm:ss | <message>`: запуск GUI, закрытие окна и сбой запуска с текстом исключения и позицией в скрипте. Файл SHALL входить в список файлов данных, которым монитор выдаёт `Users Modify`. Ротация не требуется.

#### Scenario: Startup logged
- **WHEN** редактор запущен из трея или вручную
- **THEN** в `editor.log` появляется строка запуска с версией и каталогом скрипта

#### Scenario: Startup failure logged
- **WHEN** запуск GUI завершился исключением до показа окна
- **THEN** в `editor.log` пишется текст ошибки и позиция в скрипте, пользователю показывается окно с ошибкой
