# Tasks: installer-intro-and-components

## 1. Тексты и экран-знакомство

- [x] 1.1 Единый источник текстов: `$IntroLead`, `$ComponentCards` (что делает / защищает / не защищает), `$IntroFooter`
- [x] 1.2 `Show-IntroGui` — две карточки, цветовая маркировка, «Далее»/«Отмена»; отмена прерывает установку
- [x] 1.3 `Show-IntroConsole` — те же тексты, подтверждение продолжения

## 2. Выбор состава

- [x] 2.1 Параметр `-Components` с `ValidateSet('', 'all', 'guard', 'launcher')`
- [x] 2.2 `Resolve-ComponentsParam` — неинтерактивный дефолт `guard`, повышение до `all` при `-Launchers` (не `none`)
- [x] 2.3 `Select-ComponentsGui` (радиокнопки, дефолт «всё вместе») и `Select-ComponentsConsole`
- [x] 2.4 Предупреждение, если `-Clients` задан вместе с `-Components launcher`

## 3. Ветвление установки

- [x] 3.1 `Resolve-InteractiveSelection` принимает состав, считает «Шаг N из M» динамически
- [x] 3.2 `Select-LaunchersGui`/`Select-LaunchersConsole` принимают номер и общее число шагов для заголовка
- [x] 3.3 `Invoke-Install`: ветка сторожа (админ, задача, трей, config) и ветка лаунчера (без админа, без задачи)
- [x] 3.4 Состав `launcher` не останавливает и не удаляет ранее установленный сторож
- [x] 3.5 Понятная ошибка при отказе записи в папку данных без админ-прав

## 4. Update и Status

- [x] 4.1 `Get-InstalledComponents` — определение по задаче Планировщика и папке `launchers\`
- [x] 4.2 `Invoke-Update` обновляет только установленные компоненты; при отсутствии признаков — оба
- [x] 4.3 `Invoke-Status` показывает состав компонентов

## 5. Документация и версия

- [x] 5.1 `README.md`, `docs/QUICKSTART.md`, `USER_INSTRUCTIONS.md` — экран-знакомство, выбор состава, `-Components`
- [x] 5.2 `docs/ARCHITECTURE.md` — раздел об установщике и чек-лист регрессии
- [x] 5.3 Bump 1.8 → 1.9 в `AppArbiter.ps1`, `TrayIcon.ps1`, `AppArbiterSetup.ps1`; запись в `CHANGELOG.md`

## 6. Проверки и выкладка

- [x] 6.1 BOM + CRLF у всех `.ps1`; `tools/check-ps.ps1` без находок
- [x] 6.2 Харнесс: `Resolve-ComponentsParam`, динамическая нумерация, `Get-InstalledComponents`
- [x] 6.3 `openspec validate --all --strict`
- [x] 6.4 Коммит + push; archive change; Purpose у новых требований осмысленный
- [x] 6.5 Пересборка `apparbiter-dist`, сверка sha256 и ссылок
- [ ] 6.6 Windows-регрессия на хосте (только пользователь): знакомство, три состава, нумерация, Update поверх «только ярлыки», `-Components bogus`