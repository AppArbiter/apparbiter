# Дизайн: AppArbiter Gate для macOS

Дата: 2026-12-01. Статус: предложен, ждёт утверждения.
Компонент: только **Gate**. Watch на macOS сознательно не делается.

## 1. Постановка

Перенести на macOS предзапусковую проверку страны выходного IP (`geo-launcher`, Windows v1.8):
ярлык опрашивает три сервиса гео-IP и запускает рабочее ПО только при российском выходе.
Сторож процессов (Watch) не переносится — см. §2.

Целевая аудитория: люди со **своими личными Mac**, не управляемыми организацией.
Машины для разработки у автора нет.

## 2. Почему только Gate

Watch на macOS упирается в три стены, каждая из которых ломает модель «поставил и забыл»:

1. **Перехват запуска процессов.** Endpoint Security требует managed entitlement
   `com.apple.developer.endpoint-security.client`, который Apple выдаёт отдельно на разработку
   и отдельно на распространение. Для небольшого инструмента это непроходимо.
   Обход — `eslogger` (macOS 13+), но он требует root и Full Disk Access у запускающего бинарника.
   На личном Mac незнакомого человека это почти гарантированный отказ.
2. **Остановка VPN.** VPN на Network Extension переживает закрытие приложения — туннель
   продолжает работать, процесс расширения живёт отдельно. Windows-привычка «убить процесс
   клиента» на macOS не останавливает туннель. Нужен каталог механизмов остановки под каждого
   клиента (`scutil --nc stop`, `kill`, `launchctl bootout`).
3. **Проверка.** Всё это непроверяемо без Mac.

Gate не требует ни привилегий, ни перехвата, ни остановки VPN — только исходящие HTTPS-запросы.
Поэтому он переносится, а Watch нет.

Источники:
- https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.developer.endpoint-security.client
- https://keith.github.io/xcode-man-pages/eslogger.1.html
- https://sweepformac.com/guides/mac-network-extension-corrupt
- https://github.com/ProtonVPN/ios-mac-app/issues/35

## 3. Ключевое решение: распространение без Apple Developer Program

Gatekeeper блокирует неподписанное `.app`, скачанное из интернета. Нотаризация требует платного
Apple Developer Program ($99/год), бесплатного тарифа нет. Начиная с macOS 15 Sequoia обход
«правый клик → Открыть» убран — пользователь идёт в System Settings → Privacy & Security →
Open Anyway и вводит пароль.

**Ход:** распространяется **shell-скрипт**, пользователь запускает его из Terminal, скрипт
**сам создаёт `.app`-обёртки локально**. Атрибут `com.apple.quarantine` ставится загрузчиком,
поэтому у созданного на месте бандла его нет и Gatekeeper не вызывается.

Подтверждение Apple DTS: «Gatekeeper is *not* invoked when you run a quarantined shell script
from the shell within Terminal»; про локально собранные приложения — «quarantine flags are never
set, Gatekeeper is never triggered».

Оговорка: двойной клик по скачанному скрипту в Finder идёт другим путём и Gatekeeper вызывает.
Поэтому инструкция — только «открой Terminal и выполни».

Запрещено: `xattr -dr com.apple.quarantine` на загруженной сборке — это снимает защитный
промпт без спроса пользователя.

Источники:
- https://forums.developer.apple.com/forums/thread/127709
- https://apple.stackexchange.com/questions/426846/why-am-i-able-to-run-my-own-app-without-code-signing
- https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution
- https://devshakib.jumyn.com/blog/shipping-a-macos-app-outside-the-app-store-code-signing-notarization-gatekeeper

## 4. Среда исполнения

| Решение | Обоснование |
|---|---|
| POSIX `sh` (`#!/bin/sh`) | `/bin/bash` в macOS — 3.2.57 (2007), без ассоциативных массивов и `mapfile`. zsh — шелл по умолчанию, но падает с `no matches found` на незакавыченных аргументах с `?` и `*`. POSIX-совместимый скрипт обходит обе ловушки. Все URL закавычены. |
| `/usr/bin/curl -4` | В системе с 2001 года, ставить нечего. Форс IPv4 — как на Windows: IPv6-выход даёт другой `colo` и ломает сравнение. |
| Без `jq` и без `python3` | `jq` в системе нет, `python3` появляется только с Xcode Command Line Tools. JSON-зависимость превратила бы zero-install инструмент в установку. |
| JSON через `osascript -l JavaScript` | JXA встроен в macOS с 10.10, гарантированно присутствует. Используется для разбора ответа `api.ipapi.is`. **Подлежит проверке на раннере.** |
| Плоский конфиг вместо JSON | Построчный `id\|label\|bundleid\|path` разбирается средствами шелла. |
| Без LaunchAgent | Gate работает по требованию, автозапуск не нужен. Домен `gui/$UID` и его ловушки на CI не задействуются. |

Источник по шеллам: https://myunix.org/macos/zsh-vs-bash-macos

## 5. Что переносится один в один

Три сервиса, форс IPv4, таймаут 2 с, последовательный опрос, матрица вердиктов
`ru / nonru / mixed / noanswer`, fail-closed с явным вопросом про VPN на роутере,
3-секундное окно подтверждения на успехе, перечень значений сервисов в предупреждениях,
формат строки лога. Нормативная семантика остаётся в `openspec/specs/geo-launcher/`.

## 6. Что меняется

| Windows | macOS |
|---|---|
| PowerShell 5.1 | POSIX `sh` |
| `curl.exe -4` | `/usr/bin/curl -4 --max-time 2` |
| `WScript.Shell.Popup`, флаг 4096 | `osascript -e 'display dialog …'`, `giving up after 3` |
| `.lnk` через `WScript.Shell` | `.app`-обёртка, созданная локально |
| `%ProgramData%\AppArbiter` | `~/Library/Application Support/AppArbiter` |
| `%ProgramData%\AppArbiter\launcher.log` | `~/Library/Logs/AppArbiter/launcher.log` |
| UTF-8 **с BOM** | UTF-8 **без BOM** — BOM нужен только из-за ANSI-чтения в PowerShell 5.1 |
| `launchers.json` | `launchers.conf`, плоский |
| Шаг 3 установщика | `install-AppArbiterGate.sh`, без админа |
| Запуск exe по пути | `open -b <bundle id>`, fallback `open -a "<Name>"` |

## 7. Каталог рабочего ПО под Mac

- **NGate** — клиент под macOS есть, Monterey и новее, ARM и x86-64.
  https://cpdn.cryptopro.ru/content/ngate/client-user-guide/source/client-ngate-user-guide/user-mac-os/concept-chapter-client-macos-info.html
- **IVA Connect Desktop** — macOS в официальном списке ОС.
  https://iva.ru/docs/desktop/v27.0
- **Citrix Workspace** — под macOS есть, но исключён из лаунчеров, как и на Windows.
- **Onyx** — наличие клиента под macOS **не подтверждено**. Уточнить у пользователей;
  до подтверждения в каталог не включать.

Поиск — в `/Applications` и `~/Applications`, по bundle id и по имени. Ненайденное пропускается
с сообщением, установка не прерывается.

## 8. Разделение проверки

Машины нет, поэтому работа делится на две части, и граница между ними фиксируется заранее.

**Проверяемо здесь, на Linux:**
- разбор ответов трёх сервисов и нормализация страны;
- матрица вердиктов, включая `mixed` и `noanswer`;
- разбор и запись плоского конфига;
- формат строки лога;
- генерация `Info.plist` и скрипта-обёртки как текста;
- логика выбора программ и мест размещения.

Харнесс — по образцу Windows-версии (`setup-components-test.ps1`), но на шелле.

**Проверяемо только на macOS:**
- `osascript`-диалоги, поведение `giving up after` и возврат кнопок;
- `open -b` / `open -a`;
- запуск созданной `.app`-обёртки и отсутствие промпта Gatekeeper;
- разбор JSON через JXA;
- извлечение иконки целевого приложения.

Площадка: **GitHub Actions, `macos-latest`, публичный репозиторий** — стандартные macOS-раннеры
в публичных репозиториях бесплатны. Решение принято пользователем.
https://macbox.build/guides/github-macos-runner-cost

Публикация репозитория — **отдельный шаг с отдельным подтверждением**: перед выкладкой
проверяется содержимое (имена рабочего ПО, внутренние пути, каталог клиентов). В рамках
реализации этого change репозиторий не публикуется.

## 9. Версионирование

macOS-ветка живёт в поддереве `macos/` со своей версией `1.0`. Windows-версия остаётся `1.9`,
её поведение не меняется. В `CHANGELOG.md` — отдельная секция `## [macos-1.0]`.
`AGENTS.md` обновляется: область проекта перестаёт быть «только Windows».

## 10. Границы и честные ограничения

- Защищает только от запуска при **уже включённом** VPN на роутере. Не от включения VPN во
  время работы, не от запуска мимо ярлыка, не от VPN с российским выходом, не от split-routing.
- Запуск мимо ярлыка на macOS ничем не ограничивается — Watch отсутствует.
- Наличие клиента Onyx под macOS не подтверждено.
- Поведение JXA-разбора и отсутствие промпта Gatekeeper на конкретной версии macOS подлежит
  проверке на раннере; до этого они считаются непроверенными.