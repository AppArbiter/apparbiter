# Почему

Находка 04 аудита (критично): `Set-Program` (сохранение карточки каталожной программы
в редакторе) дописывал `clientOverrides.<id>.serviceStartup = 'manual'`, если ключа не
было. Смена только названия программы на вкладке «Программы» молча включала политику
«Вручную»: монитор на следующем тике переводил службы программы в `Manual` и гасил их
без GUI, а `serviceStartupOriginal` не заполнялся — после удаления тип не возвращался.
Политика «Вручную» по замыслу задаётся вкладкой «Службы» (`Set-ClientServicePolicy`)
или установщиком (шаг согласия). Заодно (находка 67 в отчёте): «не трогать» (`none`)
оставляло пустой объект `clientOverrides.<id> = {}`.

# Что меняется

- `AppArbiterConfig.ps1` `Set-Program`: блок, добавлявший `serviceStartup = 'manual'`,
  удалён — карточка политику не задаёт.
- `Set-ClientServicePolicy`: при `none` убирает `serviceStartup`; если в override не
  осталось свойств — удаляет ключ программы из `clientOverrides` (и не создаёт пустой
  объект, если override не было).
- Спека `service-sync`: ADDED «Service startup policy is set only explicitly».
- `docs/ARCHITECTURE.md` (уточнение к `clientOverrides`).
- Тесты: `config-editor-test.ps1` 157 → 166 (живой `Set-Program` + `Set-ClientServicePolicy`).

# Риски

- Установки, где карточка успела молча включить `manual`, сохраняют своё значение в
  конфиге; пользователь может снять его на вкладке «Службы» («не трогать»).
