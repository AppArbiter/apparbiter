# Why

Находка 24: состав поставки в README расходился с `LAYOUT`/`MACOS_LAYOUT`;
`agent-manifest.json` хранил пути репозитория (в архивах документы лежат иначе);
ссылки на macOS-руководство вели в само-ссылку; числа проверок устарели; `AGENTS.md`
говорил о шести корневых `.ps1` (их девять) и не содержал `AppArbiterConfig.ps1`/
`AppArbiterShortcuts.ps1`; CHANGELOG 1.19.3 был заглушкой; `macos/USER_INSTRUCTIONS.md`
предлагал команды из отсутствующего `macos/tests/`; пример в `macos/AGENT-GUIDE.md` имел
формат `host=TCP …` вместо `host=tcp:…`; шаблон issue ссылался на несуществующее
меню «О программе» на macOS.

# What Changes

- `README.md`: состав Windows (18) и macOS (10) — точные имена из LAYOUT/MACOS_LAYOUT;
  вкладки редактора «Личное ПО»/«Рабочее ПО»/«Службы»; числа проверок убраны.
- Манифест уже локализуется `build-dist.py:localize_manifest` (находка 64);
  `build-dist-test.py` проверяет существование путей манифеста в обоих архивах.
- `AGENTS.md`: девять корневых `.ps1`, таблица дополнена `AppArbiter.Acl.ps1`,
  `AppArbiterConfig.ps1`, `AppArbiterShortcuts.ps1`; версия — в пяти файлах; macOS-
  харнессы без числа.
- `CHANGELOG.md`: заполнен раздел 1.19.3 по коммиту `7d06ac1`.
- `macos/USER_INSTRUCTIONS.md`: убраны команды `sh macos/tests/…` (тестов в архиве нет);
  `macos/AGENT-GUIDE.md`: `host=tcp:corp.local:443:down`;
  `.github/ISSUE_TEMPLATE/bug_report.yml`: версия macOS через `grep G_VERSION`.
- `docs-test`: +9 проверок (325/325).

# Risks

- Только документация и проверки; поведение кода не меняется.
