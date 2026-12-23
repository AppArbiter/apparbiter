# Why

В установщиках Windows и macOS вопрос про рабочий хост («Рабочий хост (имя или IP):») не
показывает, что именно вводить, — пользователь останавливается на этом шаге. В Конструкторе
ярлыков пример уже есть (`host22.example.com`), но он расходится с тем, что пользователь
видит в установщике, и с примером, который он сам использует. Пользователь попросил один
пример — `mob22.example.com` — во всех подсказках про хост: в установщиках обеих платформ
и в Конструкторе (заменить `host22.example.com`). Вариант подсказки согласован: В1 —
«Рабочий хост (имя или IP, например mob22.example.com): » (без квадратных скобок: в скриптах
скобки означают дефолт для Enter, а у хоста дефолта нет).

# What Changes

- macOS `macos/install-AppArbiterGate.sh`, `ask_guard_questions`: текст вопроса
  «Рабочий хост (имя или IP, например mob22.example.com): ». Поведение (дефолты, ветка
  пустого хоста) не меняется.
- Windows `AppArbiterSetup.ps1`:
  - консоль `Resolve-PersonalGuardConsole`: `Read-Host 'Рабочий хост (имя или IP, например mob22.example.com)'`;
    во вводном тексте — «Хост вводите сами: например, mob22.example.com (внутренний адрес рабочего портала).»;
  - окно шага ярлыков `Select-LaunchersGui`: подпись поля «Рабочий хост (имя или IP)» не меняется
    (надпись ограничена шириной колонки 200 px и пример в неё не влезает); пример добавляется
    в постоянную подсказку под блоком («Хост вводите сами — например, mob22.example.com
    (внутренний адрес рабочего портала). …») и в разбор «Что это?» (шаг 1).
- Windows `AppArbiterShortcuts.ps1`, карточка: подсказка «Например: mob22.example.com или
  https://mob22.example.com/health» (было `host22…`).
- Тесты: `macos/tests/install-test.sh` (вопрос содержит пример), `tools/launcher-guard-test.ps1`
  (подсказка карточки; фикстуры `Resolve-HostInput` переведены на `mob22`), `tools/install-flow-test.ps1`
  (консольный вопрос, подсказка и «Что это?» окна), `tools/docs-test.ps1` (пример в `USER_INSTRUCTIONS.md`).
- Доки: `USER_INSTRUCTIONS.md` (пример в описании Конструктора), `docs/ARCHITECTURE.md` §11
  (пример в пункте регрессии).
- Спека `geo-launcher`: требование «Shortcut builder host input» — пример `mob22.example.com`
  вместо `host22.example.com` (текст требования и примеры полей в сценариях; имена сценариев
  и семантика без изменений). Спека `macos-gate` не цитирует тексты вопросов установщика — дельты нет.

# Risks

- Только тексты: разбор ввода (`Resolve-HostInput`, `gate_check_guard`), дефолты и записи
  `launchers.json`/`launchers.conf` не меняются. Пример — поддомен `example.com` (RFC 2606),
  `tools/leak-check.py` его пропускает.

## Spec Verification

Дата: 2026-12-23. Вердикт: PASS.

- `openspec validate host-hint-example --strict` — ok; `python3 tools/openspec-check.py --self-test`
  и `python3 tools/openspec-check.py` — без предупреждений (см. tasks 1.1).
- Сверка с кодом: `macos/install-AppArbiterGate.sh:295` (вопрос хоста), `:286-331`
  (`ask_guard_questions`); `AppArbiterSetup.ps1:1482-1542` (`Resolve-PersonalGuardConsole`,
  `Read-Host` на `:1521`, вводный текст `:1490`), `:1691-1697` (`$lblH`/`$txtH`, ширина 200),
  `:1710-1721` (`$lblGuardHint`), `:1727-1752` («Что это?»); `AppArbiterShortcuts.ps1:729`
  (`$hintHost`); `openspec/specs/geo-launcher/spec.md:954-987` (требование, пример `host22` на `:956`);
  `USER_INSTRUCTIONS.md:268`, `docs/ARCHITECTURE.md:748`; проверки: `tools/launcher-guard-test.ps1:169`,
  `tools/install-flow-test.ps1:167-175`, `macos/tests/install-test.sh:193-203`, `tools/docs-test.ps1`.
- Сценарий → проверка: «Bare host with TCP» / «Bare host with HTTP» / «Full URL with HTTP» /
  «Host with port and path without scheme» / «Scheme rejected for TCP» / «Ping ignores port» —
  юнит `Resolve-HostInput` в `tools/launcher-guard-test.ps1` (фикстуры на `mob22`); пример
  в подсказке карточки — статика там же; вопросы установщиков — `macos/tests/install-test.sh`
  и `tools/install-flow-test.ps1`; доки — `tools/docs-test.ps1`. WinForms-окно на Linux не
  исполняется — правка текстов окна проверяется статически, ручная проверка на Windows — у пользователя.
- Открытые решения: нет (вариант В1 и охват «macOS и Windows» согласованы с пользователем).
- Затронутые документы: `USER_INSTRUCTIONS.md`, `docs/ARCHITECTURE.md`, `CHANGELOG.md`.
