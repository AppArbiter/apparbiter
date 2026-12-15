# tray-test.ps1 — поведение трея по исходнику TrayIcon.ps1 (находка 09).
# Трей использует WinForms/планировщик, поэтому на Linux проверяем чистую функцию
# Get-ElevatedCommand (AST-вырезка) и структуру Invoke-Elevated.

$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
$src = [System.IO.File]::ReadAllText((Join-Path $repo 'TrayIcon.ps1'))

$script:pass = 0
$script:fail = 0
function Ok([string]$name, [bool]$cond) {
    if ($cond) { $script:pass++; Write-Host "  ok   $name" }
    else { $script:fail++; Write-Host "  FAIL $name" -ForegroundColor Red }
}

$MonitorTaskName = 'AppArbiterMonitor'
$MonitorMutex = 'Global\AppArbiterMonitor_v1'
$AppTitle = 'AppArbiter'

$ast = [System.Management.Automation.Language.Parser]::ParseInput($src, [ref]$null, [ref]$null)
$fn = $ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq 'Get-ElevatedCommand' }, $true) | Select-Object -First 1
if (-not $fn) { throw 'функция не найдена: Get-ElevatedCommand' }
. ([ScriptBlock]::Create($fn.Extent.Text))

Write-Host '--- находка 09: повышенный помощник не убивает сам себя ---'
$startCmd = Get-ElevatedCommand 'start'
$stopCmd = Get-ElevatedCommand 'stop'
$restartCmd = Get-ElevatedCommand 'restart'

Ok 'start: только Start-ScheduledTask' ($startCmd -eq "Start-ScheduledTask -TaskName '$MonitorTaskName'")
Ok 'start: без Stop/CimInstance' (-not $startCmd.Contains('Stop-ScheduledTask') -and -not $startCmd.Contains('CimInstance'))
Ok 'stop: исключает себя ($_.ProcessId -ne $PID)' ($stopCmd.Contains('$_.ProcessId -ne $PID'))
Ok 'stop: матчит только процесс задачи (-File…AppArbiter.ps1)' ($stopCmd.Contains("-like '*-File*AppArbiter.ps1*'"))
Ok 'stop: нет старого шаблона *AppArbiter.ps1* без -File и $PID' (-not $stopCmd.Contains("-like '*AppArbiter.ps1*'"))
Ok 'stop: без Start-ScheduledTask' (-not $stopCmd.Contains('Start-ScheduledTask'))
Ok 'restart: содержит остановку, ожидание мьютекса и старт' ($restartCmd.Contains('Stop-ScheduledTask') -and $restartCmd.Contains('Start-ScheduledTask') -and $restartCmd.Contains('OpenExisting'))
Ok 'restart: исключает себя и матчит -File' ($restartCmd.Contains('$_.ProcessId -ne $PID') -and $restartCmd.Contains('-File*AppArbiter.ps1*'))
Ok 'restart: ждёт освобождения мьютекса монитора до старта' ($restartCmd.Contains("OpenExisting('$MonitorMutex')") -and ($restartCmd.IndexOf('OpenExisting') -lt $restartCmd.IndexOf('Start-ScheduledTask')) -and $restartCmd.Contains('Start-Sleep -Milliseconds 500'))
Ok 'restart: попыток ожидания ограниченное число (30)' ($restartCmd.Contains('$i -lt 30'))
Ok 'неизвестное действие -> пустая строка' ((Get-ElevatedCommand 'bogus') -eq '')

$invoke = [regex]::Match($src, '(?s)function Invoke-Elevated\(\[string\]\$action\) \{.*?\n\}').Value
Ok 'Invoke-Elevated: команда из Get-ElevatedCommand' ($invoke.Contains('$cmd = Get-ElevatedCommand $action'))
Ok 'Invoke-Elevated: пустая команда не запускается' ($invoke.Contains('if (-not $cmd) { return }'))
Ok 'Invoke-Elevated: Start-Process с -Verb RunAs и -ErrorAction Stop' ($invoke.Contains('Start-Process powershell -Verb RunAs -ErrorAction Stop -WindowStyle Hidden'))
Ok 'Invoke-Elevated: отказ UAC показывается MessageBox' ($invoke.Contains('catch {') -and $invoke.Contains('MessageBox]::Show') -and $invoke.Contains('Возможно, отклонён запрос UAC'))
Ok 'трей: старого убийства по *AppArbiter.ps1* без $PID нет' (-not $src.Contains('-like ''*AppArbiter.ps1*'' }') -and -not $src.Contains('Start-Sleep 5; Start-ScheduledTask'))

Write-Host '--- находка 11: повторный вход в диалог решения, дубли правил ---'
$fnEnter = $ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq 'Enter-Modal' }, $true) | Select-Object -First 1
$fnExit = $ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq 'Exit-Modal' }, $true) | Select-Object -First 1
Ok 'Enter-Modal/Exit-Modal найдены' ($null -ne $fnEnter -and $null -ne $fnExit)
if ($fnEnter -and $fnExit) {
    . ([ScriptBlock]::Create($fnEnter.Extent.Text))
    . ([ScriptBlock]::Create($fnExit.Extent.Text))
    $script:inModal = $false
    Ok 'Enter-Modal: первый вход -> true' ((Enter-Modal) -eq $true)
    Ok 'Enter-Modal: повторный (вложенный) -> false' ((Enter-Modal) -eq $false)
    Exit-Modal
    Ok 'после Exit-Modal: снова true' ((Enter-Modal) -eq $true)
    Exit-Modal
    Ok 'после Exit-Modal: снова можно войти' ((Enter-Modal) -eq $true)
    Exit-Modal
}
$rpd = [regex]::Match($src, '(?s)function Resolve-PendingDecision \{.*?\n\}').Value
Ok 'Resolve-PendingDecision найден' ($rpd.Length -gt 0)
Ok 'Resolve-PendingDecision: вход через Enter-Modal (нет повторного окна)' ($rpd.Contains('if (-not (Enter-Modal)) { return }'))
Ok 'Resolve-PendingDecision: выход через finally Exit-Modal' ($rpd.Contains('} finally { Exit-Modal }'))
Ok 'pending-decision удаляется ДО показа диалога (прочитал — удалил)' ($rpd.IndexOf('Remove-Item $PendingPath -Force -ErrorAction SilentlyContinue') -ge 0 -and $rpd.IndexOf('Remove-Item $PendingPath -Force -ErrorAction SilentlyContinue') -lt $rpd.IndexOf('MessageBox]::Show'))
Ok 'pending читается в $pRaw для восстановления' ($rpd.Contains('$pRaw = Get-Content $PendingPath -Raw -Encoding UTF8') -and $rpd.Contains('$p = $pRaw | ConvertFrom-Json'))
Ok 'Отмена возвращает pending-decision (если нет более свежего)' ($rpd.Contains('if (-not (Test-Path $PendingPath)) { Set-Content -Path $PendingPath -Value $pRaw -Encoding UTF8 -ErrorAction SilentlyContinue }'))
Ok 'ошибка сохранения правила возвращает pending' ($rpd -match 'catch \{[\s\S]{0,400}Set-Content -Path \$PendingPath -Value \$pRaw')
Ok 'Enter-Modal/Exit-Modal определены до Resolve-PendingDecision' ($src.IndexOf('function Enter-Modal') -ge 0 -and $src.IndexOf('function Enter-Modal') -lt $src.IndexOf('function Resolve-PendingDecision'))
Ok 'WinForms: EnableVisualStyles до создания контролов' ($src.Contains('[System.Windows.Forms.Application]::EnableVisualStyles()') -and $src.IndexOf('EnableVisualStyles()') -lt $src.IndexOf('New-Object System.Windows.Forms.NotifyIcon'))
Ok 'WinForms: SetCompatibleTextRenderingDefault($false) до контролов' ($src.Contains('[System.Windows.Forms.Application]::SetCompatibleTextRenderingDefault($false)') -and $src.IndexOf('SetCompatibleTextRenderingDefault') -lt $src.IndexOf('New-Object System.Windows.Forms.NotifyIcon'))
Ok 'UI-исключения пишутся в tray.log (ThreadException)' ($src.Contains('[System.Windows.Forms.Application]::add_ThreadException') -and $src.Contains('исключение UI:'))

Write-Host "итог: $script:pass ok, $script:fail FAIL"
if ($script:fail -gt 0) { exit 1 }
