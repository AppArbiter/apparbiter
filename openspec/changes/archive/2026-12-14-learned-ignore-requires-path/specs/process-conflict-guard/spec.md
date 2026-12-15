## ADDED Requirements

### Requirement: Learned ignore rule requires non-empty path

Правило `learnedRules` с `action = ignore` и пустым `pathContains` SHALL NOT действовать: `Attribute()` пропускает такие правила, `Resolve-AppConfig` не передаёт их в `LearnedSpecs` (строка `config: learned ignore без pathContains …` в логе). Правило `monitor` без пути SHALL оставаться допустимым. Причина: `FieldMatch` с пустым ограничением совпадает с любым значением, и `ignore` по одному имени отключал бы защиту для всех процессов с таким именем.

#### Scenario: Ignore without path is inert in monitor

- **WHEN** в `learnedRules` есть `{action: "ignore", name: "xray", pathContains: ""}`
- **THEN** `LearnedSpecs` его не содержит, в логе строка про пропуск; `Attribute` не вернёт `ignore` по такому правилу

#### Scenario: Ignore with path still works

- **WHEN** `{action: "ignore", name: "xray", pathContains: "C:\\Evil"}`
- **THEN** правило передаётся в монитор и действует как раньше

#### Scenario: Monitor rule without path is allowed

- **WHEN** `{action: "monitor", name: "singbox", pathContains: ""}`
- **THEN** правило передаётся в `LearnedSpecs`
