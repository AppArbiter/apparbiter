# AppArbiter — техническое описание для передачи в разработку

**Версия:** 1.20.78
**Платформа:** Windows 10/11
**Стек:** PowerShell 5.1 + C# (inline через `Add-Type`)

> Нормативные спецификации поведения — `openspec/specs/` (OpenSpec). Этот документ — архитектура, решения, ограничения, бэклог и regression checklist. При расхождении по поведению приоритет у `openspec/specs/`; изменения поведения проходят через `openspec/changes/`.

---

## 1. Назначение

Утилита для Windows, которая не даёт одновременно работать программам из двух взаимоисключающих групп. Решает проблему: пользователь забывает отключить личный VPN и пытается подключиться к корпоративному контуру — в результате конфликт туннелей и блокировка.

**Рабочая группа** (рабочий контур): CryptoPro NGate (`ngateclient`), IVA Connect, Onyx, Citrix
**Личная группа** (личный VPN): Happ (`Happ`, `xray`), FlClash (`FlClashX`, `FlClashCore`), v2rayN (`v2rayN`, `xray`, `sing-box`)

Фактический состав задаётся `config.json` поверх каталога; перечень выше — дефолт (см. §3.5).

Дополнительно:
- Управляет связанными службами Windows через `ServiceController` (запуск/остановка синхронно с приложением).
- Показывает иконку состояния в трее с меню управления.
- Ведёт статистику срабатываний (сегодня / 7 / 30 дней / всего).
- Пишет подробный лог в UTF-8 BOM с ротацией.

---

## 2. Состав проекта

```
C:\Tools\AppArbiter\
├── AppArbiter.ps1           ← основной монитор (запускается задачей Планировщика)
├── Install-AppArbiter.ps1   ← установщик задачи (от админа)
├── AppArbiter.Acl.ps1       ← единая схема ACL папки данных (dot-source из монитора и установщика)
├── TrayIcon.ps1             ← иконка в трее + меню
├── Install-Tray.ps1         ← обёртка: автозапуск трея через ярлык в Startup
├── AppArbiterSetup.ps1      ← единый установщик (Install/Uninstall/Update/Status/Configure)
├── Start-WorkApp.ps1        ← лаунчер рабочего ПО с проверкой гео-IP (вызывается ярлыком, §12)
├── clients.catalog.json     ← read-only каталог клиентов (процессы/ядра/службы)
├── docs/QUICKSTART.md       ← короткое руководство
└── README.md                ← пользовательская документация
```

**Данные:**
```
C:\ProgramData\AppArbiter\
├── monitor.log       ← лог (UTF-8 BOM, ротация при 1 MB → monitor-<stamp>.log)
├── stats.log         ← статистика срабатываний (append-only)
├── tray.log          ← ошибки трея (UTF-8 BOM, не ротируется)
├── config.json       ← настройки: активные клиенты, группы, grace, learnedRules
├── learned-rules.txt ← кэш обученных правил для монитора (action/clientId/group/name/path/parent)
├── pending-decision.json ← вопрос по неоднозначному ядру (монитор пишет, трей отвечает)
├── launcher.log      ← результат запусков через ярлыки-лаунчеры (UTF-8 BOM, §7.4)
├── launchers.json    ← программы для ярлыков-лаунчеров (id/label/exePath/check/guard)
└── launchers\Start-WorkApp.ps1 ← лаунчер (копия из папки установщика)
```

**Задача Планировщика:** `AppArbiterMonitor`
**Мутекс монитора:** `Global\AppArbiterMonitor_v1` (используется треем для определения статуса)
**Мутекс трея:** `Global\AppArbiterTray_v1`

---

## 3. Архитектура `AppArbiter.ps1`

### 3.1. Общая схема

```
┌─────────────────────────────────────────────┐
│  PowerShell main loop (Start-Sleep 60s)     │
├─────────────────────────────────────────────┤
│  ProcessGuard (C#, WMI-событийный)          │
│   ← Win32_ProcessStartTrace                 │
│   → проверка конфликта групп                │
│   → taskkill /F /T                          │
│   → MessageBox + лог + статистика           │
├─────────────────────────────────────────────┤
│  ServiceManager (C#, polling 1s)            │
│   → наблюдение GUI активных клиентов        │
│   → ServiceController.Start() / .Stop()     │
│   → обработка отсутствующих служб           │
├─────────────────────────────────────────────┤
│  ProcessGuard.Log (C#, thread-safe)         │
│   → monitor.log (UTF-8 BOM)                 │
│   → stats.log (append-only)                 │
└─────────────────────────────────────────────┘
```

### 3.2. `ProcessGuard` — проверка конфликтов

- Подписка на `Win32_ProcessStartTrace` через `ManagementEventWatcher` по именам процессов **активных** клиентов (рабочая + личная группы из конфигурации).
- **Атрибуция личного процесса** — не по одному имени, а матчером `name + pathContains + parentName + cmdlineContains` (каталог клиентов). Общие ядра (`xray`, `sing-box`, `mihomo`, `openvpn`) различаются по пути/родителю. Признаки берутся из `Win32_Process` только при совпадении имени.
- **Неоднозначное ядро** (имя активного личного клиента, но ни один матчер не подошёл и нет обученного правила): kill-first — `taskkill /F /T`, запись `conflict` в лог/статистику и `pending-decision.json`; трей спрашивает «мониторить клиента / не реагировать на чужой exe», ответ сохраняется в `config.json.learnedRules` и `learned-rules.txt`. Монитор перечитывает `learned-rules.txt` на ходу: watchdog-цикл каждые 5 с сверяет штамп файла (`Test-LearnedFileChanged` → `[ProcessGuard]::ReloadLearned`), при изменении пишет `learned rules reloaded: N` в `monitor.log` (находка 10); замена списка правил потокобезопасна (`_learnedLock`, ссылка на неизменяемый список). Правило из `config.json.learnedRules` подхватывается при старте монитора. Находка 55: `ignore` без `pathContains` (пустой путь — монитор не прочитал `ExecutablePath`) не действует — `Attribute()` пропускает такие правила, `Resolve-AppConfig` не передаёт их в `LearnedSpecs` (лог `learned ignore без pathContains`), а трей в диалоге предупреждает («путь процесса неизвестен… для ВСЕХ процессов с именем N»), ставит кнопку по умолчанию «Отмена» (`Test-LearnedRuleAllowed`: `ignore` с пустым путём запрещён, `monitor` разрешён) и не сохраняет ответ «Нет» (балун, pending возвращается, пауза 30 с). Трей показывает вопрос ровно один раз: `Enter-Modal`/`Exit-Modal` (находка 11) не дают 2-секундному таймеру открыть второй диалог, пока открыт первый; `pending-decision.json` удаляется до показа («прочитал — удалил»), при «Отмене»/ошибке сохранения восстанавливается (если монитор не записал более свежий), «Отмена» ставит паузу 30 с. Необработанные исключения UI пишутся в `tray.log` (`Application.ThreadException`), `EnableVisualStyles`/`SetCompatibleTextRenderingDefault($false)` вызываются до создания контролов.
- **Обработчик срабатывает в потоке WMI** (не в основном цикле PowerShell) — реакция < 5 мс.
- **Устойчивость подписки (1.7).** `ManagementEventWatcher` не переживает сон/гибернацию: события перестают доставаться, а процесс остаётся жив. `ProcessGuard.RestartWatcher(reason)` пересоздаёт вотчер из текущих активных имён (под `_watcherLock`, со `Stop`/отпиской/`Dispose` прежнего). Вызывается: при старте (`start`), из обработчика `_watcher.Stopped` (`stopped-event`), по `SystemEvents.PowerModeChanged` = `Resume` (`resume`) и страховочно из главного цикла раз в 60 с (`watchdog`) — так как «тихая» смерть подписки не даёт события, а `SystemEvents` требует message pump, которого в консольном хосте нет. После каждой (пере)подписки `RestartWatcher` сам вызывает `CheckInitialState()` — старты в «мёртвом» окне подписки (до 60 с) проверяются (находка 26: раньше сверка шла только в `Start`/`resume`/`OnProcessStart`); для `stopped-event`/`resume`/`start` пишется `watchdog: resubscribed (reason), initial check done`. Штатный цикл `watchdog` не пишется в лог, чтобы не вытеснять `conflict`-строки из 100-строчного окна трея.
- При старте процесса:
  - определяет его группу;
  - ищет запущенные процессы в противоположной группе;
  - если найдены — убивает новичка через `taskkill /F /T /PID` (дерево процессов); правило симметрично: рабочий старт при активном личном закрывает рабочий процесс (лог `conflict: … [newcomer]`), личный при активном рабочем — личный; приоритет у уже работающей группы;
  - пишет в `monitor.log` и `stats.log`;
  - показывает `MessageBox` в отдельном STA-потоке: одно окно на серию убийств (жертвы копятся ~0,7 с и перечисляются в одном окне «Закрыто: Happ, happd, xray»); пока окно открыто — новых окон нет; повторные события по PID окно не дублируют.
- **Стартовая проверка** (`CheckInitialState`): если на момент запуска монитора работает рабочая группа, завершаются обнаруженные процессы личной группы; если рабочая не запущена — личные не трогаются (спека `process-conflict-guard`).

### 3.3. `ServiceManager` — синхронизация служб

**Пары «приложение → служба»** берутся из каталога клиентов для активных клиентов (поля `service`/`services`), затем `customClients[].services` и `clientOverrides.<id>.services` (`Get-ServiceList`, находка 07); логика синхронизации прежняя. Пример дефолтных пар:
```powershell
@{ App = 'Happ';        Service = 'HappService' }
@{ App = 'ngateclient'; Service = 'ngatetunservice' }
@{ App = 'FlClashX';    Service = 'FlClashHelperService' }
```

**Polling-цикл (1 сек):**
- Каждое правило проверяет свой `App` через `Process.GetProcessesByName`.
- **Переход «запустилось»** (`WasRunning=false → true`) → через `AppStartSettle` (1 сек) проверяет состояние службы и при необходимости вызывает `ServiceController.Start()`.
- **Переход «остановилось»** (`WasRunning=true → false`) → через `StopDelay` (2 сек) при необходимости вызывает `ServiceController.Stop()` с `WaitForStatus`.
- Внутри личной группы приложения независимы: `Happ` тянет только `HappService`, `FlClashX` — только `FlClashHelperService`.
- **Grace period** (`StartupGraceSec` из config.json, default 10): первые N секунд после старта монитора службы не трогаются (только наблюдение: переходы фиксируются, отложенные действия выполняются после grace) — защита от сброса Wi-Fi при рестарте. Остановку службы при закрытии приложения grace-период не задерживает: после `StopDelay` (2 с) вызывается `ServiceController.Stop()`.
- **Отсутствующие службы** (v1.2): если `ServiceController.Status` бросает `InvalidOperationException` «not found / не найдена», правило помечается `ServiceMissing`, пишется одна строка в лог, дальнейшие проверки пропускаются. Раз в **5 минут** — перепроверка, если служба появилась — правило реактивируется.
- **Политика `manual` (1.12.0):** `SetIdlePolicy(string[])` помечает правила флагом `EnforceIdle`; `ReconcileIdle()` останавливает службу с этим флагом, если её процесс не запущен (загрузочный автозапуск), с учётом стартового grace (только первые `StartupGraceSec` секунд после старта монитора), окна `StopDelay` после последнего перехода и `PendingStart/PendingStop`. После остановки службы по событию закрытия клиента выставляется `_idleCheckRequested`, который главный цикл забирает через `TakeIdleCheckRequest()` и запускает сверку немедленно.
- **Блокировка (находка 27):** `_lock` защищает только состояние правил (`WasRunning`/`PendingStart`/`PendingStop`). В `PollLoop` решения копятся в списки `toStart`/`toStop`/`kept`, а `ControlService` (`Start`/`Stop`/`WaitForStatus` до 15 с) вызывается после `lock`; в `ReconcileIdle` под `lock` собираются кандидаты, а `ServiceController.Stop()`/`WaitForStatus` выполняются вне блокировки (с повторной проверкой клиента). Иначе одна операция службы замораживала `ReconcileIdle`, watchdog-цикл (ACL, policy-sweep) и остальные правила. `StartupGraceSec` — только стартовый grace, не пауза перед остановкой после выхода GUI (там `StopDelay` = 2 с).
- **Сверка типов запуска (1.12.0):** `Invoke-ServicePolicySweep` в PowerShell-части читает тип запуска из реестра (`Get-ServiceStartupType`: `Start` + `DelayedAutostart`) и возвращает drifted-службы к целевому типу политики (`Get-ServicePolicyTarget`: `Manual` для `manual`, `Automatic` для `auto`, находка 28) через `Set-Service`. Вызывается при старте после grace, на watchdog-тике с периодом `serviceCheckSec` и по запросу после остановки службы. Антифлап — `Test-ServiceAttemptAllowed`: не более 3 возвратов типа за 10 минут на службу, дальше пауза до конца окна и одна строка в лог.

### 3.4. `Logger`

- Пишет в `monitor.log` в формате:
  ```
  YYYY-MM-DD HH:mm:ss.fff  [arb]  <message>
  ```
- Пишет в `stats.log` в формате:
  ```
  YYYY-MM-DD HH:mm:ss.fff  <victim>  <conflict>
  ```
- Потокобезопасен (`lock`).
- При первом создании `monitor.log` пишет BOM (UTF-8), чтобы PowerShell корректно читал.
- Ротация `monitor.log` при >1 MB: `monitor-<yyyyMMdd-HHmmss>.log`.

### 3.5. Конфигурация

Два файла, три слоя наложения: read-only каталог `clients.catalog.json` (в установочной папке) → `customClients` из пользовательского `C:\ProgramData\AppArbiter\config.json` → `clientOverrides` оттуда же. Монитор при старте объединяет их (`Resolve-AppConfig`): активные клиенты → группы → имена процессов/матчеры/службы. Трей (`Get-StatusProcesses`: `Get-TrackedMatchers` + `Get-TrackedLearned` + `Select-TrackedProcesses`) строит список для окна статуса тем же порядком слоёв, с уточнениями матчеров и `learnedRules` (`monitor` виден, `ignore` скрыт; родитель/путь/командная строка из `Win32_Process`), находка 53. Если `clients.catalog.json` недоступен, монитор берёт встроенную копию каталога (here-string, генерируется `tools/sync-fallback.py`; совпадение с `clients.catalog.json` проверяет `docs-test`; находка 30: раньше — ручной список из 6 клиентов, отставший от каталога).

`config.json` (схема v2):
```json
{
  "schemaVersion": 1,
  "startupGraceSec": 10,
  "serviceCheckSec": 60,
  "activeClients": ["ngate", "iva", "onyx", "citrix", "happ", "flclash"],
  "groups": [
    { "id": "work", "label": "Рабочие", "members": ["ngate", "iva", "onyx", "citrix"] },
    { "id": "personal", "label": "Личные", "members": ["happ", "flclash"] }
  ],
  "customClients": [],
  "clientOverrides": {},
  "learnedRules": [],
  "serviceStartupOriginal": {}
}
```
- `activeClients` — только эти клиенты наблюдаются (WQL-подписка и службы). Неактивные не трогаются.
  Явный `[]` — «ничего не наблюдать»: монитор в режиме ожидания (WMI-подписка не создаётся, строка
  `config: наблюдаемых клиентов нет (activeClients пуст) — монитор в режиме ожидания`); состав по
  умолчанию применяется только при отсутствии ключа `activeClients` или файла конфига (находка 25).
- `groups` — ровно 2 (`work`/`personal`); членство переопределяет `defaultGroup` каталога.
- Подпись группы `label` (установщик пишет «Рабочие»/«Личные») сохраняется при пересборке
  групп редактором: `New-GroupsCanonical`/`Get-GroupLabel`/`New-GroupCanonical` (находка 52) —
  `Sync-ActiveClients`, `Set-ClientGroup`, `Repair-ActiveClientsGroups`, `Remove-Program` не теряют её;
  порядок ключей группы `id, label, members`; без `label` он не добавляется.
- Загрузка редактора (`Repair-ActiveClientsGroups`, находка 18): id из `activeClients` вне групп
  получают группу (`customClients.group` → `defaultGroup` каталога → `personal`); неизвестный id
  остаётся в `activeClients` (лог `editor.log`, ошибка валидатора). `Sync-ActiveClients` накапливает
  членов всех групп (дубль `personal` не теряет людей) и сохраняет `activeClients` вне групп; до 1.20.33
  он перезаписывал группы и обнулял состав у v1-конфига. Валидатор: дубль id группы — ошибка,
  `activeClients` вне групп — предупреждение.
- `customClients` — определения клиентов, которых нет в каталоге (1.10.0). Формат записи:
  `{ "id": "myvpn", "label": "Мой VPN", "group": "personal", "services": ["MyVpnSvc"], "match": [{ "name": "myvpnd" }] }`.
  `id` — `^[a-z0-9][a-z0-9-]{0,31}$`, не должен совпадать с каталожным; `group` — `work` или
  `personal` (по умолчанию `personal`); `services` — массив служб (1.13.0; `service` — legacy
  одиночное поле, читается при отсутствии `services`); `match` — непустой массив имён
  процессов. Монитор (`Get-ServiceList`) читает те же `services[]`, что пишет редактор
  (находка 07: раньше монитор смотрел только `service`, и службы своих программ не
  управлялись). Невалидная запись пропускается с логом, остальные клиенты работают. Запись
  переживает Update, так как живёт в конфиге, а не в каталоге. Уточнения матчеров
  (`pathContains`/`parentName`/`cmdlineContains`) действуют для обеих групп (находка 30):
  work-матчеры тоже передаются в `MatcherSpecs` (колонка группы = `work`), процесс
  считается рабочим, только если подходит под матчер своей группы; имя без уточнений
  совпадает с любым путём (см. §9.2.1а — ограничение снято).
- `clientOverrides.<id>` — правка `match`/`service`/`label` каталожного клиента без изменения каталога, а также `serviceStartup` (1.12.0): `manual` — держать тип запуска «Вручную» и не давать службе работать без клиента; `auto` — держать тип «Автоматически» (уже стоящий `AutomaticDelayed` принимается как есть; idle-политика не применяется — служба стартует с системой; находка 28: раньше значение принималось редактором, но монитор его не применял); `none` (default) — политику не применять. Значение нормализуется к нижнему регистру, недопустимое трактуется как `none` со строкой в логе. Работает и для `customClients`. `serviceStartup` пишут только вкладка «Службы» (`Set-ClientServicePolicy`) и установщик (шаг согласия) — сохранение карточки программы в редакторе политику не задаёт (находка 04).
- `learnedRules` — обученные правила разрешения неоднозначных ядер (`action: monitor|ignore`, сигнатура `name`+`pathContains`+`parentName`).
- Установщик (`Build-Config`) при Install/Configure сохраняет не только `learnedRules`/`clientOverrides`/
  `serviceStartupOriginal`/`customClients`, но и активные свои программы: id из `customClients`, бывшие
  в `activeClients` или в `members` групп, остаются в `activeClients` и своей группе (старая группа →
  `customClients[].group` → `personal`), даже если выбор установщика (он строится по каталогу) их не
  содержит (находка 08). `Save-Config` сообщает число своих программ.
- Обратная совместимость: старый `config.json` только с `StartupGraceSec` → текущий дефолтный набор (work — NGate, IVA Connect, Onyx, Citrix; personal — Happ, FlClash, v2rayN) и дефолтные группы.
- Grace редактируется из трея (**ПКМ → Настройки → Grace period**); трей сохраняет полный конфиг, не затирая остальные поля.
  Находка 20: `Get-RawConfig` различает «файла нет» (пустой объект — можно создавать) и «не разобран»
  (`$null` + строка в `tray.log`); при `$null` трей ничего не пишет (MessageBox «config.json не разобран…»
  в `Set-ConfigGrace`, «правило не сохранено» + возврат `pending-decision` в `Resolve-PendingDecision`).
  Запись — только через `Save-RawConfig`: `.tmp` → `File.Replace(tmp, config.json, config.json.bak)`
  (или `Move-Item`, если файла ещё нет), поэтому трей не затирает `customClients`/`groups`/
  `clientOverrides`/неизвестные ключи и не оставляет монитору полуфайл.
- `serviceCheckSec` (1.12.0) — период сверки типов запуска: default 60, `0` — только при старте и после остановки службы, допустимо 10–600; вне диапазона берётся 60 со строкой в логе.
- `serviceStartupOriginal` (1.12.0) — карта «имя службы → исходный тип запуска», записанная установщиком до перевода в `Manual`; используется при удалении для возврата. Допустимые типы: `Automatic`, `AutomaticDelayed`, `Manual`, `Disabled`.
- **Права на папку данных (1.12.0):** `C:\ProgramData\AppArbiter` — `Users` чтение/выполнение и создание файлов; файлы данных получают `Modify` по наследованию (трей пишет конфиг, логи и `learned-rules.txt` без админ-прав). Рабочие скрипты в папке данных (`AppArbiter.ps1`, `AppArbiter.Acl.ps1`, `TrayIcon.ps1`, `AppArbiterConfig.ps1`, `AppArbiterShortcuts.ps1`, `clients.catalog.json`) и лаунчер защищены явным запретом записи для `Users` — смена ACL не запрещена, иначе установщик не смог бы обновлять файлы. Схема ACL — единый `AppArbiter.Acl.ps1`, который монитор и установщик подключают dot-source: список защищаемых скриптов (`$ArbRuntimeFiles`), эталонные правила Users на папку (`Get-ArbDataFolderRules`), `Protect-ArbScripts` / `Unprotect-ArbFile` / `Update-ArbLauncherScriptAcl`; `Set-DataAcl`, `Protect-RuntimeFiles`, `Unprotect-RuntimeFile` и `Update-DataFileAcl` — тонкие обёртки над ними (находка 29: до 1.20.27 это были два ручных зеркала — монитор не защищал `AppArbiterShortcuts.ps1`, `Install-ShortcutBuilder` не возвращал Deny после копирования, правило подпапок в мониторе потеряло `ObjectInherit`). Наследуемое `Users Modify` на папку, выданное до 1.12.0, снимается при установке/обновлении; монитор довыдаёт и чинит права на watchdog-тике (`Update-DataFileAcl`). Правило подпапок — `ReadAndExecute` с `ContainerInherit, ObjectInherit` (без `InheritOnly`): вложенная `launchers\` и её файлы (скрипт лаунчера `Start-WorkApp.ps1`, на который ссылаются все ярлыки «(проверка VPN)») наследуют `Users: RX`; сам лаунчер дополнительно защищён явным `Deny` записи/удаления, а монитор на каждом тике проверяет у него `Users RX` и `Deny` и восстанавливает пропавшие (находка 03: до 1.20.23 правило подпапок не включало `ObjectInherit`, после первого тика файл оставался без прав `Users`, и ярлыки молча не запускались — окно скрыто, `Access denied`).
- Нормативное поведение — `openspec/specs/client-configuration/`, `process-conflict-guard/`, `service-sync/`.

---

## 4. Архитектура `TrayIcon.ps1`

### 4.1. Иконка и состояния

`NotifyIcon` в системном трее с цветными иконками-кружками, генерируемыми в памяти:

| Цвет | Условие |
|---|---|
| 🟢 Зелёный | Монитор работает (мутекс `Global\AppArbiterMonitor_v1` открывается) |
| 🔴 Красный | Монитор остановлен, задача зарегистрирована |
| 🟠 Оранжевый | Задача `AppArbiterMonitor` не найдена |

**Определение статуса монитора** — попытка `[System.Threading.Mutex]::OpenExisting($MonitorMutex)`. Это работает, когда трей запущен без админ-прав, а монитор — с `RunLevel Highest` (`CommandLine` такого процесса Windows не отдаёт непривилегированному вызывающему).

### 4.2. Структура меню (ПКМ)

```
AppArbiter 1.3                     [заголовок, bold, disabled]
Статус: работает                    [disabled]
─────────────────────────────────
Показать лог
Открыть папку лога
Очистить лог
Очистить статистику
─────────────────────────────────
Настройки ▸
   Grace period после старта, сек:
   0 / 3 / 4 / 5 / 6 / 7 / 8 / 9 / 10 / 11 / 12 / 15 / 20 / 30   [radio-check]
   ─────────
   Открыть config.json
   Редактор конфигурации…            [отдельный процесс AppArbiterConfig.ps1]
─────────────────────────────────
Перезапустить монитор               [UAC]
Остановить монитор                  [UAC]
Запустить монитор                   [UAC]
─────────────────────────────────
Статистика
Статус приложений
─────────────────────────────────
Выход
```

**Технические детали:**
- Заголовок с версией — `ToolStripMenuItem` с `Enabled=false` и полужирным шрифтом.
- Подменю «Настройки» — динамическое, заполняется в `add_DropDownOpening`. Чтобы стрелка-треугольник отображалась сразу (не только при наведении), в него изначально добавлен placeholder-элемент `'_'`.
- Пункт «Открыть config.json» — кликабельный, открывает `notepad.exe` с файлом.
- Пункт «Редактор конфигурации…» запускает `AppArbiterConfig.ps1` из папки трея отдельным процессом (`Start-Process powershell -WindowStyle Hidden`); трей не ждёт его и не зависит от него.
- UAC-операции (`start` / `stop` / `restart`) — через `Start-Process powershell -Verb RunAs`; текст команды строит
  чистая `Get-ElevatedCommand($action)` (находка 09): фильтр исключает самого помощника
  (`$_.ProcessId -ne $PID`) и матчит только процесс задачи (`*-File*AppArbiter.ps1*`), после остановки
  ждёт освобождения мьютекса `Global\AppArbiterMonitor_v1` (до 30×0,5 с) и только потом
  `Start-ScheduledTask`; отказ UAC показывается MessageBox (раньше глотался `SilentlyContinue`).
- Клик по иконке — открывает лог. Также работает `add_DoubleClick`.

### 4.3. Окно «Статистика»

Читает `stats.log`, парсит строки, агрегирует:
- **Сегодня**, **За 7 дней**, **За 30 дней**, **Всего** — выравнивание по правому краю через `'{0,-14}{1,8}' -f $label, $value`.
- **Top victim** — самое часто закрываемое приложение.

Выводится в собственном окне (`Form` + `Label`) моноширинным шрифтом Consolas 10
(запасной — Courier New), кнопка «OK». `MessageBox` для этого не годится: он рисует
пропорциональный шрифт, и выравнивание пробелами не даёт колонки (проверено на 1.12.0).
Размер окна считается по `Label.PreferredSize`.

### 4.4. Balloon-уведомления

Трей читает `monitor.log` раз в 2 секунды (через `Get-LogTail`: последние 64 КБ, Seek с конца). Новые строки с `conflict:`/`service-policy:` разбирает `Get-NewLogEvents($Lines, $Seen, $FirstPass)`; первый проход при запуске только запоминает строки (`$script:firstLogPass` — старые конфликты прошлых дней балунов не дают), дедупликация — один `HashSet` (`seenLogEvents`), при >500 набор сжимается до текущего хвоста (вместо `Clear()`, который объявлял старые строки заново). Балун конфликта — жертва, PID и время (`Имя (PID N) — 2026-12-15 09:00:01`), а не сырая строка лога; состояние задачи (`Get-ScheduledTask`) кэшируется на 15 с (находка 54).

### 4.5. Лог трея

`tray.log` — ошибки самого трея: не удалось прочитать `config.json` (трей молча откатывается на `StartupGraceSec=10`), не удалось очистить статистику (плюс MessageBox пользователю). Формат строки: `YYYY-MM-DD HH:mm:ss.fff  [tray]  <message>`; пишется через `Write-TrayLog` (`Add-Content -Encoding UTF8`, BOM создаётся 5.1 автоматически). Ошибка записи лога не пробрасывается, чтобы сбой логирования не ронял трей.

---

## 5. Установка и обновление

### 5.0. Единый установщик `AppArbiterSetup.ps1`

Рекомендуемая точка входа: `.\AppArbiterSetup.ps1` — меню Install/Update/Configure/Status/Uninstall. С 1.9 интерактивная установка начинается с экрана-знакомства и выбора состава (`-Components all|guard|launcher`, по умолчанию `all`), затем идут шаги выбранных компонентов: сторож — VPN-клиенты + рабочая группа (пишется `config.json`), проверка страны — ярлыки-лаунчеры (пишется `launchers.json`). Тихо: `.\AppArbiterSetup.ps1 -Action Install -Clients default -Silent` (без `-Components` — только сторож, как до 1.9). `Install-AppArbiter.ps1`/`Install-Tray.ps1` — обёртки над Setup. Коротко: `docs/QUICKSTART.md`.

### 5.1. Установка с нуля

```powershell
# 1. Скопировать все файлы в C:\Tools\AppArbiter\ (UTF-8 with BOM для .ps1)

# 2. От админа — установить задачу
powershell -ExecutionPolicy Bypass -File C:\Tools\AppArbiter\Install-AppArbiter.ps1

# 3. Без админа — установить трей
powershell -ExecutionPolicy Bypass -File C:\Tools\AppArbiter\Install-Tray.ps1
powershell -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File C:\Tools\AppArbiter\TrayIcon.ps1
```

### 5.2. Что делает `Install-AppArbiter.ps1`

1. Создаёт `C:\ProgramData\AppArbiter\`.
2. Выдаёт группе `Users` право `Modify` на папку (для config.json и stats.log).
3. Останавливает прежнюю задачу `AppArbiterMonitor`.
4. Убивает прежние процессы `powershell.exe` с `*AppArbiter.ps1*` в `CommandLine`.
5. Копирует `AppArbiter.ps1`, `TrayIcon.ps1`, `clients.catalog.json` в `C:\ProgramData\AppArbiter\`.
6. Регистрирует задачу `AppArbiterMonitor`:
   - `-Execute 'powershell.exe'`
   - `-Argument '-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "..."`
   - `-AtLogOn -User "$env:USERDOMAIN\$env:USERNAME"`
   - `-LogonType Interactive -RunLevel Highest`
   - `-ExecutionTimeLimit ([TimeSpan]::Zero) -RestartCount 3 -RestartInterval 1 min`
7. Запускает задачу.

### 5.3. Что делает `Install-Tray.ps1`

Создаёт ярлык `AppArbiter Tray.lnk` в `[Environment]::GetFolderPath('Startup')`:
- Target: `powershell.exe`
- Arguments: `-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "<TrayIcon.ps1>"`
- WindowStyle: Minimized

### 5.4. Обновление

```powershell
# от админа — обновить монитор и задачу
powershell -ExecutionPolicy Bypass -File C:\Tools\AppArbiter\Install-AppArbiter.ps1

# перезапустить трей (без админа)
Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" |
    Where-Object { $_.CommandLine -like '*TrayIcon.ps1*' } |
    ForEach-Object { Stop-Process -Id $_.ProcessId -Force }
powershell -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File C:\Tools\AppArbiter\TrayIcon.ps1
```

### 5.5. Удаление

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
Remove-Item C:\ProgramData\AppArbiter -Recurse -Force
Remove-Item C:\Tools\AppArbiter        -Recurse -Force
```

---

## 6. Конфигурация

### 6.1. Группы и службы (каталог + config.json)

Группы и службы больше не зашиты в скрипт. Источник — `clients.catalog.json` (каталог клиентов: `id`, `label`, `defaultGroup`, `match[]`, `service`) и `config.json` (`activeClients`, `groups`, `clientOverrides`). Дефолтный набор: work = NGate, IVA Connect, Onyx, Citrix; personal = Happ, FlClash.

**Правила:**
- Матчеры — **имена процессов без `.exe`** плюс необязательные `pathContains`/`parentName`/`cmdlineContains` для общих ядер.
- Службы управляются только через `ServiceManager` (пары из каталога для активных клиентов), не дублируются в группах.
- Службы для установщика и `Status` (`Get-ClientServices`) вычисляются по той же логике, что `Resolve-AppConfig` монитора: каталог (`service`/`services`) → `customClients` из `config.json` → `clientOverrides.<id>` (`services`/`service` заменяют список; пустое — служб нет). Окно согласия, `serviceStartupOriginal` и `Status` видят те же службы, что переводит монитор (находка 31: раньше смотрели только каталог). `-IncludeMissing` добавляет в отчёт `Status` неустановленные службы (`installed: false`).
- Службы, уже стоящие «Вручную», `Apply-ServiceStartup` пропускает до `Set-Service`: тип не меняется, служба не останавливается, в `serviceStartupOriginal` она не пишется (возвращать нечего) — записывается только политика `manual` (находка 32). Install и Update трактуют такие службы одинаково.
- Общая служба (один `service` у нескольких клиентов, например `OpenVPNService`): `Get-ClientServices` кладёт в `guis` GUI-имена всех владельцев (каталог → `customClients` → `clientOverrides`), и `Apply-ServiceStartup` останавливает её, только если не запущен GUI ни одного из них — та же модель, что `ServiceManager.AnyOwnerRunning` монитора (находка 33: раньше проверяли GUI только одного клиента, и установка рвала туннель другого).
- Внутри одной группы программы могут работать параллельно. Ограничение — только между группами.
- Наблюдаются только активные клиенты (`activeClients`); неактивные не попадают ни в подписку, ни в цикл служб.

### 6.2. `config.json`

| Ключ | Тип | Default | Описание |
|---|---|---|---|
| `schemaVersion` | int | 1 | Версия схемы конфига |
| `startupGraceSec` (legacy `StartupGraceSec`) | int 0–600 | 10 | Пауза после старта монитора, службы не трогаются |
| `serviceCheckSec` | int 0 или 10–600 | 60 | Период сверки типов запуска служб; `0` — только при старте и после остановки |
| `activeClients` | string[] | v1.3-набор + Citrix | Наблюдаемые клиенты (id из каталога) |
| `groups` | object[] | work/personal | Ровно 2 группы; `members` ⊆ `activeClients` |
| `customClients` | object[] | [] | Свои программы вне каталога: `id`, `label`, `group`, `services` (`service` — legacy), `match` |
| `clientOverrides` | object | {} | Правка `match`/`services`/`service`/`label` клиента и `serviceStartup` (`manual`/`auto`/`none`) |
| `serviceStartupOriginal` | object | {} | Исходные типы запуска служб для возврата при удалении |
| `learnedRules` | object[] | [] | Обученные правила неоднозначных ядер |

Редактируется через трей (ПКМ → Настройки → Grace period), редактором конфигурации (ПКМ → Настройки → Редактор конфигурации…) или вручную (ПКМ → Настройки → Открыть config.json).

### 6.3. Редактор конфигурации `AppArbiterConfig.ps1` (1.11.0)

Отдельный процесс, WinForms, PowerShell 5.1. Монитор и трей от него не зависят; запускается из трея
или напрямую. Копируется установщиком в `%ProgramData%\AppArbiter` вместе с остальными runtime-файлами.

Чистая логика (покрыта AST-харнессом, 57 проверок):

| Функция | Назначение |
|---|---|
| `Get-CatalogMap` | Каталог в словарь `id → клиент` |
| `Get-EffectiveClients` | Слияние каталог → `customClients` → `clientOverrides`, тот же порядок и правила пропуска, что в `Resolve-AppConfig` |
| `Test-ConfigIssues` | Валидатор: список `{Level, Text}`; ошибки блокируют запись, предупреждения — нет |
| `Save-ConfigAtomic` | `config.json` → `.bak`, запись в `.tmp`, `Move-Item -Force` |
| `Set-ClientGroup` / `Sync-ActiveClients` | Правки групп: программа только в одной группе; `activeClients` — объединение групп (плюс id вне групп, находка 18) |
| `Set-Program` / `Remove-Program` | Живые пути карточки: запись программы (каталожная → `clientOverrides`, своя → `customClients`, находка 05); удаление — из групп, `activeClients` (до `Sync`, иначе id вернётся как «вне групп»), `customClients`, `clientOverrides` (находка 48) |
| `Test-ProgramConflict` | Проверка перед добавлением/правкой программы: только наблюдаемые (`Active`) записи; совпадение с уточнённым матчером (`parentName`/`pathContains`/`cmdlineContains`) — предупреждение в своей группе, ошибка в чужой; неактивное название — лишь подсказка (находка 19) |
| Мёртвый код | Удалён старый диалог программы (`Show-ClientDialog`, `Set-ClientEdit`, `Set-ClientActive`, `Remove-FromGroups`, `Remove-CustomClient`, `Reset-Override`) — UI давно работает через `Show-ProgramCard`/`Set-Program`/`Remove-Program`; харнесс проверяет живые пути (находка 48) |
| `Get-ProblemRecords` / `Remove-ProblemRecord` | Записи, которые валидатор считает ошибкой, а `Get-EffectiveClients` пропускает (невалидные `customClients`, `clientOverrides` неизвестных программ, неизвестные `activeClients`): кнопка «Проблемные (N)» в нижней панели показывает список и удаляет их (находка 49) |
| `Test-Dirty` | Несохранённые изменения: сравнение JSON конфига со снимком `OriginalJson`; `FormClosing` спрашивает Yes/No/Cancel, «Да» вызывает `btnSave.PerformClick()`, при неудачном сохранении окно остаётся открытым (находка 47); `OriginalJson` снимается после миграции и `Sync-ActiveClients`, чтобы `Refresh-Ui` не делал конфиг «грязным» |

Режим `-Validate` печатает отчёт и возвращает `0` (ошибок нет) или `1`. Тот же валидатор вызывается
перед записью из окна; при ошибках файл не меняется.

`Test-ConfigIssues` проверяет, кроме структуры: пересечение имён процессов активных клиентов
между рабочей и личной группами — ошибка (находка 45: монитор добавляет work-имена в `_workNames`
и проверяет их первыми, без уточнений, так что личная проверка для общего имени не сработает);
дубль `id` группы — ошибка; известный `activeClients` вне групп — предупреждение (находка 18).
- Находка 46: имена процессов в редакторе нормализуются (`Normalize-ProcessName` →
  `Get-NormalizedProcesses`: `Trim()`, срез завершающего `.exe` без учёта регистра, дубли без учёта
  регистра). Карточка нормализует поле процессов при потере фокуса (`add_Leave`), при «Найти
  службы» и сохранении; `Test-ProgramConflict` и `Set-Program` — тоже. Валидатор
  предупреждает об именах с `.exe` в `customClients[].match` и `clientOverrides.<id>.match`:
  монитор сравнивает `GetBaseName` без расширения, правило бы не сработало.

Вкладки: «Программы» (состав, свои программы, правки каталожных), «Группы» (work/personal),
«Службы» (`service` и пауза после старта). Каталог read-only: правки уходят в `clientOverrides`
и `customClients`.

Применение — `Stop-ScheduledTask` / `Start-ScheduledTask -TaskName 'AppArbiterMonitor'` через
`Start-Process powershell -Verb RunAs`; без подтверждения UAC конфиг остаётся сохранённым.

Ограничение: окно проверяется только на Windows. В Linux-ВМ проверяются синтаксис, PSScriptAnalyzer
и чистая логика через AST-харнесс.

---

## 7. Логи

### 7.1. `monitor.log`

Формат: `YYYY-MM-DD HH:mm:ss.fff  [arb]  <message>`

**Ключевые сообщения:**

| Сообщение | Смысл |
|---|---|
| `AppArbiter vX.Y started. config: StartupGraceSec=N` | Старт монитора, версия и настройка |
| `guard started. G1=[...]  G2=[...]` | ProcessGuard запущен, группы |
| `guard WQL: SELECT * FROM ...` | WMI-запрос подписки |
| `initial: app='X' running=Bool, service state left as-is (grace period)` | Стартовое состояние |
| `rule disabled: service 'X' is not installed (App->Service)` | Служба не установлена, правило отключено |
| `service manager started (grace=Ns, stopDelay=Ns, settle=Ns). Rules: ...` | ServiceManager запущен |
| `startup grace period ended, entering normal operation` | Grace-период завершился |
| `app 'X' detected as started` | Приложение запустилось |
| `app 'X' detected as stopped` | Приложение остановилось |
| `service 'X' start requested (app running)` | Служба запущена |
| `service 'X' stop requested (app closed)` | Служба остановлена |
| `service 'X' became available — rule re-enabled` | Отсутствующая служба появилась |
| `service 'X' disappeared — rule disabled` | Служба исчезла во время работы |
| `conflict: victim='X.exe' (pid=N), conflict-with='Y'` | Сработала блокировка |
| `taskkill exit=0 (0=success)` | Убийство успешно |
| `pid N terminated` | Процесс убит |
| `warning shown: ...` | Пользователю показано сообщение |
| `service-policy: стартовая сверка выполнена (период N с)` | Стартовая сверка типов запуска после grace |
| `service-policy: <svc> тип запуска <тип> -> Manual` | Дрейф типа запуска устранён |
| `service-policy: не удалось удержать тип «Вручную» для <svc> (клиент сбрасывает его), пауза N с` | Антифлап: лимит 3 возврата за 10 минут |
| `service-policy: <svc> остановлена (клиент <app> не запущен)` | Служба с политикой `manual` работала без клиента |
| `service-policy: rule disabled: <svc> not found` | Служба с политикой исчезла |
| `acl: <файл>: Users Modify` | Файлу данных выдано право записи для `Users` |
| `acl: <скрипт> : запрет записи для Users` | Рабочий скрипт защищён от подмены |
| `acl: подпапки: Users чтение/выполнение` | Подпапкам данных выданы права чтения |

### 7.2. `stats.log`

Формат: `YYYY-MM-DD HH:mm:ss.fff  <victim>  <conflict>`

Пример:
```
2026-10-15 12:34:56.789  Happ  ngateclient
```

Используется треем для окна «Статистика». Не ротируется — при 100 конфликтах в день ~40 КБ в год.

### 7.3. `tray.log`

Формат: `YYYY-MM-DD HH:mm:ss.fff  [tray]  <message>`

Пишет только трей, только ошибки (см. §4.5). Пример:

```
2026-11-09 12:00:00.123  [tray]  config: не удалось прочитать C:\ProgramData\AppArbiter\config.json, использую StartupGraceSec=10 (Invalid JSON)
```

Не ротируется; при штатной работе файла может не быть вовсе.

### 7.4. `editor.log`

Формат: `YYYY-MM-DD HH:mm:ss | <message>`

Пишет редактор конфигурации (`AppArbiterConfig.ps1`): запуск GUI, закрытие окна и
сбой запуска с текстом исключения и позицией в скрипте. Нужен потому, что трей
запускает редактор со скрытой консолью (`-WindowStyle Hidden`) — без этого файла
ошибка раннего падения не видна ни пользователю, ни в логах. Не ротируется.
Файл входит в список файлов данных, которым монитор выдаёт `Users Modify`.

### 7.5. `launcher.log`

Формат: `[launcher] YYYY-MM-DD HH:mm:ss app=<id> verdict=<...> services=<...> action=<...> [ipv4=unavailable] [args=<длина>] [reason="..."]`

Пишет только `Start-WorkApp.ps1` (UTF-8 BOM, append). Файл отдельный намеренно:
`monitor.log` парсит трей регулярками, и строки лаунчера вытесняли бы `conflict:`
из окна «Лог».

- `verdict`: `ru` | `nonru` | `mixed` | `noanswer` | `error` | `noexe`
- `services`: `cf:RU|ipapi:RU|ipinfo:RU`; нет ответа — `none`
- `action`: `launch` | `override` | `cancel` | `manual` | `noexe` | `error`
- `ipv4=unavailable`: не найден `curl.exe`, форс IPv4 не гарантирован
- `args=<длина>`: ярлык передал программе аргументы командной строки `args` (сами значения
  в лог не пишутся — там могут быть секреты)
- `reason="..."`: текст ошибки, переводы строк убраны, кавычки заменены на `'`

Пример:
```
[launcher] 2026-12-01 12:00:00 app=ngate verdict=ru services=cf:RU|ipapi:RU|ipinfo:RU action=launch
```

Не ротируется: по строке на запуск, объём ничтожен.

---

## 8. Известные ограничения и точки внимания

### 8.1. Убийство процессов
- `taskkill /F /T` требует **прав администратора** (`RunLevel Highest` в задаче). Если монитор запущен без них — в лог попадёт `taskkill exit=5` (Access denied).
- Для процессов под **другой учёткой** (например, служба от `SYSTEM`) `taskkill` из пользовательской сессии не сработает. Решение: управление такими службами через `ServiceController` (уже реализовано), либо запуск монитора как службы от `SYSTEM`.

### 8.2. Управление службами
- `ServiceController.Stop()` требует прав администратора для большинства служб.
- Служба может не остановиться за 15 секунд (`WaitForStatus`) — в лог попадёт `stop failed` или таймаут, но монитор не падает.
- Если служба живёт под `SYSTEM`, а монитор — под пользователем, `Stop()` может бросить `InvalidOperationException` (Access denied). В лог попадёт `service 'X' status query failed: Access denied` — спам раз в секунду (не отфильтровано в v1.2).

### 8.3. WMI и мутексы
- `ProcessGuard` работает только при живом WMI (сервис `Winmgmt`). Если WMI остановлен — события не приходят.
- Трей определяет статус монитора по мутексу. Если в будущем мутекс переименуется — нужно синхронно править оба файла.

### 8.4. Grace period
- Полностью отключает управление службами на N секунд после старта монитора. В это время «осиротевшие» службы не гасятся и «потерянные» не запускаются.
- Увеличение до 20–30 секунд целесообразно на слабых машинах, где Wi-Fi при рестарте монитора мигает.

### 8.5. Статистика
- Считается по `stats.log`. Если файл удалён — статистика обнуляется.
- Парсинг: строки без совпадения с `^\d{4}-\d{2}-\d{2}` игнорируются.

### 8.6. Меню трея
- Стрелка у «Настройки» видна сразу только благодаря placeholder-элементу. Если его убрать — стрелка вернётся к поведению «показывать при наведении».
- Диалог «Статистика» — своё окно (`Form` + `Label`, Consolas), выравнивание через `'{0,-14}{1,8}' -f ...`; в `MessageBox` колонки не получается из-за пропорционального шрифта.

---

## 9. Что можно улучшить (бэклог)

### 9.1. Универсальная конфигурация через JSON — частично реализовано в 1.4
Базовая JSON-конфигурация реализована в 1.4: каталог клиентов + `config.json` (`activeClients`, 2 группы, `clientOverrides`, `learnedRules`), выбор клиентов при установке. Оставшееся ниже — задел на будущее (N групп, профили):

```json
{
  "version": "2.0",
  "activeProfile": "Work",
  "profiles": {
    "Work": {
      "description": "Основной рабочий профиль",
      "mode": "Standard",
      "groups": [
        {
          "name": "Work Contour",
          "processes": [
            { "name": "ngateclient", "displayName": "CryptoPro NGate" },
            { "name": "Onyx", "displayName": "Onyx" }
          ]
        },
        {
          "name": "Personal VPN",
          "processes": [
            { "name": "Happ", "displayName": "Happ" },
            { "name": "FlClashX", "displayName": "FlClash" }
          ],
          "services": [
            { "app": "Happ", "service": "HappService" },
            { "app": "FlClashX", "service": "FlClashHelperService" }
          ]
        }
      ]
    }
  }
}
```

- **Массив `groups`** (N групп вместо 2) → `ProcessGuard` сравнивает каждую с каждой.
- **`services` вложены в группу** (а не отдельная таблица).
- **Профили** — папка `C:\ProgramData\AppArbiter\profiles\*.json`, переключение из трея.

### 9.2. Редактор конфигурации и свои программы (дизайн, не реализовано)

Сейчас состав групп меняется только двумя путями: установщик (`-Action Configure`, выбор из каталога) или ручная правка `config.json`. Программу, которой нет в `clients.catalog.json`, добавить нельзя вообще — ни через GUI, ни через конфиг: `Resolve-AppConfig` берёт записи только из каталога. Это главный пробел для публикации: каталог — пресет под один конкретный стек, у других пользователей совпадений может не быть.

#### 9.2.1. Предпосылка: слой `customClients`

Без него ни редактор, ни переработанный шаг выбора не имеют смысла. Предлагаемый третий слой конфигурации:

```json
"customClients": [
  {
    "id": "myvpn",
    "label": "Мой VPN",
    "defaultGroup": "personal",
    "match": { "name": "myvpn", "pathContains": "MyVPN" },
    "service": ""
  }
]
```

- Порядок объединения: каталог → `customClients` → `clientOverrides`. `id` не должен конфликтовать с каталожным (иначе — ошибка валидации с понятным текстом).
- Поля те же, что у каталожной записи, поэтому `ProcessGuard`, `ServiceManager` и трей не требуют отдельных веток логики.
- `service` необязателен: у большинства пользовательских программ службы нет.
- Валидация: `name` обязателен и без `.exe`; `id` — `[a-z0-9-]`; пустой `match` → запись отклоняется, а не молча игнорируется.

#### 9.2.1a. Два проверенных ограничения, влияющих на дизайн

1. **Рабочая группа опознавалась только по имени процесса — снято в находке 30.**
   Раньше `Resolve-AppConfig` для `work` клал имя в `workNames` без спецификации
   матчера; теперь work-матчеры передаются в `MatcherSpecs` (группа `work`), в C#
   `GroupMatchersMatch("work", …)`/`WorkProcessMatches(pid, name)` проверяют уточнения,
   `WorkRunning()` считает работающими только подходящие процессы, а `Attribute()` для
   личных матчеров пропускает группу `work`. Голое имя (без уточнений) по-прежнему
   совпадает с любым путём; для старых `matcherSpecs` без work-записей `Start()`
   синтезирует голые матчеры.
2. **Трей игнорировал `clientOverrides` при построении списка имён — снято в находке 53.**
   Раньше `Get-ActiveProcessNames` (`TrayIcon.ps1`) читал только каталог и
   `activeClients`. Теперь `Get-StatusProcesses` использует тот же мерж «каталог →
   customClients → clientOverrides», встроенный fallback-каталог монитора, `learnedRules`
   и уточнения матчеров.

#### 9.2.2. Редактор конфигурации

Рекомендуется **ручной WinForms** (вариант 3 из прежнего списка), а не автогенерация по JSON Schema: схема не выражает связей «член группы обязан быть в `activeClients`», «клиент не может быть в двух группах», «служба управляется только через `ServiceManager`», и валидацию всё равно писать руками. `PropertyGrid` отпадает: плохо показывает вложенные списки. Schemata — новая зависимость ради формы из шести полей.

Точка входа: **трей → Настройки → Редактор конфигурации**. Отдельное окно, три вкладки:

1. **Программы** — таблица всех клиентов (каталог + свои), колонки: название, группа, процесс, служба, источник (`каталог` / `своя`). Кнопки «Добавить», «Изменить», «Удалить» активны только для своих записей; каталожные можно лишь включить/выключить и переопределить (`clientOverrides`).
2. **Группы** — два списка с переносом между ними; программа не может оказаться в обеих. Службы в списки не попадают (ими управляет `ServiceManager`).
3. **Службы** — пары «клиент → служба» с проверкой существования через `Get-Service`; несуществующая служба помечается, но не блокирует сохранение (клиент мог быть не установлен).

Общие правила:
- «Добавить программу» открывает диалог с автозаполнением из `Get-Process` (имя, путь) — пользователю не нужно знать имя процесса без `.exe`.
- Сохранение — атомарное: запись во временный файл + `Move-Item -Force`, чтобы не потерять конфиг при сбое. Трею права `Modify` на папку уже выданы установщиком.
- После сохранения — явное сообщение «Изменения применятся после перезапуска монитора» и кнопка «Перезапустить сейчас» (через UAC, как существующий restart).
- Правка карточки сохраняет уточнения матчеров (находка 05): `Merge-ProgramMatchers` переносит
  прежние матчеры (override/каталог/`customClients`) с `parentName`/`pathContains`/
  `cmdlineContains`, новые имена получают только `name`. `clientOverrides.<id>.match`
  пишется, лишь если итоговый набор отличается от каталожного (`Test-MatchersSame`), иначе
  ключ `match` удаляется; удаление уточнённого правила — предупреждение с подтверждением.
- Отмена откатывает всё окно; частичное применение запрещено.

#### 9.2.3. Шаг выбора рабочего ПО в установщике

Текущий шаг — `CheckedListBox` по каталогу с предвыбором `ngate/iva/onyx/citrix`. Для чужого стека это список нерелевантных имён. Предлагаемая форма шага (одинаковая для рабочей и личной группы):

- Сверху — три **шортката предвыбора**, а не режима: «Типовой набор» (текущий пресет), «Снять всё», «Оставить как есть» (при `-Action Configure`). Это именно предвыбор списка, а не отдельная ветка логики.
- Ниже — редактируемый список с чекбоксами: каталог + уже добавленные свои программы.
- Кнопка **«Добавить программу…»** — тот же диалог, что в редакторе; добавленная запись сразу попадает в список и в `customClients`.
- Подпись внизу: «Список — пример. Отметьте то, что установлено у вас, или добавьте своё.»
- Пустой выбор допустим и уже поддержан («можно выбрать отдельные программы или ничего»): монитор ставится, но группы пусты — об этом предупреждаем явно.

Консольный режим (`-NoGui`) сохраняет эквивалент: номера из списка + команда `add` для своей программы. Тексты GUI и консоли обязаны совпадать (правило из `AppArbiterSetup.ps1:55`).

#### 9.2.4. Объём работ

Отдельный OpenSpec change (предлагаемое имя `config-editor-and-custom-clients`), затрагивает `client-configuration`, `install-and-startup`, `tray-ui`. Требует bump версии и регресса на Windows: `Resolve-AppConfig`, валидация, сохранение конфига треем, оба режима установщика. Реализация не начата — нужен отдельный старт.

### 9.3. Режим «Router VPN Guard» — частично закрыт в 1.8 (ярлыки-лаунчеры, §12)
Проверка включённого VPN **на уровне роутера**, а не только процессов. Логика: при старте приложений из Группы 1 — проверка внешнего IP через `getmyip.pro` (или аналогичный API). Если страна ≠ RU — блокировка с предупреждением.

- **Техника приостановки:** `NtSuspendProcess` через P/Invoke сразу после `Win32_ProcessStartTrace`, затем проверка IP, затем `NtResumeProcess` (если можно) или `taskkill` (если нельзя).
- **Окно уязвимости:** 5–10 мс между созданием процесса и приостановкой. Приемлемо для обычных VPN-клиентов.
- **Альтернатива:** `CREATE_SUSPENDED` на уровне драйвера/хука — сложно, оверинжиниринг для этой задачи.

### 9.4. Оптимизация ресурсов
- **RAM:** 60–90 МБ (PowerShell + .NET). Можно скомпилировать в standalone `.exe` на C#/.NET 6 → 15–25 МБ.
- **CPU:** ~0% в покое (событийный ProcessGuard + polling 1 Гц в ServiceManager).

### 9.5. Интервальный дебаунс предупреждений
Сейчас повторное окно по одному процессу подавляется только на время его обработки (`_reportInProgress`, ключ — PID). Если личный клиент перезапускается циклом (автоперезапуск службы, watchdog), пользователь получит окно на каждый новый PID.

Возможное улучшение: подавлять повторные окна по сигнатуре `name + pathContains` в течение N секунд, оставляя запись в `monitor.log` и `stats.log` для каждого срабатывания. Это **поведенческое** изменение: требует отдельного OpenSpec change, bump версии и регресса на Windows. В `spec-code-alignment` спека приведена к текущему коду, а не наоборот.

---

## 10. Ключевые решения и обоснования

| Решение | Почему |
|---|---|
| **WMI-события для ProcessGuard** | Мгновенная реакция (< 5 мс) на старт конфликтующего процесса, до того как он успеет установить сеть |
| **Polling для ServiceManager** | `Win32_ProcessStopTrace` не всегда срабатывает для быстро завершающихся процессов; polling раз в секунду — надёжнее |
| **`ServiceController` вместо `taskkill` для служб** | Прямое убийство процесса службы оставляет SCM в неконсистентном состоянии → NGate/Happ падают с ошибкой при следующем запуске |
| **Мутекс для трея** | `CommandLine` процесса с `RunLevel Highest` Windows не отдаёт непривилегированному вызывающему |
| **Grace period** | Остановка службы в момент рестарта монитора задевает виртуальный адаптер → сброс Wi-Fi на 2–5 секунд |
| **Placeholder в «Настройки»** | WinForms не показывает стрелку подменю для пустого `DropDownItems` |
| **Дебаунс MessageBox (2 сек)** | Защита от шквала окон при спаме попыток запуска |
| **UTF-8 BOM для логов** | PowerShell 5.1 читает файлы без BOM как ANSI → кракозябры в русском тексте `taskkill` |

---

## 11. Тестовые сценарии (regression checklist)

### 11.1. Базовая логика
- [ ] Запустить NGate → запустить Happ → Happ убивается, показывается предупреждение, в `stats.log` +1 строка.
- [ ] Обратный сценарий: Happ → NGate убивается.
- [ ] NGate + Onyx + IVA Connect параллельно (все из Группы 1) — работают.
- [ ] Быстрый спам: NGate → Happ → NGate → Happ — ни одного залипшего процесса, окно показывается не чаще раза в 2 секунды.

### 11.2. Управление службами
- [ ] Запустить NGate → `ngatetunservice` поднимается (если не поднят сам).
- [ ] Закрыть NGate → через 2 сек `ngatetunservice` останавливается.
- [ ] Закрыть и быстро перезапустить NGate (в течение 2 сек) → служба не трогается.
- [ ] Запустить Happ → затрагивается только `HappService`, не `FlClashHelperService`.
- [ ] Установить FlClash → правило `FlClashX -> FlClashHelperService` само реактивируется (≤5 мин).

### 11.3. Отсутствующие службы
- [ ] Удалить `FlClashHelperService` → в логе одна строка `rule disabled: ...`, спама нет.
- [ ] Установить обратно → через ≤5 мин `became available — rule re-enabled`.

### 11.4. Трей
- [ ] Иконка зелёная при работающем мониторе, красная при остановленном, оранжевая при отсутствии задачи.
- [ ] Стрелка у «Настройки» видна сразу.
- [ ] «Открыть config.json» открывает файл в Блокноте.
- [ ] Окно «Статистика» — числа выровнены по правому краю.
- [ ] UAC-операции (start/stop/restart) работают.

### 11.5. Grace period
- [ ] Рестарт монитора с grace=10 → Wi-Fi не мигает.
- [ ] Рестарт с grace=0 → Wi-Fi может мигать (ожидаемо).
- [ ] Смена значения в трее → запрос на перезапуск.

### 11.6. Логи
- [ ] `monitor.log` читается без `-Encoding`, русский текст (если попадёт) — не кракозябры.
- [ ] Ротация при >1 MB.

### 11.7. Конфигурация клиентов (1.4)
- [ ] Дефолтный набор: NGate + Happ → конфликт, Happ убит; Citrix в рабочей группе.
- [ ] Неактивный клиент (убрать `happ` из `activeClients`) → его процессы не наблюдаются и не убиваются.
- [ ] Общий `xray`: ядро Happ (parent=Happ) атрибутируется как личное и убивается при конфликте без вопроса; чужой `xray` из другой папки → kill-first + вопрос в трее.
- [ ] Ответ «мониторить» → правило в `learnedRules`, повторного вопроса для той же сигнатуры нет; ответ «не реагировать» → чужой exe больше не убивается.
- [ ] Перенос клиента в другую группу (`groups`) меняет сторону конфликта.
- [ ] `clientOverrides` меняет имя процесса/службы без правки каталога.
- [ ] Старый `config.json` только с `StartupGraceSec` → дефолтный набор, без ошибок.
- [ ] Смена grace в трее не затирает `activeClients`/`groups`/`learnedRules`.

### 11.8. Неоднозначные ядра / обучение (1.4)
- [ ] Без трея: kill-first применяется, вопрос ждёт в `pending-decision.json` до запуска трея.
- [ ] Несколько неоднозначных событий → вопросы по одному (очередь).
- [ ] Процесс умер к моменту ответа → правило всё равно сохраняется.

### 11.9. Единый установщик (1.5)
- [ ] `AppArbiterSetup.ps1` без параметров → меню; Install от админа, выбор клиентов (шаги 1–2).
- [ ] Шаг 2 по умолчанию все рабочие; «ничего» → установка проходит, пустой набор.
- [ ] `-Action Install -Clients default -Silent` → без вопросов, дефолтный набор в config.json.
- [ ] Uninstall → задача/ярлык/процессы удалены; опция сохраняет конфиг/логи.
- [ ] Update → файлы обновлены, config.json сохранён, монитор перезапущен.
- [ ] Status → задача, процессы, службы активных клиентов.

### 11.10. Ярлыки-лаунчеры (1.8)
- [ ] Шаг 3 по умолчанию пуст; «Пропустить» → установка проходит, `launchers.json` не создаётся.
- [ ] Выбраны NGate + IVA, место «рабочий стол» → два ярлыка с пометкой «(проверка VPN)», иконка целевого exe, прежние ярлыки не тронуты.
- [ ] Папки программы нет / exe не найден → сообщение, программа пропущена, установка завершена успешно.
- [ ] `-Launchers all -LauncherLocations desktop,startmenu -Silent` → ярлыки в обоих местах, без вопросов.
- [ ] `-Launchers bogus` → ошибка со списком допустимых id, ненулевой выход.
- [ ] Ярлык при выключенном VPN на роутере → окно-отчёт «Проверка страны пройдена: регион RU.» 3 с → программа запустилась; в `launcher.log` `verdict=RU action=launch`.
- [ ] Ярлык при включённом VPN (нероссийский выход) → блок; «Нет» → `action=cancel`, программа не запущена; «Да» → `action=override`.
- [ ] Сервисы недоступны (отключить сеть) → вопрос о ручной проверке; в логе `services=cf:none|ipapi:none|ipinfo:none`.
- [ ] Разные страны (подменить ответ одного сервиса) → `verdict=mixed`, вопрос о ручной проверке.
- [ ] `monitor.log` и `stats.log` после работы лаунчера не изменились; окно трея «Лог» не вытеснено.
- [ ] Uninstall → ярлыки лаунчеров и папка `launchers\` удалены; при сохранении данных `launcher.log` остаётся.

---

### 11.11. Знакомство и выбор состава (1.9)
- [ ] `.\AppArbiterSetup.ps1 -Action Install` → первым экран-знакомство (две карточки, «Защищает» / «Не защищает»); «Отмена» прерывает установку без изменений в системе.
- [ ] «Отмена» в окне выбора состава или клиентов → «Установка отменена.», консольного вопроса нет, изменения не внесены (находка 40).
- [ ] Чистый профиль без кэша exe: во время поиска карточка «AppArbiter — установка» отвечает (окно можно двигать), кнопки закрытия и диалога «Не отвечает» нет (находка 41).
- [ ] Экран выбора: три варианта, по умолчанию «Всё вместе (рекомендуется)».
- [ ] Состав «только сторож» → два шага («Шаг 1 из 2», «Шаг 2 из 2»); ярлыков и `launchers.json` нет.
- [ ] Состав «только проверка страны» → один шаг «Шаг 1 из 1»; задача `AppArbiterMonitor` не создана, ярлыка трея нет; ранее установленный сторож не остановлен и не удалён.
- [ ] Состав «всё вместе» → три шага «Шаг N из 3».
- [ ] `-Components launcher -Silent -Launchers all -LauncherLocations desktop` без админа → ранний отказ «Действие 'Install' требует запуска от администратора…» до диалогов и копирования (находка 21); от админа — ярлыки созданы. То же для `-Action Update` на составе «только Gate».
- [ ] `-Components bogus` → ошибка со списком допустимых значений, ненулевой выход.
- [ ] `-Clients default -Silent` без `-Components` → ставится только сторож (поведение 1.8).
- [ ] `Update` на установке «только ярлыки» → задача монитора не появилась, ярлык трея не создан.
- [ ] `Status` → строка «Компоненты: сторож процессов — …; проверка страны — …».

### 11.12. macOS Gate — только на macOS 13+
- [ ] `sh macos/install-AppArbiterGate.sh` из Terminal → найдены NGate и/или IVA Connect; Citrix не предлагается.
- [ ] Обёртка создана в выбранном месте (`~/Desktop` по умолчанию или `~/Applications`); внутри `Contents/Resources/` лежат `AppArbiterGate.sh` и `AppArbiterGate.marker`.
- [ ] Двойной клик по обёртке при выключенном VPN → приложение запустилось, диалог закрылся сам через 3 с; в `~/Library/Logs/AppArbiter/launcher.log` строка `[launcher] … verdict=ru … action=launch`.
- [ ] VPN включён (выход не RU) → запуск заблокирован, диалог с кнопками; «Отмена» → `action=cancel`, приложение не запущено.
- [ ] «Всё равно запустить» при не-RU → `action=override`, приложение запущено.
- [ ] Отключить сеть → `services=cf:none|ipapi:none|ipinfo:none`, `verdict=noanswer`, вопрос о ручной проверке; без подтверждения запуска нет (`action=cancel`).
- [ ] Подменить ответ одного сервиса на другую страну → `verdict=mixed`, вопрос о ручной проверке, `action=manual` после подтверждения.
- [ ] Обёртка работает после удаления исходной папки с файлами проекта (ядро внутри бандла).
- [ ] Gatekeeper не показывает предупреждение для созданной обёртки (собрана локально, без quarantine).
- [ ] `monitor.log` и `stats.log` на macOS не созданы.
- [ ] `sh macos/uninstall-AppArbiterGate.sh` → удалены только свои обёртки, `launchers.conf` и `launcher.log`; исходные NGate/IVA Connect на месте.
- [ ] `sh macos/tests/macos-smoke.sh` → все системные утилиты найдены, `zsh -n` и `bash -n` чистые.

## 12. Ярлыки-лаунчеры `Start-WorkApp.ps1` (1.8)

### 12.1. Зачем

VPN на роутере невидим для монитора: на ПК нет ни процесса, ни адаптера, ни маршрута,
а `process-conflict-guard` работает по WMI-событию старта процесса. Опрос роутера или
фоновая сетевая проба в мониторе несовместимы с требованием реакции < 5 мс. Поэтому
проверка вынесена **до** запуска — в отдельный скрипт, который вызывает ярлык.

### 12.2. Границы защиты

Защищает только от запуска рабочего ПО при **уже включённом** VPN на роутере.
Не защищает: включение VPN во время работы; запуск в обход ярлыка (старый ярлык,
прямой exe, автозапуск); VPN с российским выходом; split-routing на роутере.
Существующие ярлыки пользователя не изменяются и не удаляются.

### 12.3. Сервисы и транспорт

| name | URL | Формат | Поле |
|---|---|---|---|
| `cf` | `https://cloudflare.com/cdn-cgi/trace` | текст key=value | `loc=`, `ip=` |
| `ipapi` | `https://api.ipapi.is/` | JSON | `country` (полное имя), `ip` |
| `ipinfo` | `https://ipinfo.io/country` | plain-text | ISO-код |

Транспорт: `curl.exe -q -4 -s -S -f --noproxy '*' --max-time 2` (штатный в Windows 10 1803+/11): `-f` превращает HTTP-статус ≥ 400 в ошибку запроса — тело ответа ошибки (429/5xx) не разбирается как страна и считается «нет ответа»; `-q` не читает `.curlrc`, `--noproxy '*'` — проверка без прокси. Форс IPv4
обязателен: без `-4` Cloudflare ответил по IPv6 (`2a00:1370:…`, `loc=RU`), и IPv4-туннель
был бы пропущен. При отсутствии `curl.exe` — fallback `Invoke-RestMethod -TimeoutSec 2`
и пометка `ipv4=unavailable` в логе (ослабление проверки не скрывается).

Опрос последовательный. Из 13 замеренных кандидатов 5 из RU не отвечали
(`ip-api.com`, `ifconfig.co`, `ipwho.is`, `freeipapi.com`, `api.country.is`),
ещё два отдавали 429 (`ipapi.co`, `ipwhois.app`) — см. `docs/plans/2026-12-01-geo-launcher-design.md`.

Нормализация: ровно две латинские буквы → ISO-код в верхнем регистре; полное
английское имя страны (`Poland` → `PL`, `Russian Federation` → `RU`, `United States` → `US`)
→ ISO-код по встроенной таблице (~335 имён ISO 3166-1 и распространённых вариантов,
одинаковой на Windows и macOS); любое нераспознанное значение (тело HTTP-ошибки, HTML,
произвольный текст) → пусто = «нет ответа», страной не считается. Для JSON-ответа
`country_code` предпочитается полю `country`, если присутствует.

### 12.4. Матрица решений

Решение принимает чистая функция `Get-GateAction` (Windows) / `gate_decide` (macOS):
определённый провал любой проверки важнее `mixed`/`noanswer` и решает по `onFail`.

| Условие | Действие | action |
|---|---|---|
| все проверки пройдены (или не настроены) | окно-отчёт 3 с («Проверка страны пройдена: регион RU.» + сервисы; «Проверка хоста … — пройдена») → запуск | `launch` |
| определённый провал (страна не соответствует allow/deny или хост не в ожидании), `onFail=block` | окно «Запуск … заблокирован» | `cancel` |
| определённый провал, `onFail=warn` | вопрос «Всё равно запустить?» | `cancel` / `override` |
| определённый провал, `onFail=allow` | отчёт о провале 3 с → запуск | `override` |
| вердикт страны `mixed`/`noanswer` и определённого провала нет | вопрос о ручной проверке VPN | `cancel` / `manual` |
| конфиг/exe не найден | сообщение, выхода нет | `error` / `noexe` |

Диалоги — WinForms (`Show-Popup` в `Start-WorkApp.ps1`): `MessageBox` для вопросов
(Да/Нет) и форма с таймером для окон с автозакрытием через 3 секунды. Автозакрытие
окна отчёта запуск не отменяет. Отчёт об успехе показывается ВСЕГДА (в том числе при
одной проверке хоста и без проверок) — тихого запуска без отчёта нет.

### 12.5. Файлы и ярлыки

- `launchers.json` в папке данных: `{ version: 3, apps: [{ id, label, exePath, args, guard?, source?, check { country, host, onFail }, locations[] }] }`; `guard: true` — ярлык личного VPN (конструктор требует `host.expect = down`); `config.json` монитора не затрагивается. `source: "installer" | "ctor"` — источник записи (находка 42): установщик помечает свои записи `source: "installer"`; снятые при переустановке записи установщика удаляются из файла вместе с ярлыками, записи конструктора (`source: "ctor"` или без поля) сохраняются; конструктор сохраняет `source` при правке и ставит `"ctor"` новым записям. Конструктор ярлыков (`Read-Launchers`/`Save-Launchers`, находка 50) сохраняет неизвестные поля записей/`check`/верхнего уровня и `version`, не отбрасывает записи без `id` (пишет предупреждение в `shortcuts.log`), а пишет файл атомарно: `.bak` + `.tmp` + `Move-Item -Force`. Диапазоны (находка 51): `host.port` 1..65535 (иначе 443), `host.timeoutSec` 1..30 (иначе 3) — при чтении конструктором с предупреждением в лог; `Test-LaunchersFile` считает такие значения ошибкой. Ошибка чтения `launchers.json` показывает MessageBox с сообщением и пишет строку в `shortcuts.log` (выход 1); `-Validate` при ошибке чтения — stderr и код 1; необработанные ошибки ловит `trap` (находка 16). Режим `-Validate` проверяет файл `Test-LaunchersIssues` (дубли/пустые `id`/`label`/`exePath`, типы и диапазоны check, `locations`; отсутствующий exe — предупреждение) и выходит 0 только без ошибок, иначе 1 (находка 17).
  Места ярлыков при переустановке — `Get-MergedLauncherLocations` (находка 36): приоритет у собственных мест записи (сторож — рабочий стол) → у мест, выбранных в этом запуске (непустых) → прежние `locations` только когда в этом запуске места не заданы; создание и удаление устаревших ярлыков идут по фактическим местам записи (`$recLocs`), поэтому переезд desktop → startmenu удаляет старый ярлык.
  Переустановка (`Install-Launchers` → `Get-MergedLauncherCheck`, находка 35): тип проверки — выбор шага установки, а не «правка конструктора». Сторож → обычный: инвертированная проверка хоста не наследуется (собирается обычный check: страна RU allow, хост выключен), из прежней записи берётся только `onFail`. Обычный/нет → сторож: новый guard-check (`New-GuardCheck`), `onFail` из прежней; правки страны и `timeoutSec` наследуются только у сторожа → сторожа. Обычный → обычный: прежний check целиком (onFail/country/timeoutSec конструктора).
- `launchers\Start-WorkApp.ps1` — копия из папки установщика (`Copy-LauncherRuntime`, также при Update).
- Ярлык: `TargetPath = powershell.exe`, `Arguments = -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "<...>\launchers\Start-WorkApp.ps1" -App <id>`, `IconLocation = <exePath>,0`, `WindowStyle = 7`.
- Места: рабочий стол (по умолчанию) и `%AppData%\...\Programs\AppArbiter` (меню Пуск). Панель задач не предлагается: verb `taskbarpin` удалён KB3093266, закрепление возможно только из `explorer.exe`.
- exe ищется рекурсивно по имени процесса из каталога (`ngateclient`, `IVA Connect`, `Onyx`) внутри заданной папки; не найден — предупреждение и пропуск. Citrix исключён.

### 12.6. Задержки (замер)

Из Linux-ВМ напрямую (форс IPv4, без прокси): `cf` 676 мс, `ipapi` 642 мс, `ipinfo` 579 мс,
суммарно ≈ 1.9 с. Ранее из RU напрямую: 0.10 / 0.16 / 0.29 с. Разброс объясняется
каналом ВМ; на хосте пользователя ожидается ближе к нижней границе. Таймаут 2 с
на сервис ограничивает худший случай ≈ 6 с.

---

## 13. macOS: AppArbiterGate

### 13.1. Почему только Gate

Сторож процессов на macOS нереализуем без подписи Developer ID и notarization:
Endpoint Security framework требует entitlement `com.apple.developer.endpoint-security.client`,
который Apple выдаёт под конкретный Team ID, а `eslogger` требует root и Full Disk Access.
`NSWorkspace`-уведомления не видят приложения с `LSUIElement`, а опрос `ps` не даёт реакции
за приемлемое время и обрезает имя процесса до 31 символа. Поэтому на macOS перенесён
только Gate — проверка страны перед запуском, которая не требует ни подписи, ни привилегий.

### 13.2. Язык и совместимость

POSIX `sh` (`/bin/sh`), а не bash и не zsh: `/bin/sh` есть в stock macOS, bash там версии 3.2
(лицензия GPLv3 мешает Apple обновлять его), zsh — интерактивная оболочка с иным поведением
глоббинга. `tools/check-sh.sh` запрещает конструкции bash 4+ (`declare -A`, `mapfile`,
`readarray`, `[[`, `${var,,}`, `${var^^}`) и гоняет синтаксис в `sh`, `bash` и `zsh`, если он есть.
Файлы `.sh` — UTF-8 **без** BOM, LF (в отличие от `.ps1`).

### 13.3. Самодостаточные обёртки

Установщик собирает `.app`-бандл, внутри которого лежит копия ядра
(`Contents/Resources/AppArbiterGate.sh`) и маркер `AppArbiterGate.marker`.
Runner в `Contents/MacOS/` вызывает ядро из своего бандла, а не из папки проекта, —
обёртка продолжает работать после удаления исходников. Bundle id `com.apparbiter.gate.<id>`,
`LSUIElement` (обёртка не появляется в Dock), иконка берётся у целевого приложения.

Обёртки создаются локально, поэтому атрибут `com.apple.quarantine` на них не попадает
и Gatekeeper их не проверяет. Снимать quarantine с загруженных файлов запрещено.
Установщик нужно запускать из Terminal: скрипт, запущенный из Terminal, Gatekeeper не проверяет.

### 13.4. Чтение `Info.plist`

`plutil -extract <key> raw` — основной путь; `plutil` есть только на macOS. Для прогонов
на Linux и на случай отсутствия `plutil` есть awk-fallback по XML. Особенность: `<key>`
и `<string>` могут быть на одной строке, поэтому fallback сначала ищет значение в текущей
строке и только потом переходит к следующей.

### 13.5. Пути и лог

- Данные: `~/Library/Application Support/AppArbiter/launchers.conf`.
- Лог: `~/Library/Logs/AppArbiter/launcher.log`, UTF-8 без BOM.
- Формат строки совпадает с Windows (§7): `[launcher] <YYYY-MM-DD HH:MM:SS> app=… verdict=… services=… action=…`;
  `action` ∈ `launch|override|manual|cancel|error|noexe`, дополнительное поле `reason="…"`.
- `monitor.log` и `stats.log` не создаются: сторожа на macOS нет.

### 13.6. Проверяемость без Mac

Все внешние вызовы вынесены в переопределяемые переменные (`APPARBITER_CURL`,
`APPARBITER_OSASCRIPT`, `APPARBITER_OPEN`, `APPARBITER_DATA_DIR`, `APPARBITER_LOG_DIR`,
`APPARBITER_CONF`, `APPARBITER_GATE_SOURCED`). Установщик и деинсталлятор дополнительно
переопределяют `APPARBITER_SEARCH_DIRS` (где искать целевое ПО), `APPARBITER_DESKTOP`,
`APPARBITER_USERAPPS`; деинсталлятор сканирует `APPARBITER_WRAPPER_DIRS` (где лежат обёртки),
а не каталоги поиска целей. Это позволяет гонять 94 проверки логики на Linux с заглушками:
`macos/tests/gate-test.sh` (59) и `macos/tests/install-test.sh` (35).
Требующее Darwin вынесено в `macos/tests/macos-smoke.sh` (на Linux пропускается)
и в CI-job `macos` (`.github/workflows/macos.yml`, `macos-latest`).
`display dialog` в smoke не вызывается: модальный диалог заблокировал бы раннер.

### 13.7. Что не проверено

Диалоги `osascript`, разбор JSON через JXA, `open -b/-a`, реальный Gatekeeper, `plutil`,
фактические bundle id и пути внутри бандлов NGate и IVA Connect, работа NGate на Apple Silicon
(FAQ вендора заявляет только MacOS X 10.9–12.5 x64). Всё это проверяется в CI на macOS-раннере
после публикации репозитория. IP раннера не российский, поэтому вердикты гео-пробы в CI
будут `nonru`, а не `ru`.

---

## 14. Контакты и передача

**Текущий статус:** версия 1.14.0 (конструктор ярлыков, launchers.json v2, диалоги Gate на WinForms); 1.13.0 (конфигуратор: вкладки по группам, свои программы со списком служб, проверки конфликтов, schemaVersion 2); 1.12.7 (пометка «не проверялся» с пояснением); 1.12.6 (чистка пустых id в activeClients, дефолт только Happ); 1.12.5 (отложенная перерисовка из `ItemCheck`, подсветка служб в окне согласия); 1.12.4 (снятие запрета записи Users перед удалением папки данных); 1.12.3 (эталонная сверка ACL папки данных, видимый запуск редактора без SW_HIDE, «Выбрать все» на шаге ярлыков); 1.12.2 (вход `INSTALL.cmd`, «Выбрать все» в выборе клиентов, шаг служб и при `Update` с дописыванием политики в конфиг, тип запуска в `Status`, отключение наследования ACL перед снятием прав записи); 1.12.1 (политика типов запуска служб `manual`/`auto`/`none` со сверкой и самолечением, шаг перевода служб в установщике с возвратом при удалении, защита рабочих скриптов от записи группой `Users`, macOS-архив в релизе); 1.11.0 (редактор конфигурации отдельным процессом и валидатор `config.json`, режим `-Validate`); 1.10.1 (установщик: границы защиты ярлыков показаны списком); 1.10.0 (пользовательские клиенты `customClients` — свои программы вне каталога; трей учитывает `clientOverrides`); 1.9.1 — вычитка русского текста ( исправлена подстановка имени программы в диалогах лаунчера и согласование с числительным в статистике трея); 1.9 — установщик: экран-знакомство и выбор состава — только сторож, только проверка страны или всё вместе); 1.8 — опциональные ярлыки-лаунчеры с проверкой страны выходного IP против VPN на роутере; 1.7 — восстановление WMI-подписки после сна/гибернации; 1.6 — v2rayN в дефолтном наборе личного VPN; 1.5 — единый установщик, выбор клиентов при установке, QUICKSTART; 1.4 — конфигурируемые клиенты и обучение неоднозначных ядер.
**Что передаётся:**
- 6 скриптов `.ps1` + `clients.catalog.json` + README.md, USER_INSTRUCTIONS.md, CHANGELOG.md, AGENTS.md.
- macOS: `macos/AppArbiterGate.sh`, установщик и деинсталлятор обёрток, `macos/QUICKSTART.md`, тесты и CI.
- Этот документ — карта архитектуры, решений и бэклога.
- Все известные ограничения — раздел 8.
- План развития — раздел 9.

**Точки для дальнейшей разработки:**
1. GUI-редактор конфигурации (9.2) и N групп/профили (9.1) — масштабирование поверх готовой JSON-конфигурации 1.4.
2. Режим «Router VPN Guard» (9.3) — новая функциональность.
3. Компиляция в `.exe` (9.4) — оптимизация ресурсов, если понадобится на терминальных серверах.

**Референсные окружения для тестирования:**
- Windows 10/11 x64
- PowerShell 5.1 (не 7, скрипт несовместим с PS7 из-за `System.Management`)
- Установленные: CryptoPro NGate, Happ, IVA Connect, Onyx, FlClash (опционально)

---

*Документ подготовлен 2026-11-09. Исходные 4 файла `.ps1` и README.md прилагаются отдельно.*

## macOS Gate: формат `launchers.conf`

Построчный, UTF-8 без BOM, комментарии — `#`. Поля разделены `|`:

```
id|label|bundleid|path|country_enabled|country_mode|country_code|host_enabled|host_method|host_host|host_port|host_url|host_expect|host_timeout|onFail
```

- `country_enabled` — `1`/`0`; `country_mode` — `allow`/`deny`; `country_code` — ISO 3166-1 alpha-2.
- `host_enabled` — `1`/`0`; `host_method` — `tcp`/`ping`/`http`; `host_expect` — `up`/`down`;
  `host_timeout` — секунды.
- `onFail` — `block`/`warn`/`allow`; при отсутствии поля — `warn`.

Старые записи из четырёх полей (`id|label|bundleid|path`) остаются валидными:
недостающие поля получают значения по умолчанию (RU, allow, хост выключен, `warn`),
поэтому поведение прежних установок не меняется. Некорректные значения полей
откатываются к этим же умолчаниям, а не ломают запуск.

Проверки: `gate_verdict_code` (код страны / `mixed` / `noanswer`),
`gate_country_decision` (`allow`/`deny` → `ok`/`fail`/`unknown`),
`gate_host_probe` (`tcp` через `nc -z -G`, `ping -c 1 -t`, `http` через `curl -L --max-redirs 5 -4`:
2xx/3xx — доступен; для ожидания `down` доступен любой HTTP-ответ, включая 4xx/5xx),
на Windows та же семантика (`Test-HttpHost -ExpectDown`, `AllowAutoRedirect`, лимит 5),
`gate_host_decision` (сравнение с ожиданием). Настройка — `macos/set-AppArbiterGateCheck.sh`.

### macOS: обёртка произвольной программы

`install-AppArbiterGate.sh --app <путь.app>` создаёт обёртку без поиска по каталогу
(`--to desktop|userapps|both`, `--yes` — без подтверждений). Идентификатор записи —
слаг имени бандла (`Google Chrome` → `google-chrome`). При повторной установке
конфиг не перезаписывается целиком: `gate_merge_conf` берёт поля проверок (5–15)
из существующей записи того же id, а записи, которых нет в новом наборе
(созданные вручную), сохраняет. Дубликаты одного id внутри нового набора
устраняются (`awk -F'|' '!seen[$1]++'`), поэтому обёртка в двух местах даёт одну
строку конфига.
