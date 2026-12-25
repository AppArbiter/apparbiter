# install-flow-test.ps1 — какие сообщения печатает установка и в каком порядке.
# Windows-команды (задачи, права, копирование) заменены заглушками: проверяется
# только последовательность шагов и то, где выполняется поиск программ.

$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
$src = [System.IO.File]::ReadAllText((Join-Path $repo 'AppArbiterSetup.ps1'))

function Get-FunctionText([string]$name) {
    $ast = [System.Management.Automation.Language.Parser]::ParseInput($src, [ref]$null, [ref]$null)
    $fn = $ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq $name }, $true) | Select-Object -First 1
    if (-not $fn) { throw "функция $name не найдена" }
    return $fn.Extent.Text
}

# реальные функции: ход установки, поиск программ и сообщения о долгих операциях
foreach ($name in @('Invoke-Install', 'Resolve-ComponentsParam', 'Get-ComponentsLabel', 'Get-ClientGroup', 'Resolve-InteractiveSelection',
                    'Ensure-LauncherLists', 'Start-StepNotice', 'Stop-StepNotice', 'Get-ExeIndex', 'Reset-ExeIndex',
                    'Find-AnyExe', 'Get-InstalledLauncherApps', 'Build-LauncherAppList', 'Build-PersonalLauncherList',
                    'Test-InteractiveInstall', 'Write-InstallLog')) {
    . ([scriptblock]::Create((Get-FunctionText $name)))
}

# вывод пишется в список: проверяем порядок, а не консоль
$script:log = New-Object System.Collections.ArrayList
function Show-Title([string]$t)  { [void]$script:log.Add("=== $t ===") }
function Show-Info([string]$t)   { [void]$script:log.Add($t) }
function Show-Ok([string]$t)     { [void]$script:log.Add("[ok] $t") }
function Show-Warn([string]$t)   { [void]$script:log.Add("[!] $t") }
function Show-Err([string]$t)    { [void]$script:log.Add("[x] $t") }

# параметры установщика
$TrayOnly = $false; $Silent = $false; $Clients = ''; $Launchers = ''; $LauncherLocations = ''
$Components = ''; $TaskName = 'AppArbiterMonitor'; $InstallDir = $repo
$script:DataDir = Join-Path ([System.IO.Path]::GetTempPath()) 'apparbiter-flow'
$ComponentChoices = @(
    @{ key = 'all'; label = 'Watch + Gate' }, @{ key = 'guard'; label = 'Watch' }, @{ key = 'launcher'; label = 'Gate' }
)
$DefaultActive = @('happ', 'ngate')

# заглушки вместо окон, служб, прав и копирования
$script:Pick = 'all'
$script:AdminAsked = 0
$script:Trace = New-Object System.Collections.ArrayList
$script:LauncherStepRan = 0
$script:LauncherListsReady = $false
$script:LauncherApps = @()
$script:PersonalLauncherApps = @()
$script:PersonalLauncherFallback = @(@{ id = 'happ'; label = 'Happ'; patterns = @('Happ.exe') })
function Show-Intro([bool]$useGui) { [void]$script:Trace.Add('intro'); return $true }
function Select-Components([bool]$useGui) { [void]$script:Trace.Add('components'); return $script:Pick }
function Assert-Admin([string]$act) { [void]$script:Trace.Add('admin'); $script:AdminAsked++ }
function Get-Catalog { return @([pscustomobject]@{ id = 'happ'; label = 'Happ'; defaultGroup = 'personal'; match = @([pscustomobject]@{ name = 'happ' }) }) }
function Select-Clients($clients, [string]$title, $preselect, [bool]$useGui, [bool]$ShowNote = $true) { return @('happ') }
function Resolve-LauncherSelection([bool]$useGui, [int]$step, [int]$total) {
    $script:LauncherStepRan++
    return @{ apps = @(); locations = @('desktop'); ctor = $false; guard = @{ enabled = $false } }
}
function Get-ClientServices($cat, $active) { return ,@() }
function Stop-ScheduledTask { param($TaskName, $ErrorAction) }
function Stop-MonitorProcesses { }
function Set-DataAcl { }
function Copy-RuntimeFiles { }
function Copy-Documentation { }
function Get-ExistingConfig { return $null }
function Build-Config($selection, $existing) { return @{} }
function Save-Config($cfg) { }
function Set-DataFilesAcl { }
function Register-MonitorTask { }
function New-TrayShortcut { }
function Start-ScheduledTask { param($TaskName) }
function Start-TrayNow { }
function Get-ScheduledTask { param($TaskName) return [pscustomobject]@{ State = 'Running' } }
function Copy-LauncherRuntime { }
function Install-Launchers($sel) { }
function Start-Sleep { param($Milliseconds, $Seconds) }

# индекс exe строится по пустому каталогу: сам обход здесь не проверяется (см. exe-index-test.ps1)
$emptyRoot = Join-Path ([System.IO.Path]::GetTempPath()) ('apparbiter-flow-root-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $emptyRoot -Force | Out-Null
$env:ProgramFiles = $emptyRoot
[System.Environment]::SetEnvironmentVariable('ProgramFiles(x86)', $emptyRoot, [System.EnvironmentVariableTarget]::Process)
$env:LOCALAPPDATA = $emptyRoot

$script:pass = 0; $script:fail = 0
function Ok([string]$name, [bool]$cond) {
    if ($cond) { $script:pass++; Write-Host "  ok   $name" } else { $script:fail++; Write-Host "  FAIL $name" }
}
function Index-Of([string]$prefix) {
    for ($i = 0; $i -lt $script:log.Count; $i++) { if ($script:log[$i].StartsWith($prefix)) { return $i } }
    return -1
}
function Count-Of([string]$prefix) { return @($script:log | Where-Object { $_.StartsWith($prefix) }).Count }
function Run-Install([string]$pick) {
    $script:Pick = $pick
    $script:log.Clear()
    $script:Trace.Clear()
    $script:AdminAsked = 0
    $script:LauncherStepRan = 0
    $script:LauncherListsReady = $false
    Reset-ExeIndex
    Invoke-Install
}

try {
    Write-Host '--- Watch + Gate ---'
    Run-Install 'all'
    Ok 'запрошены права администратора' ($script:AdminAsked -eq 1)
    Ok 'состав напечатан' ((Count-Of 'Состав установки: Watch + Gate') -eq 1)
    Ok 'окно ярлыков вызвано' ($script:LauncherStepRan -eq 1)
    Ok 'поиск программ выполнен один раз' ((Count-Of 'Ищу установленные программы') -eq 1)
    Ok 'итог поиска напечатан' ((Count-Of 'Программы каталога найдены') -eq 1)
    Ok 'поиск — до копирования файлов' ((Index-Of 'Ищу установленные программы') -lt (Index-Of 'Останавливаю монитор'))
    Ok 'сообщение перед правами и копированием' ((Count-Of 'Останавливаю монитор') -eq 1)
    Ok 'итог копирования напечатан' ((Count-Of 'Файлы скопированы') -eq 1)
    Ok 'сообщение перед ожиданием монитора' ((Count-Of 'Запускаю монитор и жду до 3 секунд') -eq 1)
    Ok 'ожидание — после копирования' ((Index-Of 'Запускаю монитор и жду') -gt (Index-Of 'Файлы скопированы'))
    Ok 'монитор активен' ((Count-Of '[ok] AppArbiter активен.') -eq 1)
    Ok 'установка завершена' ((Count-Of '[ok] Установка завершена.') -eq 1)

    Write-Host '--- только Watch ---'
    Run-Install 'guard'
    Ok 'состав напечатан' ((Count-Of 'Состав установки: Watch') -eq 1)
    Ok 'поиск программ не выполняется' ((Count-Of 'Ищу установленные программы') -eq 0)
    Ok 'окно ярлыков не вызывается' ($script:LauncherStepRan -eq 0)
    Ok 'копирование и запуск монитора на месте' (((Count-Of 'Останавливаю монитор') -eq 1) -and ((Count-Of 'Запускаю монитор и жду') -eq 1))

    Write-Host '--- только Gate ---'
    Run-Install 'launcher'
    Ok 'права администратора запрашиваются и для «только Gate» (находка 21)' ($script:AdminAsked -eq 1)
    Ok 'поиск программ выполняется перед окном ярлыков' ((Count-Of 'Ищу установленные программы') -eq 1)
    Ok 'сообщение перед ярлыками' ((Count-Of 'Настраиваю папку данных и создаю ярлыки') -eq 1)
    Ok 'часть монитора пропущена' ((Count-Of 'Останавливаю монитор') -eq 0)
    Ok 'установка завершена' ((Count-Of '[ok] Установка завершена.') -eq 1)

    Write-Host '--- параметры без диалогов ---'
    $script:Pick = 'all'
    $Silent = $true; $Clients = 'default'
    $script:log.Clear(); $script:LauncherListsReady = $false
    Reset-ExeIndex
    function Resolve-ClientParam([string]$spec, $cat) { return @{ active = @('happ') } }
    function Resolve-LauncherParam([string]$spec, [string]$locSpec) { return @{ apps = @(); locations = @('desktop'); ctor = $false } }
    Invoke-Install
    Ok 'тихая установка: состав «только Watch» по умолчанию' ((Count-Of 'Состав установки: Watch') -eq 1)
    Ok 'тихая установка: поиск не выполняется' ((Count-Of 'Ищу установленные программы') -eq 0)
    Ok 'тихая установка завершена' ((Count-Of '[ok] Установка завершена.') -eq 1)
} finally {
    $Silent = $false; $Clients = ''
    Remove-Item -LiteralPath $emptyRoot -Recurse -Force -ErrorAction SilentlyContinue
    Remove-Item -LiteralPath $script:DataDir -Recurse -Force -ErrorAction SilentlyContinue
}

Write-Host "итог: $script:pass ok, $script:fail FAIL"

Write-Host '--- права администратора: до диалогов и безусловно ---'
$instSrc = Get-FunctionText 'Invoke-Install'
$updSrc = Get-FunctionText 'Invoke-Update'
Ok 'Install: Assert-Admin без условия $wantGuard' (-not ($instSrc -match 'if \(\$wantGuard\) \{ Assert-Admin'))
Ok 'Install: Assert-Admin до экрана-знакомства' (($instSrc.IndexOf("Assert-Admin 'Install'") -ge 0) -and ($instSrc.IndexOf("Assert-Admin 'Install'") -lt $instSrc.IndexOf('Show-Intro')))
Ok 'Install: Assert-Admin до выбора состава' ($instSrc.IndexOf("Assert-Admin 'Install'") -lt $instSrc.IndexOf('Select-Components'))
Ok 'Install: Assert-Admin до шага ярлыков и копирования' ($instSrc.IndexOf("Assert-Admin 'Install'") -lt $instSrc.IndexOf('Copy-LauncherRuntime'))
Ok 'Install: нет комментария «Без сторожа админ не нужен»' (-not $instSrc.Contains('Без сторожа админ не нужен'))
Ok 'Update: Assert-Admin безусловный (не под if)' (-not ($updSrc -match 'if \(\$wantGuard\) \{[^}]*Assert-Admin'))
Ok 'Update: Assert-Admin до остановки монитора' (($updSrc.IndexOf("Assert-Admin 'Update'") -ge 0) -and ($updSrc.IndexOf("Assert-Admin 'Update'") -lt $updSrc.IndexOf('Stop-ScheduledTask')))
Ok 'Update: Assert-Admin до Set-DataAcl и копирования' (($updSrc.IndexOf("Assert-Admin 'Update'") -lt $updSrc.IndexOf("Set-DataAcl`r`n")) -and ($updSrc.IndexOf("Assert-Admin 'Update'") -lt $updSrc.IndexOf('Copy-LauncherRuntime')))

Write-Host '--- диалог шага ярлыков (сторож личного VPN) ---'
$gui = Get-FunctionText 'Select-LaunchersGui'
Ok 'диалог: пустой хост сторожа не закрывает шаг молча' ($gui.Contains("`$form.DialogResult = [System.Windows.Forms.DialogResult]::None") -and $gui.Contains('continue'))
Ok 'диалог: помещается в экран (AutoScroll + WorkingArea)' ($gui.Contains('PrimaryScreen.WorkingArea') -and $gui.Contains('AutoScroll = $true'))
Ok 'диалог: сторож заменяет обычный ярлык программы' ($gui.Contains('$apps = @($apps | Where-Object { $_ -ne $guard.appId })'))
Ok 'диалог: выбор шага пишется в install.log' ($gui.Contains('шаг ярлыков:'))
Ok 'обычные ярлыки отделены в подписи' ($gui.Contains('проверка страны = RU'))
$con = Get-FunctionText 'Resolve-PersonalGuardConsole'
Ok 'консоль: хост сторожа переспрашивается' ($con.Contains('for ($try = 0'))
Ok 'консоль: вопрос про хост называет пример mob22.example.com' ($con.Contains("Read-Host 'Рабочий хост (имя или IP, например mob22.example.com)'"))
Ok 'консоль: вводный текст называет пример mob22.example.com' ($con.Contains('например, mob22.example.com (внутренний адрес рабочего портала)'))
Ok 'окно: подсказка сторожа называет пример mob22.example.com' ($gui.Contains('например, mob22.example.com'))
Ok 'окно: «Что это?» называет пример mob22.example.com' ($gui.Contains('(например, mob22.example.com)'))
Ok 'консоль: список поддерживаемых личных VPN (например, Happ)' ($con.Contains('из списка поддерживаемых личных VPN (например, Happ)') -and -not $con.Contains('Happ или INCY'))
Ok 'окно: «Что это?» — список поддерживаемых личных VPN (например, Happ)' ($gui.Contains('из списка поддерживаемых личных VPN (например, Happ)') -and -not $gui.Contains('(Happ, INCY)'))
Ok 'консоль: порт — подсказка Enter — 443' ($con.Contains("Read-Host 'Порт (Enter — 443)'"))

Write-Host '--- шаг ярлыков: программы отмечены по умолчанию ---'
Ok 'диалог: элементы списка отмечены по умолчанию' ($gui -match 'Items\.Add\([^\r\n]*\$true\)')
Ok 'диалог: подпись сообщает, что выбраны все программы' ($gui.Contains('все программы выбраны по умолчанию'))
$hasConsole = $src.Contains('function Select-LaunchersConsole')
Ok 'консоль: Select-LaunchersConsole определена (вызов не висит)' $hasConsole
if ($hasConsole) {
    . ([scriptblock]::Create((Get-FunctionText 'Select-LaunchersConsole')))
    . ([scriptblock]::Create((Get-FunctionText 'Show-LauncherStepText')))
    $script:LauncherApps = @(
        @{ id = 'ngate'; label = 'NGate'; exePath = 'C:\Tools\ngateclient.exe' },
        @{ id = 'onyx';  label = 'Onyx';  exePath = 'C:\Tools\Onyx.exe' }
    )
    $script:ReadAnswers = New-Object System.Collections.Queue
    function Read-Host([string]$Prompt) { if ($script:ReadAnswers.Count -gt 0) { return $script:ReadAnswers.Dequeue() } return '' }
    function Resolve-PersonalGuardConsole { return @{ enabled = $false } }
    $script:ReadAnswers.Enqueue(''); $script:ReadAnswers.Enqueue(''); $script:ReadAnswers.Enqueue('')
    $consoleAll = Select-LaunchersConsole 'Шаг 3 из 3 — ярлыки'
    Ok 'консоль: Enter выбирает все программы' ((@($consoleAll.apps) -join ',') -eq 'ngate,onyx')
    Ok 'консоль: места по умолчанию — рабочий стол' ((@($consoleAll.locations) -join ',') -eq 'desktop')
    $script:ReadAnswers.Enqueue('0'); $script:ReadAnswers.Enqueue('')
    $consoleNone = Select-LaunchersConsole 'Шаг 3 из 3 — ярлыки'
    Ok 'консоль: 0 — пропустить шаг' (@($consoleNone.apps).Count -eq 0)
    $script:ReadAnswers.Enqueue('2'); $script:ReadAnswers.Enqueue(''); $script:ReadAnswers.Enqueue('')
    $consoleOne = Select-LaunchersConsole 'Шаг 3 из 3 — ярлыки'
    Ok 'консоль: номерами выбираются отдельные программы' ((@($consoleOne.apps) -join ',') -eq 'onyx')
}

Write-Host '--- списки ярлыков: CLI-ядра не предлагаются ---'
# xray / sing-box — ядра Happ, найденные поиском exe внутри его папки:
# в списке ярлыков и в выпадающем списке сторожа их быть не должно (находка 72).
Reset-ExeIndex
$script:ExeIndexCache = @{ happ = 'C:\Program Files\FlyFrogLLC\Happ\Happ.exe'; xray = 'C:\Program Files\FlyFrogLLC\Happ\core\xray.exe'; 'sing-box' = 'C:\Program Files\FlyFrogLLC\Happ\tun\sing-box.exe' }
$script:ExeIndexReady = $true
$catCli = @(
    [pscustomobject]@{ id = 'happ'; label = 'Happ'; defaultGroup = 'personal'; match = @([pscustomobject]@{ name = 'Happ' }) },
    [pscustomobject]@{ id = 'xray'; label = 'Xray-core CLI'; defaultGroup = 'personal'; noLauncher = $true; match = @([pscustomobject]@{ name = 'xray' }) },
    [pscustomobject]@{ id = 'singbox'; label = 'sing-box CLI'; defaultGroup = 'personal'; noLauncher = $true; match = @([pscustomobject]@{ name = 'sing-box' }) }
)
$launcherList = @(Get-InstalledLauncherApps $catCli)
Ok 'список ярлыков: CLI-ядра исключены' ((@($launcherList | Where-Object { $_.id -in @('xray','singbox') }).Count -eq 0))
Ok 'список ярлыков: GUI-клиент остался' ((@($launcherList | Where-Object { $_.id -eq 'happ' }).Count -eq 1))
$guardList = @(Build-PersonalLauncherList $catCli)
Ok 'сторож: выпадающий список без CLI-ядер' ((@($guardList | Where-Object { $_.id -in @('xray','singbox') }).Count -eq 0))
Ok 'сторож: Happ доступен' ((@($guardList | Where-Object { $_.id -eq 'happ' }).Count -eq 1))
Reset-ExeIndex

Write-Host '--- списки ярлыков: один элемент остаётся массивом (unroll PowerShell) ---'
# Если Build-PersonalLauncherList вернул 1 элемент, PowerShell разворачивает массив в
# голую хеш-таблицу: $list[0] становится $null (поиск ключа 0), и сторож терял appId.
function UnrollDemo { return @(@{ id = 'happ' }) }
$demo = UnrollDemo
Ok 'демо: одиночный результат функции разворачивается' ($demo -is [hashtable] -and $null -eq $demo[0])
$script:LauncherListsReady = $false
Reset-ExeIndex
$script:ExeIndexCache = @{ happ = 'C:\Program Files\FlyFrogLLC\Happ\Happ.exe'; xray = 'C:\Program Files\FlyFrogLLC\Happ\core\xray.exe'; 'sing-box' = 'C:\Program Files\FlyFrogLLC\Happ\tun\sing-box.exe' }
$script:ExeIndexReady = $true
$catOne = @(
    [pscustomobject]@{ id = 'happ'; label = 'Happ'; defaultGroup = 'personal'; match = @([pscustomobject]@{ name = 'Happ' }) },
    [pscustomobject]@{ id = 'xray'; label = 'Xray-core CLI'; defaultGroup = 'personal'; noLauncher = $true; match = @([pscustomobject]@{ name = 'xray' }) },
    [pscustomobject]@{ id = 'singbox'; label = 'sing-box CLI'; defaultGroup = 'personal'; noLauncher = $true; match = @([pscustomobject]@{ name = 'sing-box' }) }
)
Ensure-LauncherLists $catOne $false
Ok 'Ensure: личный список — массив' ($script:PersonalLauncherApps -is [array])
Ok 'Ensure: обычный список — массив' ($script:LauncherApps -is [array])
Ok 'Ensure: личный список из 1 — индексация даёт id' (@($script:PersonalLauncherApps)[0].id -eq 'happ')
Ok 'Ensure: обычный список из 1 — индексация даёт id' (@($script:LauncherApps)[0].id -eq 'happ')
$script:LauncherListsReady = $false
Reset-ExeIndex
$srcEnsure = Get-FunctionText 'Ensure-LauncherLists'
Ok 'Ensure: оборачивает оба списка в @()' ($srcEnsure.Contains('@(Build-LauncherAppList') -and $srcEnsure.Contains('@(Build-PersonalLauncherList'))

Write-Host '--- находка 38: -Action Validate при установке «только Watch» ---'
foreach ($n in @('Get-EntryValue', 'Test-LaunchersFile', 'Get-ValidateOk')) { . ([scriptblock]::Create((Get-FunctionText $n))) }
$vRoot = Join-Path ([System.IO.Path]::GetTempPath()) ('arb-validate-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $vRoot -Force | Out-Null
$vApp = Join-Path $vRoot 'app.exe'
Set-Content -LiteralPath $vApp -Value 'x' -Encoding ASCII
$vMiss = Test-LaunchersFile (Join-Path $vRoot 'absent.json')
Ok 'validate: нет launchers.json → present=false' (-not [bool]$vMiss.present)
Ok 'validate: нет launchers.json → ok=true (не ошибка)' ((Get-ValidateOk $true $vMiss) -eq $true)
Ok 'validate: нет launchers.json → ошибок в issues нет' (@($vMiss.issues | Where-Object { $_.level -eq 'error' }).Count -eq 0)
Ok 'validate: ошибка config.json → ok=false даже без launchers.json' ((Get-ValidateOk $false $vMiss) -eq $false)
$vBroken = Join-Path $vRoot 'broken.json'
Set-Content -LiteralPath $vBroken -Value '{ not json' -Encoding UTF8
$vB = Test-LaunchersFile $vBroken
Ok 'validate: битый launchers.json → ok=false' ((Get-ValidateOk $true $vB) -eq $false)
$vBad = Join-Path $vRoot 'bad.json'
@{ version = 3; apps = @(@{ id = 'a'; label = 'A'; exePath = $vApp; check = @{ host = @{ enabled = $true; method = 'dig'; host = 'h'; expect = 'up' }; onFail = 'block' } }) } |
    ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $vBad -Encoding UTF8
$vB2 = Test-LaunchersFile $vBad
Ok 'validate: некорректная запись launchers.json → ok=false' ((Get-ValidateOk $true $vB2) -eq $false)
$vGood = Join-Path $vRoot 'good.json'
@{ version = 3; apps = @(@{ id = 'a'; label = 'A'; exePath = $vApp; locations = @('desktop'); check = @{ country = @{ enabled = $true; mode = 'allow'; code = 'RU' }; host = @{ enabled = $false }; onFail = 'block' } }) } |
    ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $vGood -Encoding UTF8
$vG = Test-LaunchersFile $vGood
Ok 'validate: валидный launchers.json → ok=true' ((Get-ValidateOk $true $vG) -eq $true)
$vRange = Join-Path $vRoot 'range.json'
@{ version = 3; apps = @(@{ id = 'r'; label = 'R'; exePath = $vApp; locations = @('desktop'); check = @{ country = @{ enabled = $false }; host = @{ enabled = $true; method = 'tcp'; host = 'h'; port = 70000; url = ''; expect = 'up'; timeoutSec = 99 }; onFail = 'block' } }) } |
    ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $vRange -Encoding UTF8
$vR = Test-LaunchersFile $vRange
Ok 'validate: port 70000 → ok=false (находка 51)' ((-not [bool]$vR.ok) -and (@($vR.issues | Where-Object { $_.text -match 'host\.port' }).Count -ge 1))
Ok 'validate: timeoutSec 99 → ok=false (находка 51)' (@($vR.issues | Where-Object { $_.text -match 'host\.timeoutSec' }).Count -ge 1)
$vRangeOk = Join-Path $vRoot 'range-ok.json'
@{ version = 3; apps = @(@{ id = 'r'; label = 'R'; exePath = $vApp; locations = @('desktop'); check = @{ country = @{ enabled = $false }; host = @{ enabled = $true; method = 'tcp'; host = 'h'; port = 65535; url = ''; expect = 'up'; timeoutSec = 30 }; onFail = 'block' } }) } |
    ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $vRangeOk -Encoding UTF8
$vRO = Test-LaunchersFile $vRangeOk
Ok 'validate: границы 65535/30 валидны' ([bool]$vRO.ok)
Remove-Item -LiteralPath $vRoot -Recurse -Force -ErrorAction SilentlyContinue
$ivSrc = Get-FunctionText 'Invoke-Validate'
Ok 'validate: итог считается через Get-ValidateOk' ($ivSrc.Contains('$ok = Get-ValidateOk $configOk $l'))
Ok 'validate: JSON — код 0 при ok, 1 при ошибке' ($ivSrc.Contains('if ($ok) { exit 0 } else { exit 1 }'))
Ok 'validate: отсутствие launchers.json — предупреждение, не ошибка' ($ivSrc.Contains("if (-not `$l.present) { Show-Warn 'launchers.json не найден — ярлыки не настроены' }"))

Write-Host '--- находка 39: Update -Silent поднимает трей, если он был ---'
foreach ($n in @('Invoke-Update', 'Get-TrayProcesses', 'Test-TrayRunning')) { . ([scriptblock]::Create((Get-FunctionText $n))) }
$script:UpdTrayStarts = 0
$script:UpdTrayStops = 0
$script:UpdProcs = @()
function Get-InstalledComponents { return 'guard' }
function Stop-TrayProcesses { $script:UpdTrayStops++ }
function Start-TrayNow { param([string]$Dir = '') $script:UpdTrayStarts++ }
function Get-CimInstance { param([string]$ClassName, [string]$Filter) return $script:UpdProcs }
function Run-UpdateCase([bool]$silent, $procs) {
    $script:Silent = $silent
    $script:UpdProcs = $procs
    $script:UpdTrayStarts = 0
    $script:UpdTrayStops = 0
    Invoke-Update
}
$trayProc = [pscustomobject]@{ ProcessId = 4242; CommandLine = 'powershell.exe -File C:\ProgramData\AppArbiter\TrayIcon.ps1' }
$noProcs = @()
$script:UpdProcs = $trayProc
Ok 'трей: процесс TrayIcon.ps1 распознан' (Test-TrayRunning)
$script:UpdProcs = $noProcs
Ok 'трей: без процессов TrayIcon.ps1 — не запущен' (-not (Test-TrayRunning))
Run-UpdateCase $true $trayProc
Ok 'Update -Silent: трей был → Start-TrayNow вызван' ($script:UpdTrayStarts -eq 1)
Ok 'Update -Silent: трей был → Stop-TrayProcesses вызван' ($script:UpdTrayStops -eq 1)
Run-UpdateCase $true $noProcs
Ok 'Update -Silent: трея не было → Start-TrayNow не вызван' ($script:UpdTrayStarts -eq 0)
Run-UpdateCase $false $noProcs
Ok 'Update без -Silent: трея не было → Start-TrayNow вызван (регрессия)' ($script:UpdTrayStarts -eq 1)
Run-UpdateCase $false $trayProc
Ok 'Update без -Silent: трей был → Start-TrayNow вызван' ($script:UpdTrayStarts -eq 1)
$script:Silent = $false
$upd39 = Get-FunctionText 'Invoke-Update'
Ok 'Update: трей запоминается до остановки' (($upd39.IndexOf('Test-TrayRunning') -ge 0) -and ($upd39.IndexOf('Test-TrayRunning') -lt $upd39.IndexOf('Stop-TrayProcesses')))
Ok 'Update: Start-TrayNow по флагу трея или не-Silent' ($upd39.Contains('if ($trayWasRunning -or -not $Silent) { Start-TrayNow }'))

Write-Host '--- находка 40: отмена в GUI — не «WinForms недоступен» ---'
foreach ($n in @('Test-GuiCancelled', 'Select-Clients', 'Select-ClientsConsole', 'Select-Components', 'Select-ComponentsConsole')) {
    . ([scriptblock]::Create((Get-FunctionText $n)))
}
$script:GuiClientsResult = $null
$script:GuiComponentsResult = $null
$script:ReadHostCalls = 0
$script:ReadHostAnswer = ''
function Select-ClientsGui($clients, [string]$title, [string[]]$preselect, [bool]$ShowNote = $true) { return $script:GuiClientsResult }
function Select-ComponentsGui { return $script:GuiComponentsResult }
function Read-Host { param([string]$Prompt) $script:ReadHostCalls++; return $script:ReadHostAnswer }
$cliTest = @([pscustomobject]@{ id = 'happ'; label = 'Happ'; defaultGroup = 'personal' })
Ok 'отмена: сигнал @{cancelled} распознан' (Test-GuiCancelled @{ cancelled = $true })
Ok 'отмена: $null — не отмена (GUI недоступен)' (-not (Test-GuiCancelled $null))
Ok 'отмена: выбор — не отмена' (-not (Test-GuiCancelled @('happ')))
$script:GuiClientsResult = @{ cancelled = $true }
$script:ReadHostCalls = 0
$threw = $false; $ex = $null
try { [void](Select-Clients $cliTest 'T' @('happ') $true) } catch { $threw = $true; $ex = $_.Exception }
Ok 'Clients: отмена GUI бросает OperationCanceledException' ($threw -and ($ex -is [System.OperationCanceledException]) -and ($ex.Message -match 'Установка отменена'))
Ok 'Clients: при отмене GUI Read-Host не вызывается' ($script:ReadHostCalls -eq 0)
$script:GuiClientsResult = $null
$script:ReadHostCalls = 0
$script:ReadHostAnswer = 'all'
$rCli = Select-Clients $cliTest 'T' @() $true
Ok 'Clients: GUI=$null → консольный fallback (Read-Host вызван)' ($script:ReadHostCalls -eq 1)
Ok 'Clients: fallback вернул выбор' (@($rCli) -contains 'happ')
$script:GuiClientsResult = @('happ')
$script:ReadHostCalls = 0
$rCli2 = Select-Clients $cliTest 'T' @() $true
Ok 'Clients: выбор из GUI возвращён' (@($rCli2) -contains 'happ')
Ok 'Clients: при выборе GUI Read-Host не вызывается' ($script:ReadHostCalls -eq 0)
$script:GuiComponentsResult = @{ cancelled = $true }
$script:ReadHostCalls = 0
$threw = $false; $ex = $null
try { [void](Select-Components $true) } catch { $threw = $true; $ex = $_.Exception }
Ok 'Components: отмена GUI бросает OperationCanceledException' ($threw -and ($ex -is [System.OperationCanceledException]) -and ($ex.Message -match 'Установка отменена'))
Ok 'Components: при отмене GUI Read-Host не вызывается' ($script:ReadHostCalls -eq 0)
$script:GuiComponentsResult = $null
$script:ReadHostCalls = 0
$script:ReadHostAnswer = '2'
$rComp = Select-Components $true
Ok 'Components: GUI=$null → консольный fallback (Read-Host вызван)' ($script:ReadHostCalls -eq 1)
Ok 'Components: fallback вернул выбор' ($rComp -eq 'guard')
$script:GuiComponentsResult = 'launcher'
$script:ReadHostCalls = 0
$rComp2 = Select-Components $true
Ok 'Components: выбор из GUI возвращён' ($rComp2 -eq 'launcher')
Ok 'Components: при выборе GUI Read-Host не вызывается' ($script:ReadHostCalls -eq 0)
$scg = Get-FunctionText 'Select-ClientsGui'
Ok 'ClientsGui: отмена — отдельный сигнал' ($scg.Contains('return @{ cancelled = $true }'))
$scg2 = Get-FunctionText 'Select-ComponentsGui'
Ok 'ComponentsGui: отмена — отдельный сигнал' ($scg2.Contains('return @{ cancelled = $true }'))
Ok 'верхний catch: отмена — «Установка отменена.», код 0' ($src.Contains('} catch [System.OperationCanceledException] {') -and $src.Contains("Show-Info 'Установка отменена.'`r`n    exit 0"))

Write-Host '--- лог установщика ---'
$script:InstallLogFile = Join-Path ([System.IO.Path]::GetTempPath()) ('apparbiter-install-log-' + [guid]::NewGuid().ToString('N') + '.log')
Write-InstallLog 'тестовая строка лога'
$ilog = ''
if (Test-Path -LiteralPath $script:InstallLogFile) { $ilog = (Get-Content -LiteralPath $script:InstallLogFile -Raw) }
Ok 'install.log: файл создан и строка записана' ($ilog -match 'тестовая строка лога')
Remove-Item -LiteralPath $script:InstallLogFile -Force -ErrorAction SilentlyContinue

Write-Host '--- находка 43: Update на чистой машине отказывает ---'
. ([scriptblock]::Create((Get-FunctionText 'Get-InstalledComponents')))
. ([scriptblock]::Create((Get-FunctionText 'Invoke-Update')))
$script:InstGuard = $false; $script:InstLauncher = $false
function Get-ScheduledTask { param($TaskName, $ErrorAction) if ($script:InstGuard) { return [pscustomobject]@{ State = 'Running' } }; return $null }
function Test-Path { param([string]$Path, [switch]$LiteralPath) if ([string]$Path -like '*launchers') { return [bool]$script:InstLauncher }; return ([System.IO.File]::Exists([string]$Path) -or [System.IO.Directory]::Exists([string]$Path)) }
Ok 'installed: ничего не установлено — none' ((Get-InstalledComponents) -eq 'none')
$script:InstGuard = $true; $script:InstLauncher = $false
Ok 'installed: только сторож — guard' ((Get-InstalledComponents) -eq 'guard')
$script:InstGuard = $false; $script:InstLauncher = $true
Ok 'installed: только ярлыки — launcher' ((Get-InstalledComponents) -eq 'launcher')
$script:InstGuard = $true; $script:InstLauncher = $true
Ok 'installed: оба компонента — all' ((Get-InstalledComponents) -eq 'all')
$script:InstGuard = $false; $script:InstLauncher = $false
$script:log.Clear(); $script:AdminAsked = 0
$threw43 = $false; $msg43 = ''
try { Invoke-Update } catch { $threw43 = $true; $msg43 = $_.Exception.Message }
Ok 'Update на чистой машине: отказ с подсказкой Install' ($threw43 -and $msg43 -match 'не установлен' -and $msg43 -match '-Action Install')
Ok 'Update на чистой машине: права не запрашиваются' ($script:AdminAsked -eq 0)
Ok 'Update на чистой машине: нет ложной строки про config.json' (-not (($script:log -join ' ').Contains('config.json сохранён')))

Write-Host '--- находка 44: -Gui, -Components и порядок Assert-Admin ---'
Ok 'interactive: без параметров — true' (Test-InteractiveInstall $false '' '')
Ok 'interactive: -Silent → false' (-not (Test-InteractiveInstall $true '' ''))
Ok 'interactive: -Clients → false' (-not (Test-InteractiveInstall $false 'default' ''))
Ok 'interactive: -Components launcher → false' (-not (Test-InteractiveInstall $false '' 'launcher'))
Ok 'interactive: -Components guard → false' (-not (Test-InteractiveInstall $false '' 'guard'))
$inst44 = Get-FunctionText 'Invoke-Install'
Ok 'Invoke-Install: $interactive через Test-InteractiveInstall' ($inst44.Contains('$interactive = Test-InteractiveInstall $Silent $Clients $Components'))
# возвращаем заглушки после раздела находки 40
function Show-Intro([bool]$useGui) { [void]$script:Trace.Add('intro'); return $true }
function Select-Components([bool]$useGui) { [void]$script:Trace.Add('components'); return $script:Pick }
function Assert-Admin([string]$act) { [void]$script:Trace.Add('admin'); $script:AdminAsked++ }
$script:Components = ''
$script:InstGuard = $true
Run-Install 'all'
$ia = $script:Trace.IndexOf('admin'); $ii = $script:Trace.IndexOf('intro'); $ic = $script:Trace.IndexOf('components')
Ok 'Install: Assert-Admin до Show-Intro' ($ia -ge 0 -and $ii -gt $ia)
Ok 'Install: Assert-Admin до Select-Components' ($ia -ge 0 -and $ic -gt $ia)

Write-Host '--- находка 69: INSTALL.cmd и обёртки ---'
$cmdSrc = [IO.File]::ReadAllText((Join-Path $repo 'INSTALL.cmd'))
$wrapA = [IO.File]::ReadAllText((Join-Path $repo 'Install-AppArbiter.ps1'))
$wrapT = [IO.File]::ReadAllText((Join-Path $repo 'Install-Tray.ps1'))
Ok 'INSTALL: DisableDelayedExpansion' ($cmdSrc.Contains('setlocal EnableExtensions DisableDelayedExpansion'))
Ok 'INSTALL: проверка PowerShell до fltmc' (($cmdSrc.IndexOf('where powershell >nul 2>&1') -ge 0) -and ($cmdSrc.IndexOf('where powershell >nul 2>&1') -lt $cmdSrc.IndexOf('fltmc')))
Ok 'INSTALL: понятное сообщение без PowerShell' ($cmdSrc.Contains('PowerShell не найден'))
Ok 'INSTALL: апостроф в HERE экранируется' ($cmdSrc.Contains("%HERE:'=''%") -and $cmdSrc.Contains("-LiteralPath '%HERE_Q%'"))
Ok 'INSTALL: апостроф в пути к себе экранируется' ($cmdSrc.Contains("%SELF:'=''%") -and $cmdSrc.Contains("-FilePath '%SELF_Q%'"))
Ok 'обёртка Install-AppArbiter: возвращает код' ($wrapA -match '& \$setup -Action Install -Clients default\s+exit \$LASTEXITCODE')
Ok 'обёртка Install-Tray: возвращает код' ($wrapT -match '& \$setup -Action Install -Clients default -TrayOnly\s+exit \$LASTEXITCODE')

Write-Host "итог: $script:pass ok, $script:fail FAIL"
if ($script:fail -gt 0) { exit 1 }