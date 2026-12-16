## ADDED Requirements

### Requirement: Update refuses on clean machine

`Get-InstalledComponents` SHALL различать четыре состояния: `none` (нет ни задачи сторожа, ни каталога `launchers`), `guard`, `launcher`, `all`. `-Action Update` на состоянии `none` SHALL отказывать с кодом 1 и сообщением «AppArbiter не установлен — выполните -Action Install.» до запроса прав и любых изменений файлов или задач; ложное сообщение «Файлы обновлены; config.json сохранён» не выводится.

#### Scenario: Four installed states

- **WHEN** `Get-InstalledComponents` проверяет задачу и `launchers`
- **THEN** без обоих — `none`, только задача — `guard`, только `launchers` — `launcher`, оба — `all`

#### Scenario: Update on clean machine fails

- **WHEN** `-Action Update` запущен при состоянии `none`
- **THEN** ошибка «AppArbiter не установлен — выполните -Action Install.», код 1, права не запрашиваются, файлы и задачи не меняются, строки про сохранённый `config.json` нет

#### Scenario: Partial install still updates

- **WHEN** установлен только сторож, только ярлыки или оба компонента
- **THEN** обновляются только установленные компоненты, как раньше
