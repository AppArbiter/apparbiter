## ADDED Requirements

### Requirement: Work group matchers honor refinements

Монитор SHALL учитывать уточнения матчеров (`pathContains`/`parentName`/`cmdlineContains`) для обеих групп: `Resolve-AppConfig` SHALL передавать work-матчеры в `MatcherSpecs` с группой `work`; процесс SHALL считаться рабочим только при совпадении с work-матчером (`WorkProcessMatches`, `WorkRunning`); `Attribute()` SHALL пропускать work-матчеры. Имя без уточнений SHALL совпадать с любым путём; без work-матчеров в старом `MatcherSpecs` монитор SHALL синтезировать голые матчеры.

#### Scenario: Refined work matcher checks process path

- **WHEN** рабочая программа имеет матчер `generic` с `pathContains: "CorpApp"`
- **THEN** `generic` из папки `CorpApp` считается рабочим, `generic` из другой папки — нет (лог `не совпал с уточнениями рабочего матчера`)

#### Scenario: Plain work name matches any path

- **WHEN** work-матчер без уточнений (например `ngateclient`)
- **THEN** процесс с этим именем считается рабочим при любом пути (поведение прежнее)

#### Scenario: Shared name falls through to personal

- **WHEN** имя есть и в work-матчерах с уточнением, и в personal
- **THEN** процесс, не подошедший под work-уточнение, обрабатывается как личный (обычная ветка `_personalNames`)

#### Scenario: Attribute ignores work matchers

- **WHEN** процесс с личным именем проверяется `Attribute()`
- **THEN** work-матчеры не делают его `personal`

#### Scenario: Legacy specs get plain work matchers

- **WHEN** в `MatcherSpecs` нет work-записей для имён из `WorkNames`
- **THEN** `Start()` добавляет голые work-матчеры, поведение прежнее
