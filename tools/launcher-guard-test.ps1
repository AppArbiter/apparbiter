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
Ok 'нет проверки guard через PSObject' (-not $src.Contains('.PSObject.Properties.Name -contains ''guard'''))
Ok 'ярлык сторожа: рабочий стол' ($src -match 'guard = \$true\r?\n\s+locations = @\(''desktop''\)')
Ok 'дубликат клиента снимается' ($src.Contains('$entries = @($entries | Where-Object { $_.id -ne $ga.id })'))
Ok 'создание по местам записи' ($src.Contains('$locsForEntry = @($locations)'))
Ok 'лишний ярлык удаляется' ($src.Contains('Удалён лишний ярлык'))
Ok 'слияние учитывает места записи' ($src.Contains("if (`$e.ContainsKey('locations') -and `$e.locations) { `$locs = @(`$e.locations) }"))

Write-Host "итог: $script:pass ok, $script:fail FAIL"
if ($script:fail -gt 0) { exit 1 }
