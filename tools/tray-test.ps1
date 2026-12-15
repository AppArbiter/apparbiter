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

Write-Host '--- находка 20: битый config.json не затирается заглушкой ---'
$script:trayLog = @()
function Write-TrayLog([string]$Message) { $script:trayLog += $Message }
$tmp20 = Join-Path ([System.IO.Path]::GetTempPath()) ("apparbiter-tray-" + [guid]::NewGuid().ToString('N'))
New-Item -Path $tmp20 -ItemType Directory -Force | Out-Null
$ConfigPath = Join-Path $tmp20 'config.json'
$fnRaw = $ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq 'Get-RawConfig' }, $true) | Select-Object -First 1
$fnSave = $ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq 'Save-RawConfig' }, $true) | Select-Object -First 1
Ok 'Get-RawConfig/Save-RawConfig найдены' ($null -ne $fnRaw -and $null -ne $fnSave)
if ($fnRaw) { . ([ScriptBlock]::Create($fnRaw.Extent.Text)) }
if ($fnSave) { . ([ScriptBlock]::Create($fnSave.Extent.Text)) }
$raw = Get-RawConfig
Ok 'нет файла -> объект (не null, StartupGraceSec=10)' ($null -ne $raw -and [int]$raw.StartupGraceSec -eq 10)
Set-Content -Path $ConfigPath -Value '{"bad": ' -Encoding UTF8
$script:trayLog = @()
$raw = Get-RawConfig
Ok 'битый JSON -> null' ($null -eq $raw)
Ok 'битый JSON -> строка в лог «не удалось прочитать»' (@($script:trayLog | Where-Object { $_ -like '*не удалось прочитать*' }).Count -eq 1)
$before = (Get-FileHash -Path $ConfigPath).Hash
Ok 'Save-RawConfig $null -> false' ((Save-RawConfig $null) -eq $false)
Ok 'битый файл не тронут после отказа' ((Get-FileHash -Path $ConfigPath).Hash -eq $before -and (Get-Content $ConfigPath -Raw).Contains('"bad"'))
$script:trayLog = @()
$raw = Get-RawConfig
$good = '{"startupGraceSec": 10, "activeClients": ["happ"], "groups": [{"id":"work","members":[]},{"id":"personal","members":["happ"]}], "customClients": [{"id":"myvpn"}], "learnedRules": [], "unknownKey": 1}'
Set-Content -Path $ConfigPath -Value $good -Encoding UTF8
$origText = Get-Content $ConfigPath -Raw
$raw = Get-RawConfig
$raw | Add-Member -NotePropertyName startupGraceSec -NotePropertyValue 20 -Force
Ok 'валидный: Save-RawConfig -> true' ((Save-RawConfig $raw) -eq $true)
$after = Get-Content $ConfigPath -Raw -Encoding UTF8 | ConvertFrom-Json
Ok 'все ключи на месте, startupGraceSec = 20' ([int]$after.startupGraceSec -eq 20 -and (@($after.activeClients) -contains 'happ') -and $after.customClients[0].id -eq 'myvpn' -and (@($after.PSObject.Properties.Name) -contains 'unknownKey') -and @($after.groups).Count -eq 2)
Ok 'создан config.json.bak с прежним содержимым' ((Test-Path "$ConfigPath.bak") -and ((Get-Content "$ConfigPath.bak" -Raw) -eq $origText))
Ok '.tmp не остался после записи' (-not (Test-Path "$ConfigPath.tmp"))
Remove-Item $ConfigPath, "$ConfigPath.bak" -Force -ErrorAction SilentlyContinue
$raw2 = Get-RawConfig
$raw2 | Add-Member -NotePropertyName startupGraceSec -NotePropertyValue 15 -Force
Ok 'нет файла: Save создаёт config.json' ((Save-RawConfig $raw2) -eq $true -and (Test-Path $ConfigPath))
Remove-Item $tmp20 -Recurse -Force -ErrorAction SilentlyContinue

$scg = [regex]::Match($src, '(?s)function Set-ConfigGrace\(\[int\]\$sec\) \{.*?\n\}').Value
Ok 'Set-ConfigGrace: при null — сообщение и без записи' ($scg.Contains('if ($null -eq $raw)') -and $scg.Contains('Настройка не сохранена') -and $scg.IndexOf('if ($null -eq $raw)') -lt $scg.IndexOf('Save-RawConfig $raw'))
Ok 'Set-ConfigGrace: пишет через Save-RawConfig (атомарно)' ($scg.Contains('if (-not (Save-RawConfig $raw))'))
Ok 'Resolve-PendingDecision: null -> throw (pending вернётся), запись через Save-RawConfig' ($rpd.Contains("if (`$null -eq `$raw) { throw 'config.json не прочитан' }") -and $rpd.Contains('if (-not (Save-RawConfig $raw))'))
Ok 'трей больше не пишет config.json напрямую Set-Content' (-not $src.Contains('Set-Content -Path $ConfigPath'))
Ok 'Save-RawConfig: атомарная замена File.Replace с .bak' ($src.Contains('[System.IO.File]::Replace($tmp, $ConfigPath, "$ConfigPath.bak")'))
Ok 'Get-Config: guard на null (не падает на битом конфиге)' ($src -match 'function Get-Config \{[\s\S]{0,400}if \(\$null -ne \$raw\)')
Ok 'Get-ActiveProcessNames: guard на null' ($src.Contains('if ($null -eq $raw) { $raw = [pscustomobject]@{ StartupGraceSec = 10 } }'))

Write-Host "итог: $script:pass ok, $script:fail FAIL"
if ($script:fail -gt 0) { exit 1 }
