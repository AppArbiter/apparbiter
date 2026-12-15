# Задачи

- [x] 1.1 `Resolve-AppConfig`: пустой `activeClients` → режим ожидания, дефолт только без ключа/файла
- [x] 1.2 Редактор: текст предупреждения валидатора
- [x] 1.3 `service-policy-test.ps1` 151 → 157; `config-editor-test.ps1` 270 → 272; `docs-test` 208 → 210
- [x] 1.4 ARCHITECTURE §3.4, USER_INSTRUCTIONS; OpenSpec MODIFIED «Active client selection»
- [ ] 1.5 Живая проверка на Windows: `activeClients: []` → перезапуск монитора → в `monitor.log`
      строка про режим ожидания, WQL-подписки и конфликтов нет; конфиг без ключа → дефолтный набор
