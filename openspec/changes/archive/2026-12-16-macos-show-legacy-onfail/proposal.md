# Why

Для записи из 4 полей (без `onFail`) `show_one` печатал `onFail=block`, хотя Gate
и `apply_one` используют `warn` — пользователь видел «заблокирует», получал вопрос
(находка 60 / M41).

# What Changes

- `macos/set-AppArbiterGateCheck.sh`: в `show_one` умолчание `onFail` — `warn`.
- `macos/tests/check-cli-test.sh` 45 → 47: legacy-запись показывает `onFail=warn`
  (не `block`).
- `tools/docs-test.ps1`: якорь 267/267.

# Risks

- Записи с явным `onFail` показываются как раньше.
