## ADDED Requirements

### Requirement: OpenSpec changes are archived before release

`openspec/changes/` SHALL содержать только `archive/`: все витки архивируются до тега; `tools/release-check.py --fail-on-pending` SHALL возвращать 0, `openspec validate --all --strict` и `tools/openspec-check.py` SHALL проходить без ошибок и предупреждений, а новые требования дельт — существовать в живых спеках после архивации.

#### Scenario: No pending changes

- **WHEN** выполняется финальная проверка дерева
- **THEN** в `openspec/changes/` только `archive/`, `release-check.py --fail-on-pending` возвращает 0, `openspec list` пуст

#### Scenario: Specs and checks are clean

- **WHEN** запускаются `openspec validate --all --strict` и `openspec-check.py`
- **THEN** все спеки и архивы валидны, ошибок и предупреждений 0; требования архивированных дельт присутствуют в `openspec/specs/`
