# client-configuration Specification

## Purpose

Конфигурируемый набор отслеживаемых клиентов: read-only каталог известных VPN-клиентов и рабочих приложений (`clients.catalog.json`) плюс пользовательский `config.json` (активные клиенты, две группы, переопределения, обученные правила). Определяет, какие процессы и службы монитор наблюдает, и как разрешает неоднозначные общие ядра.

**Термины и акторы.**

- **Установщик** поставляет каталог и задаёт активных клиентов при установке; **монитор** читает конфиг при старте и применяет его.
- **Каталог** (`clients.catalog.json`) — read-only список известных клиентов; **конфиг** (`config.json`) — пользовательские настройки поверх каталога.
- **Матчер** — набор полей (`name`, `pathContains`, `parentName`, `cmdlineContains`), по которым процесс относится к клиенту.
- **Override** — пользовательская правка полей каталожной записи (`match`, `service`, `label`).
- **Общее ядро** — exe, который запускают несколько клиентов; **обученное правило** (`learnedRules`) — сохранённый ответ пользователя о принадлежности такого процесса.

## Requirements

### Requirement: Config file and catalog

Установщик SHALL поставлять read-only каталог известных клиентов `clients.catalog.json`; монитор SHALL хранить пользовательские настройки в `C:\ProgramData\AppArbiter\config.json` (схема v1), при старте объединять каталог с пользовательскими переопределениями и использовать только активных клиентов.

#### Scenario: Merge catalog and config

- **WHEN** `config.json` задаёт `activeClients` и `clientOverrides`
- **THEN** для каждого активного клиента берётся запись каталога, поверх применяются override `match`/`service`/`label`

#### Scenario: Legacy config

- **WHEN** `config.json` содержит только `StartupGraceSec` (старый формат)
- **THEN** активируется текущий дефолтный набор: work — NGate, IVA Connect, Onyx, Citrix; personal — Happ, FlClash, v2rayN (состав см. `process-conflict-guard` → Default group membership) и дефолтные группы work/personal

### Requirement: Active client selection

Монитор SHALL наблюдать только клиентов из `activeClients`: неактивные SHALL NOT попадать ни в WQL-подписку, ни в цикл служб. Явный пустой `activeClients: []` SHALL означать «ничего не наблюдать»: режим ожидания, WMI-подписка не создаётся, в лог — строка `config: наблюдаемых клиентов нет…`. Состав по умолчанию SHALL применяться только при отсутствии ключа `activeClients` или файла конфига. Установщик SHALL поддерживать выбор активных клиентов; новое значение — после перезапуска монитора.

#### Scenario: Inactive client ignored

- **WHEN** клиент есть в каталоге, но не в `activeClients`
- **THEN** его процессы не отслеживаются и его служба не управляется

#### Scenario: Config change needs restart

- **WHEN** `activeClients` изменён в `config.json` во время работы монитора
- **THEN** монитор продолжает наблюдать прежний набор до перезапуска задачи

#### Scenario: Explicit empty list means idle

- **WHEN** `config.json` существует и содержит `activeClients: []`
- **THEN** `WorkNames`/`PersonalNames`/`ServiceNames` пусты, в логе строка про режим ожидания, WMI-подписка не создаётся

#### Scenario: Missing key falls back to default

- **WHEN** в `config.json` нет ключа `activeClients` (старый конфиг) или файла нет
- **THEN** применяется состав по умолчанию

#### Scenario: Empty entries treated as empty

- **WHEN** `activeClients: [null, "", " "]`
- **THEN** это эквивалентно пустому списку (режим ожидания)

### Requirement: Groups from config

Монитор SHALL определять ровно две взаимоисключающие группы из `config.json` (`groups[].members`); члены групп SHALL быть подмножеством `activeClients`; клиент вне групп MAY иметь службу, но SHALL NOT участвовать в конфликте групп.

#### Scenario: Two groups

- **WHEN** конфиг задаёт группы `work` и `personal`
- **THEN** конфликт срабатывает только между членами разных групп

### Requirement: Config validation and fallback

Монитор SHALL валидировать конфиг (существование id в каталоге, ровно 2 группы, members ⊆ activeClients, диапазон `startupGraceSec` 0–600, `serviceCheckSec` = 0 или 10–600, допустимые значения `serviceStartup`) и при ошибке SHALL записать причину в `monitor.log` и использовать безопасный дефолтный набор, а не падать.

#### Scenario: Invalid config

- **WHEN** `config.json` повреждён или ссылается на неизвестный id
- **THEN** пишется строка `config: ...`, применяется дефолтный набор, монитор продолжает работу

#### Scenario: Invalid service policy

- **WHEN** `serviceStartup` содержит недопустимое значение
- **THEN** пишется строка `config: ...`, для этой службы применяется `none` (тип запуска не меняется без согласия), монитор продолжает работу

### Requirement: Learned rules persistence

Монитор SHALL применять обученные правила разрешения неоднозначных ядер из `config.json.learnedRules` (матчер клиента или ignore-правило по сигнатуре name+путь/родитель) при последующих событиях, а трей SHALL записывать выбор пользователя в `learnedRules` и удалять `pending-decision.json`.

#### Scenario: Persist decision

- **WHEN** пользователь ответил на вопрос трея о неоднозначном ядре
- **THEN** правило записывается в `learnedRules`, `pending-decision.json` удаляется, монитор применяет правило без повторного вопроса

### Requirement: Card edits keep matcher refinements

Правка карточки программы в редакторе SHALL сохранять уточнения матчеров (`parentName`, `pathContains`, `cmdlineContains`) для имён, которые уже были в текущих эффективных матчерах (override или каталог/`customClients`); новые имена получают матчер только по `name`. `clientOverrides.<id>.match` SHALL записываться только если итоговый набор отличается от каталожного. Удаление уточнённого правила SHALL требовать подтверждения пользователя.

#### Scenario: Rename only

- **WHEN** в карточке каталожной программы меняется только название (или службы), имена процессов те же
- **THEN** `clientOverrides.<id>.match` отсутствует, эффективные матчеры совпадают с каталогом (включая `parentName`)

#### Scenario: Added process name

- **WHEN** к списку процессов добавлено новое имя
- **THEN** прежние матчеры перенесены с уточнениями, новое имя — только `name`; override пишет `match`

#### Scenario: Removing a refined rule

- **WHEN** пользователь удаляет имя, у матчера которого есть уточнения
- **THEN** карточка предупреждает, что правило по имени может задеть чужие процессы, и сохраняет только после подтверждения

#### Scenario: Custom program

- **WHEN** своя программа (`customClients`) с `pathContains` правится в карточке
- **THEN** уточнение прежнего имени сохраняется, новые имена — без уточнений

### Requirement: Service policy configuration keys

Конфиг SHALL поддерживать ключ `serviceCheckSec` (целое: 0 или 10–600, default 60), поле `serviceStartup` в `clientOverrides.<id>` (`manual` | `auto` | `none`) и объект `serviceStartupOriginal` — карту «имя службы → исходный тип запуска», записываемую установщиком для возврата при удалении. Редактор конфигурации SHALL показывать политику на каждую службу и значение `serviceCheckSec`; валидатор SHALL проверять допустимость значений и диапазон.

#### Scenario: Edit policy in editor

- **WHEN** пользователь меняет политику службы в редакторе
- **THEN** значение сохраняется в `clientOverrides.<id>.serviceStartup`, каталог не изменяется

#### Scenario: Invalid interval

- **WHEN** `serviceCheckSec=5`
- **THEN** валидатор сообщает об ошибке диапазона, монитор использует 60 с записью причины в лог

#### Scenario: Policy value case

- **WHEN** в `serviceStartup` написано `Manual` или `AUTO`
- **THEN** значение нормализуется к нижнему регистру и применяется как `manual` / `auto`

#### Scenario: Original types recorded

- **WHEN** установщик перевёл службу в «Вручную»
- **THEN** в `serviceStartupOriginal` записан исходный тип этой службы

### Requirement: Editor keeps active clients on load and sync

Редактор конфигурации SHALL при загрузке дополнять `groups` id из `activeClients`, которых нет в группах: по `customClients[].group`, иначе по `defaultGroup` каталога, иначе `personal`; неизвестный id SHALL оставаться в `activeClients` (лог). `Sync-ActiveClients` SHALL накапливать членов всех групп (`work`/`personal`), а не перезаписывать, и сохранять `activeClients` вне групп. Валидатор: дубль id группы — ошибка, `activeClients` вне групп — предупреждение.

#### Scenario: V1 config without groups

- **WHEN** открыт конфиг `schemaVersion 1` с `activeClients: [ngate, happ]` и без `groups`
- **THEN** после миграции и Sync `activeClients` = `[ngate, happ]`, `ngate` в `work`, `happ` в `personal`; повторная миграция ничего не добавляет

#### Scenario: Custom client gets its group

- **WHEN** `activeClients: [myvpn]`, `customClients: [{id: myvpn, group: work}]`, групп нет
- **THEN** `myvpn` попадает в `work`

#### Scenario: Duplicate groups accumulate

- **WHEN** в конфиге две группы `personal` с членами `[a]` и `[b]`
- **THEN** после Sync в `personal` оба члена, `activeClients` содержит оба

#### Scenario: Unknown id survives

- **WHEN** в `activeClients` есть `ghost`, которого нет ни в каталоге, ни в `customClients`
- **THEN** он остаётся в `activeClients` (в группы не добавляется), в `editor.log` есть строка, валидатор выдаёт ошибку «неизвестная программа»

#### Scenario: Active client outside groups

- **WHEN** известный id из `activeClients` не входит ни в одну группу
- **THEN** Sync его не выбрасывает, валидатор выдаёт предупреждение; дубль id группы — ошибка

### Requirement: Program conflict check considers active clients only

`Test-ProgramConflict` SHALL учитывать только наблюдаемые записи (`Active`): неактивные записи каталога SHALL NOT давать ошибок и предупреждений о процессах, а совпадение названия с неактивной записью — не более предупреждения-подсказки. Совпадение введённого имени процесса без уточнений с уточнённым матчером (`parentName`/`pathContains`/`cmdlineContains`) активного клиента в своей группе SHALL давать предупреждение, в чужой — ошибку; с «голым» матчером — как раньше.

#### Scenario: Empty config and common cores

- **WHEN** конфиг пуст (все клиенты каталога неактивны) и в свою программу вводят процессы `xray`, `sing-box`, `mihomo`, `openvpn`, `wireguard`
- **THEN** ошибок и предупреждений нет; названия вроде «Happ» не блокируются (лишь подсказка «есть в каталоге, но не наблюдается»)

#### Scenario: Active refined core in same group

- **WHEN** Happ активен (в личной группе) и добавляют свою программу с процессом `xray` в личную группу
- **THEN** предупреждение «ядро с уточнением (родитель/путь)», не ошибка

#### Scenario: Active refined core in other group

- **WHEN** тот же `xray` добавляют в рабочую группу
- **THEN** ошибка: без уточнений запись перехватит процессы ядра из другой группы

#### Scenario: Active label collision

- **WHEN** Happ активен и вводят название «Happ»
- **THEN** ошибка о дубликате названия; при неактивном Happ — без ошибки

#### Scenario: Bare matchers unchanged

- **WHEN** вводят процесс активного клиента с «голым» матчером (`ngateclient`)
- **THEN** как раньше: те же процессы — ошибка; частичное совпадение в другой группе — ошибка, в своей — предупреждение

### Requirement: Validator reports cross-group process overlap and group bookkeeping errors

`Test-ConfigIssues` SHALL считать ошибкой пересечение имён матчеров активных клиентов рабочей и личной групп (монитор проверяет work-имена первыми и без уточнений, поэтому личная проверка для такого имени не срабатывает), дубль `id` группы; известный `activeClients` вне групп SHALL давать предупреждение. Сообщение об пересечении SHALL называть процесс и обе программы.

#### Scenario: Override creates overlap

- **WHEN** `ngate` (work) получил `clientOverrides.match = [{name: "Happ"}]`, а `happ` активна в личной группе
- **THEN** валидатор возвращает ошибку «указан и в рабочей … и в личной … группе», `-Validate` завершается с кодом 1

#### Scenario: Refined personal core still overlaps work

- **WHEN** у активной личной Happ уточнённый матчер `xray (parentName: Happ)`, а своя рабочая программа имеет имя `xray`
- **THEN** это тоже ошибка: в рабочей группе уточнения не учитываются

#### Scenario: Same group is not an overlap

- **WHEN** оба клиента с одинаковым именем процесса находятся в рабочей группе
- **THEN** ошибки пересечения нет

#### Scenario: Duplicate group and ungrouped active client

- **WHEN** в конфиге две группы `personal` или `activeClients` содержит id вне групп
- **THEN** первое — ошибка «группа указана дважды», второе — предупреждение «не входит ни в одну группу»

### Requirement: Process names are normalized without .exe

Имена процессов в редакторе SHALL нормализоваться (`Get-NormalizedProcesses`: `Trim()`, срез завершающего `.exe` без учёта регистра, дубли без учёта регистра убираются) в карточке (разбор поля, `add_Leave`, «Найти службы»), в `Test-ProgramConflict` и `Set-Program`. Валидатор SHALL предупреждать об именах с `.exe` в `customClients[].match` и `clientOverrides.<id>.match`.

#### Scenario: Set-Program strips .exe

- **WHEN** `Set-Program` получает `('happ.exe','Happ.EXE',' foo ')`
- **THEN** `match` содержит `happ` и `foo`, без дублей и пустых

#### Scenario: Card normalizes input

- **WHEN** в поле процессов введено `happ.exe` и фокус ушёл с поля или нажато «OK»
- **THEN** в поле и в матчерах — `happ`; «Найти службы» ищет по `happ`

#### Scenario: Conflict check sees normalized name

- **WHEN** в карточке вводят `xray.exe` при активном Happ (ядро `xray` с parentName)
- **THEN** это то же, что `xray`: предупреждение об уточнённом ядре, а не тихий пропуск

#### Scenario: Validator warns about .exe in existing config

- **WHEN** в `config.json` вручную вписано имя `xray.exe` в `clientOverrides`/`customClients`
- **THEN** валидатор выдаёт предупреждение «с расширением .exe — монитор сравнивает имена без .exe»

#### Scenario: Suffix only at the end

- **WHEN** имя содержит `.exe` не в конце (`my.exe.tool`)
- **THEN** оно остаётся как есть

### Requirement: Editor asks before closing with unsaved changes

При закрытии окна редактора (крестик или «Закрыть») с несохранёнными изменениями (`Test-Dirty`: JSON конфига отличается от снимка `OriginalJson`) редактор SHALL спросить «Сохранить изменения?» (Да/Нет/Отмена): Отмена — окно остаётся; Да — сохранение через кнопку «Сохранить», при неудаче окно остаётся; Нет — закрыть без сохранения. Снимок `OriginalJson` SHALL браться после миграции и `Sync-ActiveClients`.

#### Scenario: No changes — quiet close

- **WHEN** окно закрывают без правок
- **THEN** вопрос не задаётся, окно закрывается

#### Scenario: Changes — yes saves

- **WHEN** есть несохранённые изменения и пользователь отвечает «Да»
- **THEN** выполняется то же сохранение, что кнопкой «Сохранить» (проверка, предупреждения, `.bak`), после успеха окно закрывается

#### Scenario: Changes — cancel keeps window

- **WHEN** пользователь отвечает «Отмена» (или сохранение не прошло из-за ошибок валидатора)
- **THEN** `FormClosing` отменяется, окно остаётся открытым

#### Scenario: Changes — no closes without saving

- **WHEN** пользователь отвечает «Нет»
- **THEN** окно закрывается, `config.json` не меняется

#### Scenario: Refresh does not look dirty

- **WHEN** конфиг имеет неканонический порядок групп
- **THEN** после загрузки (миграция + Sync до снимка) `Test-Dirty` = false; повторный Sync в `Refresh-Ui` его не меняет

### Requirement: Editor uses live program-card paths only

В `AppArbiterConfig.ps1` SHALL NOT быть мёртвых функций старого диалога (`Show-ClientDialog`, `Set-ClientEdit`, `Set-ClientActive`, `Remove-FromGroups`, `Remove-CustomClient`, `Reset-Override`): правка программы идёт через `Show-ProgramCard`/`Set-Program`, удаление — через `Remove-Program` (убирает из групп, `activeClients`, `customClients`, `clientOverrides`). Харнесс `config-editor-test.ps1` SHALL проверять живые функции.

#### Scenario: Legacy dialog functions removed

- **WHEN** проверяется исходник `AppArbiterConfig.ps1`
- **THEN** определений `Show-ClientDialog`, `Set-ClientEdit`, `Set-ClientActive`, `Remove-FromGroups`, `Remove-CustomClient`, `Reset-Override` нет

#### Scenario: Remove-Program removes from activeClients too

- **WHEN** программа (своя или каталожная) удалена через `Remove-Program`
- **THEN** её нет в `groups`, `activeClients` (удаление идёт до `Sync-ActiveClients`, иначе id вернулся бы как «вне групп»), `customClients`, `clientOverrides`

#### Scenario: Set-Program restores catalog match

- **WHEN** у каталожной программы override.match возвращён к каталожным процессам через `Set-Program`
- **THEN** ключ `match` из override снимается, запись override остаётся с label/services

#### Scenario: Harness checks live functions

- **WHEN** запускается `tools/config-editor-test.ps1`
- **THEN** проверки правок состава идут через `Set-Program`/`Remove-Program`/`Set-ClientGroup`/`Sync-ActiveClients`

### Requirement: Problem records are visible and removable in editor

Редактор SHALL показывать записи, которые валидатор считает ошибкой, а `Get-EffectiveClients` пропускает: невалидные `customClients` (пустая, без/недопустимый `id`, `id` каталога, повтор, без имён процессов), `clientOverrides` неизвестных программ и пустые, неизвестные `activeClients` — `Get-ProblemRecords`. Кнопка «Проблемные (N)» SHALL быть активна только при их наличии, показывать список и по согласию удалять (`Remove-ProblemRecord`) с `Sync-ActiveClients`.

#### Scenario: Problem records found

- **WHEN** в конфиге `customClients[{id: "ngate"}]` и `clientOverrides.ghost` и неизвестный `activeClients`
- **THEN** `Get-ProblemRecords` возвращает все три (Kind `custom`/`override`/`active`), кнопка «Проблемные (3)» активна

#### Scenario: Remove problem records

- **WHEN** пользователь нажимает «Проблемные» и отвечает «Да»
- **THEN** записи удалены из конфига (`Remove-ProblemRecord`), `Sync-ActiveClients` пересчитан, валидатор больше не даёт этих ошибок

#### Scenario: Valid config has no problems

- **WHEN** конфиг корректен
- **THEN** `Get-ProblemRecords` пуст, кнопка неактивна

#### Scenario: Custom without process names

- **WHEN** `customClients` содержит запись без имён процессов, а `clientOverrides.happ` — пустую правку
- **THEN** обе записи видны в проблемных

#### Scenario: Problems removed one by one

- **WHEN** из списка удалена только часть записей
- **THEN** оставшиеся проблемные находятся повторным `Get-ProblemRecords`

### Requirement: Group labels preserved by editor rewrite

Пересборка `groups` редактором (`Sync-ActiveClients`, `Set-ClientGroup`, `Repair-ActiveClientsGroups`, `Remove-Program`) SHALL сохранять подпись `label` существующей группы с тем же `id` (первая непустая) и порядок ключей `id, label, members`; если подписи не было — SHALL NOT её добавлять.

#### Scenario: Sync keeps labels

- **WHEN** конфиг содержит `groups: [{id: work, label: "Рабочие"}, {id: personal, label: "Личные"}]`
- **THEN** после `Sync-ActiveClients` обе подписи на месте, ключи идут `id, label, members`

#### Scenario: Group edits keep labels

- **WHEN** программа переведена в группу (`Set-ClientGroup`) или удалена (`Remove-Program`)
- **THEN** `label` обеих групп сохранены

#### Scenario: Migration keeps label

- **WHEN** `Repair-ActiveClientsGroups` дополняет группу `personal` из `activeClients`
- **THEN** `label: "Личные"` сохраняется

#### Scenario: No inventing labels

- **WHEN** в исходных группах `label` не было
- **THEN** после пересборки `label` не появляется

### Requirement: Fallback catalog equals shipped catalog

Если `clients.catalog.json` недоступен, монитор SHALL использовать встроенную копию каталога в `AppArbiter.ps1` (here-string между маркерами `fallback-catalog`), синхронизированную с `clients.catalog.json` генератором `tools/sync-fallback.py`; совпадение SHALL проверяться `docs-test`. Встроенный каталог SHALL содержать все записи каталога, включая дефолтный набор и их уточнения/службы.

#### Scenario: Missing catalog still monitors default set

- **WHEN** `clients.catalog.json` отсутствует, а `activeClients` = `[v2rayn, incy]`
- **THEN** нет лога «неизвестный клиент», `v2rayn` (xray) и `incy` наблюдаются, в логе — «встроенный дефолтный набор»

#### Scenario: Refinements survive fallback

- **WHEN** каталог недоступен, активен `happ`
- **THEN** `MatcherSpecs` содержит `xray` с `parentName=Happ`

#### Scenario: Fallback is byte-equal to catalog

- **WHEN** проверяется `AppArbiter.ps1`
- **THEN** JSON между маркерами `fallback-catalog` совпадает с `clients.catalog.json`; дефолтный набор ⊆ id встроенного каталога

### Requirement: Custom client definitions

Монитор SHALL принимать пользовательские определения клиентов из `config.json.customClients` и объединять их с каталогом в порядке «каталог → customClients → clientOverrides»; каталог SHALL NOT изменяться.

#### Scenario: Custom client activated
- **WHEN** `customClients` содержит запись с `id`, `label`, `group` и непустым `match`, а её `id` указан в `activeClients`
- **THEN** монитор наблюдает имена процессов из `match` в объявленной группе и пишет в лог строку о пользовательском клиенте

#### Scenario: Catalog id collision
- **WHEN** `id` записи `customClients` совпадает с каталожным
- **THEN** запись пропускается с записью в лог, каталожное определение остаётся в силе

#### Scenario: Invalid custom entry
- **WHEN** запись без `id`, без имён процессов в `match` или с `id` вне формата `^[a-z0-9][a-z0-9-]{0,31}$`
- **THEN** запись пропускается с записью в лог, остальные клиенты работают

#### Scenario: Config without customClients
- **WHEN** `config.json` не содержит ключа `customClients`
- **THEN** поведение совпадает с версией 1.9.1: словарь строится только из каталога

#### Scenario: Custom client survives update
- **WHEN** установщик выполняет Update и перезаписывает файлы времени выполнения
- **THEN** `customClients` сохраняется, так как живёт в `config.json`, а не в каталоге

### Requirement: Config editor process

Конфигурация SHALL редактироваться отдельным процессом `AppArbiterConfig.ps1` с вкладками «Личное ПО», «Рабочее ПО» и «Службы»; сбой редактора SHALL NOT затрагивать трей и монитор. `editor.log` SHALL писаться в `$DataDir` (`Join-Path $DataDir 'editor.log'`), а `trap` SHALL ставиться до загрузки WinForms. Каталог клиентов SHALL оставаться read-only.

#### Scenario: Edit catalog client

- **WHEN** пользователь меняет процессы или службы каталожного клиента
- **THEN** правка сохраняется в `clientOverrides`, а `clients.catalog.json` не изменяется

#### Scenario: Add own program

- **WHEN** пользователь добавляет свою программу на вкладке «Личное ПО» или «Рабочее ПО»
- **THEN** запись сохраняется в `customClients` с проверкой id и непустым `match`, программа становится наблюдаемой

#### Scenario: Editor startup failure logged

- **WHEN** графический интерфейс редактора не смог запуститься (исключение до показа окна)
- **THEN** ошибка пишется в `$DataDir\editor.log`, показывается окном, процесс завершается с ненулевым кодом
### Requirement: Config validation command

Проверка конфигурации SHALL быть доступна без графического интерфейса и SHALL сообщать о нарушении связей между ключами; результат SHALL выражаться кодом возврата.

#### Scenario: Valid config
- **WHEN** запущен `AppArbiterConfig.ps1 -Validate` и конфигурация корректна
- **THEN** выводится отчёт без ошибок и код возврата равен 0

#### Scenario: Group member not observed
- **WHEN** в `groups[].members` указан id, отсутствующий в `activeClients`
- **THEN** валидатор сообщает об ошибке с указанием id и группы, код возврата равен 1

#### Scenario: Service listed as group member
- **WHEN** имя службы указано членом группы
- **THEN** валидатор сообщает, что службами управляет только ServiceManager, код возврата равен 1

#### Scenario: Broken JSON
- **WHEN** `config.json` не разбирается как JSON
- **THEN** валидатор сообщает текст ошибки разбора и код возврата равен 1

### Requirement: Atomic config write

Сохранение конфигурации SHALL быть атомарным и SHALL оставлять резервную копию предыдущего содержимого.

#### Scenario: Save with backup
- **WHEN** редактор сохраняет изменения
- **THEN** предыдущий `config.json` копируется в `config.json.bak`, а новый пишется во временный файл и переносится на место одной операцией

#### Scenario: Save blocked by validation
- **WHEN** валидатор нашёл ошибки
- **THEN** файл не перезаписывается, а пользователю показан список ошибок

#### Scenario: Interaction does not rebuild lists inside the event

- **WHEN** пользователь переключает галочку программы или группы
- **THEN** списки перестраиваются после завершения обработчика (отложенно), процесс редактора не падает, исключение обработчика попадает в `editor.log`

#### Scenario: Empty ids cleaned on load

- **WHEN** в `activeClients` или `members` есть пустые или вложенные пустые значения
- **THEN** редактор вычищает их при загрузке, пишет в `editor.log` «пустые id вычищены=True» и позволяет сохранить конфиг

### Requirement: Program list by group

Редактор SHALL показывать два списка программ — «Личное ПО» и «Рабочее ПО» — как самостоятельные вкладки. Каждая программа SHALL принадлежать ровно одной группе, и перенос между группами SHALL выполняться явным действием, а не снятием/установкой двух галочек.

#### Scenario: Own program added to a group

- **WHEN** пользователь добавляет свою программу на вкладке «Личное ПО»
- **THEN** программа появляется в этом списке с процессами и службами, попадает в `customClients` с `group: personal` и в `activeClients`

#### Scenario: Move between groups

- **WHEN** пользователь нажимает «Перенести в другую группу» для выбранной программы
- **THEN** программа исчезает из текущего списка и появляется в другом, `groups` в конфиге обновляется, службы и процессы сохраняются

### Requirement: Custom program with services

Карточка своей программы SHALL содержать название, список процессов и список служб (0..N). Службы SHALL допускать несколько значений на программу и SHALL сохраняться в `customClients[].services`.

#### Scenario: Two services for one program

- **WHEN** пользователь указывает две службы в карточке программы
- **THEN** обе сохраняются, обе видны в колонке «Службы» и обе попадают в правила монитора

#### Scenario: Find services

- **WHEN** пользователь нажимает «Найти службы» после ввода процессов
- **THEN** редактор ищет службы, у которых путь исполняемого файла содержит имя процесса, и подставляет найденные имена в поле служб

### Requirement: Catalog picker

Редактор SHALL позволять добавить каталожную программу в текущую группу через диалог с поиском, не требуя ручного ввода процессов и служб.

#### Scenario: Add catalog program by search

- **WHEN** пользователь вводит часть названия в «Добавить из каталога…»
- **THEN** список фильтруется, выбранная программа добавляется в текущую группу с процессами и службами из каталога

### Requirement: Program conflict check

При добавлении и изменении программы редактор SHALL проверять конфликты со списками обеих групп. Дубликат названия в текущем или противоположном списке SHALL блокировать сохранение карточки. Полное совпадение набора процессов с существующей программой SHALL блокировать сохранение. Частичное пересечение процессов SHALL показывать предупреждение с перечнем совпадений, но не блокировать.

#### Scenario: Duplicate in the same list

- **WHEN** пользователь добавляет программу с названием, которое уже есть на этой вкладке
- **THEN** карточка показывает ошибку и не сохраняет программу

#### Scenario: Duplicate in the opposite list

- **WHEN** пользователь добавляет программу, которая уже есть в противоположной группе
- **THEN** карточка показывает ошибку и предлагает перенести существующую запись, а не создавать вторую

#### Scenario: Partial process overlap warns

- **WHEN** часть процессов новой программы совпадает с процессами существующей
- **THEN** показывается предупреждение с перечнем совпавших имён, сохранение разрешено

#### Scenario: Exact process overlap blocks

- **WHEN** все процессы новой программы совпадают с процессами существующей
- **THEN** сохранение блокируется: две программы не могут наблюдать одно и то же

### Requirement: Config schema 2

Конфигурация SHALL содержать `schemaVersion: 2`. Поддержка конфигураций предыдущего формата SHALL NOT требоваться: установщик пересобирает конфиг при обновлении, редактор при виде старой версии предупреждает и сохраняет файл в новом формате.

#### Scenario: Old schema opened

- **WHEN** редактор открывает конфиг со `schemaVersion` меньше 2
- **THEN** показывается предупреждение о новом формате, а сохранение записывает `schemaVersion: 2`
