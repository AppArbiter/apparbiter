## ADDED Requirements

### Requirement: Git ignores Python bytecode

Репозиторий SHALL не отслеживать байткод Python (`__pycache__/`, `*.pyc`): `.gitignore` содержит эти шаблоны, а CI (`docs.yml`) SHALL проверять, что `git ls-files` не содержит `__pycache__`/`.pyc`, и что `tools/__pycache__/probe.pyc` игнорируется.

#### Scenario: No tracked bytecode

- **WHEN** проверяется индекс git
- **THEN** `git ls-files | grep -E '__pycache__|\.pyc$'` пуст

#### Scenario: Bytecode ignored

- **WHEN** создан `tools/__pycache__/probe.pyc`
- **THEN** `git check-ignore` подтверждает игнорирование, CI-шаг зелёный
