# AppArbiter 1.7

Монитор, который не даёт одновременно работать программам из двух групп. Плюс автоматическое управление связанными службами Windows, иконка в трее и статистика срабатываний.

**Группа 1 (рабочие):** IVA Connect, CryptoPro NGate (`ngateclient`), Onyx, Citrix (`Citrix.DesktopViewer.App`, `Citrix.EngineUI.App`)
**Группа 2 (личные):** Happ (`Happ`, `xray`), FlClash (`FlClashX`, `FlClashCore`), v2rayN (`v2rayN` + ядра)

Набор клиентов и их распределение по группам задаются в `config.json` (каталог — `clients.catalog.json`). По умолчанию — набор выше.

Короткое руководство: [docs/QUICKSTART.md](docs/QUICKSTART.md). Единый установщик: `AppArbiterSetup.ps1`.

Связанные службы:
- `Happ.exe` → `HappService`
- `ngateclient.exe` → `ngatetunservice`
- `FlClashX.exe` → `FlClashHelperService`

## Что нового в 1.7

- Монитор восстанавливает отслеживание после выхода Windows из сна/гибернации: WMI-подписка пересоздаётся автоматически (по событию выхода из сна, при остановке подписки и страховочно раз в минуту). Раньше после сна конфликты могли не пресекаться до перезапуска.

## Что нового в 1.6

- v2rayN добавлен в дефолтный набор личного VPN (отмечен по умолчанию при установке).
- Из короткого руководства убрано упоминание тихого режима.

## Что нового в 1.5

- Единый установщик `AppArbiterSetup.ps1`: Install / Uninstall / Update / Status / Configure, интерактивное меню и тихий режим (`-Action Install -Clients default -Silent`).
- Установка с выбором клиентов в два шага: VPN-клиенты (личная группа), затем рабочая группа (по умолчанию все; можно отдельные или ничего).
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
| `Install-AppArbiter.ps1` | Обёртка над Setup: установка монитора |
| `TrayIcon.ps1` | Иконка в трее + меню управления |
| `Install-Tray.ps1` | Обёртка над Setup: автозапуск трея |
| `README.md` | Этот файл |

Все файлы должны лежать в `C:\Tools\AppArbiter\`.

## Требования

Windows 10/11, PowerShell 5.1, права администратора для установки.

## Установка

Рекомендуется единый установщик (от администратора): `.\AppArbiterSetup.ps1` → меню **Install** (выбор клиентов в два шага). Тихо: `.\AppArbiterSetup.ps1 -Action Install -Clients default -Silent`. Ниже — раздельный способ.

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

## Иконка в трее

| Цвет | Значение |
|---|---|
| 🟢 Зелёный | Монитор работает |
| 🔴 Красный | Монитор остановлен |
| 🟠 Оранжевый | Задача не найдена |

Меню (ПКМ):

- Заголовок **AppArbiter 1.7** (полужирный) и текущий статус
- Показать лог / Открыть папку / Очистить лог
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

Группы и правила служб — в начале `AppArbiter.ps1`:

```powershell
$Group1 = @('IVA Connect', 'ngateclient', 'Onyx')
$Group2 = @('Happ', 'xray', 'FlClashX', 'FlClashCore')

$ServiceRules = @(
    @{ App = 'Happ';        Service = 'HappService' },
    @{ App = 'ngateclient'; Service = 'ngatetunservice' },
    @{ App = 'FlClashX';    Service = 'FlClashHelperService' }
)
```

Указываются имена процессов **без `.exe`**. Проверить имя можно так:

```powershell
Get-Process | Where-Object { $_.Path -like '*FlClash*' } | Select-Object ProcessName, Path
```

Применить изменения: перезапустить `Install-AppArbiter.ps1` либо вручную:

```powershell
Copy-Item C:\Tools\AppArbiter\AppArbiter.ps1 C:\ProgramData\AppArbiter\AppArbiter.ps1 -Force
Stop-ScheduledTask  -TaskName 'AppArbiterMonitor'
Start-ScheduledTask -TaskName 'AppArbiterMonitor'
```

## Обновление версии

Версия хранится в константе `$AppVersion` в двух файлах: `AppArbiter.ps1` и `TrayIcon.ps1`. Меняйте её одновременно в обоих, чтобы в трее и в логе отображалось одно и то же.

Версия видна:
- в трее — в первой строке меню (**AppArbiter 1.4**);
- в логе — в строке запуска: `AppArbiter v1.4 started (config-driven). grace=10 active=6`.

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
- Убедитесь, что версия монитора — 1.4 (в логе есть `AppArbiter v1.4 started`).
- Проверьте `C:\ProgramData\AppArbiter\stats.log`. Если файл есть и в нём строки — трей их прочитает при следующем открытии окна «Статистика».
- Если файла нет — конфликты возникли до обновления, либо у монитора нет прав на запись в папку.

**Не сохраняется настройка из трея.**
Папке `C:\ProgramData\AppArbiter\` нужны права на запись для группы `Users`. Их выдаёт `Install-AppArbiter.ps1`. Перезапустите установщик от админа.

**Задача в состоянии `Ready`, а не `Running`.**
`(Get-ScheduledTaskInfo -TaskName 'AppArbiterMonitor').LastTaskResult` покажет код. Для деталей — запустить вручную: `powershell -ExecutionPolicy Bypass -File C:\ProgramData\AppArbiter\AppArbiter.ps1`.

**NGate/Happ/FlClash выдают ошибку после остановки службы.**
Служба не должна убиваться как процесс — только через `ServiceController`. Убедитесь, что в `$Group1`/`$Group2` **нет** имён служб (`happd`, `ngateclienttunservice`, `FlClashHelperService`). Все они управляются через `ServiceManager`.

**Стрелка у пункта «Настройки» пропала.**
В коде пункта должен быть placeholder-элемент (`$menuSettings.DropDownItems.Add('_')`) до `add_DropDownOpening`. Если его убрать — стрелка снова будет появляться только при наведении.

## Как это работает

- **`ProcessGuard`** — событийный. Подписан на `Win32_ProcessStartTrace` по всем процессам из `$Group1` / `$Group2`. При старте конфликтующего — убивает его через `taskkill /F /T`, показывает окно, пишет в лог и в статистику. Реакция — единицы миллисекунд.
- **`ServiceManager`** — опрашивает состояние `Happ.exe` / `xray.exe` / `ngateclient.exe` / `FlClashX.exe` / `FlClashCore.exe` раз в секунду. При старте «главного» приложения запускает связанную службу через `ServiceController.Start()` (если она ещё не запущена). При остановке — ждёт 2 секунды и останавливает службу через `ServiceController.Stop()`. Первые `StartupGraceSec` секунд после старта монитора службы не трогаются.
- **Настройки** хранятся в `C:\ProgramData\AppArbiter\config.json`, редактируются из трея, применяются при следующем старте монитора.
- **Статистика** накапливается в `C:\ProgramData\AppArbiter\stats.log` (одна строка на срабатывание). Трей агрегирует по дням при открытии окна.
- **Трей** определяет, работает ли монитор, по именованному мутексу `Global\AppArbiterMonitor_v1`. Такой способ работает независимо от прав.
- **Логи:** `C:\ProgramData\AppArbiter\monitor.log` (UTF-8 BOM, ротация при 1 МБ).
- **Ресурсы в покое:** CPU ~0%, RAM 60–90 МБ.