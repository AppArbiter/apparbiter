# AppArbiter 1.10.0

Монитор, который не даёт одновременно работать программам из двух групп. Плюс автоматическое управление связанными службами Windows, иконка в трее и статистика срабатываний.

**Группа 1 (рабочие):** IVA Connect, CryptoPro NGate (`ngateclient`), Onyx, Citrix (`Citrix.DesktopViewer.App`, `Citrix.EngineUI.App`)
**Группа 2 (личные):** Happ (`Happ`, `xray`), FlClash (`FlClashX`, `FlClashCore`), v2rayN (`v2rayN` + ядра)

Набор клиентов и их распределение по группам задаются в `config.json` (каталог — `clients.catalog.json`). По умолчанию — набор выше.

Короткое руководство: [docs/QUICKSTART.md](docs/QUICKSTART.md). Единый установщик: `AppArbiterSetup.ps1`.

Связанные службы:
- `Happ.exe` → `HappService`
- `ngateclient.exe` → `ngatetunservice`
- `FlClashX.exe` → `FlClashHelperService`

## Что нового в 1.10.0

- Вычитан русский текст во всех файлах: исправлены падежи, управление глаголов и согласование с числительными.
- Исправлен баг лаунчера: в вопросах «Всё равно запустить …?» и «Проверено: VPN выключен — запустить …?» имя программы не подставлялось (`$label?` читался как имя переменной `label?`). Теперь `${label}?`.
- В статистике трея корректное согласование: «1 раз», «2 раза», «5 раз» (раньше всегда «раз»).

## Что нового в 1.9

- Установщик начинается с **экрана-знакомства**: что делает программа, два компонента, у каждого «что делает / защищает / не защищает».
- **Выбор состава:** всё вместе (рекомендуется), только сторож процессов или только проверка страны перед запуском.
- Можно поставить **только ярлыки с проверкой страны** — без задачи монитора, без ярлыка в автозапуске и без прав администратора.
- `Update` обновляет только установленное; `Status` показывает состав компонентов.

## Что нового в 1.8

- Опциональные **ярлыки с проверкой VPN на роутере** (шаг 3 установки, по умолчанию выключен): перед запуском NGate / IVA Connect / Onyx спрашивают три внешних сервиса о стране выходного IP и запускают программу только при RU. Монитор такой VPN не видит — на ПК нет ни процесса, ни адаптера. Это костыль: он не защищает от включения VPN во время работы и от запуска в обход ярлыка. Подробнее — раздел «Ярлыки с проверкой VPN на роутере».
- Новый файл `Start-WorkApp.ps1`, конфиг `launchers.json` и лог `launcher.log` в папке данных.

## Что нового в 1.7

- Монитор восстанавливает отслеживание после выхода Windows из сна/гибернации: WMI-подписка пересоздаётся автоматически (по событию выхода из сна, при остановке подписки и страховочно раз в минуту). Раньше после сна конфликты могли не пресекаться до перезапуска.

## Что нового в 1.6

- v2rayN добавлен в дефолтный набор личного VPN (отмечен по умолчанию при установке).
- Из короткого руководства убрано упоминание тихого режима.

## Что нового в 1.5

- Единый установщик `AppArbiterSetup.ps1`: Install / Uninstall / Update / Status / Configure, интерактивное меню и тихий режим (`-Action Install -Clients default -Silent`).
- Установка с выбором клиентов в два шага: VPN-клиенты (личная группа), затем рабочая группа (по умолчанию все; можно отдельные программы или ничего).
- Короткое руководство `docs/QUICKSTART.md`. `Install-AppArbiter.ps1` / `Install-Tray.ps1` сохранены как обёртки.

## Что нового в 1.4

- Отслеживаемые клиенты конфигурируются: `config.json` (`activeClients`, группы `work`/`personal`, `clientOverrides`) + каталог `clients.catalog.json` (39 клиентов). Наблюдаются только активные клиенты.
- Общие ядра VPN (`xray`, `sing-box`, `mihomo`, `openvpn`) различаются по пути/родителю, а не только по имени. Неопознанный процесс сначала убивается, затем трей спрашивает «мониторить клиента / не реагировать на чужой exe»; выбор запоминается (`learnedRules`).
- Citrix добавлен в рабочую группу.

## Что нового в 1.3

- Ошибки самого трея (не удалось прочитать `config.json`, не удалось очистить статистику) пишутся в `C:\ProgramData\AppArbiter\tray.log`; при неудачной очистке статистики показывается сообщение.
- Ошибки `config.json` у монитора пишутся в `monitor.log` при старте.

## Что нового в 1.1

- В группу 2 добавлены `xray.exe` (вспомогательный процесс Happ) и `FlClashX.exe` / `FlClashCore.exe`.
- Добавлена служба `FlClashHelperService`.
- В окне «Статистика» числа выровнены по правому краю.
- У пункта «Настройки» стрелка-треугольник видна сразу, а не только при наведении.
- Пункт про config.json стал кликабельным — «Открыть config.json».

## Состав проекта

| Файл | Назначение |
|---|---|
| `AppArbiter.ps1` | Основной монитор |
| `AppArbiterSetup.ps1` | Единый установщик (Install/Uninstall/Update/Status/Configure) |
| `Start-WorkApp.ps1` | Лаунчер рабочего ПО с проверкой страны выходного IP (вызывается ярлыком) |
| `Install-AppArbiter.ps1` | Обёртка над Setup: установка монитора |
| `TrayIcon.ps1` | Иконка в трее + меню управления |
| `Install-Tray.ps1` | Обёртка над Setup: автозапуск трея |
| `USER_INSTRUCTIONS.md` | Этот файл |

Все файлы должны лежать в `C:\Tools\AppArbiter\`.

## Требования

Windows 10/11, PowerShell 5.1, права администратора для установки.

## Установка

Рекомендуется единый установщик (от администратора): `.\AppArbiterSetup.ps1` → меню **Install**. Сначала экран-знакомство и выбор состава (оба компонента / только сторож процессов / только проверка страны), затем шаги выбранных компонентов — их 1, 2 или 3, нумерация подстраивается. Тихо: `.\AppArbiterSetup.ps1 -Action Install -Clients default -Silent`. Ниже — раздельный способ.

1. Скопируйте все файлы в `C:\Tools\AppArbiter\`. Сохраняйте `.ps1` как **UTF-8 with BOM**.

2. **От имени администратора** поставьте монитор:
   ```powershell
   powershell -ExecutionPolicy Bypass -File C:\Tools\AppArbiter\Install-AppArbiter.ps1
   ```

3. **Без прав администратора** поставьте трей:
   ```powershell
   powershell -ExecutionPolicy Bypass -File C:\Tools\AppArbiter\Install-Tray.ps1
   powershell -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File C:\Tools\AppArbiter\TrayIcon.ps1
   ```

После перезагрузки трей запустится сам, монитор поднимется автоматически при входе.

## Ярлыки с проверкой VPN на роутере (1.8)

Монитор видит VPN только на этом ПК. Если VPN включён **на роутере**, на компьютере
нет ни процесса, ни сетевого адаптера, ни маршрута — монитор такой VPN не видит.
Для этого случая есть отдельные ярлыки-лаунчеры.

### Как это работает

Ярлык «NGate (проверка VPN)» вместо прямого запуска программы сначала спрашивает
три внешних сервиса, в какой стране находится ваш выходной IP:

| Сервис | Что отдаёт |
|---|---|
| `cloudflare.com/cdn-cgi/trace` | строка `loc=RU` |
| `api.ipapi.is` | JSON, поле `country` |
| `ipinfo.io/country` | код страны текстом |

Запрос идёт по IPv4, таймаут 2 секунды на сервис. Дальше:

| Результат | Что происходит |
|---|---|
| Все ответили RU | окно «Регион RU — запускаю …» на 3 секунды, затем запуск |
| Все ответили не RU | запуск заблокирован; «Да» — осознанный запуск (пишется в лог) |
| Страны разные | вопрос: проверьте вручную, что VPN на роутере выключен |
| Никто не ответил | тот же вопрос о ручной проверке |

В любом предупреждении видны значения всех трёх сервисов (страна и IP).

### От чего защищает и от чего нет

**Защищает:** от запуска рабочего ПО, когда VPN на роутере уже включён.

**Не защищает:**
- VPN включили на роутере **во время работы** программы — проверка уже пройдена;
- запуск **в обход ярлыка**: старый ярлык, двойной клик по exe, автозапуск,
  запуск из другого приложения;
- VPN с **российским выходным IP** — страна будет RU;
- **split-routing** на роутере, когда часть трафика идёт мимо туннеля.

Это костыль, а не защита. Прежние ярлыки установщик **не удаляет и не меняет** —
чтобы проверка работала, запускайте программы только через новые ярлыки
(с пометкой «(проверка VPN)») и уберите старые из привычных мест.

### Как создать ярлыки

При установке — шаг ярлыков (состав «всё вместе» или «только проверка страны»),
по умолчанию ничего не выбрано. Отметьте программы (NGate, IVA Connect, Onyx)
и места: рабочий стол (по умолчанию) и/или меню Пуск.
Позже — `.\AppArbiterSetup.ps1 -Action Install` заново, либо тихо:

```powershell
.\AppArbiterSetup.ps1 -Action Install -Clients default -Silent -Launchers all -LauncherLocations desktop,startmenu
```

`-Launchers`: `none` (по умолчанию), `all` либо список `ngate,iva,onyx`.
`-LauncherLocations`: `desktop` (по умолчанию), `startmenu`, `desktop,startmenu`, `none`.

Citrix не предлагается: он запускается из скачиваемых файлов, и без NGate до них
не добраться. Панель задач не предлагается: Windows не позволяет закрепить ярлык
программно. Если exe программы не найден в её папке, установщик сообщит об этом
и пропустит программу — установка не прервётся.

### Что делать при предупреждении

- **«Выходной IP НЕ в России»** — выключите VPN на роутере, дождитесь, пока интернет
  поднимется напрямую, и запустите ярлык снова. Кнопка «Да» запускает программу
  несмотря на проверку — используйте, только если уверены (например, сервисы ошиблись).
- **«Нет ответа» / «разные страны»** — откройте админку роутера и убедитесь, что VPN
  выключен, затем нажмите «Да». Если интернет не работает вообще, проверка тоже
  не пройдёт — это ожидаемо.

### Файлы

- `C:\ProgramData\AppArbiter\launchers.json` — какие программы и где их exe;
- `C:\ProgramData\AppArbiter\launchers\Start-WorkApp.ps1` — сам лаунчер;
- `C:\ProgramData\AppArbiter\launcher.log` — по строке на каждый запуск
  (`verdict`, значения сервисов, `action`). В `monitor.log` лаунчер не пишет.

Ярлыки можно удалить вручную; `-Action Uninstall` снимает их сам.

## Иконка в трее

| Цвет | Значение |
|---|---|
| 🟢 Зелёный | Монитор работает |
| 🔴 Красный | Монитор остановлен |
| 🟠 Оранжевый | Задача не найдена |

Меню (ПКМ):

- Заголовок **AppArbiter 1.10.0** (полужирный) и текущий статус
- Показать лог / Открыть папку лога / Очистить лог
- **Очистить статистику**
- **Настройки** (подменю: grace period и «Открыть config.json»)
- Перезапустить / Остановить / Запустить монитор
- **Статистика**
- Статус приложений
- Выход

Операции «остановить», «запустить», «перезапустить» требуют UAC (трей сам по себе работает без админ-прав).

## Статистика

**ПКМ → Статистика** открывает окно со счётчиками:

```
Срабатываний (закрытий конфликтующего процесса):

  Сегодня:             3
  За 7 дней:          12
  За 30 дней:         47
  Всего:             128

Чаще всего закрывалось: Happ  (85 раз)

Файл: C:\ProgramData\AppArbiter\stats.log
```

Числа выровнены по правому краю, метрики — по левому, столбцы не «плывут» при любых значениях.

Монитор пишет каждое срабатывание в `C:\ProgramData\AppArbiter\stats.log` — по строке на конфликт:

```
2026-10-15 12:34:56.789  Happ  ngateclient
```

Файл не ротируется — при 100 конфликтах в день это ~40 КБ в год. Для очистки: **ПКМ → Очистить статистику** либо удалить файл вручную.

## Настройки

**ПКМ → Настройки → Grace period после старта** — выбор из `0, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 15, 20, 30` секунд. Текущее значение отмечено галочкой.

**ПКМ → Настройки → Открыть config.json** — открывает файл настроек в Блокноте (то же, что вручную `notepad C:\ProgramData\AppArbiter\config.json`).

При выборе нового значения:
1. Обновляется `C:\ProgramData\AppArbiter\config.json`.
2. Появляется вопрос — перезапустить монитор сейчас? По «Да» вызывается UAC и задача перезапускается.

**Что такое grace period.** После старта монитора службы (`HappService`, `ngatetunservice`, `FlClashHelperService`) не трогаются в течение указанного времени — только наблюдается их состояние. Это нужно, чтобы рестарт монитора не задел виртуальный адаптер VPN и не сбросил Wi-Fi. По окончании grace-периода службы приводятся в соответствие с состоянием приложений.

**Как подобрать значение.**
- Если при рестарте монитора мигает Wi-Fi — увеличьте (15, 20, 30).
- Если важно, чтобы «зависшие» службы гасились сразу — уменьшите (3–5).
- `0` — grace выключен, синхронизация сразу, Wi-Fi может мигать. Значение по умолчанию — `10`.

## Отключение автозапуска HappService (опционально)

Если хочется, чтобы служба Happ не поднималась вообще без ведома монитора:

```powershell
# найти службу
Get-Service | Where-Object { $_.Name -like '*happ*' -or $_.DisplayName -like '*happ*' }

# отключить (заменить HAPP_SERVICE_NAME на реальное имя)
Stop-Service -Name 'HAPP_SERVICE_NAME' -Force
Set-Service -Name 'HAPP_SERVICE_NAME' -StartupType Disabled
```

Или через `services.msc` → свойства службы → тип запуска «Отключена» → Остановить.

## Изменение конфигурации

Состав отслеживаемых программ и правила служб задаются в `C:\ProgramData\AppArbiter\config.json`, а не в коде. Каталог известных клиентов `clients.catalog.json` — read-only: он поставляется вместе с программой и перезаписывается при обновлении, поэтому правки в него не вносятся.

`config.json` (схема v1):

```json
{
  "schemaVersion": 1,
  "startupGraceSec": 10,
  "activeClients": ["ngate", "iva", "onyx", "citrix", "happ", "flclash", "v2rayn"],
  "groups": [
    { "id": "work", "label": "Рабочие", "members": ["ngate", "iva", "onyx", "citrix"] },
    { "id": "personal", "label": "Личные", "members": ["happ", "flclash", "v2rayn"] }
  ],
  "clientOverrides": {},
  "learnedRules": []
}
```

- `activeClients` — какие клиенты наблюдаются. Неактивный клиент не попадает ни в подписку на процессы, ни в цикл служб.
- `groups` — ровно две взаимоисключающие группы; члены групп должны входить в `activeClients`.
- `clientOverrides.<id>` — правка полей каталожной записи (`match`, `service`, `label`) без изменения каталога.
- `learnedRules` — обученные ответы о принадлежности неоднозначных ядер; пишутся треем, вручную не редактируются.
- `startupGraceSec` — сколько секунд после старта монитора службы не трогаются (0–600).

Имена процессов указываются **без `.exe`**. Проверить имя можно так:

```powershell
Get-Process | Where-Object { $_.Path -like '*FlClash*' } | Select-Object ProcessName, Path
```

Состав клиентов проще менять установщиком:

```powershell
powershell -ExecutionPolicy Bypass -File .\AppArbiterSetup.ps1 -Action Configure
```

Конфиг читается только при старте монитора. После правки вручную перезапустите задачу:

```powershell
Stop-ScheduledTask  -TaskName 'AppArbiterMonitor'
Start-ScheduledTask -TaskName 'AppArbiterMonitor'
```

### Как добавить свою программу (1.10.0)

Если вашей программы нет в каталоге `clients.catalog.json`, опишите её сами — ключ
`customClients` в `C:\ProgramData\AppArbiter\config.json`:

```json
{
  "activeClients": ["ngate", "happ", "myvpn"],
  "customClients": [
    {
      "id": "myvpn",
      "label": "Мой VPN",
      "group": "personal",
      "service": "MyVpnSvc",
      "match": [{ "name": "myvpnd" }]
    }
  ]
}
```

- `id` — короткий код латиницей (`a-z`, цифры, дефис, до 32 символов), не совпадающий
  с каталожным. Его же нужно добавить в `activeClients`, иначе программа не наблюдается.
- `label` — как показывать в логе и трее.
- `group` — `work` (рабочая) или `personal` (личная). По умолчанию `personal`.
- `match` — имена процессов без `.exe` (диспетчер задач → «Подробности»). Для рабочей
  группы пока учитывается только имя процесса.
- `service` — имя службы Windows, если она есть (`Get-Service`). Необязательно.

Запись с ошибкой (нет `id`, нет имён процессов, `id` совпадает с каталожным) пропускается,
причина пишется в `monitor.log`; остальные программы продолжают работать.

Правка переживает обновление версии: `customClients` хранится в конфиге, а не в каталоге.
Чтобы поправить программу **из каталога**, используйте `clientOverrides`, а не `customClients`.

Нормативное описание полей и правил — в `openspec/specs/client-configuration/`.

## Обновление версии

Версия хранится в константе `$AppVersion` в трёх файлах: `AppArbiter.ps1`, `TrayIcon.ps1` и `AppArbiterSetup.ps1`. Меняйте её одновременно во всех трёх, чтобы в трее, в логе и в установщике отображалось одно и то же. Версия дублируется также в `README.md`, `docs/ARCHITECTURE.md` и этом файле.

Версия видна:
- в трее — в первой строке меню (**AppArbiter 1.10.0**);
- в логе — в строке запуска: `AppArbiter 1.10.0 started (event-driven; active: NGate, IVA Connect, …; services: ngatetunservice, …)`.

## Полезные команды

```powershell
# Лог в реальном времени
Get-Content C:\ProgramData\AppArbiter\monitor.log -Tail 50 -Wait

# Текущая настройка
Get-Content C:\ProgramData\AppArbiter\config.json

# Сырая статистика
Get-Content C:\ProgramData\AppArbiter\stats.log

# Статус задачи
Get-ScheduledTask -TaskName 'AppArbiterMonitor' | Format-List TaskName, State

# Перезапуск монитора
Stop-ScheduledTask  -TaskName 'AppArbiterMonitor'
Start-ScheduledTask -TaskName 'AppArbiterMonitor'

# Что из отслеживаемого запущено
Get-Process 'IVA Connect','ngateclient','Onyx','Happ','xray','happd',
            'FlClashX','FlClashCore','FlClashHelperService',
            'ngateclienttunservice' -ErrorAction SilentlyContinue
```

## Удаление

```powershell
# трей
Remove-Item (Join-Path ([Environment]::GetFolderPath('Startup')) 'AppArbiter Tray.lnk') -Force
Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" |
    Where-Object { $_.CommandLine -like '*TrayIcon.ps1*' } |
    ForEach-Object { Stop-Process -Id $_.ProcessId -Force }

# монитор (от админа)
Stop-ScheduledTask     -TaskName 'AppArbiterMonitor' -ErrorAction SilentlyContinue
Unregister-ScheduledTask -TaskName 'AppArbiterMonitor' -Confirm:$false
Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" |
    Where-Object { $_.CommandLine -like '*AppArbiter.ps1*' } |
    ForEach-Object { Stop-Process -Id $_.ProcessId -Force }

# файлы
Remove-Item C:\ProgramData\AppArbiter -Recurse -Force -ErrorAction SilentlyContinue
Remove-Item C:\Tools\AppArbiter        -Recurse -Force -ErrorAction SilentlyContinue
```

## Устранение неполадок

**Трей всегда красный, хотя монитор работает.**
Трей определяет статус по именованному мутексу `Global\AppArbiterMonitor_v1`. Если монитор — старой версии (мутекс назывался иначе), обновите оба файла.

**При рестарте монитора мигает Wi-Fi.**
Увеличьте grace period через **ПКМ → Настройки** (например, до 20 или 30 сек).

**Службы `HappService` / `ngatetunservice` / `FlClashHelperService` не останавливаются после закрытия приложения.**
- Проверьте лог: должна быть последовательность
  ```
  app 'FlClashX' detected as stopped
  service 'FlClashHelperService' stop requested (app closed)
  ```
- Если строки нет — возможно, ещё идёт grace-период (см. `service manager started (grace=Ns...)`).
- Если `stop skipped ... reappeared` — приложение перезапустилось в течение 2 секунд, это защита.
- Если `status query failed: Access denied` — монитор запущен без прав администратора. Проверьте: `(Get-ScheduledTask -TaskName 'AppArbiterMonitor').Principal.RunLevel` должен быть `Highest`.

**Статистика пустая, хотя конфликты были.**
- Убедитесь, что версия монитора — 1.10.0 (в логе есть `AppArbiter v1.10.0 started`).
- Проверьте `C:\ProgramData\AppArbiter\stats.log`. Если файл есть и в нём строки — трей их прочитает при следующем открытии окна «Статистика».
- Если файла нет — конфликты возникли до обновления, либо у монитора нет прав на запись в папку.

**Не сохраняется настройка из трея.**
Папке `C:\ProgramData\AppArbiter\` нужны права на запись для группы `Users`. Их выдаёт `Install-AppArbiter.ps1`. Перезапустите установщик от админа.

**Задача в состоянии `Ready`, а не `Running`.**
`(Get-ScheduledTaskInfo -TaskName 'AppArbiterMonitor').LastTaskResult` покажет код. Для деталей — запустить вручную: `powershell -ExecutionPolicy Bypass -File C:\ProgramData\AppArbiter\AppArbiter.ps1`.

**NGate/Happ/FlClash выдают ошибку после остановки службы.**
Служба не должна убиваться как процесс — только через `ServiceController`. Убедитесь, что в группах `config.json` (`groups[].members`) **нет** имён служб (`happd`, `ngateclienttunservice`, `FlClashHelperService`). Все они управляются через `ServiceManager`.

**Стрелка у пункта «Настройки» пропала.**
В коде пункта должен быть placeholder-элемент (`$menuSettings.DropDownItems.Add('_')`) до `add_DropDownOpening`. Если его убрать — стрелка снова будет появляться только при наведении.

## Как это работает

- **`ProcessGuard`** — событийный. Подписан на `Win32_ProcessStartTrace` по именам процессов активных клиентов из `config.json`. При старте конфликтующего — убивает его через `taskkill /F /T`, показывает окно, пишет в лог и в статистику. Реакция — единицы миллисекунд.
- **`ServiceManager`** — опрашивает состояние `Happ.exe` / `xray.exe` / `ngateclient.exe` / `FlClashX.exe` / `FlClashCore.exe` раз в секунду. При старте «главного» приложения запускает связанную службу через `ServiceController.Start()` (если она ещё не запущена). При остановке — ждёт 2 секунды и останавливает службу через `ServiceController.Stop()`. Первые `StartupGraceSec` секунд после старта монитора службы не трогаются.
- **Настройки** хранятся в `C:\ProgramData\AppArbiter\config.json`, редактируются из трея, применяются при следующем старте монитора.
- **Статистика** накапливается в `C:\ProgramData\AppArbiter\stats.log` (одна строка на срабатывание). Трей агрегирует по дням при открытии окна.
- **Трей** определяет, работает ли монитор, по именованному мутексу `Global\AppArbiterMonitor_v1`. Такой способ работает независимо от прав.
- **Логи:** `C:\ProgramData\AppArbiter\monitor.log` (UTF-8 BOM, ротация при 1 МБ).
- **Ресурсы в покое:** CPU ~0%, RAM 60–90 МБ.