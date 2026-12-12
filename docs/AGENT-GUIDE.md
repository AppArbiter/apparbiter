# AppArbiter: инструкция для агента

Документ для ИИ-агента, у которого есть доступ к компьютеру пользователя. Цель —
настроить AppArbiter по просьбе, сформулированной словами («поставь сторож»,
«сделай так, чтобы личный VPN не запускался при рабочем»), без разбора GUI.

Человеку предназначены `docs/USER_INSTRUCTIONS.md`, `docs/QUICKSTART.md` и
`macos/QUICKSTART.md`; здесь — команды, форматы и проверки.

## 0. Что это за программа

AppArbiter не даёт одновременно работать программам из двух групп на одном ПК:
**рабочее ПО** (NGate, IVA Connect, Onyx, Citrix) и **личный VPN/прокси** (Happ,
FlClash, INCY, v2rayN и др.). Два компонента:

| Компонент | Что делает | Где работает |
|---|---|---|
| **Watch** | Гасит конфликтующий процесс по WMI-событию старта, синхронизирует службы, ведёт статистику | Windows |
| **Gate** | Ярлыки: перед запуском проверяют страну выходного IP и/или доступность хоста | Windows и macOS |

Данные программы не отправляются никуда. Watch сетевых запросов не делает. Gate
читает ответы трёх публичных geo-IP сервисов и, если настроено, проверяет TCP/ping/HTTP.

- Страница проекта: <https://github.com/AppArbiter/apparbiter>
- Последняя версия: <https://github.com/AppArbiter/apparbiter/releases/latest>
- Почта: <apparbiterwg@gmail.com>

## 1. Границы: что агенту можно и чего нельзя

МОЖНО:

- ставить, обновлять, удалять программу штатными командами установщика;
- читать и править `C:\ProgramData\AppArbiter\config.json` и `launchers.json`
  (после остановки монитора и с проверкой `-Validate`);
- создавать ярлыки, перечисленные в `launchers.json`;
- читать логи для диагностики.

НЕЛЬЗЯ (даже если пользователь просит «сделай, чтобы работало»):

- менять тип запуска служб без явного согласия пользователя. Штатный путь —
  `-Silent` (переводит службы выбранных клиентов в «Вручную») или
  `-KeepServiceStartup` (не трогает);
- удалять `C:\ProgramData\AppArbiter` без `-KeepData` при удалении программы;
- править рабочие скрипты (`AppArbiter.ps1`, `TrayIcon.ps1`, `AppArbiterConfig.ps1`,
  `AppArbiterShortcuts.ps1`, `Start-WorkApp.ps1`, `clients.catalog.json`) — на них
  стоит запрет записи, правка ломает защиту и обновление;
- записывать в логи и конфиг пароли, токены, содержимое ключей;
- удалять старые ярлыки пользователя: установщик их не трогает (это записано в
  предупреждении шага ярлыков).

## 2. Быстрый старт (Windows, PowerShell 5.1)

```powershell
# распаковать архив в постоянную папку, затем:
powershell -NoProfile -ExecutionPolicy Bypass -File .\AppArbiterSetup.ps1 -Action Install -Silent
powershell -NoProfile -ExecutionPolicy Bypass -File .\AppArbiterSetup.ps1 -Action Status
```

`-Action Install` требует прав администратора (установщик сам проверяет это и
завершается с понятным сообщением). `-Action Status` — без прав.

Проверка, что всё поднялось (ожидаемые строки в `Status`):

- `Задача 'AppArbiterMonitor': Ready` (или `Running`);
- `Компоненты: сторож процессов — установлен; проверка страны — установлена`;
- `Процессы монитора: 1; трея: 1`;
- `Активные клиенты (N): …`.

## 3. Команды установщика

```text
AppArbiterSetup.ps1 -Action Install|Update|Uninstall|Status|Configure
  -Clients default|all|<id>,<id>         набор отслеживаемых клиентов
  -Components all|guard|launcher         что ставить
  -Launchers all|none|<id>,<id>          ярлыки рабочего ПО
  -LauncherLocations desktop,startmenu   куда класть ярлыки
  -PersonalGuard happ|incy|none          ярлык личного VPN со сторожем рабочего VPN
  -GuardMethod tcp|ping|http             способ сторожевой проверки (по умолчанию tcp)
  -GuardHost <имя|IP>                    рабочий хост, доступный только из-под рабочего VPN
  -GuardPort 443                         порт для tcp/http
  -GuardUrl <url>                        адрес для http (пусто — http://хост:порт/)
  -Silent                                без вопросов; службы выбранных клиентов → «Вручную»
  -KeepServiceStartup                    не менять типы запуска служб
  -Gui | -TrayOnly | -KeepData           GUI-режим; только трей; при удалении сохранить данные
```

Типовые наборы:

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

# удалить программу, оставив конфиг и логи
-Action Uninstall -KeepData
```

`-Action Configure` открывает редактор конфигурации; для агента полезнее его
консольная проверка (раздел 4).

## 4. Проверка конфига без GUI

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File "C:\ProgramData\AppArbiter\AppArbiterConfig.ps1" -Validate
echo $LASTEXITCODE   # 0 — ошибок нет, 1 — есть ошибки (текст выше)
```

## 5. Файлы и форматы

Папка данных: `C:\ProgramData\AppArbiter`.

| Файл | Назначение |
|---|---|
| `config.json` | что отслеживать: `schemaVersion: 2`, `activeClients`, `groups[]`, `clientOverrides{}`, `customClients[]`, `serviceCheckSec`, `startupGraceSec` |
| `launchers.json` | ярлыки Gate: `version: 3`, `apps[]` |
| `clients.catalog.json` | read-only каталог клиентов (40 записей), править нельзя |
| `launchers\Start-WorkApp.ps1` | исполняемая часть ярлыков |
| `monitor.log`, `stats.log`, `tray.log`, `launcher.log`, `editor.log` | диагностика |

Запись ярлыка (`launchers.json`):

```json
{
  "id": "happ", "label": "Happ", "exePath": "C:\\Program Files\\Happ\\Happ.exe", "args": "",
  "check": {
    "country": { "enabled": false, "mode": "allow", "code": "RU" },
    "host":    { "enabled": true, "method": "tcp", "host": "corp.local", "port": 443,
                 "url": "", "expect": "down", "timeoutSec": 2 },
    "onFail":  "block"
  },
  "locations": ["desktop"]
}
```

- `country.mode`: `allow` — страна должна совпасть с `code`, `deny` — должна отличаться.
- `host.expect`: `up` или `down`. `down` — это сторож «рабочий VPN выключен».
- `onFail`: `block` (не запускать), `warn` (спросить), `allow` (пускать, писать в лог).
- Коды страны — ISO 3166-1 alpha-2.

Каталог `clients.catalog.json`: `id`, `label`, `category`, `defaultGroup`
(`work`/`personal`), `confidence` (`verified`/`check`/`varies`), `match[]`
(имена процессов, `parentName` для дочерних), `service`.

## 6. Добавить ярлык без GUI

1. Дописать запись в `launchers.json` (формат выше), сохранив существующие записи.
2. Создать `.lnk` тем же способом, что установщик:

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

3. Проверить: запустить ярлык и посмотреть `launcher.log` (раздел 7).

## 7. Логи: как убедиться, что сработало

`C:\ProgramData\AppArbiter\monitor.log` — запуск, конфликты, службы:

```text
2026-12-11 14:37:59.433  [arb]  AppArbiter 1.17.0 started (event-driven; active: Happ, NGate; services: HappService, ngatetunservice)
2026-12-11 14:41:02.115  [arb]  conflict: personal 'xray' (PID 5312) killed, reason=work 'ngateclient'
```

`launcher.log` — решения Gate, по одной строке на запуск:

```text
[launcher] 2026-12-11 14:30:12 app=happ verdict=skip services=-|host=TCP corp.local:443:down action=launch
```

`action`: `launch`, `override`, `manual`, `cancel`, `error`, `noexe`.
`verdict`: код страны, `mixed`, `noanswer` или `skip` (проверка страны выключена).

Быстрая проверка «ярлык-сторож работает»:

1. при выключенном рабочем VPN запустить ярлык → в логе `host=…:down action=launch`;
2. включить рабочий VPN, запустить снова → окно с подсказкой, в логе `host=…:up action=cancel`.

## 8. macOS (только Gate)

```sh
mkdir -p ~/AppArbiterGate
tar -xzf ~/Downloads/AppArbiter-<версия>-macos.tar.gz -C ~/AppArbiterGate
cd ~/AppArbiterGate
sh install-AppArbiterGate.sh --app "/Applications/Happ.app" \
    --guard-host corp.local --guard-method tcp --guard-port 443
sh set-AppArbiterGateCheck.sh happ            # текущие проверки
sh uninstall-AppArbiterGate.sh                # удалить обёртки, конфиг и лог
```

- Файлы: `~/Library/Application Support/AppArbiter/launchers.conf` (15 полей через `|`),
  лог `~/Library/Logs/AppArbiter/launcher.log`.
- Каталог: NGate, IVA Connect (рабочие), Happ, INCY (личный VPN); любую другую
  программу оборачивают через `--app`.
- Сторожа процессов на macOS нет. Права администратора не нужны, кроме установки
  CLI сторонних клиентов (Tailscale и т. п.).

## 9. Диагностика

| Симптом | Что проверить |
|---|---|
| Конфликт не гасится | `-Action Status`; задача `AppArbiterMonitor`; строка `started` в `monitor.log`; имя процесса в `clients.catalog.json` |
| Служба осталась «Автоматически» | тип запуска в реестре и `serviceStartupOriginal` в `config.json`; повторный `-Action Update` с согласием |
| Редактор не открывается | `tray.log` (`editor: запуск …`) и `editor.log`; там код ошибки |
| Ярлык не запускает программу | `launcher.log`: `action=noexe` — неверный `exePath`; `action=cancel` — не прошла проверка |
| Gate блокирует всегда | `check.host.expect` и доступность хоста; `check.country.code` и фактическая страна |
| «Нет ответа от сервисов» | сеть/файрвол; это не ошибка конфига, Gate спросит пользователя |

## 10. Что вернуть пользователю

Короткий отчёт: что установлено (компоненты), какие клиенты отслеживаются, какие
ярлыки созданы, где логи, что осталось проверить вручную. Если что-то не удалось —
точную команду и текст ошибки, без домыслов.