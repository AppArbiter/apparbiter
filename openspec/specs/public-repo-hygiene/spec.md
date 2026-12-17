# public-repo-hygiene Specification

## Purpose

Правила публичного репозитория AppArbiter: в код, тесты, документацию, примеры логов и историю не должны попадать внутренние домены, корпоративные имена, реальные email/IP и секреты. Словарь запрещённых терминов и локальные проверки хранятся вне репозитория, а сканер и CI блокируют нарушения до публикации.

## Requirements

### Requirement: Public examples only

Публичные файлы репозитория (код, тесты, документация, примеры логов и сообщения коммитов) SHALL использовать только зарезервированные примеры: домены RFC 2606 (`example.com`, `example.org`, `*.example`) и IP RFC 5737. Внутренние домены, корпоративные имена, реальные email/IP и секреты SHALL NOT попадать в git.

#### Scenario: Reserved example for a test host

- **WHEN** в тестовых данных или документации нужен пример хоста
- **THEN** используется домен из RFC 2606 или IP из RFC 5737, а не реальный внутренний адрес

#### Scenario: Real internal host appears

- **WHEN** в публичном файле появился домен вне allowlist или приватный IP
- **THEN** проверка публичного кода завершается ошибкой и указывает файл, строку и правило

### Requirement: Private term dictionary

Список запрещённых терминов SHALL храниться только вне репозитория: в локальном файле `~/.config/apparbiter/leak-words.txt` и/или в GitHub Actions Secret `LEAK_WORDS`. Значения словаря SHALL NOT коммититься и SHALL NOT выводиться в логах. Проверка SHALL искать термины без учёта регистра как подстроку, включая вхождение в другое слово или фразу.

#### Scenario: Term inside another word

- **WHEN** термин из словаря встречается как часть другого слова или фразы
- **THEN** проверка фиксирует нарушение и блокирует коммит или push

#### Scenario: Dictionary stays private

- **WHEN** проверка выполняется локально или в CI
- **THEN** значения терминов отсутствуют в репозитории и в выводе проверки

### Requirement: Leak check enforcement

Репозиторий SHALL предоставлять сканер `tools/leak-check.py` с режимами `--staged`, `--tracked`, `--history` и `--self-test`. Хуки `.githooks/pre-commit` и `.githooks/pre-push` SHALL запускать проверку до коммита и push; CI SHALL запускать `--tracked` на каждом push и pull request. Вывод SHALL содержать только файл, строку и правило, без значения совпадения. Новый публичный внешний домен или email SHALL добавляться в `tools/leak-allowlist.txt` осознанно.

#### Scenario: Pre-commit blocks violation

- **WHEN** в staged-файле найдено запрещённое слово, домен, IP или секрет
- **THEN** pre-commit завершается с ошибкой и коммит не создаётся

#### Scenario: CI runs on every push

- **WHEN** выполняется push или pull request
- **THEN** шаг CI запускает сканер и падает при нарушении

### Requirement: Git ignores Python bytecode

Репозиторий SHALL не отслеживать байткод Python (`__pycache__/`, `*.pyc`): `.gitignore` содержит эти шаблоны, а CI (`docs.yml`) SHALL проверять, что `git ls-files` не содержит `__pycache__`/`.pyc`, и что `tools/__pycache__/probe.pyc` игнорируется.

#### Scenario: No tracked bytecode

- **WHEN** проверяется индекс git
- **THEN** `git ls-files | grep -E '__pycache__|\.pyc$'` пуст

#### Scenario: Bytecode ignored

- **WHEN** создан `tools/__pycache__/probe.pyc`
- **THEN** `git check-ignore` подтверждает игнорирование, CI-шаг зелёный

### Requirement: Catalog matches reference table

`clients.catalog.json` и `docs/VPN_CLIENT_CATALOG.md` SHALL быть согласованы: `confidence` соответствует маркеру таблицы (`⚠️` → `varies`, `🟡` → `check`, только `✅` → `verified`), служба AmneziaVPN указана как `AmneziaVPN-service`.

#### Scenario: Confidence matches markers

- **WHEN** сверяются `clients.catalog.json` и таблица `docs/VPN_CLIENT_CATALOG.md`
- **THEN** `Hiddify` (✅/⚠️) имеет `varies`, остальные строки соответствуют своим маркерам

#### Scenario: AmneziaVPN service name

- **WHEN** читается строка AmneziaVPN
- **THEN** служба указана как `AmneziaVPN-service`

### Requirement: User instructions match shipped behavior

`USER_INSTRUCTIONS.md` SHALL соответствовать фактическому поведению: примеры `config.json` — `schemaVersion: 2`, пункты меню трея и вкладки редактора совпадают с кодом, примеры строк `monitor.log`/`stats.log` — с форматами `ProcessGuard.Log`/`LogStat`, ручное удаление — через `-Action Uninstall`, dev-ссылки (`openspec/`, `tools/`, `macos/tests/`) и устаревшая история версий отсутствуют.

#### Scenario: Menu and editor documented

- **WHEN** `docs-test` сверяет статические пункты меню `TrayIcon.ps1`
- **THEN** каждый пункт (включая «Редактор конфигурации…», «Конструктор ярлыков…», «О программе») найден в `USER_INSTRUCTIONS.md`, а вкладки «Личное ПО»/«Рабочее ПО»/«Службы» описаны без старой галочки «наблюдать»

#### Scenario: Logs and removal are real

- **WHEN** проверяются примеры логов и удаления
- **THEN** `stats.log` показан как `yyyy-MM-dd HH:mm:ss  <victim>` (≈0,95 МБ в год), примеры служб существуют в `AppArbiter.ps1`, ручное удаление — через `-Action Uninstall` (не `Remove-Item` по папке с Deny), dev-ссылки отсутствуют

#### Scenario: No self links in distribution

- **WHEN** собирается Windows-архив
- **THEN** `fix_links` не переписывает ссылку на сам файл, `build-dist-test.py` проверяет отсутствие само-ссылок

### Requirement: Architecture document matches code

`docs/ARCHITECTURE.md` SHALL описывать фактическое поведение текущей версии: `schemaVersion` 2, актуальные вкладки редактора («Личное ПО»/«Рабочее ПО»/«Службы») и запуск его без `-WindowStyle Hidden` с `-STA`, фактические строки `monitor.log`/`stats.log`, стартовую проверку всех личных процессов, реализованные `customClients` и редактор, `macos-15-intel` в CI; устаревшие числа проверок и термины (`WScript.Shell.Popup`, дебаунс, `macos-latest`) отсутствуют.

#### Scenario: No stale architecture facts

- **WHEN** `docs-test` читает `docs/ARCHITECTURE.md`
- **THEN** в нём нет `schemaVersion": 1`, `WScript.Shell.Popup`, «дебаунс», «самый молодой», `macos-latest`, старых вкладок и чисел проверок; есть `schemaVersion: 2`, новые вкладки, `macos-15-intel`, реальные примеры логов и дефолт personal = Happ, FlClash, v2rayN

#### Scenario: Editor and ACL described as implemented

- **WHEN** проверяются разделы про редактор и ACL
- **THEN** описаны запуск с `-STA` без `-WindowStyle Hidden`, `editor.log` в `$DataDir`, пять защищённых скриптов, реализованные `customClients` и редактор

### Requirement: Distribution layout and docs stay in sync

`README.md` SHALL перечислять точный состав архивов, совпадающий с `LAYOUT` (18 файлов) и `MACOS_LAYOUT` (10 файлов); `docs/agent-manifest.json` SHALL локализоваться при сборке так, чтобы все пути `docs` существовали внутри архива; `AGENTS.md` SHALL перечислять все корневые `.ps1`; `CHANGELOG.md` не содержит заглушек «(опишите изменение)»; macOS-документы и шаблон issue SHALL не ссылаться на отсутствующие в архиве пути.

#### Scenario: README composition matches builder

- **WHEN** `docs-test` сравнивает перечни состава архивов в `README.md` с `LAYOUT` и `MACOS_LAYOUT`
- **THEN** множества имён совпадают (18 и 10 файлов)

#### Scenario: Agent-facing docs have no dead paths

- **WHEN** проверяются AGENTS, macOS-руководства и шаблон issue
- **THEN** AGENTS перечисляет все корневые `.ps1`, `macos/USER_INSTRUCTIONS.md` не содержит команд из отсутствующего `macos/tests/`, пример Gate — `host=tcp:…`, а версия macOS берётся через `grep G_VERSION`

#### Scenario: Manifest paths exist in archives

- **WHEN** собираются zip и tar.gz
- **THEN** `localize_manifest` приводит `docs` манифеста к раскладке архива, `build-dist-test.py` подтверждает существование каждого пути

### Requirement: OpenSpec changes are archived before release

`openspec/changes/` SHALL содержать только `archive/`: все витки архивируются до тега; `tools/release-check.py --fail-on-pending` SHALL возвращать 0, `openspec validate --all --strict` и `tools/openspec-check.py` SHALL проходить без ошибок и предупреждений, а новые требования дельт — существовать в живых спеках после архивации.

#### Scenario: No pending changes

- **WHEN** выполняется финальная проверка дерева
- **THEN** в `openspec/changes/` только `archive/`, `release-check.py --fail-on-pending` возвращает 0, `openspec list` пуст

#### Scenario: Specs and checks are clean

- **WHEN** запускаются `openspec validate --all --strict` и `openspec-check.py`
- **THEN** все спеки и архивы валидны, ошибок и предупреждений 0; требования архивированных дельт присутствуют в `openspec/specs/`

### Requirement: Feedback docs stay in sync

Руководства SHALL описывать фактическое меню трея («Открыть папку программы», «Открыть QUICKSTART.md»), разделы «Статус приложений», автора и MIT в «О программе», копирование `QUICKSTART.md`/`docs/` в папку программы и поведение поля страны Конструктора ярлыков; `clients.catalog.json` SHALL помечать `happd` как `serviceOnly`, а `docs-test` SHALL проверять это соответствие.

#### Scenario: Docs match UI and catalog

- **WHEN** запущен `docs-test`
- **THEN** проверяются новые пункты меню, разделы статуса, автор/MIT, блок документации в QUICKSTART, копирование документации установщиком и `serviceOnly` для `happd`

### Requirement: History leak scan is batched and memoized

`tools/leak-check.py --history` SHALL читать blob'ы одним процессом `git cat-file --batch`, кэшировать результат `check_line` по строке и использовать быстрые префильтры (ASCII-нормализация, суффиксный поиск в allowlist, маркеры токенов); результаты SHALL совпадать с построчной проверкой, а `--self-test`, `--staged`, `--tracked` и `--history` SHALL сохранять прежние правила и вывод.

#### Scenario: Faster history scan preserves findings

- **WHEN** выполняется `python3 tools/leak-check.py --history`
- **THEN** полный проход читает объекты через один `git cat-file --batch`, повторяющиеся строки проверяются один раз, а находки в старых blob'ах, сообщениях коммитов и тегов те же, что у построчного сканера

#### Scenario: Fast path keeps all rules

- **WHEN** строка содержит URL/email/домен/приватный IP/токен/слово из словаря
- **THEN** `--self-test` и `check_line` возвращают те же правила, что и до оптимизации; вывод не раскрывает совпадение
