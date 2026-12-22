# monitor-guard-test.ps1 — поведение монитора по исходнику AppArbiter.ps1.
# C#-класс ProcessGuard/ServiceManager использует Windows API и в Linux-харнессе
# не компилируется, поэтому проверяется структура кода: какие ветки и вызовы есть.
# Контракт — openspec/specs/process-conflict-guard и service-sync.

$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
$src = [System.IO.File]::ReadAllText((Join-Path $repo 'AppArbiter.ps1'))

$script:pass = 0
$script:fail = 0
function Ok([string]$name, [bool]$cond) {
    if ($cond) { $script:pass++; Write-Host "  ok   $name" }
    else { $script:fail++; Write-Host "  FAIL $name" -ForegroundColor Red }
}

function Get-Method([string]$name) {
    # тело C#-метода до парной закрывающей скобки (считаем фигурные скобки)
    $m = [regex]::Match($src, "private static [\w<>\[\]]+\s+" + [regex]::Escape($name) + "\s*\([^)]*\)\s*\{")
    if (-not $m.Success) { return '' }
    $i = $m.Index + $m.Length - 1
    $depth = 0
    $sb = New-Object System.Text.StringBuilder
    for ($k = $i; $k -lt $src.Length; $k++) {
        $ch = $src[$k]
        [void]$sb.Append($ch)
        if ($ch -eq '{') { $depth++ }
        elseif ($ch -eq '}') { $depth--; if ($depth -eq 0) { break } }
    }
    return $sb.ToString()
}

$onStart = Get-Method 'OnProcessStart'
$killNew = Get-Method 'KillNewcomer'
$killWarn = Get-Method 'KillAndWarn'
$killAmb = Get-Method 'KillFirstAmbiguous'
$persRun = Get-Method 'PersonalRunning'
$checkInit = Get-Method 'CheckInitialState'
$report = Get-Method 'ReportConflict'
$warnLoop = Get-Method 'WarnLoop'
$poll = Get-Method 'PollLoop'

Write-Host '--- конфликт: новичок — жертва (в обе стороны) ---'
Ok 'OnProcessStart найден' ($onStart.Length -gt 0)
Ok 'рабочий старт при активном личном: PersonalRunning -> KillNewcomer' (
    $onStart -match 'if \(_workNames\.Contains\(name\)\)[\s\S]{0,500}if \(PersonalRunning\(\)\)[\s\S]{0,120}KillNewcomer\(pid, name\)')
Ok 'рабочий старт без личных: стартовая сверка (как раньше)' (
    $onStart -match 'KillNewcomer\(pid, name\)[\s\S]{0,200}CheckInitialState\(\)')
Ok 'личный старт при активной рабочей: HandlePersonal (убивает новичка)' (
    $onStart -match 'if \(WorkRunning\(\)\) HandlePersonal\(pid, name\)')
Ok 'PersonalRunning пропускает learned-ignore' (
    $persRun.Length -gt 0 -and $persRun.Contains('Attribute(p, name) == "ignore"'))
Ok 'KillNewcomer: taskkill-дерево, лог с [newcomer], статистика, отчёт' (
    $killNew.Contains('KillTree(pid)') -and $killNew.Contains('[newcomer]') -and
    $killNew.Contains('LogStat(name)') -and $killNew.Contains('ReportConflict(name)'))
Ok 'стартовая сверка: рабочая активна -> гасит личных' (
    $checkInit.Contains('if (!WorkRunning()) return;') -and $checkInit.Contains('HandlePersonal(pid, name)'))
Ok 'все убийцы сообщают через ReportConflict' (
    $killWarn.Length -gt 0 -and $killWarn.Contains('ReportConflict(name)') -and
    $killAmb.Length -gt 0 -and $killAmb.Contains('ReportConflict(name)'))
Ok 'одно окно на серию: ReportConflict + WarnLoop' (
    $report.Length -gt 0 -and $report.Contains('_warnVictims') -and $report.Contains('_warnLoopActive') -and
    $warnLoop.Length -gt 0 -and $warnLoop.Contains('Thread.Sleep(700') -and
    $warnLoop.Contains('string.Join(", ", victims') -and $warnLoop.Contains('MessageBox.Show'))
Ok 'ShowWarningAsync больше нет (окно на жертву не множится)' (-not $src.Contains('ShowWarningAsync'))
Ok 'окно конфликта без совета «перезапустите рабочий клиент»' (
    $warnLoop.Length -gt 0 -and -not $warnLoop.Contains('перезапустите рабочий клиент') -and
    $warnLoop.Contains('только одной группы'))

Write-Host '--- службы: grace только на старте, стоп без задержки ---'
Ok 'PollLoop найден' ($poll.Length -gt 0)
Ok 'в PollLoop нет Thread.Sleep(_graceSec…)' (-not $poll.Contains('Thread.Sleep(_graceSec'))
Ok 'в PollLoop нет лога «grace period ... before stopping»' (-not $poll.Contains('grace period " + _graceSec'))
Ok 'PollLoop считает стартовый grace от _startedAt' (
    $poll.Contains('_startedAt') -and $poll.Contains('inStartupGrace'))
Ok 'в grace старт/стоп служб не выполняются' (
    $poll -match 'if \(!inStartupGrace && rule\.PendingStart' -and
    $poll -match 'if \(!inStartupGrace && rule\.PendingStop')
Ok 'стоп после закрытия ждёт только _stopDelaySec' (
    $poll -match 'rule\.PendingStop && \(DateTime\.Now - rule\.LastChangeTime\)\.TotalSeconds >= _stopDelaySec')
Ok 'Start запоминает время старта' (
    $src.Contains('_startedAt = DateTime.UtcNow'))

Write-Host '--- находка 10: живое перечитывание learned-rules.txt ---'
$ast10 = [System.Management.Automation.Language.Parser]::ParseInput($src, [ref]$null, [ref]$null)
$fn10 = $ast10.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq 'Test-LearnedFileChanged' }, $true) | Select-Object -First 1
if (-not $fn10) { Ok 'Test-LearnedFileChanged найден' $false } else {
    . ([ScriptBlock]::Create($fn10.Extent.Text))
}
$tmp10 = Join-Path ([System.IO.Path]::GetTempPath()) ("apparbiter-learned-" + [guid]::NewGuid().ToString('N') + '.txt')
Set-Content -LiteralPath $tmp10 -Value "monitor`tmyvpn`tpersonal`txray`tD:\vpn`t`t" -Encoding UTF8
$stamp10 = (Get-Item -LiteralPath $tmp10).LastWriteTimeUtc
Ok 'файл не менялся -> false' (-not (Test-LearnedFileChanged $tmp10 $stamp10))
Start-Sleep -Milliseconds 30
Set-Content -LiteralPath $tmp10 -Value "ignore`tmyvpn`tpersonal`txray`tD:\vpn`t`t" -Encoding UTF8
Ok 'файл переписан -> true' (Test-LearnedFileChanged $tmp10 $stamp10)
$stamp10b = (Get-Item -LiteralPath $tmp10).LastWriteTimeUtc
Ok 'штамп обновлён -> false' (-not (Test-LearnedFileChanged $tmp10 $stamp10b))
Ok 'нет файла -> false' (-not (Test-LearnedFileChanged (Join-Path $tmp10 'nope.txt') $stamp10))
Ok 'пустой путь -> false' (-not (Test-LearnedFileChanged '' $stamp10))
Remove-Item -LiteralPath $tmp10 -Force -ErrorAction SilentlyContinue

$load10 = [regex]::Match($src, 'private static int LoadLearned\(\)[\s\S]*?\n    \}').Value
Ok 'LoadLearned: замена ссылки под _learnedLock' ($load10.Contains('lock (_learnedLock) { _learned = list; }'))
Ok 'LoadLearned: повтор чтения при смене штампа' ($load10.Contains('File.GetLastWriteTimeUtc(_learnedPath) == before'))
Ok 'ReloadLearned: публичный метод вызывает LoadLearned' ($src -match 'public static int ReloadLearned\(\)\s*\{\s*return LoadLearned\(\);')
Ok '_learnedLock объявлен' ($src.Contains('private static readonly object _learnedLock = new object();'))
$wd10 = [regex]::Match($src, '(?s)while \(\$true\) \{.*?finally \{').Value
Ok 'watchdog: Update-LearnedRules в 5-секундном цикле' ($wd10.Contains('[void](Update-LearnedRules)'))
Ok 'штамп снимается после Start' ($src.Contains('if (Test-Path -LiteralPath $LearnedPath) { $script:LearnedStamp = (Get-Item -LiteralPath $LearnedPath).LastWriteTimeUtc }'))
Ok 'Update-LearnedRules пишет строку в лог' ($src.Contains('learned rules reloaded: $n'))
$tray10 = [System.IO.File]::ReadAllText((Join-Path $repo 'TrayIcon.ps1'))
Ok 'трей: балун сообщает про применение в течение 5 с' ($tray10.Contains('(применится в течение 5 с)'))

Write-Host '--- находка 26: стартовая проверка после переподписки WMI ---'
$restart26 = [regex]::Match($src, '(?s)public static void RestartWatcher\(string reason\).*?\n    \}').Value
Ok 'RestartWatcher: тело найдено' ($restart26.Length -gt 0)
Ok 'RestartWatcher: CheckInitialState после пересоздания подписки' ($restart26.Contains('CheckInitialState();'))
Ok 'RestartWatcher: CheckInitialState стоит после _watcher = w' ($restart26.IndexOf('_watcher = w;') -ge 0 -and $restart26.IndexOf('_watcher = w;') -lt $restart26.IndexOf('CheckInitialState();'))
Ok 'RestartWatcher: строка лога resubscribed, initial check done' ($restart26.Contains('watchdog: resubscribed ('))
Ok 'RestartWatcher: в штатном watchdog-тике без лишнего лога' ($restart26.Contains('if (reason != "watchdog")') -and $restart26.Contains('if (reason != "watchdog" || !hadWatcher)'))
$start26 = [regex]::Match($src, '(?s)public static void Start\(string\[\] workNames.*?\n    \}').Value
Ok 'Start: не дублирует CheckInitialState (он в RestartWatcher)' ($start26.Length -gt 0 -and -not ($start26 -match '(?m)^\s*CheckInitialState\(\);'))
$resume26 = [regex]::Match($src, '(?s)private static void OnPowerModeChanged.*?\n    \}').Value
Ok 'resume: CheckInitialState не дублируется (внутри RestartWatcher)' ($resume26.Length -gt 0 -and -not $resume26.Contains('CheckInitialState') -and $resume26.Contains('RestartWatcher("resume")'))
$stopped26 = [regex]::Match($src, '(?s)private static void OnWatcherStopped.*?\n    \}').Value
Ok 'stopped-event: RestartWatcher вызывается (проверка внутри)' ($stopped26.Contains('RestartWatcher("stopped-event")'))
$wd26 = [regex]::Match($src, '(?s)while \(\$true\) \{.*?finally \{').Value
Ok 'watchdog PS: RestartWatcher("watchdog") без отдельного CheckInitialState' ($wd26.Contains("RestartWatcher('watchdog')") -and -not $wd26.Contains('CheckInitialState'))

Write-Host '--- находка 27: службы вне _lock; startupGraceSec — только стартовый grace ---'
function Get-LockBlock([string]$body) {
    $i = $body.IndexOf('lock (_lock)')
    if ($i -lt 0) { return '' }
    $j = $body.IndexOf('{', $i)
    if ($j -lt 0) { return '' }
    $depth = 0
    $sb = New-Object System.Text.StringBuilder
    for ($k = $j; $k -lt $body.Length; $k++) {
        $ch = $body[$k]
        [void]$sb.Append($ch)
        if ($ch -eq '{') { $depth++ }
        elseif ($ch -eq '}') { $depth--; if ($depth -eq 0) { break } }
    }
    return $sb.ToString()
}
$pollLock = Get-LockBlock $poll
Ok 'PollLoop: блок lock (_lock) найден' ($pollLock.Length -gt 0)
Ok 'PollLoop: в lock нет ControlService (Start/Stop и WaitForStatus — вне блокировки)' (-not $pollLock.Contains('ControlService('))
Ok 'PollLoop: в lock нет WaitForStatus' (-not $pollLock.Contains('WaitForStatus'))
Ok 'PollLoop: решения копятся в toStart/toStop' ($pollLock.Contains('toStart.Add(rule.ServiceName)') -and $pollLock.Contains('toStop.Add(rule.ServiceName)'))
Ok 'PollLoop: ControlService вызывается после lock' ($poll.IndexOf('ControlService(svc, true)') -gt $poll.IndexOf('lock (_lock)') -and $poll.Contains('ControlService(svc, false)'))
Ok 'PollLoop: лог «kept by another owner» сохранён' ($poll.Contains('kept by another owner, not stopping'))
$reconcile27 = [regex]::Match($src, '(?s)public static List<string> ReconcileIdle\(\).*?\n    \}').Value
Ok 'ReconcileIdle найден' ($reconcile27.Length -gt 0)
$recLock = Get-LockBlock $reconcile27
Ok 'ReconcileIdle: блок lock найден' ($recLock.Length -gt 0)
Ok 'ReconcileIdle: в lock нет sc.Stop/ожидания службы' (-not $recLock.Contains('sc.Stop()') -and -not $recLock.Contains('WaitForStatus'))
Ok 'ReconcileIdle: кандидаты собираются под lock' ($recLock.Contains('candidates.Add(rule)'))
Ok 'ReconcileIdle: остановка вне lock (sc.Stop + WaitForStatus)' ($reconcile27.Contains('sc.Stop();') -and ($reconcile27.IndexOf('sc.Stop();') -gt $reconcile27.IndexOf('candidates.Add(rule)')))
Ok 'ReconcileIdle: стартовый grace от _startedAt (не по LastChangeTime)' ($reconcile27.Contains('inStartupGrace = _graceSec > 0 && (DateTime.UtcNow - _startedAt).TotalSeconds < _graceSec'))
Ok 'ReconcileIdle: окно после перехода — _stopDelaySec, не _graceSec' ($reconcile27 -match '\(DateTime\.Now - rule\.LastChangeTime\)\.TotalSeconds < _stopDelaySec' -and -not ($reconcile27 -match 'LastChangeTime\)\.TotalSeconds < _graceSec'))
Ok 'ReconcileIdle: повторная проверка клиента вне lock' ($reconcile27.Contains('// повторная проверка вне блокировки'))

Write-Host '--- находка 30: уточнения матчеров для work; встроенный fallback-каталог ---'
Ok 'Matcher: поле Group' ($src.Contains('private class Matcher { public string Group, ClientId, Name, PathContains, ParentName, CmdlineContains; }'))
Ok 'Start: группа матчера из p[1]' ($src.Contains('new Matcher { Group = p[1], ClientId = p[0], Name = p[2], PathContains = p[3], ParentName = p[4], CmdlineContains = p[5] }'))
Ok 'Start: для work-имён без матчеров синтезируется голый матчер' ($src.Contains('if (!hasWork) _matchers.Add(new Matcher { Group = "work", ClientId = "", Name = wn'))
Ok 'Attribute: личные матчеры пропускают Group=work' ($src.Contains('if (!string.Equals(m.Group, "work", StringComparison.OrdinalIgnoreCase) && MatcherMatches(m, name, path, parentName, cmdline)) return "personal";'))
Ok 'GroupMatchersMatch + WorkProcessMatches есть' ($src.Contains('private static bool GroupMatchersMatch(string group, string name, string path, string parentName, string cmdline)') -and $src.Contains('private static bool WorkProcessMatches(int pid, string name)'))
$workRun30 = [regex]::Match($src, '(?s)private static bool WorkRunning\(\).*?\n    \}').Value
Ok 'WorkRunning учитывает уточнения (WorkProcessMatches)' ($workRun30.Contains('if (WorkProcessMatches(pid, n)) return true;'))
Ok 'OnProcessStart: work-старт проверяется по уточнениям' ($onStart.Contains('if (WorkProcessMatches(pid, name))'))
Ok 'OnProcessStart: несовпадение — лог «не совпал с уточнениями рабочего матчера»' ($onStart.Contains('не совпал с уточнениями рабочего матчера'))
Ok 'OnProcessStart: общее имя с personal → обработка как личного' ($onStart -match 'if \(!_personalNames\.Contains\(name\)\)[\s\S]{0,500}if \(_personalNames\.Contains\(name\)\)')

Write-Host '--- находка 55: learned ignore без пути не действует ---'
Ok 'Attribute: ignore без PathContains пропускается' ($src.Contains('if (r.Action == "ignore" && !string.IsNullOrEmpty(r.PathContains) && LearnedMatches(r, name, path, parentName)) return "ignore";'))
Ok 'Resolve-AppConfig: ignore без pathContains не передаётся в монитор' ($src.Contains("if ([string]`$r.action -eq 'ignore' -and -not ([string]`$pc).Trim())") -and $src.Contains('learned ignore без pathContains'))

Write-Host '--- 1.20.86: процессы служб (Session 0) не убиваются ---'
$isSvc86 = Get-Method 'IsServiceSession'
$noteSvc86 = Get-Method 'NoteServiceProcess'
$isRun86 = Get-Method 'IsRunning'
$handle86 = Get-Method 'HandlePersonal'
$workRun86 = Get-Method 'WorkRunning'
Ok 'IsServiceSession: SessionId == 0' ($isSvc86.Contains('p.SessionId == 0') -and $isSvc86.Contains('Process.GetProcessById(pid)'))
Ok 'NoteServiceProcess: лог один раз на имя' ($noteSvc86.Contains('_serviceSkipLogged.Add(name)') -and $noteSvc86.Contains("service-process: пропуск '"))
Ok 'OnProcessStart пропускает процесс службы до матчинга' ($onStart.Contains('int pid = Convert.ToInt32(e.NewEvent.Properties["ProcessID"].Value);') -and $onStart.IndexOf('IsServiceSession(pid)') -gt 0 -and $onStart.IndexOf('IsServiceSession(pid)') -lt $onStart.IndexOf('if (_workNames.Contains(name))'))
Ok 'HandlePersonal пропускает процесс службы' ($handle86.Contains('if (IsServiceSession(pid)) { NoteServiceProcess(name, pid); return; }'))
Ok 'CheckInitialState пропускает процесс службы' ($checkInit.Contains('if (IsServiceSession(pid)) { NoteServiceProcess(name, pid); continue; }'))
Ok 'PersonalRunning пропускает процесс службы' ($persRun.Contains('if (IsServiceSession(p)) continue;'))
Ok 'WorkRunning пропускает процесс службы' ($workRun86.Contains('if (IsServiceSession(pid)) continue;'))
Ok 'IsRunning не считает процесс службы запущенным GUI' ($isRun86.Contains('if (!IsServiceSession(pid)) return true;'))
Ok 'KillNewcomer/KillAndWarn/KillFirstAmbiguous защищены' ($killNew.Contains('if (IsServiceSession(pid))') -and $killWarn.Contains('if (IsServiceSession(pid))') -and $killAmb.Contains('if (IsServiceSession(pid))'))

Write-Host '--- 1.20.92: окно старта — при рестарте монитор не поднимает службу давно работающего клиента ---'
# ServiceManager.Start — public static, OldestStartUtc возвращает DateTime?: под Get-Method
# (только private static, тип без «?») не попадают — тело вырезаем по сигнатуре.
function Get-CSharpBody([string]$sigPattern) {
    $m = [regex]::Match($src, $sigPattern)
    if (-not $m.Success) { return '' }
    $i = $m.Index + $m.Length - 1
    $depth = 0
    $sb = New-Object System.Text.StringBuilder
    for ($k = $i; $k -lt $src.Length; $k++) {
        $ch = $src[$k]
        [void]$sb.Append($ch)
        if ($ch -eq '{') { $depth++ }
        elseif ($ch -eq '}') { $depth--; if ($depth -eq 0) { break } }
    }
    return $sb.ToString()
}
$start92 = Get-CSharpBody 'public static void Start\(string\[\] appNames[^\{]*\{'
Ok 'ServiceManager.Start: тело найдено' ($start92.Length -gt 0)
Ok 'Start: безусловного старта службы для работающего клиента нет' (-not $src.Contains('PendingStart = running'))
Ok 'Start: PendingStart = adopt (только новичок)' ($start92.Contains('PendingStart = adopt'))
Ok 'Start: время старта клиента через OldestStartUtc' ($start92.Contains('OldestStartUtc(appNames[i])'))
Ok 'Start: окно старта — константа 60 с, сравнение upSec < окно' ($src.Contains('private const int _startupWindowSec = 60;') -and $start92.Contains('upSec < _startupWindowSec'))
Ok 'Start: судьба правила в строке service rule: (pending after grace / observe only / start time unknown / initially stopped)' ($start92.Contains('service start pending after grace') -and $start92.Contains('observe only, service untouched') -and $start92.Contains('start time unknown') -and $start92.Contains('"initially stopped"'))
Ok 'Start: судьба пишется в service rule: вместо (initially running)' ($start92.Contains('" (" + fate + ")"') -and -not $start92.Contains('(initially " + (running'))
$oldest92 = Get-CSharpBody 'private static DateTime\? OldestStartUtc\(string appName\)\s*\{'
Ok 'OldestStartUtc: тело найдено' ($oldest92.Length -gt 0)
Ok 'OldestStartUtc: StartTime в UTC, процессы служб (Session 0) пропускаются' ($oldest92.Contains('p.StartTime.ToUniversalTime()') -and $oldest92.Contains('if (p.SessionId == 0) continue;'))
Ok 'OldestStartUtc: непрочитанное время -> null (правило ведёт себя как раньше)' ($oldest92 -match 'catch\s*\{\s*return null;' -and $oldest92.Contains('finally { p.Dispose(); }'))
Ok 'PollLoop не менялся: PendingStart исполняется после grace' ($poll -match 'if \(!inStartupGrace && rule\.PendingStart')

Write-Host "итог: $script:pass ok, $script:fail FAIL"
if ($script:fail -gt 0) { exit 1 }
