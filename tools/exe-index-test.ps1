# exe-index-test.ps1 — поиск установленных программ без Windows.
# Проверяет индекс exe (глубина, регистр, отказ в доступе, ссылки, кэш),
# Find-AnyExe и то, что списки для шага ярлыков строятся один раз.

$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
$src = [System.IO.File]::ReadAllText((Join-Path $repo 'AppArbiterSetup.ps1'))

function Get-FunctionText([string]$name) {
    $ast = [System.Management.Automation.Language.Parser]::ParseInput($src, [ref]$null, [ref]$null)
    $fn = $ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq $name }, $true) | Select-Object -First 1
    if (-not $fn) { throw "функция $name не найдена" }
    return $fn.Extent.Text
}

foreach ($name in @('Show-Info', 'Start-StepNotice', 'Stop-StepNotice', 'Get-ExeIndex', 'Reset-ExeIndex',
                    'Find-AnyExe', 'Get-InstalledLauncherApps', 'Build-LauncherAppList', 'Build-PersonalLauncherList',
                    'Ensure-LauncherLists')) {
    . ([scriptblock]::Create((Get-FunctionText $name)))
}

$script:pass = 0; $script:fail = 0
function Ok([string]$name, [bool]$cond) {
    if ($cond) { $script:pass++; Write-Host "  ok   $name" } else { $script:fail++; Write-Host "  FAIL $name" }
}
$script:log = @()
function Show-Info([string]$t) { $script:log += $t; Write-Host "  $t" }

# умолчания установщика, которые функции читают из области скрипта
$script:LauncherApps = @(@{ id = 'ngate'; label = 'NGate'; dir = 'X:\нет'; proc = 'ngateclient' })
$script:PersonalLauncherFallback = @(@{ id = 'happ'; label = 'Happ'; patterns = @('Happ.exe') })
$script:PersonalLauncherApps = @($script:PersonalLauncherFallback)

# --- синтетическое дерево (пути собираются через Path.Combine: тест идёт и на Linux) ---
function Combine([string[]]$parts) { return [System.IO.Path]::Combine($parts) }
$T = Combine @([System.IO.Path]::GetTempPath(), ('apparbiter-exe-' + [guid]::NewGuid().ToString('N')))
$pf = Combine @($T, 'pf'); $pf86 = Combine @($T, 'pf86'); $la = Combine @($T, 'la'); $out = Combine @($T, 'outside')
$dirs = @(
    @( $pf, 'App1'), @( $pf, 'a', 'b', 'c', 'd', 'e'), @( $pf86, 'Other'),
    @( $la, 'Programs', 'Incy'), @( $la, 'X', 'Extra'), @( $pf, 'denied'), @( $out )
)
$files = @(
    @( $pf, 'App1', 'Happ.exe'), @( $pf, 'a', 'b', 'c', 'd', 'deep.exe'), @( $pf, 'a', 'b', 'c', 'd', 'e', 'deeper.exe'),
    @( $pf86, 'Other', 'UPPER.EXE'), @( $la, 'Programs', 'Incy', 'incy.exe'), @( $la, 'X', 'Extra', 'extra.exe1'),
    @( $pf, 'denied', 'nope.exe'), @( $out, 'secret.exe'), @( $pf, 'App1', 'readme.txt')
)
foreach ($d in $dirs) { New-Item -ItemType Directory -Path (Combine $d) -Force | Out-Null }
foreach ($f in $files) { [System.IO.File]::WriteAllText((Combine $f), 'x') }
$happPath = Combine @($pf, 'App1', 'Happ.exe')
$deniedDir = Combine @($pf, 'denied')
$env:ProgramFiles = $pf
[System.Environment]::SetEnvironmentVariable('ProgramFiles(x86)', $pf86, [System.EnvironmentVariableTarget]::Process)
$env:LOCALAPPDATA = $la
$linked = $true
try { New-Item -ItemType SymbolicLink -Path (Combine @($pf, 'link')) -Target $out -ErrorAction Stop | Out-Null } catch { $linked = $false }
$denied = $true
try { [System.IO.File]::SetUnixFileMode($deniedDir, [System.IO.UnixFileMode]::None) } catch { $denied = $false }

try {
    Write-Host '--- индекс exe ---'
    Reset-ExeIndex
    $map = Get-ExeIndex
    Ok 'файл в корне найден' ($map['happ'] -eq $happPath)
    Ok 'глубина 4 включена' ($map.ContainsKey('deep'))
    Ok 'глубина 5 исключена' (-not $map.ContainsKey('deeper'))
    # маска *.exe на Windows регистронезависима; на чувствительной к регистру ФС файл не вернётся
    if ([System.Environment]::OSVersion.Platform -eq [System.PlatformID]::Win32NT) {
        Ok 'регистр имени не важен' ($map.ContainsKey('upper'))
    }
    Ok 'второй корень и вложенная Programs' ($map.ContainsKey('incy'))
    Ok 'не exe не попадает' (-not $map.ContainsKey('readme'))
    Ok 'имя вида name.exe1 отброшено' (-not $map.ContainsKey('extra'))
    if ($denied) {
        Ok 'папка без доступа не ломает обход' (-not $map.ContainsKey('nope'))
        Ok 'папка без доступа посчитана' ([int]$script:ExeIndexUnreadable -ge 1)
    }
    if ($linked) { Ok 'символьная ссылка не проходится' (-not $map.ContainsKey('secret')) }
    Ok 'время обхода зафиксировано' ($null -ne $script:ExeIndexSecs)

    Write-Host '--- кэш ---'
    $builds = $script:ExeIndexBuilds
    $map2 = Get-ExeIndex
    Ok 'повторный вызов без обхода' ($script:ExeIndexBuilds -eq $builds)
    Ok 'возвращается тот же индекс' ([object]::ReferenceEquals($map, $map2))
    Reset-ExeIndex
    [void](Get-ExeIndex)
    Ok 'Reset-ExeIndex заставляет построить заново' ($script:ExeIndexBuilds -eq ($builds + 1))

    Write-Host '--- Find-AnyExe ---'
    Ok 'по имени' ($null -ne (Find-AnyExe @('Happ.exe')))
    Ok 'по имени в другом регистре' ($null -ne (Find-AnyExe @('INCY.exe')))
    Ok 'несуществующий → null' ($null -eq (Find-AnyExe @('no-such.exe')))
    Ok 'маска уходит в запасной обход' ($null -ne (Find-AnyExe @('*.exe')))
    [System.IO.File]::Delete((Combine @($la, 'X', 'Extra', 'extra.exe1')))

    Write-Host '--- списки шага ярлыков ---'
    Reset-ExeIndex
    $script:LauncherListsReady = $false
    $catalog = @(
        [pscustomobject]@{ id = 'happ';  label = 'Happ';  defaultGroup = 'personal'; match = @([pscustomobject]@{ name = 'happ' }) },
        [pscustomobject]@{ id = 'incy';  label = 'INCY';  defaultGroup = 'personal'; match = @([pscustomobject]@{ name = 'incy' }) },
        [pscustomobject]@{ id = 'ghost'; label = 'Ghost'; defaultGroup = 'work';     match = @([pscustomobject]@{ name = 'ghost' }) }
    )
    $script:log = @()
    $n = Start-StepNotice 'Проверка карточки' $false
    Ok 'без GUI карточки нет' ($null -eq $n)
    Ok 'строка в консоль напечатана' ($script:log -contains 'Проверка карточки…')
    Stop-StepNotice $n 'Готово'
    Ok 'итог долгой операции напечатан' ($script:log -contains 'Готово')

    $script:log = @()
    Ensure-LauncherLists $catalog $false
    Ok 'найдены только установленные' (@($script:LauncherApps).Count -eq 2)
    Ok 'личные: Happ и INCY' ((@($script:PersonalLauncherApps | ForEach-Object { $_.id }) -join ',') -eq 'happ,incy')
    Ok 'у личных есть exePath и patterns' ([bool]$script:PersonalLauncherApps[0].exePath -and @($script:PersonalLauncherApps[0].patterns).Count -gt 0)
    Ok 'перед поиском напечатано сообщение' (@($script:log | Where-Object { $_ -like 'Ищу установленные программы*' }).Count -eq 1)
    Ok 'после поиска напечатан итог' (@($script:log | Where-Object { $_ -like 'Программы каталога найдены*' }).Count -eq 1)
    $builds = $script:ExeIndexBuilds
    $script:log = @()
    Ensure-LauncherLists $catalog $false
    Ok 'повторный вызов ничего не ищет' (($script:ExeIndexBuilds -eq $builds) -and $script:log.Count -eq 0)

    Reset-ExeIndex
    $script:LauncherListsReady = $false
    $script:LauncherApps = @($script:LauncherApps[0])
    $script:PersonalLauncherApps = @($script:PersonalLauncherFallback)
    [void](Find-AnyExe @('happ.exe'))   # ищет по индексу, поэтому обход уже сделан
    # индекс пуст: каталог должен дать «ничего не найдено», списки — прежние умолчания
    $empty = Get-InstalledLauncherApps @()
    Ok 'пустой каталог → пусто' (@($empty).Count -eq 0)

    Write-Host '--- pump сообщений во время обхода (находка 41) ---'
    $manyRoot = Combine @($T, 'many')
    $emptyPumpRoot = Combine @($T, 'empty-pump')
    for ($i = 0; $i -lt 60; $i++) { New-Item -ItemType Directory -Path (Combine @($manyRoot, "d$i")) -Force | Out-Null }
    New-Item -ItemType Directory -Path $emptyPumpRoot -Force | Out-Null
    $env:ProgramFiles = $manyRoot
    [System.Environment]::SetEnvironmentVariable('ProgramFiles(x86)', $emptyPumpRoot, [System.EnvironmentVariableTarget]::Process)
    $env:LOCALAPPDATA = $emptyPumpRoot
    $script:PumpCalls = 0
    $pump = { $script:PumpCalls++ }
    Reset-ExeIndex
    [void](Get-ExeIndex $pump)
    Ok 'pump вызывается во время обхода' ($script:PumpCalls -ge 1)
    $script:StepPumpCalls = 0
    $script:StepPump = { $script:StepPumpCalls++ }
    Reset-ExeIndex
    [void](Get-ExeIndex)
    Ok 'pump из карточки (StepPump) подхватывается без параметра' ($script:StepPumpCalls -ge 1)
    $script:StepPump = $null
} finally {
    if ($denied) { try { [System.IO.File]::SetUnixFileMode($deniedDir, [System.IO.UnixFileMode]::UserRead -bor [System.IO.UnixFileMode]::UserWrite -bor [System.IO.UnixFileMode]::UserExecute) } catch { $cleanupFailed = $true } }
    Remove-Item -LiteralPath $T -Recurse -Force -ErrorAction SilentlyContinue
}

Write-Host '--- исходник установщика ---'
Ok 'списки строятся перед окном ярлыков' ($src -match 'Ensure-LauncherLists \$cat \$useGui\r?\n\s+\$launchers = Resolve-LauncherSelection')
Ok 'списки строятся в неинтерактивном пути' ($src.Contains('Ensure-LauncherLists $cat $false'))
Ok 'нет безусловного обхода в начале установки' (-not $src.Contains("`r`n    `$script:LauncherApps = Build-LauncherAppList `$cat`r`n    `$script:PersonalLauncherApps"))
Ok 'обход один раз за запуск' ($src.Contains('if ($script:ExeIndexReady) { return $script:ExeIndexCache }'))
Ok 'карточка перед запуском монитора' ($src -match "Start-StepNotice 'Запускаю монитор и жду до 3 секунд'[^\n]*\n\s+Start-ScheduledTask[^\n]*\n\s+Start-Sleep -Seconds 3")
Ok 'карточка перед правами и копированием' ($src -match "Start-StepNotice 'Останавливаю монитор[^\n]*\n\s+Stop-ScheduledTask")
Ok 'карточка перед ярлыками' ($src -match "Start-StepNotice 'Настраиваю папку данных[^\n]*\n\s+Set-DataAcl\r?\n\s+Copy-LauncherRuntime")
Ok 'находка 41: карточка без кнопки закрытия (ControlBox=false)' ((Get-FunctionText 'Start-StepNotice').Contains('$form.ControlBox = $false'))
Ok 'находка 41: Start-StepNotice ставит StepPump' ((Get-FunctionText 'Start-StepNotice').Contains('$script:StepPump = {'))
Ok 'находка 41: Stop-StepNotice сбрасывает StepPump' ((Get-FunctionText 'Stop-StepNotice').Contains('$script:StepPump = $null'))
$gei = Get-FunctionText 'Get-ExeIndex'
Ok 'находка 41: Get-ExeIndex принимает Pump' ($gei.Contains('param($Pump = $null)'))
Ok 'находка 41: Get-ExeIndex берёт StepPump по умолчанию' ($gei.Contains('if (-not $Pump -and $script:StepPump) { $Pump = $script:StepPump }'))
Ok 'находка 41: pump вызывается каждые 50 папок' ($gei.Contains('if ($Pump -and (($visited % 50) -eq 0)) { & $Pump }'))

Write-Host "итог: $script:pass ok, $script:fail FAIL"
if ($script:fail -gt 0) { exit 1 }