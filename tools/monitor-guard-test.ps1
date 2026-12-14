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

Write-Host "итог: $script:pass ok, $script:fail FAIL"
if ($script:fail -gt 0) { exit 1 }
