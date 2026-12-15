## ADDED Requirements

### Requirement: Launcher locations chosen this run override previous

Места ярлыков при переустановке (`Get-MergedLauncherLocations`) SHALL иметь приоритет: собственные места записи (сторож — рабочий стол) → места, выбранные в этом запуске (непустые) → прежние `locations` из `launchers.json` (только если в этом запуске места не заданы). Создание ярлыков и удаление устаревших SHALL идти по фактическим местам записи (`$recLocs`), поэтому смена desktop → startmenu переносит ярлык, а не оставляет старый.

#### Scenario: Move shortcut from desktop to start menu

- **WHEN** прежняя запись `ngate` имела `locations: ["desktop"]`, переустановка с `locations: ["startmenu"]`
- **THEN** новая запись `locations: ["startmenu"]`, ярлык создан в startmenu, старый desktop-ярлык удалён

#### Scenario: Move back

- **WHEN** прежняя запись `locations: ["startmenu"]`, запуск с `desktop`
- **THEN** запись получает `desktop`, ярлык Пуска удалён

#### Scenario: Empty current keeps previous

- **WHEN** в этом запуске места не заданы (`@()`)
- **THEN** используются прежние `locations` записи

#### Scenario: Guard keeps own location

- **WHEN** запись сторожа (собственные `locations: ["desktop"]`), в запуске выбрано `startmenu`
- **THEN** у сторожа остаётся рабочий стол (регрессия)

#### Scenario: Default when nothing previous

- **WHEN** прежней записи нет и места не заданы
- **THEN** список мест пуст
