## ADDED Requirements

### Requirement: Service startup policy is set only explicitly

Политика типа запуска служб (`clientOverrides.<id>.serviceStartup`) SHALL задаваться только явным действием: вкладкой «Службы» редактора (`Set-ClientServicePolicy`) или установщиком (шаг согласия, с записью `serviceStartupOriginal`). Сохранение карточки программы (`Set-Program`) SHALL NOT добавлять `serviceStartup`. Выбор «не трогать» (`none`) SHALL удалять ключ, а override без свойств SHALL удаляться из `clientOverrides`.

#### Scenario: Card rename keeps startup policy untouched

- **WHEN** пользователь меняет название (или процессы/службы) каталожной программы в карточке
- **THEN** `clientOverrides.<id>.serviceStartup` не появляется, монитор не меняет тип запуска служб

#### Scenario: Explicit policy via Services tab

- **WHEN** `Set-ClientServicePolicy <id> manual` (или `auto`)
- **THEN** `clientOverrides.<id>.serviceStartup = manual`

#### Scenario: None removes the policy key

- **WHEN** `Set-ClientServicePolicy <id> none`
- **THEN** ключ `serviceStartup` удалён; если других свойств в override не осталось — ключ программы удаляется из `clientOverrides`; если override не было — пустой объект не создаётся
