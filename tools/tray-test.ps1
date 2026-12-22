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
Ok 'Get-TrackedMatchers/Select-TrackedProcesses/Get-StatusProcesses определены' ($src.Contains('function Get-TrackedMatchers') -and $src.Contains('function Select-TrackedProcesses') -and $src.Contains('function Get-StatusProcesses'))

Write-Host '--- находка 53: «Статус приложений» = логика монитора (learned, fallback, уточнения) ---'
$ScriptDir = $repo
foreach ($fnName in @('Get-EmbeddedCatalog','Get-TrackedMatchers','Get-TrackedLearned','Select-TrackedProcesses')) {
    $f = $ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq $fnName }, $true) | Select-Object -First 1
    if (-not $f) { throw "функция не найдена: $fnName" }
    . ([ScriptBlock]::Create($f.Extent.Text))
}
$catalog53 = @((Get-Content (Join-Path $repo 'clients.catalog.json') -Raw -Encoding UTF8 | ConvertFrom-Json).clients)
$emb53 = @(Get-EmbeddedCatalog)
Ok 'Get-EmbeddedCatalog: встроенная копия монитора (40 клиентов)' ($emb53.Count -eq 40 -and (@($emb53 | Where-Object { $_.id -eq 'v2rayn' }).Count -eq 1))
$cfg53 = [pscustomobject]@{
    activeClients = @('happ')
    learnedRules = @([pscustomobject]@{ action = 'monitor'; name = 'singbox'; pathContains = 'C:\VPN'; parentName = '' })
}
$m53 = @(Get-TrackedMatchers $catalog53 $cfg53)
Ok 'матчеры: Happ/xray (happd serviceOnly, у xray parentName=Happ)' ((@($m53 | Where-Object { $_.Name -eq 'Happ' }).Count -eq 1) -and (@($m53 | Where-Object { $_.Name -eq 'xray' -and $_.ParentName -eq 'Happ' }).Count -eq 1) -and (@($m53 | Where-Object { $_.Name -eq 'happd' }).Count -eq 0))
Ok 'матчеры: группа Happ = personal' ((@($m53 | Where-Object { $_.Name -eq 'Happ' })[0].Group) -eq 'personal')
$cfg53e = [pscustomobject]@{ activeClients = @() }
Ok 'матчеры: явный пустой activeClients -> ничего' (@(Get-TrackedMatchers $catalog53 $cfg53e).Count -eq 0)
$cfg53d = [pscustomobject]@{ startupGraceSec = 10 }
$md53 = @(Get-TrackedMatchers $catalog53 $cfg53d)
Ok 'матчеры: без ключа activeClients -> дефолтный набор' ((@($md53 | Where-Object { $_.Name -eq 'ngateclient' }).Count -eq 1) -and (@($md53 | Where-Object { $_.Name -eq 'Happ' }).Count -eq 1))
$cfg53c = [pscustomobject]@{
    activeClients = @('myvpn')
    customClients = @([pscustomobject]@{ id = 'myvpn'; match = @([pscustomobject]@{ name = 'myvpnd'; pathContains = 'MyVPN' }) })
    clientOverrides = [pscustomobject]@{ myvpn = [pscustomobject]@{ match = @([pscustomobject]@{ name = 'myvpn'; parentName = 'MyLauncher' }) } }
}
$mc53 = @(Get-TrackedMatchers $catalog53 $cfg53c)
Ok 'матчеры: customClients + override.match заменяет' ($mc53.Count -eq 1 -and $mc53[0].Name -eq 'myvpn' -and $mc53[0].ParentName -eq 'MyLauncher')
$l53 = @(Get-TrackedLearned $cfg53)
Ok 'Get-TrackedLearned: правило monitor с полями' ($l53.Count -eq 1 -and $l53[0].action -eq 'monitor' -and $l53[0].name -eq 'singbox' -and $l53[0].pathContains -eq 'C:\VPN')

$procs53 = @(
    [pscustomobject]@{ Name = 'Happ'; Id = 1; Path = 'C:\Happ\Happ.exe'; ParentName = ''; Cmdline = 'happ.exe' },
    [pscustomobject]@{ Name = 'xray'; Id = 2; Path = 'C:\Happ\xray.exe'; ParentName = 'Happ'; Cmdline = 'xray.exe' },
    [pscustomobject]@{ Name = 'xray'; Id = 3; Path = 'D:\evil\xray.exe'; ParentName = 'cmd'; Cmdline = 'xray.exe' },
    [pscustomobject]@{ Name = 'singbox'; Id = 4; Path = 'C:\VPN\singbox.exe'; ParentName = 'Happ'; Cmdline = 'singbox.exe' },
    [pscustomobject]@{ Name = 'singbox'; Id = 5; Path = 'D:\other\singbox.exe'; ParentName = ''; Cmdline = 'singbox.exe' }
)
$sel53 = @(Select-TrackedProcesses $procs53 $m53 $l53 | ForEach-Object { $_.Id })
Ok 'статус: Happ, свой xray, learned-monitor singbox — видны; чужой xray и чужой singbox — нет' ((($sel53 -join ',') -eq '1,2,4'))
Ok 'статус: у найденных процессов есть группа (work/personal/learned)' ((@(Select-TrackedProcesses $procs53 $m53 $l53 | Where-Object { $_.Id -eq 1 })[0].Group -eq 'personal') -and (@(Select-TrackedProcesses $procs53 $m53 $l53 | Where-Object { $_.Id -eq 4 })[0].Group -eq 'learned'))
$l53ign = @([pscustomobject]@{ action = 'ignore'; name = 'xray'; pathContains = 'C:\Happ'; parentName = '' })
$sel53b = @(Select-TrackedProcesses $procs53 $m53 $l53ign | ForEach-Object { $_.Id })
Ok 'статус: learned ignore скрывает процесс (xray из C:\Happ исключён)' (($sel53b -join ',') -eq '1')
$m53w = @([pscustomobject]@{ Name = 'generic'; PathContains = 'CorpApp'; ParentName = ''; CmdlineContains = '' })
$procs53w = @(
    [pscustomobject]@{ Name = 'generic'; Id = 10; Path = 'C:\CorpApp\generic.exe'; ParentName = ''; Cmdline = '' },
    [pscustomobject]@{ Name = 'generic'; Id = 11; Path = 'D:\home\generic.exe'; ParentName = ''; Cmdline = '' }
)
$sel53w = @(Select-TrackedProcesses $procs53w $m53w @() | ForEach-Object { $_.Id })
Ok 'статус: уточнение pathContains соблюдается (чужой путь не показан)' (($sel53w -join ',') -eq '10')
$m53cmd = @([pscustomobject]@{ Name = 'customtool'; PathContains = ''; ParentName = ''; CmdlineContains = '--profile=work' })
$procs53c = @(
    [pscustomobject]@{ Name = 'customtool'; Id = 20; Path = 'C:\x\customtool.exe'; ParentName = ''; Cmdline = 'customtool.exe --profile=work' },
    [pscustomobject]@{ Name = 'customtool'; Id = 21; Path = 'C:\x\customtool.exe'; ParentName = ''; Cmdline = 'customtool.exe' }
)
Ok 'статус: cmdlineContains соблюдается' ((@(Select-TrackedProcesses $procs53c $m53cmd @() | ForEach-Object { $_.Id }) -join ',') -eq '20')
Ok 'статус: регистр имени не важен' ((@(Select-TrackedProcesses @([pscustomobject]@{ Name = 'HAPP'; Id = 30; Path = ''; ParentName = ''; Cmdline = '' }) $m53 @() | ForEach-Object { $_.Id }) -join ',') -eq '30')

$statusFn = [regex]::Match($src, '(?s)function Get-StatusProcesses \{.*?\n\}').Value
Ok 'Get-StatusProcesses: каталог или встроенная копия, матчеры + learned, отбор' ($statusFn.Contains('if (-not $catalog) { $catalog = Get-EmbeddedCatalog }') -and $statusFn.Contains('Get-TrackedMatchers $catalog $raw') -and $statusFn.Contains('Get-TrackedLearned $raw') -and $statusFn.Contains('Select-TrackedProcesses') )
$runFn = [regex]::Match($src, '(?s)function Get-RunningProcesses \{.*?\n\}').Value
Ok 'Get-RunningProcesses: Win32_Process с ParentProcessId (родитель по имени)' ($runFn.Contains('Get-CimInstance Win32_Process') -and $runFn.Contains('ParentProcessId') -and $runFn.Contains('ExecutablePath') -and $runFn.Contains('CommandLine'))
Ok 'меню «Статус приложений» использует Get-StatusProcesses' ($src.Contains('$running = @(Get-StatusProcesses | Sort-Object Group, Name, Id)'))
Ok 'статус: окно с заголовками Рабочее/Личное ПО' ($src.Contains('function Format-StatusProcesses') -and $src.Contains("'Рабочее ПО'") -and $src.Contains("'Личное ПО'"))
Ok 'трей: пункт «Открыть папку программы»' ($src.Contains("ToolStripMenuItem 'Открыть папку программы'"))
Ok 'трей: пункт «Открыть QUICKSTART.md»' ($src.Contains("ToolStripMenuItem 'Открыть QUICKSTART.md'") -and $src.Contains('Join-Path $ScriptDir ''QUICKSTART.md'''))
Ok 'трей: в «О программе» автор и лицензия MIT' ($src.Contains('Emvylton') -and $src.Contains('Лицензия: MIT'))
Ok 'старый захардкоженный fallback-список трея удалён' (-not $src.Contains("'IVA Connect', 'ngateclient'"))
Ok 'Get-ActiveProcessNames больше нет (заменён на Get-StatusProcesses)' (-not $src.Contains('function Get-ActiveProcessNames'))

Write-Host '--- фидбек 16.12: заголовки групп в «Статус приложений» ---'
$f70 = $ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq 'Format-StatusProcesses' }, $true) | Select-Object -First 1
Ok 'Format-StatusProcesses найдена' ($null -ne $f70)
if ($f70) { . ([ScriptBlock]::Create($f70.Extent.Text)) }
$st70 = @(
    [pscustomobject]@{ Name = 'Happ'; Id = 1; Group = 'personal' },
    [pscustomobject]@{ Name = 'ngateclient'; Id = 2; Group = 'work' },
    [pscustomobject]@{ Name = 'singbox'; Id = 3; Group = 'learned' }
)
$txt70 = Format-StatusProcesses $st70
Ok 'статус: есть заголовок «Рабочее ПО:»' ($txt70.Contains('Рабочее ПО:') -and $txt70.Contains('ngateclient'))
Ok 'статус: есть заголовок «Личное ПО:»' ($txt70.Contains('Личное ПО:') -and $txt70.Contains('Happ'))
Ok 'статус: learned-процесс в отдельном разделе' ($txt70.Contains('Наблюдаемые по learned-правилам:') -and $txt70.Contains('singbox'))
Ok 'статус: пустой список — прежний текст' ((Format-StatusProcesses @()) -eq 'Ничего из отслеживаемых приложений не запущено.')

Write-Host '--- находка 54: балуны о старых конфликтах при входе ---'
$f54 = $ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq 'Get-NewLogEvents' }, $true) | Select-Object -First 1
Ok 'Get-NewLogEvents найдена' ($null -ne $f54)
if ($f54) { . ([ScriptBlock]::Create($f54.Extent.Text)) }
$seen54 = New-Object 'System.Collections.Generic.HashSet[string]'
$cLine = '2026-12-13 10:20:30.123  [arb]  conflict: victim=''Happ'' (pid=4242) [personal]'
$sLine = '2026-12-13 10:21:00.000  [arb]  service-policy: ngatetunservice остановлена (клиент ngateclient не запущен)'
$ev1 = @(Get-NewLogEvents @($cLine, $sLine) $seen54 $true)
Ok 'первый проход: событий 0, строки запомнены' ($ev1.Count -eq 0 -and $seen54.Count -eq 2)
$ev2 = @(Get-NewLogEvents @($cLine, $sLine) $seen54 $false)
Ok 'повторный проход по тем же строкам: 0 событий' ($ev2.Count -eq 0)
$c2 = '2026-12-15 09:00:01.500  [arb]  conflict: victim=''xray'' (pid=777) [ambiguous, kill-first]'
$ev3 = @(Get-NewLogEvents @($cLine, $sLine, $c2) $seen54 $false)
Ok 'новая строка конфликта: 1 событие' ($ev3.Count -eq 1 -and $ev3[0].Kind -eq 'conflict')
Ok 'событие конфликта: жертва, PID, время' ($ev3[0].Victim -eq 'xray' -and $ev3[0].Pid -eq 777 -and $ev3[0].Time -eq '2026-12-15 09:00:01')
$s2 = '2026-12-15 09:00:02.000  [arb]  service-policy: HappService остановлена (клиент Happ не запущен)'
$ev4 = @(Get-NewLogEvents @($cLine, $sLine, $c2, $s2) $seen54 $false)
Ok 'новая строка служб: 1 событие с текстом' ($ev4.Count -eq 1 -and $ev4[0].Kind -eq 'service' -and $ev4[0].Text -like '*HappService остановлена*')
$c3 = 'conflict: victim=''foo'' (pid=5) [newcomer]'
$ev5 = @(Get-NewLogEvents @($c3) $seen54 $false)
Ok 'строка без даты: Time пустой, событие есть' ($ev5.Count -eq 1 -and $ev5[0].Time -eq '' -and $ev5[0].Victim -eq 'foo')
$ev6 = @(Get-NewLogEvents @('2026-12-15 09:00:03.000  [arb]  start: xray (pid=1)', '') $seen54 $false)
Ok 'прочие строки и пустые — не события' ($ev6.Count -eq 0)

$upd54 = [regex]::Match($src, '(?s)function Update-State \{.*?\n\}').Value
Ok 'Update-State: события через Get-NewLogEvents с firstLogPass' ($upd54.Contains('$logEvents = @(Get-NewLogEvents $logLines $script:seenLogEvents $script:firstLogPass)') -and $upd54.Contains('$script:firstLogPass = $false'))
Ok 'Update-State: балун конфликта — жертва/PID/время, не сырая строка' ($upd54.Contains('$txt = "$($ev.Victim) (PID $($ev.Pid))"') -and -not $upd54.Contains('$notify.BalloonTipText  = $line'))

Write-Host '--- 1.20.92: балуны об операциях монитора со службами и о запуске монитора ---'
$svStart = '2026-12-22 15:43:20.731  [arb]  service: ngatetunservice started'
$ev92a = @(Get-NewLogEvents @($svStart) $seen54 $false)
Ok 'service: <svc> started -> событие svc «Служба <svc> запущена»' ($ev92a.Count -eq 1 -and $ev92a[0].Kind -eq 'svc' -and $ev92a[0].Text -eq 'Служба ngatetunservice запущена')
$svStop = '2026-12-22 15:44:00.000  [arb]  service: HappService stopped'
$ev92b = @(Get-NewLogEvents @($svStop) $seen54 $false)
Ok 'service: <svc> stopped -> событие svc «Служба <svc> остановлена»' ($ev92b.Count -eq 1 -and $ev92b[0].Kind -eq 'svc' -and $ev92b[0].Text -eq 'Служба HappService остановлена')
$svNoise = @(
    '2026-12-22 15:43:10.100  [arb]  service: ngatetunservice already running',
    '2026-12-22 15:43:10.200  [arb]  service: ngatetunservice already stopped',
    '2026-12-22 15:43:10.300  [arb]  service: Happ started, will start HappService in 1s',
    '2026-12-22 15:43:10.400  [arb]  service: Happ exited, will stop HappService in 2s',
    '2026-12-22 15:43:10.500  [arb]  service: ngatetunservice kept by another owner, not stopping',
    '2026-12-22 15:43:10.600  [arb]  service rule: Happ -> HappService (initially running, up 90s — observe only, service untouched)'
)
$ev92c = @(Get-NewLogEvents $svNoise $seen54 $false)
Ok 'service: промежуточные строки и service rule: не события (балун не дают)' ($ev92c.Count -eq 0)
$mnStart = '2026-12-22 15:45:51.495  [arb]  AppArbiter 1.20.92 started (event-driven; active: NGate, IVA Connect; services: ngatetunservice)'
$ev92d = @(Get-NewLogEvents @($mnStart) $seen54 $false)
Ok 'AppArbiter <версия> started -> событие monitor с версией' ($ev92d.Count -eq 1 -and $ev92d[0].Kind -eq 'monitor' -and $ev92d[0].Text -eq '1.20.92')
$seen92 = New-Object 'System.Collections.Generic.HashSet[string]'
$ev92e = @(Get-NewLogEvents @($svStart, $mnStart) $seen92 $true)
Ok 'первый проход (FirstPass): новые виды тоже молчат' ($ev92e.Count -eq 0 -and $seen92.Count -eq 2)
Ok 'Update-State: событие monitor -> балун «Монитор запущен (<версия>)»' ($upd54.Contains("if (`$ev.Kind -eq 'monitor')") -and $upd54.Contains('Монитор запущен ($($ev.Text))'))
Ok 'Update-State: событие svc идёт под заголовком о службах (ветка service без конфликта)' ($upd54.Contains("if (`$ev.Kind -eq 'conflict')") -and $upd54.IndexOf("if (`$ev.Kind -eq 'monitor')") -lt $upd54.IndexOf('$notify.BalloonTipTitle = "${AppTitle}: службы"'))
Ok 'старого seenConflicts/seenServicePolicy больше нет' (-not $src.Contains('seenConflicts') -and -not $src.Contains('seenServicePolicy'))
Ok 'прунинг: Clear + перезаполнение текущим хвостом' ($upd54.Contains('$script:seenLogEvents.Clear()') -and $upd54.Contains('foreach ($l in $logLines) { [void]$script:seenLogEvents.Add($l) }'))
Ok 'Get-LogTail: читает последние 64 КБ (Seek с конца)' ($src.Contains('$take = [Math]::Min([int64]$len, [int64]65536)') -and $src.Contains('[System.IO.SeekOrigin]::Begin'))
Ok 'Get-MonitorTaskState: кэш 15 с' ($src.Contains('$script:taskStateCacheUntil = (Get-Date).AddSeconds(15)') -and $src.Contains('if ((Get-Date) -lt $script:taskStateCacheUntil) { return $script:taskStateCache }'))

Write-Host '--- находка 55: пустой folder — правило по одному имени ---'
$fnAl = $ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq 'Test-LearnedRuleAllowed' }, $true) | Select-Object -First 1
Ok 'Test-LearnedRuleAllowed найдена' ($null -ne $fnAl)
if ($fnAl) { . ([ScriptBlock]::Create($fnAl.Extent.Text)) }
Ok 'ignore + пустой путь -> нельзя' ((Test-LearnedRuleAllowed 'ignore' '') -eq $false)
Ok 'ignore + пробелы -> нельзя' ((Test-LearnedRuleAllowed 'ignore' '   ') -eq $false)
Ok 'monitor + пустой путь -> можно' ((Test-LearnedRuleAllowed 'monitor' '') -eq $true)
Ok 'ignore + путь -> можно' ((Test-LearnedRuleAllowed 'ignore' 'C:\Happ') -eq $true)
Ok 'диалог: предупреждение при пустом пути' ($rpd.Contains('путь процесса неизвестен (монитор не смог его прочитать)') -and $rpd.Contains('для ВСЕХ процессов с именем $name'))
Ok 'диалог: при пустом пути кнопка по умолчанию — Отмена' ($rpd.Contains("if (`$emptyFolder) { `$defBtn = [System.Windows.Forms.MessageBoxDefaultButton]::Button3 }") -and $rpd.Contains('[System.Windows.Forms.MessageBoxDefaultButton]::Button1'))
Ok 'ignore без пути не сохраняется (проверка + лог + возврат pending)' ($rpd.Contains('if (-not (Test-LearnedRuleAllowed $action $folder))') -and $rpd.Contains('не сохранено «не реагировать» без пути') -and $rpd -match 'Test-LearnedRuleAllowed \$action \$folder\)\) \{[\s\S]{0,600}Set-Content -Path \$PendingPath -Value \$pRaw')
Ok 'ignore без пути: балун-предупреждение' ($rpd.Contains('«не реагировать» по одному имени отключило бы защиту для всех $name'))

Write-Host '--- находка 68: Local-мутекс трея, ошибки Start-Process ---'
Ok 'трей: локальный мутекс Local\AppArbiterTray_v1' ($src.Contains("New-Object System.Threading.Mutex(`$false, 'Local\AppArbiterTray_v1')"))
Ok 'трей: мутекс монитора остался Global' ($src.Contains('Global\AppArbiterMonitor_v1'))
Ok 'трей: нет Global-мутекса трея' (-not $src.Contains('Global\AppArbiterTray_v1'))
$unprotected68 = @([regex]::Matches($src, '(?m)^\s*(?:try\s*\{\s*)?Start-Process[^\r\n]*') | Where-Object { $_.Value -notmatch '-ErrorAction Stop' })
Ok 'трей: все Start-Process с -ErrorAction Stop' ($unprotected68.Count -eq 0)
Ok 'трей: ошибка ссылки пишется в лог' ($src.Contains('ссылка: не удалось открыть'))

Write-Host "итог: $script:pass ok, $script:fail FAIL"
if ($script:fail -gt 0) { exit 1 }
