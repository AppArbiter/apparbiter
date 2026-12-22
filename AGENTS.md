# AGENTS.md — правила работы с репозиторием AppArbiter

> **Если вы агент пользователя, а не разработчик проекта** — этот файл не ваш.
> Вам нужен `docs/AGENT-GUIDE.md`: команды установки, форматы `config.json` и
> `launchers.json`, проверка `-Action Validate`, разбор логов и правила «чего нельзя».
> Машинный манифест: `docs/agent-manifest.json`.

## Что это за проект

Две платформы, один продукт:

- **Windows** — утилита на PowerShell 5.1 + inline C# (`Add-Type`). Девять `.ps1` в корне:
  `AppArbiter.ps1` (монитор), `AppArbiter.Acl.ps1` (схема ACL), `AppArbiterSetup.ps1`
  (установщик/меню), `AppArbiterConfig.ps1` (редактор конфигурации), `AppArbiterShortcuts.ps1`
  (Конструктор ярлыков), `Start-WorkApp.ps1` (лаунчер с проверкой страны), `Install-AppArbiter.ps1`,
  `Install-Tray.ps1`, `TrayIcon.ps1`. Каталог клиентов — `clients.catalog.json` (read-only),
  вход установки — `INSTALL.cmd`.
- **macOS** — только Gate (проверка страны перед запуском), POSIX `sh` в `macos/`.
  Сторожа процессов на macOS нет и не планируется: Endpoint Security требует подписи
  и notarization. Версия macOS живёт отдельно (`G_VERSION` в `macos/AppArbiterGate.sh`).

- **Нормативное поведение** — `openspec/specs/` (OpenSpec, spec-anchored): источник истины по тому, что система делает.
- **Архитектура, решения, ограничения, бэклог и regression checklist** — `docs/ARCHITECTURE.md`.

## Жёсткие ограничения

- **PowerShell 5.1, не 7.** Скрипты используют `System.Management` (WMI-события) и WinForms; в PS7 не работают. Не «модернизировать» под PS7 и не заменять WMI на `Register-ObjectEvent` без явного решения.
- **Windows-код — только Windows.** Проверка и запуск `.ps1` — на Windows 10/11 x64 с PowerShell 5.1. В Linux-ВМ разработки Windows PowerShell нет: код пишется здесь, функционально тестируется пользователем на хосте. `pwsh` 7 в ВМ — только для линтера и AST, не для проверки поведения.
- **macOS-код — POSIX `sh`, не bash.** `/bin/sh` есть в stock macOS, bash там 3.2. Запрещены конструкции bash 4+ (`declare -A`, `mapfile`, `[[`, `${var,,}`); проверяет `tools/check-sh.sh`. Файлы `.sh` — UTF-8 **без** BOM, LF. Реальные `osascript`/`open`/`plutil`/Gatekeeper в ВМ не проверить: логика гоняется с заглушками, macOS-специфика — в CI на macOS-раннере.
- **Снятие `com.apple.quarantine` запрещено.** Обёртки `.app` собираются локально установщиком, поэтому quarantine на них не попадает; скачанные бандлы так «лечить» нельзя.
- **Кодировка `.ps1` — UTF-8 with BOM.** Без BOM PowerShell 5.1 читает файл как ANSI и ломает кириллицу. После любой правки проверять BOM.
- **Логи — UTF-8 BOM**, формат строк фиксирован в `docs/ARCHITECTURE.md` §7 и `openspec/specs/logging-and-stats/`; трей парсит их регулярками. Менять формат — только синхронно в мониторе и трее.
- **Мутексы** `Global\AppArbiterMonitor_v1` (монитор) / `Local\AppArbiterTray_v1` (трей) — общий контракт монитора и трея. Переименование только парой или с правкой обоих контрактов.
- **Службы не дублировать в списках процессов** (`groups.work` / `groups.personal` в `config.json`) — ими управляет только `ServiceManager` через `ServiceController`. Массивы `$Group1/$Group2` из ранних версий удалены; конфиг теперь `activeClients` + `groups` + `clientOverrides` поверх каталога.

## Что где менять

| Файл | Ответственность | Не трогать без нужды |
|---|---|---|
| `AppArbiter.ps1` | ProcessGuard, ServiceManager, Logger, config | формат логов, имена мутексов |
| `AppArbiter.Acl.ps1` | единая схема ACL папки данных и защита скриптов | список защищаемых файлов |
| `AppArbiterConfig.ps1` | редактор конфигурации (WinForms), `-Validate`, `editor.log` | формат `config.json` v2 |
| `AppArbiterShortcuts.ps1` | Конструктор ярлыков, `launchers.json` v3, `-Validate` | формат `launchers.json`, `shortcuts.log` |
| `TrayIcon.ps1` | NotifyIcon, меню, статистика, balloon | парсинг `stats.log` / `monitor.log` |
| `Install-AppArbiter.ps1` | папка ProgramData, ACL, задача Планировщика | имя задачи и параметры запуска |
| `Install-Tray.ps1` | ярлык в Startup | — |
| `AppArbiterSetup.ps1` | меню Install/Update/Configure/Status/Uninstall, GUI и консоль, выбор компонентов и клиентов | паритет текстов GUI и консоли (общие константы), границы защиты |
| `Start-WorkApp.ps1` | гео-проба трёх сервисов, матрица вердиктов, запуск рабочего ПО | формат строки `[launcher]` в логе |
| `clients.catalog.json` | справочник клиентов (read-only) | править нельзя: затирается при Update; переопределения — в `clientOverrides` |
| `macos/AppArbiterGate.sh` | ядро Gate: проба, матрица, диалоги, лог, запуск | формат строки `[launcher]`, версия в `G_VERSION` |
| `macos/install-AppArbiterGate.sh` | сборка самодостаточных `.app`-обёрток, `launchers.conf` | маркер `AppArbiterGate.marker`, bundle id `com.apparbiter.gate.*` |
| `macos/uninstall-AppArbiterGate.sh` | удаление только своих обёрток | исходные приложения не трогать |

## Спецификации (OpenSpec)

Проект работает через OpenSpec. Навыки лежат в `.hermes/skills/` (симлинки на `.agents/skills/`), репозиторий доверен (`hermes skills trust`). Вызов навыков: `/openspec-propose`, `/openspec-apply-change`, `/openspec-archive-change`, `/openspec-explore`, `/openspec-sync-specs`, `/openspec-update-change`.

- `openspec/specs/<capability>/spec.md` — текущее поведение (SHALL + сценарии WHEN/THEN). Правится только через sync/archive изменения, не вручную «по ходу».
- `openspec/changes/<id>/` — одно изменение: `proposal.md`, `specs/` (дельты ADDED/MODIFIED/REMOVED/RENAMED), `design.md`, `tasks.md`.
- Любое изменение поведения начинается с `/openspec-propose "<что и зачем>"` (или `openspec new change <id>`), затем ревью дельты, затем `/openspec-apply-change`, затем `/openspec-archive-change` (сливает дельту в `openspec/specs/`).
- Дельта и `tasks.md` коммитятся до старта реализации, чтобы их видели все воркеры и worktree.
- Архив — в том же коммите, что bump версии и CHANGELOG. Перед тегом `openspec list` должен быть пуст: проверяет `python3 tools/release-check.py --fail-on-pending` (шаг `release.yml`).
- Структуру проверяет CI: `openspec validate --all --strict` и `python3 tools/openspec-check.py` (SHALL и сценарий у каждого требования, Purpose не TBD, `superseded_by` не в никуда, пересечение pending-витков по одному требованию, ссылки на файлы, маркеры нерешённых решений).
- Перед реализацией — **верификация спецификации (Spec Gate)**: до правки кода виток проходит `openspec validate <id> --strict`, `python3 tools/openspec-check.py --self-test` и `python3 tools/openspec-check.py`, затем сверку с кодом: каждое упомянутое имя файла/функции/параметра/ключа/дефолта/строки лога проверяется grep’ом или помечается как новое; каждое утверждение о текущем поведении сверяется с кодом, а не с документацией. Нерешённые развилки выписываются в `proposal.md` разделом «Решения, которые нужно подтвердить» (вариант + рекомендация); без ответа пользователя код не меняется. Итог — вердикт PASS/FAIL и раздел `## Spec Verification` в `proposal.md`; без PASS этап apply не начинается.
- `docs/ARCHITECTURE.md` обновляется для архитектурных решений, ограничений и regression checklist (§11); нормативные сценарии поведения живут в `openspec/specs/`.
- Структурные заголовки и SHALL/MUST — на английском; текст — на русском (см. `openspec/config.yaml`).

## Актуализация документации после изменения

После правки поведения обновляются ВСЕ затронутые слои; список обязательных файлов определяется поверхностью изменения, а не памятью:

- нормативное поведение — дельта и `openspec/specs/` (через archive), `docs/ARCHITECTURE.md` (архитектура, решения, ограничения, бэклог, regression checklist §11);
- пользовательские сценарии — `USER_INSTRUCTIONS.md`, `docs/QUICKSTART.md`, `README.md` (состав поставки = `LAYOUT`/`MACOS_LAYOUT`), для macOS — `macos/USER_INSTRUCTIONS.md`, `macos/QUICKSTART.md`, `docs/TESTING-macOS.md`;
- агентский контракт — `docs/AGENT-GUIDE.md`, `docs/agent-manifest.json`, `macos/AGENT-GUIDE.md` (команды, параметры, коды выхода, форматы, файлы, критерии проверки, safety/unknown);
- конфиги, ярлыки, логи, UI — соответствующие разделы `ARCHITECTURE`, `USER_INSTRUCTIONS`, `AGENT-GUIDE`, `docs/VPN_CLIENT_CATALOG.md`; новый runtime-файл — `$ArbRuntimeFiles` в `AppArbiter.Acl.ps1`, `LAYOUT` в `tools/build-dist.py`, `required` в `.github/workflows/release.yml`, меню трея, `README.md`;
- каждый новый факт в доках закрепляется проверкой в `tools/docs-test.ps1`; после правок — `pwsh -NoProfile -File tools/docs-test.ps1`; старые значения и формулировки ищутся grep’ом по репозиторию (кроме `CHANGELOG.md`, `openspec/changes/archive/`, `dist*`);
- правка доков, входящих в поставку, — тоже патч-релиз (bump + CHANGELOG + пересборка dist).

## Публичный репозиторий: без внутренних данных

- В коде, тестах, документации, примерах логов и сообщениях коммитов — только публичные примеры: домены RFC 2606 (`example.com`, `example.org`, `*.example`), IP RFC 5737 (`192.0.2.x`, `198.51.100.x`, `203.0.113.x`). Внутренние домены, корпоративные имена, реальные email/IP и секреты не попадают в git.
- Словарь запрещённых терминов хранится только локально: `~/.config/apparbiter/leak-words.txt` (один термин в строке, вне репозитория). Для CI его можно передать через GitHub Actions Secret `LEAK_WORDS`; в репозитории и логах значений нет.
- Локальные хуки: `git config core.hooksPath .githooks` (pre-commit проверяет staged, pre-push — историю и сообщения коммитов). Сканер: `python3 tools/leak-check.py --tracked|--staged|--history` (и `--self-test`); он же первым шагом в `.github/workflows/docs.yml`.
- Новый публичный внешний домен/email добавляется осознанно в `tools/leak-allowlist.txt`; совпадения сканер не печатает, потому что логи CI публичны.

## Проверка перед отдачей

1. Основная проверка Windows-кода — в VM, Windows не нужен: `pwsh -NoProfile -File tools/check-ps.ps1`. Парсит все `*.ps1` и гоняет PSScriptAnalyzer с `PSScriptAnalyzerSettings.psd1` (профиль совместимости Windows PowerShell 5.1). Код возврата 0 — чисто, 1 — есть находки, отдавать нельзя. pwsh 7 стоит локально (`~/.local/bin/pwsh`), проверяемый код при этом остаётся 5.1.
2. Синтаксис на Windows (финальная проверка на хосте): `powershell -NoProfile -Command "[void][System.Management.Automation.Language.Parser]::ParseFile('...',[ref]$null,[ref]$errs); $errs"`.
3. BOM: первые три байта файла — `EF BB BF`.
4. Regression checklist — `docs/ARCHITECTURE.md` §11; результат прикладывать в формате «пункт → факт/вывод из `monitor.log`».
5. Любая правка поведения проходит через OpenSpec: дельта в `openspec/changes/<id>/specs/`, после реализации — archive/sync в `openspec/specs/`. Архитектурные решения и regression checklist обновляются в `docs/ARCHITECTURE.md`.
6. `openspec validate` — зелёный по затронутым спекам/изменениям.
7. macOS-код: `sh tools/check-sh.sh` (синтаксис + запрет bash 4+), `sh macos/tests/gate-test.sh`, `sh macos/tests/install-test.sh` и `sh macos/tests/check-cli-test.sh` (проверки логики с заглушками). `macos/tests/macos-smoke.sh` — только на Darwin, на Linux пропускается.
8. BOM у `.sh` быть не должно (в отличие от `.ps1`); переводы строк — LF.

## Версии и история

- Каждое изменение поведения — запись в `CHANGELOG.md` + повышение версии. Формат — Keep a Changelog, секции «Добавлено / Изменено / Исправлено / Удалено»; до выпуска изменения копятся в `## [Не выпущено]`.
- Версия Windows живёт в `$AppVersion` в пяти файлах (`AppArbiter.ps1`, `TrayIcon.ps1`, `AppArbiterSetup.ps1`, `AppArbiterConfig.ps1`, `AppArbiterShortcuts.ps1`) и дублируется в `README.md`, `docs/ARCHITECTURE.md`, `USER_INSTRUCTIONS.md` — менять синхронно. Для смены версии есть `python3 tools/bump-version.py <X.Y.Z>`: обновляет все якоря (PS-файлы, `G_VERSION` macOS, README, ARCHITECTURE, заголовок USER_INSTRUCTIONS, пример лога в AGENT-GUIDE), вставляет раздел в CHANGELOG и запускает `docs-test`; `--dry-run` показывает список файлов, `--self-test` проверяет сам инструмент. Версия macOS (вид `macos-N.M`) независима и живёт в `G_VERSION` в `macos/AppArbiterGate.sh` (grep по номеру, а не только заголовок: макеты меню и примеры в устранении неполадок тоже содержат версию).
- SemVer: 1.x — обратно совместимые изменения; ломающее изменение контракта (имя мутекса, формат лога, ключ config) — 2.0.
- Коммит, меняющий поведение, содержит bump версии, запись в CHANGELOG и archive/sync OpenSpec в том же коммите. `git commit` и `git push` — отдельными вызовами.

## Стиль

- Минимальный дифф: не переписывать работающие блоки ради стиля.
- Все внешние вызовы (`taskkill`, `ServiceController`, файловые операции) — с логированием результата.
- Не глотать исключения молча: в лог хотя бы одна строка.
- Русский текст в UI/логах — как в текущей версии; комментарии в коде — по-русски.
