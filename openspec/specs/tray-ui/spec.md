# tray-ui Specification

## Purpose

Иконка в системном трее, меню управления, окно статистики и balloon-уведомления; определение статуса монитора по мутексу без прав администратора.

**Термины и акторы.**

- **Трей** — актор всех требований этой спеки; в коде — `TrayIcon.ps1`.
- **Мутекс** — системный объект-замок (`Global\AppArbiterMonitor_v1`, `Global\AppArbiterTray_v1`); по его доступности трей определяет, работает ли монитор, без прав администратора.
- **UAC** — запрос повышения прав Windows; нужен для start/stop/restart задачи монитора.
- **Balloon** — всплывающее уведомление у иконки трея.

## Requirements

### Requirement: Icon states

Трей SHALL показывать цветную иконку: зелёную, если открывается мутекс монитора `Global\AppArbiterMonitor_v1` (монитор работает); красную, если монитор остановлен, но задача зарегистрирована; оранжевую, если задача `AppArbiterMonitor` не найдена. Статус SHALL определяться через `Mutex.OpenExisting`, а не через `CommandLine`.

#### Scenario: Monitor running

- **WHEN** мутекс монитора открывается
- **THEN** иконка зелёная

#### Scenario: Task missing

- **WHEN** задача Планировщика отсутствует
- **THEN** иконка оранжевая

### Requirement: Context menu

Трей SHALL предоставлять меню ПКМ: заголовок с версией (bold, disabled), строка статуса, действия с логом (показать / открыть папку / очистить лог / очистить статистику), динамическое подменю «Настройки» (grace period radio 0/3/4/5/6/7/8/9/10/11/12/15/20/30 + «Открыть config.json»), UAC-операции монитора (перезапустить / остановить / запустить), «Статистика», «Статус приложений», «Выход». Подменю «Настройки» SHALL содержать placeholder-элемент, чтобы стрелка была видна сразу.

#### Scenario: Settings arrow

- **WHEN** меню открыто
- **THEN** стрелка подменю «Настройки» видна без наведения

#### Scenario: Open config

- **WHEN** нажат «Открыть config.json»
- **THEN** `notepad.exe` открывает файл

### Requirement: UAC operations

Трей SHALL выполнять start/stop/restart через `Start-Process powershell -Verb RunAs` (UAC — запрос повышения прав Windows).

#### Scenario: Restart monitor

- **WHEN** нажат «Перезапустить монитор»
- **THEN** монитор перезапускается через elevated powershell (UAC)

### Requirement: Statistics window

Трей SHALL показывать окно статистики моноширинным шрифтом: счётчики (сегодня / 7 / 30 / всего) SHALL образовывать одну колонку, выровненную по правому краю, ниже — строка «Чаще всего закрывалось: <процесс> (<N> раз)» и путь к `stats.log`. Окно SHALL закрываться кнопкой «OK».

#### Scenario: Statistics

- **WHEN** нажата «Статистика»
- **THEN** числа выровнены по правому краю в одну колонку (моноширинный шрифт, колонка чисел — 8 символов), последняя строка называет самый часто закрывавшийся процесс и число его закрытий

### Requirement: Balloon notifications

Трей SHALL читать `monitor.log` раз в 2 секунды (`Get-LogTail`) и показывать новые строки `conflict:`, `service-policy:`, `service: <служба> started|stopped` и `AppArbiter <версия> started` как `BalloonTip` с дедупликацией через `HashSet` (лимит 500 записей). Строки `service-policy:` и `service: … started|stopped` SHALL идти с заголовком о службах, отличным от заголовка конфликта; строка старта монитора — с заголовком приложения и текстом «Монитор запущен (<версия>)».

#### Scenario: Conflict balloon

- **WHEN** появляется новая строка `conflict:`
- **THEN** balloon показывается один раз

#### Scenario: Service policy balloon

- **WHEN** появляется новая строка `service-policy:` о возврате типа запуска или остановке службы без клиента
- **THEN** balloon показывается один раз с заголовком о службах

#### Scenario: Anti-flap warning balloon

- **WHEN** появляется строка `service-policy:` о невозможности удержать тип запуска
- **THEN** пользователь видит одно предупреждение, а не поток уведомлений

#### Scenario: Service operation balloon

- **WHEN** появляется новая строка `service: ngatetunservice started` (или `service: ngatetunservice stopped`)
- **THEN** balloon с заголовком о службах и текстом «Служба ngatetunservice запущена» (или «Служба ngatetunservice остановлена») показывается один раз; строки `service: … already running`, `… already stopped`, `… exited, will stop …`, `… started, will start …`, `… kept by another owner` балун не дают

#### Scenario: Monitor started balloon

- **WHEN** при работающем трее появляется новая строка `AppArbiter <версия> started (…)` (после «Запустить» или «Перезапустить монитор»)
- **THEN** balloon «Монитор запущен (<версия>)» с заголовком приложения показывается один раз; строки, уже бывшие в логе к первому чтению после старта трея, балун не дают

### Requirement: Grace period editing

Трей SHALL позволять менять `StartupGraceSec` из подменю «Настройки» и записывать `config.json`; трей без админ-прав может писать, так как группе `Users` выдано `Modify` на папку. Смена значения SHALL запрашивать перезапуск монитора.

#### Scenario: Change grace

- **WHEN** пользователь выбирает новое значение grace
- **THEN** `config.json` обновляется и запрашивается перезапуск

### Requirement: Tray single instance

Трей SHALL удерживать локальный мутекс `Local\AppArbiterTray_v1` для единственного экземпляра трея в сеансе пользователя; мутекс монитора остаётся `Global\AppArbiterMonitor_v1` (для определения статуса без прав администратора).

#### Scenario: Second tray

- **WHEN** стартует второй экземпляр трея в том же сеансе пользователя
- **THEN** он завершается (мутекс `Local\AppArbiterTray_v1` уже удерживается)

#### Scenario: Fast user switch

- **WHEN** второй пользователь входит в систему при работающем трее первого
- **THEN** трей второго запускается со своим локальным мутексом и не выходит молча

### Requirement: Ambiguous process decision prompt

Трей SHALL при появлении `pending-decision.json` показывать уведомление и диалог с двумя вариантами — «мониторить этого клиента» и «не реагировать на чужой exe» (с именем exe, путём и родителем); выбор SHALL записываться в `config.json.learnedRules`, файл решения SHALL удаляться; при нескольких ожидающих решениях SHALL обрабатывать их по одному.

#### Scenario: Prompt shown

- **WHEN** монитор записал `pending-decision.json`, трей запущен
- **THEN** трей показывает уведомление и диалог «мониторить клиента / не реагировать на чужой exe» с деталями процесса

#### Scenario: Decision recorded

- **WHEN** пользователь выбрал вариант в диалоге
- **THEN** правило сохраняется в `config.json.learnedRules`, `pending-decision.json` удаляется, диалог закрывается

### Requirement: Elevated monitor helper excludes itself

Повышенный помощник трея (`Invoke-Elevated` → `Get-ElevatedCommand`) SHALL строить `stop`/`restart` так, чтобы не убить сам себя: фильтр `Win32_Process` SHALL исключать `$_.ProcessId -ne $PID` и матчить только процесс задачи планировщика (`-like '*-File*AppArbiter.ps1*'`). После остановки `restart` SHALL ждать освобождения мьютекса `Global\AppArbiterMonitor_v1` (до 15 с, шаг 0,5 с) и затем вызывать `Start-ScheduledTask`. Отказ UAC/ошибка запуска SHALL показываться MessageBox, а не глотаться.

#### Scenario: Restart does not kill the helper

- **WHEN** трей запускает повышенный помощник для `restart`
- **THEN** его командная строка содержит `$_.ProcessId -ne $PID` и `-File*AppArbiter.ps1*`, сам помощник под фильтр не попадает, `Start-ScheduledTask` выполняется

#### Scenario: Stop leaves scheduling alone

- **WHEN** `Get-ElevatedCommand 'stop'`
- **THEN** строка содержит `Stop-ScheduledTask`, `-ne $PID`, матч `-File`, ожидание мьютекса; `Start-ScheduledTask` нет

#### Scenario: Start is just the task start

- **WHEN** `Get-ElevatedCommand 'start'`
- **THEN** строка равна `Start-ScheduledTask -TaskName 'AppArbiterMonitor'`

#### Scenario: UAC denial is reported

- **WHEN** `Start-Process -Verb RunAs` бросает ошибку (отказ UAC)
- **THEN** трей показывает MessageBox с текстом про права администратора/UAC

### Requirement: Pending decision dialog is single

Трей SHALL показывать вопрос по `pending-decision.json` не более одного раза одновременно: вход через `Enter-Modal`, выход через `Exit-Modal` в `finally` (повторный вход при открытом диалоге → `$false`, тик 2 с второе окно не открывает). Файл SHALL удаляться до показа («прочитал — удалил»); «Отмена»/ошибка сохранения восстанавливают его (если монитор не записал свежий) с паузой 30 с. Исключения UI SHALL писаться в `tray.log`, VisualStyles — до контролов.

#### Scenario: Timer tick while dialog is open

- **WHEN** пользователь читает вопрос, а таймер трея тикает каждые 2 с
- **THEN** `Enter-Modal` возвращает `$false`, второй диалог не открывается

#### Scenario: Pending file removed before showing

- **WHEN** диалог открыт
- **THEN** `pending-decision.json` уже удалён; повторный тик не видит файл

#### Scenario: Cancel restores the question

- **WHEN** пользователь нажал «Отмена» (или правило не сохранилось)
- **THEN** файл восстановлен из прочитанного текста (если монитор не записал новый), вопрос повторится через 30 с

#### Scenario: UI exceptions are logged

- **WHEN** обработчик UI бросает необработанное исключение
- **THEN** в `tray.log` строка `исключение UI: …`

### Requirement: Corrupt config is never overwritten by tray

Трей SHALL различать отсутствие `config.json` (пустой объект, файл можно создать) и ошибку разбора (`$null` + строка в `tray.log`). При `$null` трей SHALL NOT записывать `config.json`: `Set-ConfigGrace` показывает MessageBox «config.json не разобран…»; `Resolve-PendingDecision` не сохраняет правило, возвращает `pending-decision.json`, пауза 30 с. Запись SHALL идти только через `Save-RawConfig`: `.tmp` → `File.Replace(tmp, config.json, config.json.bak)` (или `Move-Item`, если файла нет).

#### Scenario: Missing file is creatable

- **WHEN** `config.json` отсутствует
- **THEN** `Get-RawConfig` возвращает объект с `StartupGraceSec=10`, `Save-RawConfig` создаёт файл

#### Scenario: Broken JSON is not overwritten

- **WHEN** `config.json` не разбирается как JSON
- **THEN** `Get-RawConfig` возвращает `$null` и пишет в `tray.log`; `Save-RawConfig $null` возвращает `$false`, файл не изменён (байты те же)

#### Scenario: Valid save keeps everything

- **WHEN** валидный конфиг изменён (`startupGraceSec=20`) и сохранён
- **THEN** все ключи (включая `customClients`, `groups`, неизвестные) на месте; создан `config.json.bak` с прежним содержимым; `.tmp` не остался

#### Scenario: Broken config blocks grace save

- **WHEN** пользователь меняет grace, а `config.json` битый
- **THEN** MessageBox «config.json не разобран», файл не тронут

#### Scenario: Broken config blocks learned rule

- **WHEN** пользователь отвечает на вопрос о неоднозначном ядре, а `config.json` битый
- **THEN** правило не сохраняется, `pending-decision.json` возвращается, пауза 30 с

### Requirement: Application status shows monitor-attributed processes

Трей (`Get-StatusProcesses`) SHALL показывать в «Статус приложений» только процессы, которые монитор считает наблюдаемыми: клиенты из `activeClients` по слоям каталог (или встроенная копия `AppArbiter.ps1`) → `customClients` → `clientOverrides`, с уточнениями `pathContains`/`parentName`/`cmdlineContains` по `Win32_Process` и `learnedRules` (`monitor` — показать, `ignore` — скрыть). Явный `[]` SHALL давать пустой список; без ключа — дефолтный набор.

#### Scenario: Learned monitor is visible

- **WHEN** пользователь ответил «Да» на вопрос о ядре (`learnedRules: action=monitor`)
- **THEN** процесс с подходящим путём показан в «Статус приложений»

#### Scenario: Learned ignore is hidden

- **WHEN** есть правило `ignore` для `xray` из `C:\Happ`
- **THEN** такой процесс скрыт, даже если подходит под матчер

#### Scenario: Foreign core hidden, own core shown

- **WHEN** запущены `xray` с родителем `Happ` и «голый» `xray` с родителем `cmd`
- **THEN** в списке только первый

#### Scenario: Refinements and work matchers respected

- **WHEN** рабочая программа имеет матчер `generic` с `pathContains: "CorpApp"`
- **THEN** показан только `generic` из `CorpApp`

#### Scenario: Missing catalog uses monitor embedded copy

- **WHEN** `clients.catalog.json` отсутствует
- **THEN** трей берёт встроенную копию из `AppArbiter.ps1` (`fallback-catalog`)

#### Scenario: Empty active list means empty status

- **WHEN** `activeClients: []`
- **THEN** матчеров нет, список пуст (режим ожидания, как у монитора)

### Requirement: Tray announces only fresh log events

Трей SHALL показывать балуны только по новым строкам `monitor.log`: первый проход Update-State (`$script:firstLogPass`) только запоминает строки без балунов; разбор и дедупликацию делает `Get-NewLogEvents($Lines, $Seen, $FirstPass)` с одним `HashSet` (`seenLogEvents`). При >500 записей набор SHALL сжиматься до текущего хвоста, а не очищаться. Балун конфликта SHALL показывать жертву, PID и время, не сырую строку. `Get-LogTail` SHALL читать последние 64 КБ, `Get-MonitorTaskState` — кэш 15 с.

#### Scenario: Startup does not replay old conflicts

- **WHEN** в `monitor.log` есть строки `conflict:` за прошлые дни, трей стартует
- **THEN** первый проход заполняет `seenLogEvents` без единого балуна; повторный проход по тем же строкам — 0 событий

#### Scenario: Fresh conflict is announced with victim and time

- **WHEN** в хвосте лога появилась новая строка `conflict: victim='xray' (pid=777)`
- **THEN** `Get-NewLogEvents` возвращает событие `Kind=conflict`, `Victim=xray`, `Pid=777`, `Time=...`; балун — «xray (PID 777) — 2026-12-15 09:00:01»

#### Scenario: Fresh service-policy line is announced

- **WHEN** появилась новая строка `service-policy: HappService остановлена …`
- **THEN** событие `Kind=service` с текстом после `service-policy:`

#### Scenario: Set pruning does not re-announce

- **WHEN** набор `seenLogEvents` превысил 500 записей
- **THEN** он сжимается до текущего хвоста лога; строки, уже показанные, не всплывают повторно

#### Scenario: Log tail read is capped

- **WHEN** `monitor.log` больше 64 КБ
- **THEN** `Get-LogTail` читает только последние 64 КБ (Seek с конца), первая усечённая строка отбрасывается

### Requirement: Empty folder warns and blocks ignore in tray

Если `pending-decision.json` пришёл с пустым `folder` (путь неизвестен), диалог трея SHALL предупреждать, что правило будет действовать по одному имени для всех процессов с ним, кнопка по умолчанию SHALL быть «Отмена» (`Button3`), а ответ «Нет» (`ignore`) SHALL NOT сохраняться: `Test-LearnedRuleAllowed` возвращает `$false`, трей пишет в `tray.log`, показывает балун-предупреждение, возвращает `pending-decision.json` и ставит паузу 30 с. Ответ «Да» (`monitor` по имени) SHALL сохраняться.

#### Scenario: Empty folder shows warning

- **WHEN** `pending-decision.json` с пустым `folder`
- **THEN** текст диалога содержит «путь процесса неизвестен… для ВСЕХ процессов с именем N», по умолчанию — «Отмена»

#### Scenario: Ignore without path is rejected

- **WHEN** пользователь нажал «Нет» при пустом пути
- **THEN** правило не сохранено, `tray.log` — «не сохранено «не реагировать» без пути», балун-предупреждение, pending возвращён, пауза 30 с

#### Scenario: Monitor without path is saved

- **WHEN** пользователь нажал «Да» при пустом пути
- **THEN** правило `monitor` сохраняется как обычно

#### Scenario: Rule gate helper

- **WHEN** `Test-LearnedRuleAllowed 'ignore' ''` / `'monitor' ''` / `'ignore' 'C:\\Happ'`
- **THEN** `$false` / `$true` / `$true`

### Requirement: Active process names resolution

Трей SHALL строить список имён процессов для окна статуса из каталога, `customClients` и `clientOverrides` — тем же порядком наложения, что и монитор.

#### Scenario: Status shows custom client
- **WHEN** активен пользовательский клиент из `customClients`
- **THEN** окно статуса показывает имена его процессов

#### Scenario: Status respects overrides
- **WHEN** для каталожного клиента задан `clientOverrides.<id>.match`
- **THEN** окно статуса показывает переопределённые имена, а не каталожные

### Requirement: Config editor menu entry

Меню трея SHALL содержать пункт запуска редактора конфигурации отдельным процессом; пункт «Открыть config.json» SHALL сохраняться. Трей SHALL писать запуск редактора в `tray.log`; отказ запуска SHALL показываться окном с текстом ошибки и логироваться, молчаливый отказ SHALL NOT допускаться.

#### Scenario: Open editor from tray
- **WHEN** пользователь выбирает «Настройки» → «Редактор конфигурации…»
- **THEN** запускается `AppArbiterConfig.ps1` отдельным процессом, трей продолжает работать

#### Scenario: Editor missing
- **WHEN** файл редактора отсутствует рядом с треем
- **THEN** трей сообщает об этом и не падает

#### Scenario: Launch failure visible
- **WHEN** запуск редактора завершился ошибкой
- **THEN** ошибка пишется в `tray.log` и показывается окном с текстом ошибки, трей продолжает работать

#### Scenario: Editor window becomes visible
- **WHEN** редактор запущен из трея
- **THEN** окно редактора показывается пользователю (`editor.log` содержит строку «окно показано»), а запуск не передаёт `-WindowStyle Hidden`, из-за которого первое окно процесса создаётся скрытым

### Requirement: Status window groups processes by side

Окно «Статус приложений» SHALL группировать найденные процессы под заголовками «Рабочее ПО» и «Личное ПО» (по группе клиента из `groups`/`defaultGroup`), с отдельными разделами для learned-правил и прочего наблюдаемого; `serviceOnly`-процессы в список SHALL NOT попадать.

#### Scenario: Work and personal shown separately

- **WHEN** запущены `ngateclient` и `Happ`
- **THEN** окно показывает раздел «Рабочее ПО:» с `ngateclient`, затем «Личное ПО:» с `Happ`

#### Scenario: Service daemon hidden

- **WHEN** у клиента Happ есть `serviceOnly`-матчер `happd`
- **THEN** `happd` не показывается в «Статус приложений»

### Requirement: Tray menu opens program folder and quickstart

Трей SHALL иметь пункт «Открыть папку программы» (открывает `$DataDir` с логами, `config.json`, `QUICKSTART.md`, `docs\` и `LICENSE`) и пункт «Открыть QUICKSTART.md» над «О программе» (открывает `QUICKSTART.md` из папки программы); «О программе» SHALL показывать автора `Emvylton` и лицензию MIT.

#### Scenario: Open program folder

- **WHEN** нажат «Открыть папку программы»
- **THEN** `explorer.exe` открывает папку программы; ошибка пишется в `tray.log` и показывается MessageBox

#### Scenario: Open quickstart above About

- **WHEN** меню трея открыто
- **THEN** «Открыть QUICKSTART.md» расположен над «О программе»; нажатие открывает файл в `notepad.exe` или сообщает об отсутствии

#### Scenario: About credits

- **WHEN** открыто «О программе»
- **THEN** показаны автор Emvylton и лицензия MIT (файл `LICENSE` в папке программы)
