# AppArbiter Gate для macOS — руководство

Страница проекта: <https://github.com/AppArbiter/apparbiter>
Последний опубликованный релиз: <https://github.com/AppArbiter/apparbiter/releases/latest>
Почта: <apparbiterwg@gmail.com>

Короткая версия — `QUICKSTART.md`. Здесь полное описание: параметры, форматы
файлов, поведение, ограничения и диагностика. Для настройки агентом без диалогов —
`AGENT-GUIDE.md`.

## Что это

Только компонент **Gate**: проверка перед запуском программы по ярлыку-обёртке.
Сторож процессов (**Watch**), трей и статистика есть в Windows-версии; на macOS их
нет, `monitor.log` и `stats.log` не создаются.

Gate спрашивает три публичных сервиса, в какой стране выходной IP, и, если задано,
проверяет доступность хоста — TCP-порт, ping или HTTP-ответ 200. Если условие не
выполнено, ярлык не запускает программу или спрашивает пользователя.

Данные никуда не отправляются: Gate только читает ответы сервисов. Логи пишутся
локально.

## Требования

- macOS 13 и новее;
- `/bin/sh` и `/usr/bin/curl` — есть в системе;
- `jq`, `python3`, Homebrew и Command Line Tools не нужны;
- права администратора не нужны.

## Установка из каталога

```sh
mkdir -p ~/AppArbiterGate
tar -xzf ~/Downloads/AppArbiter-<версия>-macos.tar.gz -C ~/AppArbiterGate
cd ~/AppArbiterGate
sh install-AppArbiterGate.sh
```

Скрипт запускайте **из Terminal**, а не двойным кликом в Finder: двойной клик по
загруженному скрипту вызывает Gatekeeper.

Установщик ищет программы в `/Applications` и `~/Applications` по имени бандла
(подстрока, без учёта регистра) и печатает перед поиском два списка: рабочее ПО и
личный VPN. Каталог:

| id | Программа | Группа |
|---|---|---|
| `ngate` | CryptoPro NGate | рабочее ПО |
| `iva` | IVA Connect | рабочее ПО |
| `onyx` | Onyx | рабочее ПО |
| `happ` | Happ | личный VPN |
| `incy` | INCY | личный VPN |
| `pepper` | Pepper VPN | личный VPN |
| `hitvpn` | HitVPN | личный VPN |

Если по имени нашлось несколько приложений (например, Happ в `/Applications` и
`~/Applications`), установщик показывает нумерованный список путей и отдельно
спрашивает, какое приложение обернуть: `0` — пропустить, Enter — первое, неверный
номер переспрашивается. При одном совпадении печатается путь и вопрос
«Создать обёртку для …? [Y/n]».

Для рабочего ПО проверка по умолчанию — страна RU. Для личного VPN установщик
спрашивает, включать ли сторож рабочего VPN (см. ниже); если сторож не нужен,
обёртка личного VPN создаётся без проверок: личный VPN меняет страну выхода,
проверка RU и запрет запуска ему не подходят.

Pepper VPN (Paper Media LLC) и HitVPN (OverwinTest) на macOS ставятся из Mac App
Store в `/Applications`; установщик находит их как остальные приложения — по имени
бандла. Для личного VPN, которого нет в каталоге, используйте `--app` или
диалоговый шаг ниже.

Citrix на macOS не поддерживается.

## Обёртка любой программы

Без флагов установщик после обхода каталога спрашивает «Создать ярлык для другой
программы? [y/N]». При ответе `y` он показывает нумерованный список всех `.app`
из `/Applications` и `~/Applications` (пункт `0` — ввести путь вручную; можно
перетащить приложение из Finder), затем тип проверки: `1` — страна RU (по
умолчанию), `2` — сторож рабочего VPN (способ, хост, порт/URL), `3` — без
проверок; и место размещения. `id` и подпись берутся из имени бандла, как у
`--app`. Шаг можно повторять, пока вы не ответите `n`.

Тот же результат без диалогов:

```sh
sh install-AppArbiterGate.sh --app /Applications/Notes.app
sh install-AppArbiterGate.sh --app "/Applications/Google Chrome.app" --to both --yes
```

- `--to desktop` (по умолчанию), `userapps` (`~/Applications`) или `both`;
- `--yes` — не спрашивать подтверждений и перезаписывать существующие обёртки;
- `--help` — справка;
- идентификатор записи образуется из имени бандла: `Notes` → `notes`,
  `Google Chrome` → `google-chrome`. Для не-ASCII имени — `app-<8 hex>` (md5 имени);
  при совпадении слагов (`A B` и `A-B` → `a-b`) второму добавляется хеш-суффикс
  `a-b-<8 hex>`, id печатается в выводе установщика.

Обёртки собираются локально и не получают `com.apple.quarantine`. Снимать карантин
с загруженных файлов не требуется. Если macOS всё же предупреждает о разработчике:
правый клик по обёртке → «Открыть» → «Открыть».

## Сторож рабочего VPN

Сценарий: личный VPN нельзя включать, пока работает рабочий. Признак рабочего VPN —
доступность хоста, который виден только из-под него. Проверка требует, чтобы хост
был **недоступен**; иначе запуск блокируется.

```sh
sh install-AppArbiterGate.sh --app "/Applications/Happ.app" \
    --guard-host corp.local --guard-method tcp --guard-port 443
sh install-AppArbiterGate.sh --app "/Applications/INCY.app" \
    --guard-host iva.corp --guard-method http --guard-url https://iva.corp/health
```

Ключи: `--guard-host` (обязателен), `--guard-method tcp|ping|http` (по умолчанию
`tcp`), `--guard-port` (по умолчанию 443), `--guard-url` (для http).

Если на вопрос установщика о стороже ответить «нет» (или не указать хост), обёртка
личного VPN создаётся без проверок вовсе.

При срабатывании сторож показывает: «Похоже, рабочий VPN включён: хост, доступный
только из-под него, отвечает. Закройте рабочий VPN перед запуском личного.»

## Проверки и их настройка

У записи две независимые проверки.

**Страна выхода.** Код — ISO 3166-1 alpha-2; направление — «должна быть» (`allow`)
или «должна быть НЕ» (`deny`):

```sh
sh set-AppArbiterGateCheck.sh ngate --country allow --code RU   # по умолчанию
sh set-AppArbiterGateCheck.sh ngate --country deny  --code RU
sh set-AppArbiterGateCheck.sh ngate --country off
```

**Доступность хоста.** Три способа, по умолчанию выключена:

```sh
sh set-AppArbiterGateCheck.sh ngate --host tcp  --host-name corp.local --host-port 443 --host-expect up
sh set-AppArbiterGateCheck.sh ngate --host ping --host-name 10.0.0.1 --host-expect down
sh set-AppArbiterGateCheck.sh ngate --host http --host-name corp.local --host-port 8443 \
    --host-url https://corp.local/health --host-expect up
sh set-AppArbiterGateCheck.sh ngate --host off
```

- `tcp` открывает TCP-соединение (`nc -z`), таймаут по умолчанию 3 с;
- `ping` шлёт один ICMP-пакет — часто режется файрволами;
- `http` ждёт код 200; пустой URL означает `http://хост:порт/`;
- `--host-expect down` требует, чтобы хост не отвечал (сторож рабочего VPN).

**Поведение при провале:** `--on-fail block` — не запускать; `warn` — спросить
(по умолчанию для записей старого формата); `allow` — пускать и писать в лог.

**Порт и URL.** Порт используется способами `tcp` и `http`. Для `http` при пустом
URL адрес собирается как `http://хост:порт/`; если нужен другой путь или https,
задайте `--host-url`.

Посмотреть настройки:

```sh
sh set-AppArbiterGateCheck.sh          # список записей
sh set-AppArbiterGateCheck.sh ngate    # проверки одной записи
```

## Поведение при запуске

| Что ответили сервисы | Поведение по умолчанию (`allow RU`, `on-fail block`) |
|---|---|
| Все — Россия | Окно «Регион RU — запускаю …», автозакрытие через 3 с, запуск |
| Все — не Россия | «Страна выхода: NL. Ожидалось: должна быть RU», запуск заблокирован |
| Страны разные | «Сервисы проверки гео-IP вернули разные страны», нужно подтверждение |
| Никто не ответил | «Нет ответа от сервисов проверки гео-IP», нужно подтверждение |

При `on-fail warn` вместо блокировки окно с кнопкой «Всё равно запустить». При
`on-fail allow` запуск происходит, результат пишется в лог.

Если включена и проверка хоста, её результат добавляется второй строкой:
«Проверка хоста tcp corp.local:443: недоступен, ожидалось — доступен».

## Файлы

| Путь | Назначение |
|---|---|
| `~/Library/Application Support/AppArbiter/launchers.conf` | конфиг обёрток, 15 полей |
| `~/Library/Logs/AppArbiter/launcher.log` | лог запусков, UTF-8 без BOM |

Формат `launchers.conf`, поля через `|`:

```text
id|label|bundleid|path|country_enabled|country_mode|country_code|host_enabled|host_method|host_host|host_port|host_url|host_expect|host_timeout|onFail
```

- `country_mode`: `allow` или `deny`; `country_code` — ISO 3166-1 alpha-2;
- `host_method`: `tcp`, `ping` или `http`; `host_expect`: `up` или `down`;
- `onFail`: `block`, `warn` или `allow`.

Записи старого формата (четыре поля) работают: недостающие поля получают значения
по умолчанию — страна RU, `allow`, хост выключен, `onFail=warn`. Некорректные
значения откатываются к этим же умолчаниям, а не ломают запуск.

Строка лога:

```text
[launcher] 2026-12-01 14:30:12 app=ngate verdict=ru services=cf:RU|ipapi:RU|ipinfo:RU action=launch
```

`action`: `launch`, `override`, `manual`, `cancel`, `error`, `noexe`.
`verdict`: код страны, `mixed`, `noanswer` или `skip`.

## Переустановка

Повторный запуск установщика сохраняет настройки проверок: при слиянии конфига
поля 5–15 берутся из существующей записи того же id. Если проверку задали в этом
же запуске (`--guard-*` или ответ на вопрос), применяются новые значения. Записи,
созданные вручную, не удаляются.

## Удаление

```sh
sh uninstall-AppArbiterGate.sh
```

Удаляются только обёртки AppArbiter Gate, `launchers.conf` и `launcher.log`.
Исходные приложения и их данные не трогаются.

## Границы защиты

Gate защищает только от запуска при уже включённом VPN на роутере. Он не защищает от:

- включения VPN во время работы программы;
- запуска программы в обход обёртки;
- VPN с российским выходным IP;
- split-routing на роутере, когда рабочие адреса идут мимо туннеля;
- включения рабочего VPN после старта личного (сторож проверяет только момент запуска).

## Диагностика

| Симптом | Что проверить |
|---|---|
| Ярлык не открывает программу | `launcher.log`: `action=noexe` — неверный путь; `action=cancel` — не прошла проверка |
| Gate блокирует всегда | `host_expect`, доступность хоста, `country_code` и фактическую страну |
| «Нет ответа от сервисов» | сеть или файрвол; конфиг исправен, Gate спросит пользователя |
| Нет окна вообще | `log show --last 5m --predicate 'process == "AppArbiterGate"' --info` |
| Обёртка не запускается после загрузки архива | снять карантин: `xattr -dr com.apple.quarantine ~/Desktop/"AppArbiter Gate — …"` |

## Проверка сборки без macOS

Тесты логики Gate (`gate-test.sh`, `install-test.sh`, `check-cli-test.sh`) и проверка
переносимости `check-sh.sh` лежат в исходном репозитории проекта и в пользовательский
архив не входят. Реальные `osascript`-диалоги, JXA-разбор JSON, `open -b`/`open -a`,
генерация `.app` и поведение Gatekeeper проверяются только на macOS (CI-раннер);
сценарии для живого Mac — `TESTING.md`.