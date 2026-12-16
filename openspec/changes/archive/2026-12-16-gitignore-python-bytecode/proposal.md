# Why

`.gitignore` не содержал правил Python: в git лежал
`tools/__pycache__/bump-version.cpython-314.pyc` (под конкретную версию
интерпретатора), и `git add -A` добавлял новый байткод (находка 67 / I5).

# What Changes

- `.gitignore`: `__pycache__/`, `*.pyc`.
- Из индекса удалён `tools/__pycache__/bump-version.cpython-314.pyc`.
- `docs.yml`: шаг «Нет байткода Python в git» (`git ls-files` + `git check-ignore`).
- `tools/docs-test.ps1`: проверки `.gitignore` и CI-шага.

# Risks

- Байткод больше не коммитится; локально генерируется заново.
