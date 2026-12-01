# Design: config-driven-client-guard

## Цели / не-цели

- Цель: конфигурируемые группы/клиенты/службы через внешний файл; различение общих ядер; выбор активных клиентов.
- Не-цель: GUI-редактор конфига (§9.2), компиляция в exe (§9.4), смена PowerShell-рантайма.

## Решение 1. Два слоя: каталог + пользовательский конфиг

- `clients.catalog.json` (в установочной папке, read-only, поставляется с проектом) — известные клиенты и их дефолтные матчеры/службы. Источник: `docs/VPN_CLIENT_CATALOG.md`.
- `config.json` (`C:\ProgramData\AppArbiter\`) — пользовательский: какие клиенты активны, группы, переопределения матчеров/служб, `StartupGraceSec`.
- Монитор при старте: читает каталог, читает конфиг, для каждого **активного** клиента берёт каталог-запись и применяет пользовательские override. Неактивные клиенты **не** попадают ни в WQL, ни в service-цикл (item 3: «не проверять все»).

### Схема config.json (v1)

```json
{
  "schemaVersion": 1,
  "startupGraceSec": 10,
  "activeClients": ["ngate", "iva", "onyx", "citrix", "happ", "flclash"],
  "groups": [
    { "id": "work",     "label": "Рабочие",     "members": ["ngate","iva","onyx","citrix"] },
    { "id": "personal", "label": "Личные VPN",  "members": ["happ","flclash"] }
  ],
  "clientOverrides": {
    "happ": { "service": "HappService",
              "match": [ {"name":"Happ"}, {"name":"xray","parentName":"Happ"} ] }
  }
}
```

- `activeClients` — подмножество id каталога; только они наблюдаются.
- `groups` — ровно 2 взаимоисключающие группы; `members` ⊆ `activeClients`. Клиент вне групп не участвует в конфликтах, но может иметь службу.
- `clientOverrides` — необязательно; переопределяет `match`/`service`/`label` каталог-записи.
- Обратная совместимость: если есть только `StartupGraceSec` (старый конфиг) → активен дефолтный набор (текущие v1.3 + Citrix), группы work/personal по умолчанию.

### Запись каталога

```json
{
  "id": "flclash", "label": "FlClash", "category": "proxy",
  "match": [ {"name":"FlClash"}, {"name":"FlClashCore","parentName":"FlClash"} ],
  "service": "FlClashHelperService",
  "defaultGroup": "personal"
}
```

## Решение 2. Матчер процесса (item 4 — общие ядра)

Матчер — конъюнкция полей (все заданные должны совпасть):

| Поле | Смысл | Сравнение |
|---|---|---|
| `name` | имя процесса без `.exe` | обязательно, case-insensitive equals |
| `pathContains` | подстрока полного пути exe | case-insensitive contains |
| `parentName` | имя родительского процесса без `.exe` | case-insensitive equals |
| `cmdlineContains` | подстрока командной строки | case-insensitive contains |

- GUI-процесс клиента матчится по `name` (уникален: `FlClash`, `Happ`, `clash-verge`).
- Общее ядро матчится по `name` + `parentName`/`pathContains`: `xray` с родителем `Happ` → клиент Happ; `xray` из другой папки/родителя → не наш.
- Если у ядра нет надёжного признака — клиент помечается «требует уточнения», и по умолчанию ядро НЕ считается активным (fail-safe: лучше пропустить, чем убить чужое).

### Разрешение события WMI

`Win32_ProcessStartTrace` даёт только `ProcessName`/`ProcessID`. При совпадении имени с активным матчером монитор до-запрашивает:

```
SELECT ExecutablePath, CommandLine, ParentProcessId FROM Win32_Process WHERE ProcessId=<pid>
```

затем имя родителя (`Win32_Process` по `ParentProcessId`) и применяет полный матчер. Только при полном совпадении процесс считается процессом клиента. Запрос обёрнут в try/catch: процесс мог уже умереть → пропуск.

- `FindFirstRunning` / `CheckInitialState` / service-цикл: кандидатов берут по имени (`GetProcessesByName`), затем подтверждают матчером по пути/родителю/командной строке.
- Производительность: до-запрос только при имя-совпадении, не для всех процессов.

## Решение 3. Citrix в рабочей группе (item 5)

Каталог-запись `citrix`: `match = [{name:"Citrix.DesktopViewer.App"},{name:"Citrix.EngineUI.App"}]`, `defaultGroup=work`, службы нет. Имена с точками корректно работают в WQL (`ProcessName='Citrix.DesktopViewer.App.exe'`) и `GetProcessesByName`.

## Решение 4. Службы

`service-sync` строит правила из активных клиентов с непустым `service`. Детект «приложение запущено» — через матчер GUI-процесса клиента (не только имя). Тайминги (`AppStartSettle`, `StopDelay`, grace, missing-retry) без изменений.

## Почему PowerShell 5.1 (item 8) — контекст, не менять в этом change

- 5.1 встроен в Windows 10/11 → zero-install на корпоративных машинах, где установка PS7 может быть запрещена. `powershell.exe` гарантированно есть для задачи Планировщика; `pwsh.exe` требует установки.
- Заявленная причина «System.Management/WinForms не работают в PS7» — упрощение: на Windows в PS7 они в целом доступны. Реальный lock-in — модель развёртывания (без установки рантайма) и корпоративные политики, а не жёсткая несовместимость.
- PS7 дал бы `??`/тернарник/`-Parallel`/лучший JSON, но для этой нагрузки не нужно;迁移 потребовал бы ставить PS7 на каждый хост и менять задачу на `pwsh.exe`. Альтернатива — компиляция в self-contained exe (§9.4), снимающая вопрос версии. Вывод: остаёмся на 5.1; миграция не входит в этот change.

## Риски

- До-запрос `Win32_Process` добавляет латентность в обработчик события (цель < 5 мс может вырасти). Митигация: только при имя-совпадении; кэш родитель→клиент на короткое время.
- Ошибочный матчер может убить чужой процесс. Митигация: fail-safe для неоднозначных ядер; лог причины; regression checklist.
- Имена служб/процессов плавают между версиями клиентов → каталог с флагами достоверности, проверка на хосте.