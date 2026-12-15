## ADDED Requirements

### Requirement: Step notice pumps messages during index scan

Во время долгого обхода диска (`Get-ExeIndex`) карточка шага установки (`Start-StepNotice`) SHALL оставаться отзывчивой: `Get-ExeIndex` SHALL принимать `$Pump` (по умолчанию `$script:StepPump` карточки) и вызывать его каждые 50 посещённых папок; карточка SHALL создаваться без кнопки закрытия (`ControlBox = $false`).

#### Scenario: Pump called during long scan

- **WHEN** `Get-ExeIndex` обходит дерево из 60 и более папок
- **THEN** переданный `$Pump` (или `$script:StepPump` карточки) вызван не менее одного раза на 50 папок

#### Scenario: Card has no close button

- **WHEN** интерактивная установка показывает карточку шага
- **THEN** у окна нет кнопки закрытия (`ControlBox = $false`), а `Stop-StepNotice` сбрасывает `$script:StepPump`

#### Scenario: Card pump is optional

- **WHEN** установка идёт без GUI или карточка не создана
- **THEN** `$Pump` пуст и обход диска выполняется без вызова `DoEvents`
