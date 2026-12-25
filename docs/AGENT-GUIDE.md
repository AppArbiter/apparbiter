# AppArbiter: руководство для агента

Читайте этот файл, если вы агент и настраиваете AppArbiter на компьютере
пользователя. Здесь команды, форматы и критерии проверки. Разработку проекта
описывает `AGENTS.md` — этот файл для другой задачи.

Машинный манифест с теми же данными: `docs/agent-manifest.json`.

- Проект: <https://github.com/AppArbiter/apparbiter>
- Последний опубликованный релиз: <https://github.com/AppArbiter/apparbiter/releases/latest>
- Версия в коде: `$AppVersion` в `AppArbiter.ps1`, macOS — `G_VERSION`; сверка: `python3 tools/release-check.py`
- Почта: <apparbiterwg@gmail.com>

## 1. Что делает программа

AppArbiter запрещает одновременную работу программ из двух групп:

- **рабочее ПО** — NGate, IVA Connect, Onyx, Citrix;
- **личный VPN** — Happ, FlClash, INCY, v2rayN и другие.

| Компонент | Действие | Платформа |
|---|---|---|
| **Watch** | Гасит конфликтующий процесс по событию старта. Синхронизирует службы. Ведёт статистику. | Windows |
| **Gate** | Проверяет страну выходного IP и доступность хоста перед запуском ярлыка. | Windows, macOS |

Watch не делает сетевых запросов. Gate читает ответы трёх публичных geo-IP сервисов.
Компоненты не отправляют данные наружу.

## 2. Правила безопасности

Вы МОЖЕТЕ:

- устанавливать, обновлять и удалять программу командами установщика;
- читать и править `config.json` и `launchers.json`, если монитор остановлен;
- создавать ярлыки, описанные в `launchers.json`;
- читать логи.

Вы НЕ ДОЛЖНЫ:

- менять тип запуска служб без согласия пользователя. Штатные пути: `-Silent`
  и `-KeepServiceStartup`;
- удалять `C:\ProgramData\AppArbiter` без флага `-KeepData`;
- править рабочие скрипты и `clients.catalog.json`. На них стоит запрет записи;
- записывать пароли, токены и ключи в логи или в конфиг;
- удалять старые ярлыки пользователя.

Если прав администратора нет, `-Action Install` завершится с ошибкой. Попросите
пользователя подтвердить запрос UAC.

## 3. Установка (Windows)

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\AppArbiterSetup.ps1 -Action Install -Silent
powershell -NoProfile -ExecutionPolicy Bypass -File .\AppArbiterSetup.ps1 -Action Status -Json
```

Проверьте поля JSON:

- `components.guard = true`;
- `task.state` равно `Ready` или `Running`;
- `processes.monitor` больше нуля;
- `config.present = true`.

Если условие не выполнено, установка не завершена. Прочитайте `monitor.log`.

## 4. Параметры установщика

```text
-Action Install|Update|Uninstall|Status|Validate|Configure
-Json                                   вывод в JSON для Status и Validate

-Clients default|all|<id>,<id>          набор отслеживаемых клиентов
-Components all|guard|launcher          что установить
-Launchers all|none|<id>,<id>           ярлыки рабочего ПО
-LauncherLocations desktop,startmenu    куда положить ярлыки
-PersonalGuard happ|incy|none           ярлык личного VPN со сторожем рабочего VPN
                                        (создаётся один ярлык на рабочем столе)
-GuardMethod tcp|ping|http              способ сторожевой проверки (по умолчанию tcp)
-GuardHost <имя|IP>                     рабочий хост, доступный только из-под рабочего VPN
-GuardPort 443                          порт для tcp и http
-GuardUrl <url>                         адрес для http; пусто — http://хост:порт/
-Silent                                 без вопросов; службы выбранных клиентов → «Вручную»

При установке с ярлыками в выводе две служебные строки — «Ищу установленные программы…»
и «Программы каталога найдены: …». Это ход установки, а не ошибка.
-KeepServiceStartup                     не менять типы запуска служб
-TrayOnly | -KeepData                   только трей; сохранить данные при удалении
```

Проверенные наборы команд:

```powershell
# только сторож процессов
-Action Install -Components guard -Clients default -Silent

# только ярлыки Gate для рабочего ПО
-Action Install -Components launcher -Launchers all -LauncherLocations desktop -Silent

# личный VPN не должен запускаться при включённом рабочем
-Action Install -Components launcher -PersonalGuard happ -GuardMethod tcp `
  -GuardHost corp.local -GuardPort 443 -Silent

# обновление без изменения политики служб
-Action Update -KeepServiceStartup -Silent

# удаление с сохранением конфига и логов
-Action Uninstall -KeepData
```

Тихий `-Action Update -Silent` восстанавливает ранее запущенный трей; если трея до
обновления не было, он не запускается.

На чистой машине (нет задачи сторожа и папки `launchers`) `-Action Update` отказывает
с кодом 1: `AppArbiter не установлен — выполните -Action Install.`

## 5. Проверка конфигурации

Выполните одну команду:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\AppArbiterSetup.ps1 -Action Validate -Json
```

Прочитайте поля:

- `ok = true` — ошибок нет;
- `config.ok` и `config.output` — результат проверки `config.json`;
- `launchers.issues[]` — замечания по ярлыкам. `level = "error"` — ошибка,
  `level = "warn"` — предупреждение;
- `launchers.present = false` — файла `launchers.json` нет (установка «только Watch»):
  это не ошибка, `ok` остаётся `true`, код выхода `0`.

Код выхода: `0` — ошибок нет, `1` — ошибки есть.

Отдельная проверка только `config.json`:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File "C:\ProgramData\AppArbiter\AppArbiterConfig.ps1" -Validate
```

Отдельная проверка только `launchers.json` конструктором (без GUI):

```powershell
powershell -NoProfile -STA -ExecutionPolicy Bypass -File .\AppArbiterShortcuts.ps1 -Validate
```

Проверяются дубли и пустые `id`/`label`/`exePath`, `check.type`, `country.mode`/`code`
(ISO 3166-1 alpha-2), `host.method`/`host`/`expect`, порт 1..65535, `timeoutSec` 1..30,
`onFail`, `onSuccess` и `locations` ⊆ `desktop|startmenu`. Код выхода: `0` — ошибок нет, `1` — есть
ошибки, файл не найден или JSON не читается.

## 6. Файлы и форматы

Папка данных: `C:\ProgramData\AppArbiter`.

| Файл | Назначение |
|---|---|
| `config.json` | `schemaVersion: 2`; `activeClients`, `groups[]`, `clientOverrides{}`, `customClients[]`, `serviceCheckSec`, `startupGraceSec` |
| `launchers.json` | `version: 3`; массив `apps[]` |
| `clients.catalog.json` | каталог клиентов, 40 записей, только чтение |
| `launchers\Start-WorkApp.ps1` | исполняемая часть ярлыков |
| `AppArbiter.Acl.ps1` | единая схема прав на папку данных (dot-source из монитора и установщика): список защищаемых скриптов, правила `Users`, защита/снятие защиты; скрипты `AppArbiter*.ps1`, `TrayIcon.ps1`, `clients.catalog.json` и лаунчер — `Deny` записи для `Users` |
| `monitor.log`, `stats.log`, `tray.log`, `launcher.log`, `editor.log` | диагностика |

Запись ярлыка:

```json
{
  "id": "happ",
  "label": "Happ",
  "exePath": "C:\\Program Files\\Happ\\Happ.exe",
  "args": "",
  "check": {
    "country": { "enabled": false, "mode": "allow", "code": "RU" },
    "host": {
      "enabled": true, "method": "tcp", "host": "corp.local",
      "port": 443, "url": "", "expect": "down", "timeoutSec": 2
    },
    "onFail": "block",
    "onSuccess": "launch"
  },
  "locations": ["desktop"]
}
```

Значения:

- `country.mode`: `allow` — страна должна совпасть с `code`; `deny` — должна отличаться.
- `country.code`: ISO 3166-1 alpha-2.
- `host.expect`: `up` или `down`. Значение `down` включает сторож рабочего VPN.
- `onFail`: `block` — не запускать; `warn` — спросить; `allow` — пускать и писать в лог.
- `onSuccess`: `launch` — запустить после отчёта 5 с с кнопкой «Запустить» и обратным
  отсчётом (по умолчанию, поля может не быть);
  `ask` — спросить «Запустить …?» (Нет → `action=cancel`).

Каталог `clients.catalog.json` содержит поля `id`, `label`, `category`,
`defaultGroup`, `confidence`, `match[]`, `service`.

## 7. Ярлык без GUI

1. Добавьте запись в `launchers.json`. Сохраните существующие записи.
2. Создайте ярлык командой:

```powershell
$data = 'C:\ProgramData\AppArbiter'
$lnkPath = Join-Path ([Environment]::GetFolderPath('Desktop')) 'Happ (проверка VPN).lnk'
$ws = New-Object -ComObject WScript.Shell
$lnk = $ws.CreateShortcut($lnkPath)
$lnk.TargetPath = "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe"
$lnk.Arguments = '-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "' +
    (Join-Path $data 'launchers\Start-WorkApp.ps1') + '" -App happ'
$lnk.WorkingDirectory = 'C:\Program Files\Happ'
$lnk.IconLocation = 'C:\Program Files\Happ\Happ.exe,0'
$lnk.WindowStyle = 7
$lnk.Description = 'AppArbiter: не запускать Happ, если включён рабочий VPN'
$lnk.Save()
```

3. Выполните `-Action Validate -Json`. Все записи должны быть без ошибок.

## 8. Логи и доказательство работы

`monitor.log` — запуск, конфликты, службы:

```text
2026-12-11 14:37:59.433  [arb]  service rule: ngateclient -> ngatetunservice (initially running, up 7243s — observe only, service untouched)
2026-12-11 14:37:59.436  [arb]  service rule: Happ -> HappService (initially stopped)
2026-12-11 14:37:59.533  [arb]  AppArbiter 1.20.96 started (event-driven; active: Happ, NGate; services: HappService, ngatetunservice)
2026-12-11 14:41:02.115  [arb]  conflict: victim='xray' (pid=5312) [newcomer]
2026-12-11 14:45:10.010  [arb]  service: HappService started
```

- `service rule:` — в скобках судьба правила на старте монитора: `initially running, up Ns — observe only, service untouched`
  (клиент работает дольше 60 с — службу монитор не трогает до его перезапуска), `initially running, up Ns — service start pending after grace`
  (клиент стартовал менее 60 с назад — служба будет запущена после grace при необходимости), `initially stopped` (клиент не запущен).
- `service: <служба> started|stopped` — итоговая операция монитора со службой (трей показывает её балуном).

`launcher.log` — одно решение Gate на строку:

```text
[launcher] 2026-12-11 14:30:12 app=happ verdict=skip services=-|host=TCP corp.local:443:down action=launch
```

- `action`: `launch`, `override`, `manual`, `cancel`, `error`, `noexe`.
- `verdict`: код страны, `mixed`, `noanswer` или `skip`.

Проверка сторожа рабочего VPN:

1. Выключите рабочий VPN. Запустите ярлык. Ожидайте `host=…:down action=launch`.
2. Включите рабочий VPN. Запустите ярлык. Ожидайте окно с подсказкой и
   `host=…:up action=cancel`.

### Общие ядра и неопознанные процессы

Ядра `xray`, `sing-box`, `mihomo`, `openvpn`, `v2ray` встречаются у нескольких клиентов —
монитор различает их по уточнениям матчера (`parentName`, `pathContains`,
`cmdlineContains`), а не только по имени.

- `xray` с родителем `Happ` (или `v2rayN`) — процесс этого клиента: обычный конфликт,
  окно без вопроса (`conflict: victim='xray' (pid=…) [newcomer]`).
- Процесс с именем ядра активного личного клиента, но без подходящего матчера и без
  правила в `learnedRules`, — `ambiguous`:
  - рабочая группа работает, процесс стартует → kill-first (`taskkill /F /T`, лог
    `conflict: victim='xray' (pid=…) [ambiguous, kill-first]`), пишется
    `pending-decision.json`, трей спрашивает «мониторить клиента / не реагировать»;
  - неопознанный процесс уже работает, стартует рабочая программа → закрывается она
    как новичок (`[newcomer]`, окно «Закрыто: …`) **без вопроса**: `ambiguous` (как и
    любой не-`ignore`) считается «личная группа работает»;
  - рабочая группа не запущена → старт ничего не делает, только `start: xray (pid=…)`.
- Ответ трея — в `config.json.learnedRules` и `learned-rules.txt` (`name` + `pathContains`
  = папка exe; `ignore` — не трогать, `monitor` — считать личным). Монитор перечитывает
  файл на ходу (watchdog каждые 5 с, `learned rules reloaded: N`), перезапуск не нужен
  (находка 10).
- «Статус приложений» (трей) — `Get-StatusProcesses`: те же слои (каталог или встроенная
  копия → customClients → clientOverrides → activeClients), уточнения матчеров и `learnedRules`
  (`monitor` виден, `ignore` скрыт) по `Win32_Process` (путь, родитель, командная строка);
  чужой `xray` в список не попадает (находка 53). Окно разбито на разделы «Рабочее ПО» и
  «Личное ПО» (плюс learned/прочее), `serviceOnly`-процессы (например, `happd`) скрыты.
- Документация в папке программы (`C:\ProgramData\AppArbiter`): `QUICKSTART.md`, `LICENSE`
  и `docs\` (USER_INSTRUCTIONS, ARCHITECTURE, VPN_CLIENT_CATALOG, AGENT-GUIDE, agent-manifest)
  копируются установщиком при Install и Update; трей открывает их пунктами «Открыть папку
  программы» и «Открыть QUICKSTART.md» (над «О программе»).
- Записи каталога «Xray-core CLI» и «sing-box CLI» — голые матчеры по имени, в
  `activeClients` по умолчанию не входят; добавили в наблюдаемые — любой процесс с этим
  именем считается личным без вопросов.

## 9. macOS (только Gate)

```sh
mkdir -p ~/AppArbiterGate
tar -xzf ~/Downloads/AppArbiter-<версия>-macos.tar.gz -C ~/AppArbiterGate
cd ~/AppArbiterGate
sh install-AppArbiterGate.sh --app "/Applications/Happ.app" \
    --guard-host corp.local --guard-method tcp --guard-port 443
sh set-AppArbiterGateCheck.sh happ
sh uninstall-AppArbiterGate.sh
```

Пути:

- конфиг: `~/Library/Application Support/AppArbiter/launchers.conf`, 15 полей через `|`;
- лог: `~/Library/Logs/AppArbiter/launcher.log`.

Каталог установщика: CryptoPro NGate, IVA Connect, Onyx (рабочее ПО), Happ, INCY,
Pepper VPN, HitVPN (личный VPN); поиск — подстрока имени бандла без учёта регистра по
всем `.app`, при нескольких совпадениях установщик спрашивает номер. После каталога
диалог предлагает ярлык для любой другой программы. Агенту — флаги `--app`/`--guard-*`
без вопросов (тот же результат).

UNKNOWN: обёртки `.app`, диалоги `osascript` и Gatekeeper проверяются только на
машине с macOS. Сторожа процессов на macOS нет. Сторож рабочего VPN проверяет хост
только в момент запуска.

## 10. Диагностика

| Симптом | Что проверить |
|---|---|
| Конфликт не гасится | `-Action Status -Json`; `task.state`; строку `started` в `monitor.log`; имя процесса в каталоге |
| Служба осталась «Автоматически» | тип запуска в реестре и `serviceStartupOriginal` в `config.json`; повторите `-Action Update` с согласием |
| Редактор не открывается | `tray.log` (`editor: запуск …`) и `editor.log` |
| Ярлык не запускает программу | `launcher.log`: `action=noexe` — неверный `exePath`; `action=cancel` — не прошла проверка |
| Gate блокирует всегда | `host.expect`, доступность хоста, `country.code` и фактическую страну |
| «Нет ответа от сервисов» | сеть или файрвол. Конфиг исправен: Gate спросит пользователя |
| Рабочая программа закрывается сразу, хотя личный VPN не запущен | запущен неопознанный процесс с именем ядра (`xray`…): см. «Общие ядра и неопознанные процессы», `[ambiguous]`/`learnedRules` в `monitor.log` |

## 11. Отчёт пользователю

Сообщите: что установлено, каких клиентов отслеживает программа, какие ярлыки
созданы, где лежат логи, что осталось проверить вручную. Если что-то не удалось,
приведите точную команду и текст ошибки. Не догадывайтесь о причине.

## 12. Публичный репозиторий и примеры

Если готовите примеры конфигов, логов, баг-репорты или правки кода, не используйте
реальные внутренние домены, корпоративные имена и адреса. Для примеров берите
`example.com`/`*.example`, `192.0.2.x` и подобные зарезервированные значения.
Запрещённые термины для локальной проверки лежат в `~/.config/apparbiter/leak-words.txt`
(файл не коммитится). Проверка: `python3 tools/leak-check.py --tracked`; хуки —
`git config core.hooksPath .githooks`.
