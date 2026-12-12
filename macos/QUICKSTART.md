# AppArbiter Gate для macOS — быстрый старт

Версия `macos-1.2`. Только компонент **Gate**: проверка страны выходного IP перед
запуском рабочего ПО. Сторожа процессов (**Watch**) на macOS нет — `monitor.log`
и `stats.log` не создаются.

## Что это решает

На Mac нет ни процесса, ни адаптера, ни маршрута, по которым можно было бы
заметить VPN, включённый на роутере. Gate спрашивает три внешних сервиса, в какой
стране выходной IP, и не даёт запустить рабочую программу при не-RU.

## Требования

- macOS 13 и новее;
- `/bin/sh` и `/usr/bin/curl` — есть в системе;
- `jq`, `python3`, Homebrew и Command Line Tools **не нужны**;
- права администратора **не нужны**;
- установленное рабочее ПО: CryptoPro NGate или IVA Connect. Citrix не поддерживается.

## Скачать

Страница проекта — <https://github.com/AppArbiter/apparbiter>, последняя версия —
<https://github.com/AppArbiter/apparbiter/releases/latest>, почта —
<apparbiterwg@gmail.com>.

Готовый архив — в [Releases](https://github.com/AppArbiter/apparbiter/releases/latest):
**`AppArbiter-<версия>-macos.tar.gz`** (только Gate). Контрольная сумма лежит рядом,
в файле `AppArbiter-<версия>-macos.tar.gz.sha256`.

```sh
mkdir -p ~/AppArbiterGate
tar -xzf ~/Downloads/AppArbiter-<версия>-macos.tar.gz -C ~/AppArbiterGate
```

Windows-архив `AppArbiter-<версия>-win.zip` содержит сторож процессов (Watch) и трей;
файлы macOS в него не входят. Исходники — в папке `macos/` репозитория.

## Установка

Скрипт нужно запускать **из Terminal**, а не двойным кликом в Finder: двойной клик
по загруженному скрипту вызывает Gatekeeper.

```sh
cd /путь/к/папке-с-файлами-Gate
sh install-AppArbiterGate.sh
```

Установщик найдёт рабочее ПО в `/Applications` и `~/Applications`, спросит
подтверждение по каждой программе и предложит место для обёртки: рабочий стол
(по умолчанию) или дополнительно `~/Applications`.

Установщик знает четыре программы: рабочее ПО **NGate** и **IVA Connect** и личный
VPN **Happ** и **INCY**. Для личных он спрашивает, включать ли сторож рабочего VPN:
рабочий хост должен быть **недоступен** (значит рабочий VPN выключен), иначе ярлык
не запустит программу.

Любую другую программу можно обернуть явно — поиск по каталогу тогда не выполняется:

```sh
sh install-AppArbiterGate.sh --app /Applications/Notes.app
sh install-AppArbiterGate.sh --app "/Applications/Google Chrome.app" --to both --yes
```

`--to` — `desktop` (по умолчанию), `userapps` (`~/Applications`) или `both`;
`--yes` — не спрашивать подтверждений. Сторож рабочего VPN включается флагами:

```sh
sh install-AppArbiterGate.sh --app "/Applications/Happ.app" \
    --guard-host corp.local --guard-method tcp --guard-port 443
sh install-AppArbiterGate.sh --app "/Applications/INCY.app" \
    --guard-host iva.corp --guard-method http --guard-url https://iva.corp/health
```

`--guard-method` — `tcp` (по умолчанию), `ping` или `http`; `--guard-port` — порт,
`--guard-url` — адрес для http. Идентификатор записи в конфиге образуется
из имени программы (`Notes` → `notes`, `Google Chrome` → `google-chrome`).

Обёртки собираются **локально**, поэтому не получают атрибут
`com.apple.quarantine` и не вызывают промпт Gatekeeper. Снимать quarantine
с загруженных файлов не требуется и не делается.

## Использование

Запускайте рабочее ПО через обёртку **«AppArbiter Gate — …»**, а не напрямую.

Поведение зависит от настроек проверки (`--country allow|deny`, `--on-fail`).

| Что ответили сервисы | Поведение по умолчанию (`allow RU`, `on-fail block`) |
|---|---|
| Все — Россия | Окно «Регион RU — запускаю …», автозакрытие через 3 с, запуск |
| Все — не Россия | «Страна выхода: NL. Ожидалось: должна быть RU», запуск заблокирован |
| Страны разные | «Сервисы проверки гео-IP вернули разные страны», требуется подтверждение |
| Никто не ответил | «Нет ответа от сервисов проверки гео-IP», требуется подтверждение |

При `on-fail warn` вместо блокировки окно с кнопкой «Всё равно запустить»; при
`on-fail allow` запуск происходит, а результат пишется только в лог. Второй блок
строки — проверка хоста: «Проверка хоста tcp corp.local:443: недоступен, ожидалось — доступен».

## Файлы

| Путь | Назначение |
|---|---|
| `~/Library/Application Support/AppArbiter/launchers.conf` | Конфиг обёрток: 15 полей, см. ниже |
| `~/Library/Logs/AppArbiter/launcher.log` | Лог запусков, UTF-8 без BOM |

Формат строки лога совпадает с Windows-версией:

```text
[launcher] 2026-12-01 14:30:12 app=ngate verdict=ru services=cf:RU|ipapi:RU|ipinfo:RU action=launch
```

Значения `action`: `launch`, `override`, `manual`, `cancel`, `error`, `noexe`.

## Удаление

```sh
sh uninstall-AppArbiterGate.sh
```

Удаляются только обёртки AppArbiter Gate, их конфиг и лог. Исходные приложения
NGate / IVA Connect и их данные не трогаются.

## Границы защиты

Gate защищает **только** от запуска при уже включённом VPN на роутере. Он **не**
защищает от:

- включения VPN во время работы программы;
- запуска программы в обход обёртки;
- VPN с российским выходным IP;
- split-routing на роутере, когда рабочие адреса идут мимо туннеля.

## Проверка

Локально (Linux или macOS), без сети и GUI:

```sh
sh macos/tests/gate-test.sh        # логика Gate
sh macos/tests/check-cli-test.sh   # конструктор проверок
sh macos/tests/install-test.sh     # установка, --app и удаление на фейковых бандлах
sh tools/check-sh.sh               # синтаксис и переносимость
```

Реальные `osascript`-диалоги, JXA-разбор JSON, `open -b`/`open -a`, генерация
`.app` и поведение Gatekeeper проверяются только на macOS — см. CI
(`.github/workflows/macos.yml`).

## Проверки перед запуском

У каждой обёртки две независимые проверки — как в Windows-версии.

**Страна выхода.** По умолчанию требуется RU. Направление и код меняются:

```sh
sh set-AppArbiterGateCheck.sh ngate --country deny --code RU   # пускать только при НЕ-RU
sh set-AppArbiterGateCheck.sh ngate --country allow --code NL  # пускать только при NL
sh set-AppArbiterGateCheck.sh ngate --country off              # не проверять страну
```

Код — ISO 3166-1 alpha-2 (`RU`, `NL`, `US`). Проверка опрашивает три публичных
geo-ip сервиса; если они ответили разными странами или не ответили — Gate спросит,
запускать ли программу.

**Доступность хоста.** Три способа, по умолчанию выключена:

```sh
sh set-AppArbiterGateCheck.sh ngate --host tcp  --host-name corp.local --host-port 443 --host-expect up
sh set-AppArbiterGateCheck.sh ngate --host ping --host-name 10.0.0.1 --host-expect down
sh set-AppArbiterGateCheck.sh ngate --host http --host-name corp.local --host-port 8443 \
    --host-url https://corp.local/health --host-expect up
sh set-AppArbiterGateCheck.sh ngate --host off
```

`tcp` открывает TCP-соединение (nc), `ping` шлёт один ICMP-пакет (часто режется
файрволами), `http` ждёт код 200. `--host-expect down` — наоборот, требует, чтобы
хост не отвечал (удобно проверять, что VPN на роутере выключен).

**Что делать при провале:** `--on-fail block` (не пускать), `--on-fail warn`
(спросить, по умолчанию), `--on-fail allow` (пускать всегда, только писать в лог).

Посмотреть текущие настройки:

```sh
sh set-AppArbiterGateCheck.sh          # список записей
sh set-AppArbiterGateCheck.sh ngate    # проверки одной записи
```

Файл настроек — `~/Library/Application Support/AppArbiter/launchers.conf`,
формат: `id|label|bundleid|path|country_enabled|country_mode|country_code|`
`host_enabled|host_method|host_host|host_port|host_url|host_expect|host_timeout|onFail`.
