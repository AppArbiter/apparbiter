# AppArbiter Gate на macOS: руководство для агента

Читайте этот файл, если вы агент и настраиваете AppArbiter на Mac пользователя.
Здесь команды, форматы и критерии проверки. Для человека — `QUICKSTART.md`
и `USER_INSTRUCTIONS.md`. Машинный манифест — `agent-manifest.json`.

Проект: <https://github.com/AppArbiter/apparbiter>
Последний опубликованный релиз: <https://github.com/AppArbiter/apparbiter/releases/latest>
Почта: <apparbiterwg@gmail.com>

## 1. Что делает Gate

Gate — обёртка `.app`, которая перед запуском программы проверяет:

- страну выходного IP (три публичных geo-IP сервиса);
- доступность хоста: `tcp host:port`, `ping` или `http` (код 2xx/3xx после редиректов).

Если условие не выполнено, программа не запускается или Gate спрашивает
пользователя (`onFail`: `block`, `warn`, `allow`).

Сторожа процессов (Watch) на macOS нет: Gate проверяет только момент запуска.

## 2. Правила

Вы МОЖЕТЕ:

- устанавливать и удалять обёртки скриптами из этой папки;
- менять проверки через `set-AppArbiterGateCheck.sh`;
- оборачивать любую программу флагом `--app`;
- читать `launcher.log` и `launchers.conf`.

Вы НЕ ДОЛЖНЫ:

- удалять обёртки через Finder вместо `uninstall-AppArbiterGate.sh`;
- менять системные настройки VPN, профили и ключи;
- запускать `sudo` для установки Gate: права администратора не нужны;
- записывать пароли и токены в `launchers.conf` или в лог.

## 3. Установка

```sh
mkdir -p ~/AppArbiterGate
tar -xzf ~/Downloads/AppArbiter-<версия>-macos.tar.gz -C ~/AppArbiterGate
cd ~/AppArbiterGate
sh install-AppArbiterGate.sh --app /Applications/Notes.app
```

Флаги: `--app <путь.app>` (можно несколько раз), `--to desktop|userapps|both`,
`--yes` (без подтверждений), `--guard-host <хост>` (сторож рабочего VPN: хост должен
быть НЕдоступен), `--guard-method tcp|ping|http`, `--guard-port`, `--guard-url`.

`id` при `--app` — ASCII-слаг из имени; для не-ASCII имени или коллизии слагов
(`A B` / `A-B`) добавляется `app-<md5>` / `-<md5>`; id печатается в выводе.

Каталог установщика без флагов: CryptoPro NGate, IVA Connect, Onyx (рабочее ПО),
Happ, INCY, Pepper VPN, HitVPN (личный VPN). Поиск — подстрока имени бандла без
учёта регистра в `/Applications` и `~/Applications`, находятся ВСЕ совпадения;
при нескольких установщик спрашивает номер приложения. После каталога установщик
предлагает в диалоге ярлык для любой другой программы (список `.app` или ручной
путь, тип проверки, место). Агенту удобнее флаги `--app` — они не задают вопросов.
Citrix на macOS не поддерживается.

Проверка после установки:

```sh
grep G_VERSION ~/AppArbiterGate/AppArbiterGate.sh    # версия ядра, вид macos-N.M
sh set-AppArbiterGateCheck.sh                        # список id
sh set-AppArbiterGateCheck.sh notes                  # проверки записи
ls ~/Desktop | grep 'AppArbiter Gate'
```

## 4. Настройка проверок

```sh
sh set-AppArbiterGateCheck.sh notes --country allow --code RU
sh set-AppArbiterGateCheck.sh notes --country deny  --code RU
sh set-AppArbiterGateCheck.sh notes --country off
sh set-AppArbiterGateCheck.sh notes --host tcp  --host-name corp.local --host-port 443 --host-expect up
sh set-AppArbiterGateCheck.sh notes --host ping --host-name 10.0.0.1 --host-expect down
sh set-AppArbiterGateCheck.sh notes --host http --host-name corp.local --host-port 8443 \
    --host-url https://corp.local/health --host-expect up
sh set-AppArbiterGateCheck.sh notes --host off
sh set-AppArbiterGateCheck.sh notes --on-fail block|warn|allow
```

Значения:

- `country.mode`: `allow` — страна должна совпасть с кодом; `deny` — отличаться;
- `country.code`: ISO 3166-1 alpha-2;
- `host.method`: `tcp`, `ping`, `http`; `host.expect`: `up` или `down`;
- `down` — это сторож «рабочий VPN выключен»;
- `onFail`: `block` — не запускать, `warn` — спросить, `allow` — пускать и писать в лог.

## 5. Файлы

| Путь | Назначение |
|---|---|
| `~/Library/Application Support/AppArbiter/launchers.conf` | 15 полей через `|` |
| `~/Library/Logs/AppArbiter/launcher.log` | лог запусков, UTF-8 без BOM |

Поля `launchers.conf`:

```text
id|label|bundleid|path|country_enabled|country_mode|country_code|host_enabled|host_method|host_host|host_port|host_url|host_expect|host_timeout|onFail
```

Записи старого формата (четыре поля) работают: страна RU, `allow`, хост выключен,
`onFail=warn`. Некорректные значения откатываются к этим умолчаниям.

## 6. Лог и доказательство работы

```text
[launcher] 2026-12-12 14:30:12 app=notes verdict=RU services=cf:RU|ipapi:RU|ipinfo:RU|host=tcp:corp.local:443:down action=launch
```

- `action`: `launch`, `override`, `manual`, `cancel`, `error`, `noexe`;
- `verdict`: код страны, `mixed`, `noanswer` или `skip`.

Проверка сторожа рабочего VPN:

1. Хост недоступен → запуск, в логе `host=…:down action=launch`.
2. Хост доступен → блокировка и подсказка, в логе `host=…:up action=cancel`.

## 7. Диагностика

| Симптом | Что проверить |
|---|---|
| Ярлык не открывает программу | `launcher.log`: `action=noexe` — неверный путь; `action=cancel` — не прошла проверка |
| Gate блокирует всегда | `host_expect`, доступность хоста, `country_code` и фактическую страну |
| «Нет ответа от сервисов» | сеть или файрвол; конфиг исправен, Gate спросит пользователя |
| Нет окна вообще | `log show --last 5m --predicate 'process == "AppArbiterGate"' --info` |
| macOS не запускает обёртку | `xattr -dr com.apple.quarantine ~/Desktop/"AppArbiter Gate — …"` |

## 8. Удаление

```sh
cd ~/AppArbiterGate && sh uninstall-AppArbiterGate.sh
```

Удаляются обёртки, `launchers.conf` и `launcher.log`. Исходные приложения и их
данные не трогаются.

UNKNOWN: диалоги `osascript`, Gatekeeper на живом Mac и фактические bundle id
сторонних клиентов проверяются только на машине с macOS; клиент INCY помечен как
непроверенный на практике.

## 9. Отчёт пользователю

Сообщите: какие программы обёрнуты, какие проверки заданы, где лог, что осталось
проверить вручную. Если что-то не удалось, приведите точную команду и текст ошибки. Окно-отчёт при успехе и `onFail = allow` имеет кнопку «Запустить» и закрывается через 5 секунд; живого отсчёта нет.