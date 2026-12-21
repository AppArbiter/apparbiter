# launcher-guard-test.ps1 — разбор сторожа личного VPN без Windows.
# Проверяет Get-GuardSelection, New-GuardCheck и места ярлыков.

$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
$setup = Join-Path $repo 'AppArbiterSetup.ps1'
$src = [System.IO.File]::ReadAllText($setup)

function Get-FunctionText([string]$name) {
    $ast = [System.Management.Automation.Language.Parser]::ParseInput($src, [ref]$null, [ref]$null)
    $fn = $ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq $name }, $true) | Select-Object -First 1
    if (-not $fn) { throw "функция $name не найдена" }
    return $fn.Extent.Text
}

. ([scriptblock]::Create((Get-FunctionText 'Get-EntryValue')))
. ([scriptblock]::Create((Get-FunctionText 'New-GuardCheck')))
. ([scriptblock]::Create((Get-FunctionText 'Get-GuardSelection')))

$script:pass = 0; $script:fail = 0
function Ok([string]$name, [bool]$cond) {
    if ($cond) { $script:pass++; Write-Host "  ok   $name" } else { $script:fail++; Write-Host "  FAIL $name" }
}

Write-Host '--- хеш-таблица (GUI и консоль) ---'
$sel = @{
    apps = @('ngate'); locations = @('desktop', 'startmenu'); ctor = $false
    guard = @{ enabled = $true; appId = 'happ'; method = 'ping'; host = 'corp.example'; port = 443 }
}
$g = Get-GuardSelection $sel
Ok 'сторож распознан' ($null -ne $g)
Ok 'клиент' ($g.appId -eq 'happ')
Ok 'способ ping' ($g.method -eq 'ping')
Ok 'хост' ($g.host -eq 'corp.example')

Write-Host '--- выключен и неполный ---'
Ok 'enabled=false → нет' ($null -eq (Get-GuardSelection @{ guard = @{ enabled = $false; appId = 'happ'; host = 'x' } }))
Ok 'нет ключа guard → нет' ($null -eq (Get-GuardSelection @{ apps = @('ngate') }))
Ok 'пустой host → нет' ($null -eq (Get-GuardSelection @{ guard = @{ enabled = $true; appId = 'happ'; host = '' } }))
Ok 'пустой appId → нет' ($null -eq (Get-GuardSelection @{ guard = @{ enabled = $true; appId = ''; host = 'x' } }))
Ok 'null → нет' ($null -eq (Get-GuardSelection $null))

Write-Host '--- значения по умолчанию ---'
$g2 = Get-GuardSelection @{ guard = @{ enabled = $true; appId = 'happ'; host = 'x'; method = 'icmp'; port = 0 } }
Ok 'неизвестный способ → tcp' ($g2.method -eq 'tcp')
Ok 'порт 0 → 443' ($g2.port -eq 443)
$g3 = Get-GuardSelection @{ guard = @{ enabled = $true; appId = 'happ'; host = 'x'; method = 'http'; port = 70000; url = 'https://h/' } }
Ok 'порт 70000 → 443' ($g3.port -eq 443)
Ok 'url сохранён' ($g3.url -eq 'https://h/')
$g4 = Get-GuardSelection @{ guard = @{ enabled = $true; appId = 'happ'; host = 'x'; method = 'tcp'; port = 8443 } }
Ok 'порт 8443 сохранён' ($g4.port -eq 8443)

Write-Host '--- PSCustomObject ---'
$po = [pscustomobject]@{
    apps = @('ngate'); locations = @('desktop')
    guard = [pscustomobject]@{ enabled = $true; appId = 'incy'; method = 'tcp'; host = 'h'; port = 443 }
}
$g5 = Get-GuardSelection $po
Ok 'PSCustomObject распознан' ($null -ne $g5 -and $g5.appId -eq 'incy')

Write-Host '--- проверка хоста в конфиге ---'
$chk = New-GuardCheck 'ping' 'corp.example' 443 ''
Ok 'страна выключена' (-not $chk.country.enabled)
Ok 'хост включён' ($chk.host.enabled)
Ok 'ожидание down' ($chk.host.expect -eq 'down')
Ok 'onFail block' ($chk.onFail -eq 'block')
Ok 'хост записан' ($chk.host.host -eq 'corp.example')
$chk2 = New-GuardCheck 'http' 'corp.example' 8443 'https://corp.example/health'
Ok 'http: URL записан' ($chk2.host.url -eq 'https://corp.example/health')
Ok 'http: порт записан' ($chk2.host.port -eq 8443)

Write-Host '--- исходник установщика ---'
Ok 'guard определяется через Get-GuardSelection' ($src -match 'function Install-Launchers\(\$sel\)[\s\S]{0,900}Get-GuardSelection \$sel')
Ok 'нет проверки guard через PSObject в Get-GuardSelection' (-not (Get-FunctionText 'Get-GuardSelection').Contains('.PSObject.Properties.Name -contains ''guard'''))
Ok 'ярлык сторожа: рабочий стол' ($src -match 'guard = \$true\r?\n\s+locations = @\(''desktop''\)')
Ok 'дубликат клиента снимается' ($src.Contains('$entries = @($entries | Where-Object { $_.id -ne $ga.id })'))
Ok 'создание по местам записи' ($src.Contains('$locsForEntry = @($locations)'))
Ok 'лишний ярлык удаляется' ($src.Contains('Удалён лишний ярлык'))
Ok 'слияние учитывает места записи' ($src.Contains("`$hasOwnLocs = (`$e.ContainsKey('locations') -and `$e.locations)") -and $src.Contains('$locs = @(Get-MergedLauncherLocations $hasOwnLocs $ownLocs $locations $prevLocs)'))
Ok 'слияние сохраняет признак личного VPN' ($src.Contains("`$rec['guard'] = `$true"))

Write-Host '--- Install-Launchers целиком: запись сторожа ---'
# Заглушки файловой системы и COM: проверяем только то, что попадает в launchers.json.
foreach ($n in @('Get-PersonalLauncherApp', 'New-DefaultLauncherCheck', 'Get-MergedLauncherCheck', 'Get-MergedLauncherLocations', 'Install-Launchers')) { . ([scriptblock]::Create((Get-FunctionText $n))) }
function Show-Info([string]$t) { }
function Show-Ok([string]$t) { }
function Show-Warn([string]$t) { }
function Show-Err([string]$t) { Write-Host "  err: $t" }
function Show-Title([string]$t) { }
function Find-AnyExe($p) { foreach ($x in @($p)) { if ($x -like 'happ*') { return 'C:\Happ.exe' } }; return $null }
function Find-LauncherExe($a) { return $null }
function Get-LauncherApp($id) { return $null }
function Get-LauncherShortcutDir($loc) { return $null }
function New-LauncherShortcut($e, $loc, $sp) { return $true }
function Install-ShortcutBuilder($l) { }
$LauncherOldWarn = ''
$script:PersonalLauncherApps = @(@{ id = 'happ'; label = 'Happ'; patterns = @('happ.exe') })
$script:LauncherApps = @()
$script:DataDir = Join-Path ([System.IO.Path]::GetTempPath()) ('arb-guard-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Force $script:DataDir | Out-Null
$oldCountry = [ordered]@{ country = [ordered]@{ enabled = $true; mode = 'allow'; code = 'RU' }
                          host = [ordered]@{ enabled = $false; method = 'tcp'; host = ''; port = 443; url = ''; expect = 'up'; timeoutSec = 3 }
                          onFail = 'block' }
@{ version = 3; apps = @(
    [ordered]@{ id = 'ngate'; label = 'NGate'; exePath = 'C:\ngate.exe'; args = ''; check = $oldCountry; locations = @('desktop') },
    [ordered]@{ id = 'happ'; label = 'Happ'; exePath = 'C:\Happ.exe'; args = ''; check = $oldCountry; locations = @('desktop') }
) } | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath (Join-Path $script:DataDir 'launchers.json') -Encoding UTF8
Install-Launchers @{ apps = @(); locations = @('desktop'); ctor = $false
                     guard = @{ enabled = $true; appId = 'happ'; method = 'tcp'; host = 'corp.local'; port = 443; url = '' } }
$j = Get-Content -LiteralPath (Join-Path $script:DataDir 'launchers.json') -Raw | ConvertFrom-Json
$h = $j.apps | Where-Object { $_.id -eq 'happ' }
Ok 'запись сторожа создана' ($null -ne $h)
Ok 'сторож: проверка хоста включена' ($h.check.host.enabled)
Ok 'сторож: хост записан' ($h.check.host.host -eq 'corp.local')
Ok 'сторож: ожидание недоступен' ($h.check.host.expect -eq 'down')
Ok 'сторож: проверка страны выключена' (-not $h.check.country.enabled)
Ok 'сторож: запись помечена guard' ($h.guard -eq $true)
Ok 'сторож: рабочие записи сохранены' (@($j.apps | Where-Object { $_.id -eq 'ngate' }).Count -eq 1)
Write-Host '--- находка 34: «только конструктор» без программ и мест ---'
$script:CtorCalls = 0; $script:CtorArg = $null; $script:WarnLog = @(); $script:ShortcutCalls = @()
function Show-Warn([string]$t) { $script:WarnLog += [string]$t }
function Install-ShortcutBuilder($l) { $script:CtorCalls++; $script:CtorArg = @($l) }
function New-LauncherShortcut($e, $loc, $sp) { $script:ShortcutCalls += "$($e.id)@$loc"; return $true }
function Find-LauncherExe($a) { return 'C:\ngate.exe' }
function Get-LauncherApp($id) { return @{ id = $id; label = $id; proc = $id; dir = 'C:\x' } }
$script:DataDir = Join-Path ([System.IO.Path]::GetTempPath()) ('arb-ctor-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Force $script:DataDir | Out-Null

# 1) только конструктор: ни программ, ни мест
$script:CtorCalls = 0; $script:CtorArg = $null; $script:WarnLog = @(); $script:ShortcutCalls = @()
Install-Launchers @{ apps = @(); locations = @(); ctor = $true }
Ok 'только конструктор: Install-ShortcutBuilder вызван' ($script:CtorCalls -eq 1)
Ok 'только конструктор: места пустые — конструктор сам подставит desktop' (@($script:CtorArg).Count -eq 0)
Ok 'только конструктор: нет предупреждения «программы выбраны, но места»' (-not (($script:WarnLog -join ' ') -match 'программы выбраны, но места'))
Ok 'только конструктор: ярлыков программ нет' (@($script:ShortcutCalls).Count -eq 0)

# 2) программы есть, мест нет, конструктор запрошен
$script:CtorCalls = 0; $script:CtorArg = $null; $script:WarnLog = @(); $script:ShortcutCalls = @()
Install-Launchers @{ apps = @('ngate'); locations = @(); ctor = $true }
Ok 'программы без мест: предупреждение выведено' (($script:WarnLog -join ' ') -match 'программы выбраны, но места ярлыков не выбраны')
Ok 'программы без мест: ярлыки не созданы' (@($script:ShortcutCalls).Count -eq 0)
Ok 'программы без мест: конструктор всё равно установлен' ($script:CtorCalls -eq 1)
Ok 'программы без мест: нет лишнего «Ни один exe не найден»' (-not (($script:WarnLog -join ' ') -match 'Ни один exe не найден'))

# 3) программы и места — как раньше
$script:CtorCalls = 0; $script:CtorArg = $null; $script:WarnLog = @(); $script:ShortcutCalls = @()
Install-Launchers @{ apps = @('ngate'); locations = @('desktop'); ctor = $true }
Ok 'программы + desktop: ярлык создан' (@($script:ShortcutCalls) -contains 'ngate@desktop')
Ok 'программы + desktop: конструктор установлен' ($script:CtorCalls -eq 1)

# 4) программы без мест, без конструктора — только предупреждение, без «Ни один exe не найден»
$script:CtorCalls = 0; $script:WarnLog = @(); $script:ShortcutCalls = @()
Install-Launchers @{ apps = @('ngate'); locations = @(); ctor = $false }
Ok 'программы без мест и без конструктора: предупреждение одно' (($script:WarnLog -join ' ') -match 'места ярлыков не выбраны' -and -not (($script:WarnLog -join ' ') -match 'Ни один exe не найден'))

$il34 = Get-FunctionText 'Install-Launchers'
Ok 'находка 34: нет раннего return после «ярлыки не созданы»' (-not ($il34 -match "ярлыки не созданы\.'\s*\r?\n\s*return"))
Ok 'находка 34: выход по местам — только при наличии программ' ($il34 -match 'if \(\$locations\.Count -eq 0\) \{\s*\r?\n\s*if \(\$ids\.Count -gt 0\) \{')
Ok 'находка 34: Install-ShortcutBuilder подставляет desktop сам' ((Get-FunctionText 'Install-ShortcutBuilder') -match "if \(\`$locs\.Count -eq 0\) \{ \`$locs = @\('desktop'\) \}")
Write-Host '--- виток shortcut-card-and-gate-report: карточка начинается с типа программы ---'
$ctorSrc70 = [System.IO.File]::ReadAllText((Join-Path $repo 'AppArbiterShortcuts.ps1'))
Ok 'карточка: галок «Проверять страну/хост» больше нет' (-not $ctorSrc70.Contains('$cbCountry = New-Object') -and -not $ctorSrc70.Contains('$cbHost = New-Object'))
Ok 'карточка: есть переключатель типа «Рабочее ПО» / «Личное ПО»' ($ctorSrc70.Contains('$rbTypeWork = New-Object System.Windows.Forms.RadioButton') -and $ctorSrc70.Contains('$rbTypeWork.Text = ''Рабочее ПО''') -and $ctorSrc70.Contains('$rbTypePersonal = New-Object System.Windows.Forms.RadioButton') -and $ctorSrc70.Contains('$rbTypePersonal.Text = ''Личное ПО'''))
Ok 'карточка: смена типа показывает только нужный блок' ($ctorSrc70.Contains('$blkCountry.Visible = $isWork') -and $ctorSrc70.Contains('$blkHost.Visible = (-not $isWork)'))
Ok 'карточка: тип меняет разметку (Update-CardLayout)' ($ctorSrc70.Contains('function Update-CardLayout') -and $ctorSrc70.Contains('$rbTypeWork.add_CheckedChanged({ & $syncTypeFields })') -and $ctorSrc70.Contains('$rbTypePersonal.add_CheckedChanged({ & $syncTypeFields })'))
Ok 'карточка: при сохранении тип задаёт единственную проверку' ($ctorSrc70.Contains('$isWork = [bool]$rbTypeWork.Checked') -and $ctorSrc70.Contains('enabled = $isWork; mode = $mode; code = $code') -and $ctorSrc70.Contains('enabled = (-not $isWork); method = $method'))
Ok 'карточка: высота формы пересчитывается, а не фиксирована (640x642)' (-not $ctorSrc70.Contains('Size(640, 642)') -and $ctorSrc70.Contains('$dlg.ClientSize = New-Object System.Drawing.Size(640, $cardHeight)'))
Write-Host '--- карточка: один инпут «Хост или URL» ---'
Ok 'карточка: подпись «Хост или URL» с примером host22.example.com' ($ctorSrc70.Contains("'Хост или URL'") -and $ctorSrc70.Contains('host22.example.com или https://host22.example.com/health') -and -not $ctorSrc70.Contains('URL для HTTP 200'))
Ok 'карточка: второго поля для URL нет' (-not $ctorSrc70.Contains('$tUrl = New-Object') -and $ctorSrc70.Contains('Resolve-HostInput'))
Ok 'карточка: подсказка про личный VPN' ($ctorSrc70.Contains('Личный VPN: запуск разрешён, только когда рабочий хост не отвечает'))
Ok 'карточка: подсказка про запись с обеими проверками' ($ctorSrc70.Contains('В записи включены обе проверки. Для личнего ПО проверка страны при сохранении отключается.'))
Ok 'карточка: заголовок карточки личного VPN сохранён' ($ctorSrc70.Contains('(личный VPN)'))
Ok 'переключатель «доступен» не заблокирован' (-not $ctorSrc70.Contains('$rbUp.Enabled = $false'))
Ok 'expect не принудительно down при сохранении' (-not $ctorSrc70.Contains('and $cbHost.Checked) { $expect = ''down'' }'))
Ok 'guard сбрасывается, если проверка изменена' ($ctorSrc70.Contains('guard     = [bool]($Entry -and $Entry.guard -and (-not $isWork) -and ($expect -eq ''down''))'))
Write-Host '--- карточка: блок «Действия» ---'
Ok 'действия: «Если проверка пройдена» — список из двух пунктов' ($ctorSrc70.Contains('$cboSuccess.Items.Add(''Запустить программу'')') -and $ctorSrc70.Contains('$cboSuccess.Items.Add(''Спросить, запускать ли'')'))
Ok 'действия: «Если проверка не пройдена» — Не запускать / Спросить, запускать ли (+ Запустить всё равно только для старой записи)' ($ctorSrc70.Contains('[void]$cboFail.Items.Add(''Не запускать'')') -and $ctorSrc70.Contains('$cboFail.Items.Add(''Спросить, запускать ли'')') -and $ctorSrc70.Contains('$cboFail.Items.Add(''Запустить всё равно'')'))
Ok 'действия: старых формулировок нет' (-not $ctorSrc70.Contains('Спросить и разрешить запуск') -and -not $ctorSrc70.Contains('Запускать всегда'))
Ok 'действия: onSuccess пишется из списка' ($ctorSrc70.Contains('$cboSuccess.SelectedIndex -eq 1') -and $ctorSrc70.Contains('onSuccess = ''ask'''))
Ok 'способ: «HTTP-ответ 2xx/3xx», не «HTTP 200»' ($ctorSrc70.Contains("'HTTP-ответ 2xx/3xx'") -and -not $ctorSrc70.Contains("'HTTP 200'"))
Remove-Item -LiteralPath $script:DataDir -Recurse -Force -ErrorAction SilentlyContinue

Remove-Item -LiteralPath $script:DataDir -Recurse -Force -ErrorAction SilentlyContinue

Write-Host '--- находка 42: снятая с установки запись установщика удаляется с ярлыком ---'
$f42Root = Join-Path ([System.IO.Path]::GetTempPath()) ('arb-f42-' + [guid]::NewGuid().ToString('N'))
$f42Desk = Join-Path $f42Root 'desktop'
$f42Menu = Join-Path $f42Root 'programs/AppArbiter'
$f42Data = Join-Path $f42Root 'data'
New-Item -ItemType Directory -Path $f42Desk, $f42Menu, $f42Data -Force | Out-Null
function Get-LauncherShortcutDir([string]$loc) {
    if ($loc -eq 'startmenu') { return $f42Menu }
    return $f42Desk
}
$script:DataDir = $f42Data
Set-Content -LiteralPath (Join-Path $f42Desk 'A (проверка VPN).lnk') -Value 'x' -Encoding UTF8
Set-Content -LiteralPath (Join-Path $f42Menu 'A (проверка VPN).lnk') -Value 'x' -Encoding UTF8
Set-Content -LiteralPath (Join-Path $f42Desk 'B (проверка VPN).lnk') -Value 'x' -Encoding UTF8
@{ version = 3; apps = @(
    [ordered]@{ id = 'a'; label = 'A'; exePath = 'C:\a.exe'; args = ''; check = $oldCountry; locations = @('desktop', 'startmenu'); source = 'installer' },
    [ordered]@{ id = 'b'; label = 'B'; exePath = 'C:\b.exe'; args = ''; check = $oldCountry; locations = @('desktop'); source = 'ctor' }
) } | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath (Join-Path $f42Data 'launchers.json') -Encoding UTF8
$script:WarnLog = @(); $script:CtorCalls = 0; $script:ShortcutCalls = @()
Install-Launchers @{ apps = @(); locations = @('desktop'); ctor = $true }
$j42 = Get-Content -LiteralPath (Join-Path $f42Data 'launchers.json') -Raw -Encoding UTF8 | ConvertFrom-Json
Ok 'находка 42: снятая запись установщика удалена' (@($j42.apps | Where-Object { $_.id -eq 'a' }).Count -eq 0)
Ok 'находка 42: запись конструктора сохранена' (@($j42.apps | Where-Object { $_.id -eq 'b' }).Count -eq 1)
Ok 'находка 42: source конструктора сохранён' ((@($j42.apps | Where-Object { $_.id -eq 'b' })[0].source) -eq 'ctor')
Ok 'находка 42: ярлык A удалён с рабочего стола' (-not (Test-Path -LiteralPath (Join-Path $f42Desk 'A (проверка VPN).lnk')))
Ok 'находка 42: ярлык A удалён из Пуска' (-not (Test-Path -LiteralPath (Join-Path $f42Menu 'A (проверка VPN).lnk')))
Ok 'находка 42: ярлык B не тронут' (Test-Path -LiteralPath (Join-Path $f42Desk 'B (проверка VPN).lnk'))
Ok 'находка 42: удаление попало в предупреждение' (($script:WarnLog -join ' ') -match "Ярлык 'A' снят")

# выбранная запись установщика получает source=installer
@{ version = 3; apps = @([ordered]@{ id = 'ngate2'; label = 'NGate2'; exePath = 'C:\ngate2.exe'; args = ''; check = $oldCountry; locations = @('desktop'); source = 'ctor' }) } |
    ConvertTo-Json -Depth 8 | Set-Content -LiteralPath (Join-Path $f42Data 'launchers.json') -Encoding UTF8
$script:WarnLog = @(); $script:CtorCalls = 0; $script:ShortcutCalls = @()
Install-Launchers @{ apps = @('ngate'); locations = @('desktop'); ctor = $false }
$j42b = Get-Content -LiteralPath (Join-Path $f42Data 'launchers.json') -Raw -Encoding UTF8 | ConvertFrom-Json
$sel42 = @($j42b.apps | Where-Object { $_.id -eq 'ngate' })
Ok 'находка 42: выбранная запись помечена source=installer' ($sel42.Count -eq 1 -and $sel42[0].source -eq 'installer')
Ok 'находка 42: соседняя запись конструктора сохранена' (@($j42b.apps | Where-Object { $_.id -eq 'ngate2' }).Count -eq 1)

# старый файл без source — ничего не удаляется (как раньше)
$f42Legacy = Join-Path $f42Root 'legacy'
New-Item -ItemType Directory -Path $f42Legacy -Force | Out-Null
$script:DataDir = $f42Legacy
Set-Content -LiteralPath (Join-Path $f42Desk 'C (проверка VPN).lnk') -Value 'x' -Encoding UTF8
@{ version = 3; apps = @([ordered]@{ id = 'c'; label = 'C'; exePath = 'C:\c.exe'; args = ''; check = $oldCountry; locations = @('desktop') }) } |
    ConvertTo-Json -Depth 8 | Set-Content -LiteralPath (Join-Path $f42Legacy 'launchers.json') -Encoding UTF8
$script:WarnLog = @(); $script:CtorCalls = 0; $script:ShortcutCalls = @()
Install-Launchers @{ apps = @(); locations = @('desktop'); ctor = $true }
$j42c = Get-Content -LiteralPath (Join-Path $f42Legacy 'launchers.json') -Raw -Encoding UTF8 | ConvertFrom-Json
Ok 'находка 42: старая запись без source сохранена' (@($j42c.apps | Where-Object { $_.id -eq 'c' }).Count -eq 1)
Ok 'находка 42: старый ярлык без source не удалён' (Test-Path -LiteralPath (Join-Path $f42Desk 'C (проверка VPN).lnk'))
Ok 'находка 42: исходник помечает записи установщика' ($src.Contains("`$rec['source'] = 'installer'"))
Remove-Item -LiteralPath $f42Root -Recurse -Force -ErrorAction SilentlyContinue

Write-Host '--- находка 50: неизвестные поля, записи без id, атомарная запись ---'
$ctorSrc = [System.IO.File]::ReadAllText((Join-Path $repo 'AppArbiterShortcuts.ps1'))
function Get-CtorFunctionText([string]$name) {
    $ast = [System.Management.Automation.Language.Parser]::ParseInput($ctorSrc, [ref]$null, [ref]$null)
    $fn = $ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq $name }, $true) | Select-Object -First 1
    if (-not $fn) { throw "функция $name не найдена в AppArbiterShortcuts.ps1" }
    return $fn.Extent.Text
}
foreach ($n in @('Get-Prop', 'Get-List', 'ConvertTo-OrderedMap', 'ConvertTo-RangeInt', 'Read-Launchers', 'Save-Launchers', 'Test-LaunchersIssues')) {
    . ([scriptblock]::Create((Get-CtorFunctionText $n)))
}
$script:ShortcutLogLines = @()
function Add-LauncherLog([string]$m) { $script:ShortcutLogLines += [string]$m }
$f50Dir = Join-Path ([System.IO.Path]::GetTempPath()) ('arb-f50-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $f50Dir -Force | Out-Null
$f50Path = Join-Path $f50Dir 'launchers.json'
@{ version = 3; customTop = 'keep'; apps = @(
    [ordered]@{ id = 'a'; label = 'A'; exePath = 'C:\a.exe'; args = ''; note = 'x'; workDir = 'C:\w'
        check = [ordered]@{ customFlag = 'keepme'; country = [ordered]@{ enabled = $true; mode = 'allow'; code = 'RU'; extra = 'c' }
            host = [ordered]@{ enabled = $false; method = 'tcp'; host = ''; port = 443; url = ''; expect = 'up'; timeoutSec = 3; extraH = 1 }; onFail = 'block' }
        guard = $false; locations = @('desktop'); source = 'installer' },
    [ordered]@{ label = 'NoId'; exePath = 'C:\no.exe'; args = ''; note = 'noid'
        check = [ordered]@{ onFail = 'block'; country = [ordered]@{ enabled = $true; mode = 'allow'; code = 'RU' }; host = [ordered]@{ enabled = $false } }
        locations = @('desktop') }
) } | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $f50Path -Encoding UTF8
$apps50 = @(Read-Launchers $f50Path)
Ok 'находка 50: запись без id не отброшена' ($apps50.Count -eq 2)
Ok 'находка 50: запись без id попала в лог' (($script:ShortcutLogLines -join ' ') -match 'запись без id')
Save-Launchers $f50Path $apps50
$saved50 = Get-Content -LiteralPath $f50Path -Raw -Encoding UTF8 | ConvertFrom-Json
$ra50 = @($saved50.apps | Where-Object { $_.id -eq 'a' })[0]
Ok 'находка 50: note/workDir сохранены' ($ra50.note -eq 'x' -and $ra50.workDir -eq 'C:\w')
Ok 'находка 50: check.customFlag сохранён' ($ra50.check.customFlag -eq 'keepme')
Ok 'находка 50: неизвестные поля country/host сохранены' ($ra50.check.country.extra -eq 'c' -and $ra50.check.host.extraH -eq 1)
Ok 'находка 50: source сохранён' ($ra50.source -eq 'installer')
Ok 'находка 50: version и верхнее поле сохранены' ($saved50.version -eq 3 -and $saved50.customTop -eq 'keep')
$noid50 = @($saved50.apps | Where-Object { -not $_.id })
Ok 'находка 50: запись без id сохранена в файле' ($noid50.Count -eq 1)
Ok 'находка 50: поля записи без id сохранены' ($noid50[0].note -eq 'noid')
Ok 'находка 50: .bak создан после сохранения' (Test-Path -LiteralPath ($f50Path + '.bak'))

# сбой записи (Set-Content бросает) не повреждает исходный файл
$before50 = Get-Content -LiteralPath $f50Path -Raw -Encoding UTF8
$script:F50Fail = $false
function Set-Content {
    param([string]$LiteralPath, [string]$Path, $Value, [string]$Encoding, [switch]$Force, [switch]$NoNewline)
    if ($script:F50Fail) { throw 'disk full' }
    if ($LiteralPath) { Microsoft.PowerShell.Management\Set-Content -LiteralPath $LiteralPath -Value $Value -Encoding $Encoding }
    else { Microsoft.PowerShell.Management\Set-Content -Path $Path -Value $Value -Encoding $Encoding }
}
$script:F50Fail = $true
$threw50 = $false
try { Save-Launchers $f50Path $apps50 } catch { $threw50 = $true }
$script:F50Fail = $false
$after50 = Get-Content -LiteralPath $f50Path -Raw -Encoding UTF8
Ok 'находка 50: сбой записи пробрасывается' $threw50
Ok 'находка 50: исходный файл не повреждён при сбое' ($after50 -eq $before50)
Ok 'находка 50: .tmp не остался после сбоя' (-not (Test-Path -LiteralPath ($f50Path + '.tmp')))
Remove-Item function:Set-Content -ErrorAction SilentlyContinue

# правка записи по id (как из карточки, без _raw) сохраняет неизвестные поля
Save-Launchers $f50Path @([pscustomobject]@{
    id = 'a'; label = 'A2'; exePath = 'C:\a2.exe'; args = ''
    country = @{ enabled = $true; mode = 'allow'; code = 'RU' }
    host = @{ enabled = $false; method = 'tcp'; host = ''; port = 443; url = ''; expect = 'up'; timeoutSec = 3 }
    onFail = 'block'; guard = $false; locations = @('desktop'); source = 'installer'
})
$edit50 = Get-Content -LiteralPath $f50Path -Raw -Encoding UTF8 | ConvertFrom-Json
$ea50 = @($edit50.apps | Where-Object { $_.id -eq 'a' })[0]
Ok 'находка 50: правка по id сохраняет note/workDir/customFlag' ($ea50.label -eq 'A2' -and $ea50.note -eq 'x' -and $ea50.workDir -eq 'C:\w' -and $ea50.check.customFlag -eq 'keepme')
Remove-Item -LiteralPath $f50Dir -Recurse -Force -ErrorAction SilentlyContinue

Write-Host '--- находка 51: диапазоны port/timeoutSec ---'
$f51Dir = Join-Path ([System.IO.Path]::GetTempPath()) ('arb-f51-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $f51Dir -Force | Out-Null
$f51Path = Join-Path $f51Dir 'launchers.json'
@{ version = 3; apps = @(
    [ordered]@{ id = 'r1'; label = 'R1'; exePath = 'C:\r.exe'; args = ''; guard = $false; locations = @('desktop')
        check = [ordered]@{ country = @{ enabled = $true; mode = 'allow'; code = 'RU' }; host = [ordered]@{ enabled = $true; method = 'tcp'; host = 'h'; port = 70000; url = ''; expect = 'up'; timeoutSec = 99 }; onFail = 'block' } },
    [ordered]@{ id = 'r2'; label = 'R2'; exePath = 'C:\r2.exe'; args = ''; guard = $false; locations = @('desktop')
        check = [ordered]@{ country = @{ enabled = $true; mode = 'allow'; code = 'RU' }; host = [ordered]@{ enabled = $true; method = 'tcp'; host = 'h'; port = 'abc'; url = ''; expect = 'up'; timeoutSec = 2 }; onFail = 'block' } },
    [ordered]@{ id = 'r3'; label = 'R3'; exePath = 'C:\r3.exe'; args = ''; guard = $false; locations = @('desktop')
        check = [ordered]@{ country = @{ enabled = $true; mode = 'allow'; code = 'RU' }; host = [ordered]@{ enabled = $true; method = 'tcp'; host = 'h'; port = 8443; url = ''; expect = 'up'; timeoutSec = 5 }; onFail = 'block' } }
) } | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $f51Path -Encoding UTF8
$script:ShortcutLogLines = @()
$r51 = @(Read-Launchers $f51Path)
$r1 = @($r51 | Where-Object { $_.id -eq 'r1' })[0]
$r2 = @($r51 | Where-Object { $_.id -eq 'r2' })[0]
$r3 = @($r51 | Where-Object { $_.id -eq 'r3' })[0]
Ok 'находка 51: port 70000 → 443' ([int]$r1.host.port -eq 443)
Ok 'находка 51: timeoutSec 99 → 3' ([int]$r1.host.timeoutSec -eq 3)
Ok 'находка 51: нечисловой port → 443 (чтение не падает)' ([int]$r2.host.port -eq 443)
Ok 'находка 51: валидные port/timeout сохранены' ([int]$r3.host.port -eq 8443 -and [int]$r3.host.timeoutSec -eq 5)
Ok 'находка 51: предупреждение о диапазоне в логе' (($script:ShortcutLogLines -join ' ') -match 'вне диапазона')
Ok 'находка 51: карточка ограничивает port' ($ctorSrc.Contains('$portVal -lt 1 -or $portVal -gt 65535'))

Write-Host '--- находка 16: битый launchers.json — управляемая ошибка ---'
$f16Broken = Join-Path $f51Dir 'broken.json'
Set-Content -LiteralPath $f16Broken -Value '{ not json' -Encoding UTF8
$f16Threw = $false; $f16Msg = ''
try { [void](Read-Launchers $f16Broken) } catch { $f16Threw = $true; $f16Msg = $_.Exception.Message }
Ok 'находка 16: битый JSON — управляемая ошибка с launchers.json' ($f16Threw -and $f16Msg -match 'launchers\.json' -and $f16Msg -match 'JSON не разбирается')
$f16Empty = Join-Path $f51Dir 'empty.json'
Set-Content -LiteralPath $f16Empty -Value '' -Encoding UTF8
$f16Threw2 = $false; $f16Msg2 = ''
try { [void](Read-Launchers $f16Empty) } catch { $f16Threw2 = $true; $f16Msg2 = $_.Exception.Message }
Ok 'находка 16: пустой файл — управляемая ошибка' ($f16Threw2 -and $f16Msg2 -match 'launchers\.json' -and $f16Msg2 -match 'файл пуст')

Write-Host '--- находка 17: -Validate конструктора проверяет launchers.json ---'
$f17Dir = Join-Path ([System.IO.Path]::GetTempPath()) ('arb-f17-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $f17Dir -Force | Out-Null
$f17Exe = Join-Path $f17Dir 'app.exe'
Set-Content -LiteralPath $f17Exe -Value 'x' -Encoding ASCII
function Write-F17([string]$name, $apps) {
    $p = Join-Path $f17Dir $name
    @{ version = 3; apps = $apps } | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $p -Encoding UTF8
    return $p
}
$good17Check = @{ country = @{ enabled = $true; mode = 'allow'; code = 'RU' }; host = @{ enabled = $true; method = 'tcp'; host = 'h'; port = 443; url = ''; expect = 'up'; timeoutSec = 3 }; onFail = 'block' }
$valid17 = Write-F17 'valid.json' @(@{ id = 'a'; label = 'A'; exePath = $f17Exe; args = ''; locations = @('desktop'); check = $good17Check })
Ok 'находка 17: валидный v3 — 0 замечаний' (@(Test-LaunchersIssues $valid17).Count -eq 0)
$dup17 = Write-F17 'dup.json' @(
    @{ id = 'dup'; label = 'A'; exePath = $f17Exe; locations = @('desktop'); check = $good17Check },
    @{ id = 'dup'; label = 'B'; exePath = $f17Exe; locations = @('desktop'); check = $good17Check })
Ok 'находка 17: дубль id — ошибка' (@(Test-LaunchersIssues $dup17 | Where-Object { $_.level -eq 'error' -and $_.text -match 'дубликат id' }).Count -ge 1)
$badPort17 = Write-F17 'port.json' @(@{ id = 'p'; label = 'P'; exePath = $f17Exe; locations = @('desktop'); check = @{ country = @{ enabled = $false }; host = @{ enabled = $true; method = 'tcp'; host = 'h'; port = 70000; url = ''; expect = 'up'; timeoutSec = 99 }; onFail = 'block' } })
$issPort = @(Test-LaunchersIssues $badPort17)
Ok 'находка 17: port 70000 — ошибка' (@($issPort | Where-Object { $_.level -eq 'error' -and $_.text -match 'host\.port' }).Count -ge 1)
Ok 'находка 17: timeoutSec 99 — ошибка' (@($issPort | Where-Object { $_.level -eq 'error' -and $_.text -match 'host\.timeoutSec' }).Count -ge 1)
$badMethod17 = Write-F17 'method.json' @(@{ id = 'm'; label = 'M'; exePath = $f17Exe; locations = @('desktop'); check = @{ country = @{ enabled = $false }; host = @{ enabled = $true; method = 'ftp'; host = 'h'; port = 443; url = ''; expect = 'up'; timeoutSec = 3 }; onFail = 'block' } })
Ok 'находка 17: method ftp — ошибка' (@(Test-LaunchersIssues $badMethod17 | Where-Object { $_.level -eq 'error' -and $_.text -match 'host\.method' }).Count -ge 1)
$badCode17 = Write-F17 'code.json' @(@{ id = 'c'; label = 'C'; exePath = $f17Exe; locations = @('desktop'); check = @{ country = @{ enabled = $true; mode = 'allow'; code = 'RUS' }; host = @{ enabled = $false }; onFail = 'block' } })
Ok 'находка 17: code RUS — ошибка' (@(Test-LaunchersIssues $badCode17 | Where-Object { $_.level -eq 'error' -and $_.text -match 'country\.code' }).Count -ge 1)
$badOnFail17 = Write-F17 'onfail.json' @(@{ id = 'o'; label = 'O'; exePath = $f17Exe; locations = @('desktop'); check = @{ country = @{ enabled = $false }; host = @{ enabled = $false }; onFail = 'maybe' } })
Ok 'находка 17: onFail maybe — ошибка' (@(Test-LaunchersIssues $badOnFail17 | Where-Object { $_.level -eq 'error' -and $_.text -match 'onFail' }).Count -ge 1)
$badLoc17 = Write-F17 'loc.json' @(@{ id = 'l'; label = 'L'; exePath = $f17Exe; locations = @('downloads'); check = $good17Check })
Ok 'находка 17: locations downloads — ошибка' (@(Test-LaunchersIssues $badLoc17 | Where-Object { $_.level -eq 'error' -and $_.text -match 'locations' }).Count -ge 1)
$badExe17 = Write-F17 'exe.json' @(@{ id = 'e'; label = 'E'; exePath = ''; locations = @('desktop'); check = $good17Check })
Ok 'находка 17: пустой exePath — ошибка' (@(Test-LaunchersIssues $badExe17 | Where-Object { $_.level -eq 'error' -and $_.text -match 'пустой exePath' }).Count -ge 1)
$badId17 = Write-F17 'id.json' @(@{ label = 'N'; exePath = $f17Exe; locations = @('desktop'); check = $good17Check })
Ok 'находка 17: пустой id — ошибка' (@(Test-LaunchersIssues $badId17 | Where-Object { $_.level -eq 'error' -and $_.text -match 'запись без id' }).Count -ge 1)
$badType17 = Write-F17 'type.json' @(@{ id = 't'; label = 'T'; exePath = $f17Exe; locations = @('desktop'); check = @{ type = 'bogus'; onFail = 'block' } })
Ok 'находка 17: check.type bogus — ошибка' (@(Test-LaunchersIssues $badType17 | Where-Object { $_.level -eq 'error' -and $_.text -match 'check\.type' }).Count -ge 1)
Ok 'находка 17: отсутствующий файл — ошибка' (@(Test-LaunchersIssues (Join-Path $f17Dir 'absent.json') | Where-Object { $_.level -eq 'error' -and $_.text -match 'файл не найден' }).Count -ge 1)
$broken17 = Join-Path $f17Dir 'broken.json'
Set-Content -LiteralPath $broken17 -Value '{ nope' -Encoding UTF8
Ok 'находка 17: битый JSON — ошибка' (@(Test-LaunchersIssues $broken17 | Where-Object { $_.level -eq 'error' -and $_.text -match 'JSON не разбирается' }).Count -ge 1)
$missExe17 = Write-F17 'miss-exe.json' @(@{ id = 'w'; label = 'W'; exePath = 'C:\nope\missing.exe'; locations = @('desktop'); check = $good17Check })
$issMiss = @(Test-LaunchersIssues $missExe17)
Ok 'находка 17: несуществующий exe — предупреждение, не ошибка' (@($issMiss | Where-Object { $_.level -eq 'error' }).Count -eq 0 -and @($issMiss | Where-Object { $_.level -eq 'warn' -and $_.text -match 'exePath' }).Count -ge 1)
Remove-Item -LiteralPath $f17Dir -Recurse -Force -ErrorAction SilentlyContinue
Remove-Item -LiteralPath $f51Dir -Recurse -Force -ErrorAction SilentlyContinue

Write-Host '--- удаление ярлыков (замечание 1 / находка 37) ---'
Ok 'удаление снимает ярлык конструктора' ((Get-FunctionText 'Remove-LauncherShortcuts').Contains('Конструктор ярлыков.lnk'))
. ([scriptblock]::Create((Get-FunctionText 'Remove-LauncherShortcuts')))
$rmRoot = Join-Path ([System.IO.Path]::GetTempPath()) ('arb-rm-' + [guid]::NewGuid().ToString('N'))
$rmDesktop = Join-Path $rmRoot 'desktop'
$rmMenu = Join-Path $rmRoot 'programs/AppArbiter'
$rmData = Join-Path $rmRoot 'data'
New-Item -ItemType Directory -Path $rmDesktop, $rmMenu, $rmData -Force | Out-Null
$script:DataDir = $rmData
$script:LauncherApps = @(@{ id = 'ngate'; label = 'X' })
Set-Content -LiteralPath (Join-Path $rmDesktop 'X (проверка VPN).lnk') -Value 'x' -Encoding UTF8
Set-Content -LiteralPath (Join-Path $rmDesktop 'Конструктор ярлыков.lnk') -Value 'x' -Encoding UTF8
Set-Content -LiteralPath (Join-Path $rmMenu 'X (проверка VPN).lnk') -Value 'x' -Encoding UTF8
Set-Content -LiteralPath (Join-Path $rmMenu 'Конструктор ярлыков.lnk') -Value 'x' -Encoding UTF8
function Get-LauncherShortcutDir([string]$location) {
    if ($location -eq 'startmenu') { return $rmMenu }
    return $rmDesktop
}
Remove-LauncherShortcuts
Ok 'удаление: ярлык программы на столе снят' (-not (Test-Path -LiteralPath (Join-Path $rmDesktop 'X (проверка VPN).lnk')))
Ok 'удаление: ярлык конструктора на столе снят' (-not (Test-Path -LiteralPath (Join-Path $rmDesktop 'Конструктор ярлыков.lnk')))
Ok 'удаление: ярлык программы в Пуске снят' (-not (Test-Path -LiteralPath (Join-Path $rmMenu 'X (проверка VPN).lnk')))
Ok 'удаление: ярлык конструктора в Пуске снят' (-not (Test-Path -LiteralPath (Join-Path $rmMenu 'Конструктор ярлыков.lnk')))
Ok 'удаление: пустая папка Пуска удалена' (-not (Test-Path -LiteralPath $rmMenu))
# посторонний ярлык в папке Пуска остаётся, папка не удаляется
New-Item -ItemType Directory -Path $rmMenu -Force | Out-Null
Set-Content -LiteralPath (Join-Path $rmMenu 'Конструктор ярлыков.lnk') -Value 'x' -Encoding UTF8
Set-Content -LiteralPath (Join-Path $rmMenu 'Other.lnk') -Value 'x' -Encoding UTF8
Remove-LauncherShortcuts
Ok 'удаление: чужой ярлык не тронут' (Test-Path -LiteralPath (Join-Path $rmMenu 'Other.lnk'))
Ok 'удаление: конструктор снят, папка с чужим ярлыком осталась' ((-not (Test-Path -LiteralPath (Join-Path $rmMenu 'Конструктор ярлыков.lnk'))) -and (Test-Path -LiteralPath $rmMenu))
Remove-Item -LiteralPath $rmRoot -Recurse -Force -ErrorAction SilentlyContinue

$ctorSrc = [System.IO.File]::ReadAllText((Join-Path $repo 'AppArbiterShortcuts.ps1'))
Write-Host '--- карточка: радиогруппы разделены, статус формы не обрезается ---'
Ok 'радио страны в своём контейнере' ($ctorSrc.Contains('$pnlCountry.Controls.Add($rbAllow)') -and $ctorSrc.Contains('$pnlCountry.Controls.Add($rbDeny)'))
Ok 'радио хоста в своём контейнере' ($ctorSrc.Contains('$pnlHost.Controls.Add($rbUp)') -and $ctorSrc.Contains('$pnlHost.Controls.Add($rbDown)'))
Ok 'радио типа в своём контейнере' ($ctorSrc.Contains('$pnlType.Controls.Add($rbTypeWork)') -and $ctorSrc.Contains('$pnlType.Controls.Add($rbTypePersonal)'))
Ok 'все шесть радио не добавляются в форму напрямую' (-not ($ctorSrc -match '\$dlg\.Controls\.Add\(\$rb(Allow|Deny|Up|Down|TypeWork|TypePersonal)\)'))
Ok 'блоки проверки — контейнеры New-Block, которые скрываются по типу' ($ctorSrc.Contains('function New-Block') -and $ctorSrc.Contains('$blkCountry = New-Block 250 108') -and $ctorSrc.Contains('$blkHost = New-Block 250 152') -and $ctorSrc.Contains('$blkCountry.Controls.Add($pnlCountry)') -and $ctorSrc.Contains('$blkHost.Controls.Add($pnlHost)'))
Ok 'статусная строка двухстрочная (высота 42)' ($ctorSrc.Contains('$lblStatus.Size = New-Object System.Drawing.Size 830, 42'))
Ok 'окно конструктора вмещает статус (860x472)' ($ctorSrc.Contains('$form.ClientSize = New-Object System.Drawing.Size 860, 472'))

Write-Host '--- карточка: горизонтальные разделители блоков ---'
Ok 'есть разделитель New-Sep' ($ctorSrc.Contains('function New-Sep'))
Ok 'четыре разделителя блоков' (([regex]::Matches($ctorSrc, 'New-Sep \d+')).Count -eq 4)
Ok 'линии между блоками (162/244/после проверки/после действий — две нижние двигает Update-CardLayout)' ($ctorSrc.Contains('[void](New-Sep 162)') -and $ctorSrc.Contains('[void](New-Sep 244)') -and $ctorSrc.Contains('$sepCheck.Location = New-Object System.Drawing.Point 12, $y') -and $ctorSrc.Contains('$sepActions.Location = New-Object System.Drawing.Point 12, $y'))
Ok 'подписи блока «Действия»' ($ctorSrc.Contains("'Если проверка пройдена'") -and $ctorSrc.Contains("'Если проверка не пройдена'") -and -not $ctorSrc.Contains("'Если проверка не прошла'"))
Ok 'блок «Действия»: панель с двумя подписанными списками' ($ctorSrc.Contains('$blkActions = New-Block 370 80') -and $ctorSrc.Contains('$blkActions.Controls.Add($cboSuccess)') -and $ctorSrc.Contains('$blkActions.Controls.Add($cboFail)') -and $ctorSrc.Contains('$lblSucc = New-Label ''Если проверка пройдена''') -and $ctorSrc.Contains('$lblFail = New-Label ''Если проверка не пройдена'''))
Ok 'блок «Где создать ярлык» — панель, двигается вместе с разметкой' ($ctorSrc.Contains('$blkWhere = New-Block 462 50') -and $ctorSrc.Contains('$blkWhere.Controls.Add($cbDesktop)') -and $ctorSrc.Contains('$blkWhere.Controls.Add($cbMenu)') -and $ctorSrc.Contains('$lblWhere = New-Label ''Где создать ярлык'''))
Ok 'карточка: высота формы пересчитывается по типу (два значения)' (([regex]::Matches($ctorSrc, '\$cardHeight = \d+')).Count -eq 2)

Write-Host '--- список: колонка «Где», «Если не пройдена», статус и уведомление по местам ---'
Ok 'список: колонка «Если не пройдена»' ($ctorSrc.Contains("[void]`$list.Columns.Add('Если не пройдена', 120)") -and -not $ctorSrc.Contains("'Если не прошла'"))
Ok 'список: колонка «Где»' ($ctorSrc.Contains("[void]`$list.Columns.Add('Где', 130)") -and $ctorSrc.Contains('[void]$it.SubItems.Add((Get-LocationText $a.locations))'))
Ok 'список: ширины колонок влезают в 830' ($ctorSrc.Contains("Columns.Add('Название', 170)") -and $ctorSrc.Contains("Columns.Add('Программа', 280)") -and $ctorSrc.Contains("Columns.Add('Проверка', 130)"))
Ok 'создание: счётчики по местам и уведомление через Format-CreateReport' ($ctorSrc.Contains('$nDesktop++') -and $ctorSrc.Contains('$nStart++') -and $ctorSrc.Contains('Format-CreateReport $stamp $nDesktop $nStart $failed'))
Ok 'создание: лог с разбивкой по местам' ($ctorSrc.Contains('"создано ярлыков: {0} (desktop={1}, startmenu={2})"'))
Ok 'статус: записи и файлы раздельно (Format-StatusLine)' ($ctorSrc.Contains('Format-StatusLine $script:Apps $ConfigPath') -and -not $ctorSrc.Contains('"Ярлыков: $(@($script:Apps).Count)'))
Ok 'статус обновляется после добавления/изменения/удаления' (([regex]::Matches($ctorSrc, '\$lblStatus\.Text = \$statusLine \+ ')).Count -eq 3)
Ok 'подсказка окна описывает оба типа' ($ctorSrc.Contains('Рабочее ПО запускается, только если выходной IP в нужной стране. Личное ПО — только если рабочий хост в нужном состоянии.'))
foreach ($n in @('Get-EntryType', 'Get-LocationText', 'Format-CreateReport', 'Format-StatusLine', 'Resolve-HostInput')) {
    . ([scriptblock]::Create((Get-CtorFunctionText $n)))
}
Write-Host '--- Resolve-HostInput: один инпут «Хост или URL» ---'
$r1 = Resolve-HostInput 'tcp' 'host22.example.com' 443
Ok 'tcp: голый хост' ($r1.ok -and $r1.host -eq 'host22.example.com' -and $r1.port -eq 443 -and $r1.url -eq '')
$r1b = Resolve-HostInput 'tcp' '  host22.example.com  ' 8443
Ok 'tcp: тримминг и порт из поля' ($r1b.ok -and $r1b.host -eq 'host22.example.com' -and $r1b.port -eq 8443)
Ok 'tcp: https:// — ошибка с просьбой указать имя или IP' (-not (Resolve-HostInput 'tcp' 'https://host22.example.com' 443).ok -and ((Resolve-HostInput 'tcp' 'https://host22.example.com' 443).error -match 'только имя или IP'))
Ok 'tcp: слэш — ошибка' (-not (Resolve-HostInput 'tcp' 'host/path' 443).ok)
Ok 'tcp: пробел — ошибка' (-not (Resolve-HostInput 'tcp' 'host example' 443).ok)
Ok 'tcp: IP-литерал допустим' ((Resolve-HostInput 'tcp' '192.0.2.10' 443).ok)
Ok 'ping: голый хост, порт игнорируется' ((Resolve-HostInput 'ping' 'host22.example.com' 443).ok -and (Resolve-HostInput 'ping' 'host22.example.com' 443).port -eq 0)
$r2 = Resolve-HostInput 'http' 'host22.example.com' 8443
Ok 'http: голый хост → http://host:порт/' ($r2.ok -and $r2.url -eq 'http://host22.example.com:8443/' -and $r2.host -eq 'host22.example.com' -and $r2.port -eq 8443)
$r3 = Resolve-HostInput 'http' 'https://host22.example.com/health' 443
Ok 'http: полный URL — как введено, порт 443' ($r3.ok -and $r3.url -eq 'https://host22.example.com/health' -and $r3.host -eq 'host22.example.com' -and $r3.port -eq 443)
$r3b = Resolve-HostInput 'http' 'http://host22.example.com/health' 443
Ok 'http: http:// без порта → 80' ($r3b.ok -and $r3b.port -eq 80)
$r4 = Resolve-HostInput 'http' 'host22.example.com:8080/health' 443
Ok 'http: хост:порт/путь без схемы → http' ($r4.ok -and $r4.url -eq 'http://host22.example.com:8080/health' -and $r4.port -eq 8080)
Ok 'http: пусто — ошибка «Укажите хост или URL»' (-not (Resolve-HostInput 'http' '  ' 443).ok -and ((Resolve-HostInput 'http' '  ' 443).error -match 'Укажите хост или URL'))
Ok 'http: ftp:// — ошибка' (-not (Resolve-HostInput 'http' 'ftp://host22.example.com' 443).ok)
Ok 'http: мусор — ошибка «Недопустимый адрес»' (-not (Resolve-HostInput 'http' 'not a host' 443).ok -and ((Resolve-HostInput 'http' 'not a host' 443).error -match 'Недопустимый адрес'))
Write-Host '--- тип записи, колонка «Где», уведомление и статус ---'
Ok 'тип: хост включён → личное (и для гибрида)' ((Get-EntryType ([pscustomobject]@{ country = @{ enabled = $true }; host = @{ enabled = $true } })) -eq 'personal')
Ok 'тип: только страна → рабочее' ((Get-EntryType ([pscustomobject]@{ country = @{ enabled = $true }; host = @{ enabled = $false } })) -eq 'work')
Ok 'тип: без проверок → рабочее' ((Get-EntryType ([pscustomobject]@{ country = @{ enabled = $false }; host = @{ enabled = $false } })) -eq 'work')
Ok 'колонка «Где»: оба места через запятую' ((Get-LocationText @('desktop', 'startmenu')) -eq 'Рабочий стол, Меню Пуск')
Ok 'колонка «Где»: одно место' ((Get-LocationText @('startmenu')) -eq 'Меню Пуск')
Ok 'колонка «Где»: пусто' ((Get-LocationText @()) -eq '')
$cr = Format-CreateReport '10:05:30' 5 4 @()
Ok 'уведомление: заголовок, три строки счётчиков' ($cr.Contains('Ярлыки созданы — перезаписаны в 10:05:30.') -and $cr.Contains('Рабочий стол: 5') -and $cr.Contains('Меню Пуск: 4') -and $cr.Contains('Всего: 9'))
Ok 'уведомление: строка про дату создания сохранена' ($cr.Contains('Windows сохраняет дату создания файла'))
Ok 'уведомление: без сбоев нет строки «Не удалось»' (-not $cr.Contains('Не удалось создать'))
$cr2 = Format-CreateReport '10:05:30' 4 4 @('startmenu', 'startmenu')
Ok 'уведомление: сбои по местам' ($cr2.Contains('Не удалось создать: Меню Пуск (2)') -and $cr2.Contains('Всего: 8'))
$st = Format-StatusLine @(
    [pscustomobject]@{ locations = @('desktop', 'startmenu') }, [pscustomobject]@{ locations = @('desktop', 'startmenu') },
    [pscustomobject]@{ locations = @('desktop', 'startmenu') }, [pscustomobject]@{ locations = @('desktop', 'startmenu') },
    [pscustomobject]@{ locations = @('desktop') }) 'C:\ProgramData\AppArbiter\launchers.json'
Ok 'статус: записи и файлы раздельно' ($st -eq 'Записей: 5 · ярлыков: 9 (рабочий стол 5, Пуск 4). Конфиг: C:\ProgramData\AppArbiter\launchers.json')
Ok 'статус: пустой список' ((Format-StatusLine @() 'x.json') -eq 'Записей: 0 · ярлыков: 0 (рабочий стол 0, Пуск 0). Конфиг: x.json')
Write-Host '--- onSuccess в чтении, сохранении и -Validate ---'
$fOsDir = Join-Path ([System.IO.Path]::GetTempPath()) ('arb-os-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $fOsDir -Force | Out-Null
$fOsPath = Join-Path $fOsDir 'launchers.json'
@{ version = 3; apps = @(
    [ordered]@{ id = 'ask'; label = 'Ask'; exePath = 'C:\a.exe'; args = ''; guard = $false; locations = @('desktop')
        check = [ordered]@{ country = @{ enabled = $true; mode = 'allow'; code = 'RU' }; host = @{ enabled = $false }; onFail = 'block'; onSuccess = 'ask' } },
    [ordered]@{ id = 'old'; label = 'Old'; exePath = 'C:\b.exe'; args = ''; guard = $false; locations = @('desktop')
        check = [ordered]@{ country = @{ enabled = $true; mode = 'allow'; code = 'RU' }; host = @{ enabled = $false }; onFail = 'block' } }
) } | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $fOsPath -Encoding UTF8
$osApps = @(Read-Launchers $fOsPath)
$osAsk = @($osApps | Where-Object { $_.id -eq 'ask' })[0]
$osOld = @($osApps | Where-Object { $_.id -eq 'old' })[0]
Ok 'чтение: onSuccess = ask' ($osAsk.onSuccess -eq 'ask')
Ok 'чтение: без поля → launch' ($osOld.onSuccess -eq 'launch')
$fOsMaybe = Join-Path $fOsDir 'maybe.json'
@{ version = 3; apps = @([ordered]@{ id = 'm'; label = 'M'; exePath = 'C:\m.exe'; locations = @('desktop'); check = [ordered]@{ country = @{ enabled = $true; mode = 'allow'; code = 'RU' }; host = @{ enabled = $false }; onFail = 'block'; onSuccess = 'maybe' } }) } | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $fOsMaybe -Encoding UTF8
Ok 'чтение: onSuccess = maybe → launch' ([string](Read-Launchers $fOsMaybe)[0].onSuccess -eq 'launch')
Save-Launchers $fOsPath $osApps
$osSaved = Get-Content -LiteralPath $fOsPath -Raw -Encoding UTF8 | ConvertFrom-Json
Ok 'сохранение: check.onSuccess записан (launch и ask)' ((@($osSaved.apps | Where-Object { $_.id -eq 'ask' })[0].check.onSuccess -eq 'ask') -and (@($osSaved.apps | Where-Object { $_.id -eq 'old' })[0].check.onSuccess -eq 'launch'))
$fOsBad = Join-Path $fOsDir 'bad.json'
@{ version = 3; apps = @([ordered]@{ id = 'b'; label = 'B'; exePath = 'C:\b.exe'; locations = @('desktop'); check = [ordered]@{ country = @{ enabled = $true; mode = 'allow'; code = 'RU' }; host = @{ enabled = $false }; onFail = 'block'; onSuccess = 'maybe' } }) } | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $fOsBad -Encoding UTF8
Ok '-Validate: onSuccess maybe — ошибка' (@(Test-LaunchersIssues $fOsBad | Where-Object { $_.level -eq 'error' -and $_.text -match 'onSuccess' }).Count -ge 1)
$fOsOk = Join-Path $fOsDir 'ok.json'
@{ version = 3; apps = @([ordered]@{ id = 'b'; label = 'B'; exePath = 'C:\b.exe'; locations = @('desktop'); check = [ordered]@{ country = @{ enabled = $true; mode = 'allow'; code = 'RU' }; host = @{ enabled = $false }; onFail = 'block'; onSuccess = 'ask' } }) } | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $fOsOk -Encoding UTF8
Ok '-Validate: onSuccess ask — без ошибок по onSuccess' (@(Test-LaunchersIssues $fOsOk | Where-Object { $_.text -match 'onSuccess' }).Count -eq 0)
Remove-Item -LiteralPath $fOsDir -Recurse -Force -ErrorAction SilentlyContinue

Write-Host '--- находка 35: смена типа ярлыка при переустановке ---'
. ([scriptblock]::Create((Get-FunctionText 'New-DefaultLauncherCheck')))
. ([scriptblock]::Create((Get-FunctionText 'Get-MergedLauncherCheck')))
$gPrev = New-GuardCheck 'tcp' 'corp.local' 443 ''
$gPrev.onFail = 'warn'
$oPrev = New-DefaultLauncherCheck
$oPrev.onFail = 'warn'
$c1 = Get-MergedLauncherCheck ([pscustomobject]$gPrev) $true $false $null
Ok 'guard -> обычный: страна включена' ($c1.country.enabled -eq $true -and $c1.country.code -eq 'RU')
Ok 'guard -> обычный: проверка хоста выключена' ($c1.host.enabled -eq $false -and $c1.host.expect -eq 'up')
Ok 'guard -> обычный: onFail унаследован' ($c1.onFail -eq 'warn')
$c2 = Get-MergedLauncherCheck ([pscustomobject]$oPrev) $false $false $null
Ok 'обычный -> обычный: прежний check сохранён (onFail=warn)' ($c2.onFail -eq 'warn' -and $c2.host.enabled -eq $false -and $c2.country.enabled -eq $true)
$oPrev2 = New-DefaultLauncherCheck
$oPrev2.onFail = 'warn'
$oPrev2.country.code = 'DE'
$newGuard = New-GuardCheck 'http' 'portal.local' 8443 'https://portal.local/h'
$c3 = Get-MergedLauncherCheck ([pscustomobject]$oPrev2) $false $true $newGuard
Ok 'обычный -> сторож: host-check из выбора' ($c3.host.enabled -eq $true -and $c3.host.expect -eq 'down' -and $c3.host.host -eq 'portal.local' -and $c3.host.method -eq 'http')
Ok 'обычный -> сторож: onFail унаследован, страна — как у сторожа (выключена)' ($c3.onFail -eq 'warn' -and $c3.country.enabled -eq $false -and $c3.country.code -eq 'RU')
$c4 = Get-MergedLauncherCheck $null $false $false $null
Ok 'новый обычный без прежней: дефолт' ($c4.country.enabled -eq $true -and $c4.host.enabled -eq $false -and $c4.onFail -eq 'block')
$c5 = Get-MergedLauncherCheck $null $false $true (New-GuardCheck 'ping' 'h' 443 '')
Ok 'новый сторож без прежней: guard-check как есть' ($c5.host.enabled -eq $true -and $c5.host.expect -eq 'down' -and $c5.onFail -eq 'block')
$legacyGuard = [pscustomobject](New-GuardCheck 'tcp' 'corp.local' 443 '')
$c6 = Get-MergedLauncherCheck $legacyGuard $true $false $null
Ok 'легаси-сторож (без guard, host down) -> обычный: host выключен' ($c6.host.enabled -eq $false -and $c6.country.enabled -eq $true)

# Интеграция через Install-Launchers: guard -> обычный (реальные файлы в temp)
$script:DataDir = Join-Path ([System.IO.Path]::GetTempPath()) ('arb-merge-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Force $script:DataDir | Out-Null
function Find-LauncherExe($a) { return ('C:\' + $a.id + '.exe') }
function Get-LauncherApp($id) { return @{ id = $id; label = $id; proc = $id; dir = 'C:\' } }
function New-LauncherShortcut($e, $loc, $sp) { return $true }
function Get-LauncherShortcutDir($loc) { return $null }
function Install-ShortcutBuilder($l) { }
$gp = New-GuardCheck 'tcp' 'corp.local' 443 ''
$gp['onFail'] = 'warn'
$op = New-DefaultLauncherCheck
$op['onFail'] = 'warn'
@{ version = 3; apps = @(
    [ordered]@{ id = 'happ'; label = 'Happ'; exePath = 'C:\Happ.exe'; args = ''; guard = $true; locations = @('desktop'); check = $gp },
    [ordered]@{ id = 'ngate'; label = 'NGate'; exePath = 'C:\ngate.exe'; args = ''; locations = @('desktop'); check = $op }
) } | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath (Join-Path $script:DataDir 'launchers.json') -Encoding UTF8
Install-Launchers @{ apps = @('happ'); locations = @('desktop'); ctor = $false }
$jj = Get-Content -LiteralPath (Join-Path $script:DataDir 'launchers.json') -Raw -Encoding UTF8 | ConvertFrom-Json
$hh = $jj.apps | Where-Object { $_.id -eq 'happ' }
Ok 'integration: happ стал обычным — без guard-флага' ($null -ne $hh -and -not ($hh.PSObject.Properties.Name -contains 'guard' -and $hh.guard))
Ok 'integration: happ — проверка страны включена, хоста выключена' ($hh.check.country.enabled -eq $true -and $hh.check.host.enabled -eq $false)
Ok 'integration: happ — onFail=warn унаследован' ($hh.check.onFail -eq 'warn')
Ok 'integration: запись ngate конструктора не потеряна' (@($jj.apps | Where-Object { $_.id -eq 'ngate' }).Count -eq 1)

# сторож -> сторож: правки страны и timeoutSec сохраняются
$gp2 = New-GuardCheck 'tcp' 'corp.local' 443 ''
$gp2.onFail = 'warn'
$gp2.country.enabled = $true
$gp2.country.code = 'DE'
$gp2.host.timeoutSec = 7
$c7 = Get-MergedLauncherCheck ([pscustomobject]$gp2) $true $true (New-GuardCheck 'tcp' 'corp.local' 443 '')
Ok 'сторож -> сторож: страна DE и timeoutSec=7 сохранены' ($c7.country.enabled -eq $true -and $c7.country.code -eq 'DE' -and $c7.host.timeoutSec -eq 7 -and $c7.onFail -eq 'warn')

# Интеграция: обычный -> сторож (onFail и страна наследуются)
$op2 = New-DefaultLauncherCheck
$op2['onFail'] = 'warn'
$op2['country']['code'] = 'DE'
@{ version = 3; apps = @(
    [ordered]@{ id = 'happ'; label = 'Happ'; exePath = 'C:\Happ.exe'; args = ''; locations = @('desktop'); check = $op2 }
) } | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath (Join-Path $script:DataDir 'launchers.json') -Encoding UTF8
Install-Launchers @{ apps = @(); locations = @('desktop'); ctor = $false
                     guard = @{ enabled = $true; appId = 'happ'; method = 'tcp'; host = 'corp.local'; port = 443; url = '' } }
$jj2 = Get-Content -LiteralPath (Join-Path $script:DataDir 'launchers.json') -Raw -Encoding UTF8 | ConvertFrom-Json
$hh2 = $jj2.apps | Where-Object { $_.id -eq 'happ' }
Ok 'integration: обычный -> сторож: host-check включён, expect down' ($hh2.check.host.enabled -eq $true -and $hh2.check.host.expect -eq 'down' -and $hh2.check.host.host -eq 'corp.local')
Ok 'integration: обычный -> сторож: onFail=warn сохранён, страна выключена' ($hh2.check.onFail -eq 'warn' -and $hh2.check.country.enabled -eq $false)
Ok 'integration: guard-флаг выставлен' ($hh2.guard -eq $true)
Remove-Item -LiteralPath $script:DataDir -Recurse -Force -ErrorAction SilentlyContinue

Write-Host '--- находка 36: места ярлыков из этого запуска не подменяются прежними ---'
Ok 'Get-MergedLauncherLocations: текущие непустые — приоритет над прежними' ((@(Get-MergedLauncherLocations $false $null @('startmenu') @('desktop')) -join ',') -eq 'startmenu')
Ok 'Get-MergedLauncherLocations: пустые текущие -> прежние' ((@(Get-MergedLauncherLocations $false $null @() @('desktop')) -join ',') -eq 'desktop')
Ok 'Get-MergedLauncherLocations: собственные (guard) — всегда' ((@(Get-MergedLauncherLocations $true @('desktop') @('startmenu') @('startmenu')) -join ',') -eq 'desktop')
Ok 'Get-MergedLauncherLocations: пусто везде -> пусто' (@(Get-MergedLauncherLocations $false $null @() @()).Count -eq 0)

$script:ShortcutCalls = @()
function New-LauncherShortcut($e, $loc, $sp) { $script:ShortcutCalls += "$($e.id)@$loc"; return $true }
function Get-LauncherShortcutDir($loc) {
    if ($loc -eq 'desktop') { return (Join-Path $script:DataDir 'desktop') }
    if ($loc -eq 'startmenu') { return (Join-Path $script:DataDir 'startmenu') }
    return $null
}
function Find-LauncherExe($a) { return ('C:\' + $a.id + '.exe') }
function Get-LauncherApp($id) { return @{ id = $id; label = $id; proc = $id; dir = 'C:\' } }
function Install-ShortcutBuilder($l) { }
$script:DataDir = Join-Path ([System.IO.Path]::GetTempPath()) ('arb-locs-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Force (Join-Path $script:DataDir 'desktop') | Out-Null
New-Item -ItemType Directory -Force (Join-Path $script:DataDir 'startmenu') | Out-Null
$oldD = New-DefaultLauncherCheck
@{ version = 3; apps = @(
    [ordered]@{ id = 'ngate'; label = 'ngate'; exePath = 'C:\ngate.exe'; args = ''; locations = @('desktop'); check = $oldD }
) } | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath (Join-Path $script:DataDir 'launchers.json') -Encoding UTF8
$deskLnk = Join-Path (Join-Path $script:DataDir 'desktop') 'ngate (проверка VPN).lnk'
Set-Content -LiteralPath $deskLnk -Value 'x' -Encoding UTF8
Install-Launchers @{ apps = @('ngate'); locations = @('startmenu'); ctor = $false }
$jl = Get-Content -LiteralPath (Join-Path $script:DataDir 'launchers.json') -Raw -Encoding UTF8 | ConvertFrom-Json
$ng = $jl.apps | Where-Object { $_.id -eq 'ngate' }
Ok 'переезд desktop -> startmenu: запись получила startmenu' ((@($ng.locations) -join ',') -eq 'startmenu')
Ok 'переезд: ярлык создан в startmenu, не в desktop' (($script:ShortcutCalls -contains 'ngate@startmenu') -and ($script:ShortcutCalls -notcontains 'ngate@desktop'))
Ok 'переезд: старый ярлык с рабочего стола удалён' (-not (Test-Path -LiteralPath $deskLnk))
# обратный случай: prev startmenu, этот запуск desktop
$script:ShortcutCalls = @()
$jl.apps[0].locations = @('startmenu')
@{ version = 3; apps = @($jl.apps) } | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath (Join-Path $script:DataDir 'launchers.json') -Encoding UTF8
$startLnk = Join-Path (Join-Path $script:DataDir 'startmenu') 'ngate (проверка VPN).lnk'
Set-Content -LiteralPath $startLnk -Value 'x' -Encoding UTF8
Install-Launchers @{ apps = @('ngate'); locations = @('desktop'); ctor = $false }
$jl2 = Get-Content -LiteralPath (Join-Path $script:DataDir 'launchers.json') -Raw -Encoding UTF8 | ConvertFrom-Json
$ng2 = $jl2.apps | Where-Object { $_.id -eq 'ngate' }
Ok 'переезд startmenu -> desktop: запись получила desktop' ((@($ng2.locations) -join ',') -eq 'desktop')
Ok 'переезд: ярлык Пуска удалён' (-not (Test-Path -LiteralPath $startLnk))
Remove-Item -LiteralPath $script:DataDir -Recurse -Force -ErrorAction SilentlyContinue

Write-Host "итог: $script:pass ok, $script:fail FAIL"
if ($script:fail -gt 0) { exit 1 }
