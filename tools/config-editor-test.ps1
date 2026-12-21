# Харнесс чистой логики редактора конфигурации (без WinForms).
# Запуск: pwsh -NoProfile -File tools/config-editor-test.ps1
$ErrorActionPreference = 'Stop'
$repo = Split-Path $PSScriptRoot -Parent
$src = Get-Content (Join-Path $repo 'AppArbiterConfig.ps1') -Raw
$tokens = $null; $perr = $null
$ast = [System.Management.Automation.Language.Parser]::ParseInput($src, [ref]$tokens, [ref]$perr)
if ($perr.Count) { throw "синтаксис: $($perr[0].Message)" }

$want = @('Read-ConfigRaw','Get-CatalogMap','Get-Prop','Get-List','Get-EffectiveClients','Test-ConfigIssues',
          'Format-IssueReport','Test-HasErrors','Save-ConfigAtomic','Set-RawProp','Set-ClientGroup','Remove-EmptyIds',
          'Test-ProgramConflict','Sync-ActiveClients','Set-Program','Remove-Program','Get-ClientPolicy','Get-ServicePolicyRu','Set-ClientServicePolicy',
          'Test-MatcherRefined','Get-MatcherKey','Test-MatchersSame','Merge-ProgramMatchers','Get-DroppedRefinedMatchers','Get-EffectiveMatchers','Repair-ActiveClientsGroups','Normalize-ProcessName','Get-NormalizedProcesses','Test-Dirty','Get-ProblemRecords','Remove-ProblemRecord','Get-GroupLabel','New-GroupCanonical','New-GroupsCanonical')
$defs = $ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)
foreach ($name in $want) {
    $f = $defs | Where-Object { $_.Name -eq $name }
    if (-not $f) { throw "функция не найдена: $name" }
    . ([ScriptBlock]::Create($f.Extent.Text))
}
$KnownKeys = @('activeClients','groups','customClients','clientOverrides','startupGraceSec','StartupGraceSec','learnedRules','serviceCheckSec','serviceStartupOriginal')
$catalog = Get-CatalogMap (Join-Path $repo 'clients.catalog.json')

$script:pass = 0; $script:fail = 0
function Check([string]$Name, [bool]$Cond) {
    if ($Cond) { $script:pass++; Write-Host "  ok   $Name" }
    else { $script:fail++; Write-Host "  FAIL $Name" }
}
function ErrCount($Issues) { $n = 0; foreach ($i in $Issues) { if ($i.Level -eq 'error') { $n++ } }; return $n }
function WarnCount($Issues) { $n = 0; foreach ($i in $Issues) { if ($i.Level -ne 'error') { $n++ } }; return $n }
function HasText($Issues, [string]$Part) {
    foreach ($i in $Issues) { if ($i.Text -like "*$Part*") { return $true } }
    return $false
}
function Eff($Raw) { return Get-EffectiveClients $Raw $catalog }
function One($List, [string]$Id) { foreach ($c in $List) { if ($c.Id -eq $Id) { return $c } }; return $null }

Write-Host '--- слияние каталог -> customClients -> clientOverrides ---'
$base = Eff $null
Check 'каталог загружен (40, с INCY)' ($base.Count -eq 40)
$ng = One $base 'ngate'
Check 'каталожная группа work' ($ng.Group -eq 'work')
Check 'каталожная служба' ($ng.Service -eq 'ngatetunservice')
Check 'имена процессов из каталога' ($ng.Names -contains 'ngateclient')
Check 'источник catalog' ($ng.Source -eq 'catalog')
Check 'без конфига ничего не наблюдается' (-not $ng.Active)

$raw = [pscustomobject]@{ activeClients = @('ngate','iva') }
$e = Eff $raw
Check 'activeClients отмечает наблюдение' ((One $e 'ngate').Active -and (One $e 'iva').Active)
Check 'неактивная программа не наблюдается' (-not (One $e 'happ').Active)

$raw = [pscustomobject]@{
    activeClients = @('myapp')
    customClients = @([pscustomobject]@{ id='myapp'; label='Моя программа'; group='work'; match=@([pscustomobject]@{ name='myapp' }) })
}
$e = Eff $raw
$my = One $e 'myapp'
Check 'своя программа появилась' ($null -ne $my)
Check 'своя помечена источником custom' ($my.Source -eq 'custom')
Check 'своя группа work' ($my.Group -eq 'work')
Check 'своя наблюдается' ($my.Active)

$raw = [pscustomobject]@{ customClients = @(
    [pscustomobject]@{ id='Bad_Id'; match=@([pscustomobject]@{ name='x' }) },
    [pscustomobject]@{ id='ngate'; match=@([pscustomobject]@{ name='podmena' }) },
    [pscustomobject]@{ id='nonames'; match=@() }
) }
$e = Eff $raw
Check 'недопустимый id пропущен' ($null -eq (One $e 'Bad_Id'))
Check 'коллизия с каталогом пропущена' ((One $e 'ngate').Source -eq 'catalog')
Check 'каталог не подменён своей записью' ((One $e 'ngate').Names -contains 'ngateclient')
Check 'запись без имён пропущена' ($null -eq (One $e 'nonames'))

$raw = [pscustomobject]@{ clientOverrides = [pscustomobject]@{
    ngate = [pscustomobject]@{ match=@([pscustomobject]@{ name='other' }); label='Другой NGate' }
} }
$e = Eff $raw
$ng = One $e 'ngate'
Check 'override заменяет имена целиком' (($ng.Names -join ',') -eq 'other')
Check 'override меняет название' ($ng.Label -eq 'Другой NGate')
Check 'источник override' ($ng.Source -eq 'override')
Check 'служба каталога сохранена при правке имён' ($ng.Service -eq 'ngatetunservice')

$raw = [pscustomobject]@{ clientOverrides = [pscustomobject]@{ ngate = [pscustomobject]@{ service='' } } }
Check 'пустая служба в override снимает службу' ((One (Eff $raw) 'ngate').Service -eq '')

$raw = [pscustomobject]@{
    activeClients = @('iva')
    groups = @([pscustomobject]@{ id='personal'; members=@('iva') })
}
Check 'groups важнее defaultGroup' ((One (Eff $raw) 'iva').Group -eq 'personal')

Write-Host '--- валидатор ---'
$ok = [pscustomobject]@{
    activeClients = @('ngate','iva')
    groups = @([pscustomobject]@{ id='work'; members=@('ngate') }, [pscustomobject]@{ id='personal'; members=@('iva') })
    startupGraceSec = 10
}
Check 'корректный конфиг без ошибок' ((ErrCount (Test-ConfigIssues $ok $catalog $null)) -eq 0)
Check 'отчёт о корректном конфиге' ((Format-IssueReport (Test-ConfigIssues $ok $catalog $null)) -like '*Ошибок и предупреждений нет*')

$i = Test-ConfigIssues ([pscustomobject]@{ activeClients=@('ngate'); groups=@([pscustomobject]@{ id='work'; members=@('ngate','iva') }) }) $catalog $null
Check 'член группы вне наблюдения — ошибка' (HasText $i 'не отмечена как наблюдаемая')

$i = Test-ConfigIssues ([pscustomobject]@{ activeClients=@('ngate'); groups=@([pscustomobject]@{ id='work'; members=@('ngatetunservice') }) }) $catalog $null
Check 'служба в группе — ошибка' (HasText $i 'ServiceManager')

$i = Test-ConfigIssues ([pscustomobject]@{ activeClients=@('неттакой') }) $catalog $null
Check 'неизвестный id в activeClients — ошибка' (HasText $i "неизвестная программа 'неттакой'")

$i = Test-ConfigIssues ([pscustomobject]@{ activeClients=@('ngate','ngate') }) $catalog $null
Check 'повтор в activeClients — ошибка' (HasText $i 'указан дважды')

$i = Test-ConfigIssues ([pscustomobject]@{ activeClients=@('ngate','iva'); groups=@(
    [pscustomobject]@{ id='work'; members=@('ngate') }, [pscustomobject]@{ id='personal'; members=@('ngate') }) }) $catalog $null
Check 'программа в двух группах — ошибка' (HasText $i 'только в одной')

$i = Test-ConfigIssues ([pscustomobject]@{ customClients=@([pscustomobject]@{ id='Bad_Id'; match=@([pscustomobject]@{ name='x' }) }) }) $catalog $null
Check 'недопустимый id своей программы — ошибка' (HasText $i 'id должен состоять')

$i = Test-ConfigIssues ([pscustomobject]@{ customClients=@([pscustomobject]@{ id='ngate'; match=@([pscustomobject]@{ name='x' }) }) }) $catalog $null
Check 'коллизия с каталогом — ошибка' (HasText $i 'совпадает с каталожным')

$i = Test-ConfigIssues ([pscustomobject]@{ customClients=@([pscustomobject]@{ id='nonames'; match=@() }) }) $catalog $null
Check 'своя программа без имён — ошибка' (HasText $i 'нет ни одного имени процесса')

$i = Test-ConfigIssues ([pscustomobject]@{ customClients=@(
    [pscustomobject]@{ id='dup'; match=@([pscustomobject]@{ name='x' }) },
    [pscustomobject]@{ id='dup'; match=@([pscustomobject]@{ name='y' }) }) }) $catalog $null
Check 'повтор id своих программ — ошибка' (HasText $i 'повтор id')

$i = Test-ConfigIssues ([pscustomobject]@{ clientOverrides=[pscustomobject]@{ призрак=[pscustomobject]@{ label='x' } } }) $catalog $null
Check 'override для неизвестной программы — ошибка' (HasText $i 'неизвестной программы')

$i = Test-ConfigIssues ([pscustomobject]@{ startupGraceSec=999 }) $catalog $null
Check 'grace вне диапазона — ошибка' (HasText $i 'вне диапазона')

$i = Test-ConfigIssues ([pscustomobject]@{ startupGraceSec='abc' }) $catalog $null
Check 'grace не число — ошибка' (HasText $i 'должен быть числом')

$i = Test-ConfigIssues ([pscustomobject]@{ serviceCheckSec=0 }) $catalog $null
Check 'serviceCheckSec=0 допустим' ((ErrCount $i) -eq 0)

$i = Test-ConfigIssues ([pscustomobject]@{ serviceCheckSec=30 }) $catalog $null
Check 'serviceCheckSec=30 допустим' ((ErrCount $i) -eq 0)

$i = Test-ConfigIssues ([pscustomobject]@{ serviceCheckSec=5 }) $catalog $null
Check 'serviceCheckSec вне диапазона — ошибка' (HasText $i 'serviceCheckSec=5 вне диапазона')

$i = Test-ConfigIssues ([pscustomobject]@{ serviceCheckSec=700 }) $catalog $null
Check 'serviceCheckSec=700 — ошибка' ((ErrCount $i) -ge 1)

$i = Test-ConfigIssues ([pscustomobject]@{ serviceCheckSec='abc' }) $catalog $null
Check 'serviceCheckSec не число — ошибка' (HasText $i 'должен быть числом')

$i = Test-ConfigIssues ([pscustomobject]@{ clientOverrides=[pscustomobject]@{ ngate=[pscustomobject]@{ serviceStartup='manual' } } }) $catalog $null
Check 'политика manual допустима' ((ErrCount $i) -eq 0)

$i = Test-ConfigIssues ([pscustomobject]@{ clientOverrides=[pscustomobject]@{ ngate=[pscustomobject]@{ serviceStartup='always' } } }) $catalog $null
Check 'неизвестная политика — ошибка' (HasText $i 'serviceStartup')

$i = Test-ConfigIssues ([pscustomobject]@{ serviceStartupOriginal=[pscustomobject]@{ HappService='AutomaticDelayed' } }) $catalog $null
Check 'отложенный автозапуск распознан' (-not (HasText $i 'не распознан'))

$i = Test-ConfigIssues ([pscustomobject]@{ serviceStartupOriginal=[pscustomobject]@{ HappService='Bogus' } }) $catalog $null
Check 'нераспознанный исходный тип — предупреждение' ((WarnCount $i) -ge 1 -and (ErrCount $i) -eq 0)

$i = Test-ConfigIssues ([pscustomobject]@{ learnedRules=@([pscustomobject]@{ action='bogus'; name='x' }) }) $catalog $null
Check 'неизвестное действие правила — ошибка' (HasText $i 'действие')

$i = Test-ConfigIssues ([pscustomobject]@{ activeClients=@('ngate'); непонятныйКлюч=1 }) $catalog $null
Check 'неизвестный ключ — предупреждение, не ошибка' ((ErrCount $i) -eq 0 -and (HasText $i 'Неизвестный ключ'))

$i = Test-ConfigIssues ([pscustomobject]@{ clientOverrides=[pscustomobject]@{ ngate=[pscustomobject]@{ match=@() } } }) $catalog $null
Check 'пустой match в override — предупреждение' ((WarnCount $i) -ge 1 -and (HasText $i 'оставит имена из каталога'))

$i = Test-ConfigIssues $null $catalog 'Unexpected token'
Check 'битый JSON — ошибка с текстом разбора' ((ErrCount $i) -eq 1 -and (HasText $i 'Unexpected token'))
Check 'битый JSON даёт код ошибки' (Test-HasErrors $i)

$i = Test-ConfigIssues $null $catalog $null
Check 'пустой конфиг — только предупреждение' ((ErrCount $i) -eq 0 -and (WarnCount $i) -eq 1)

# Оба ключа сразу в объекте невозможны: ConvertFrom-Json отказывается от ключей,
# различающихся только регистром. Проверяем legacy-ключ отдельно.
$i = Test-ConfigIssues ([pscustomobject]@{ StartupGraceSec=900 }) $catalog $null
Check 'legacy-ключ паузы проверяется' ((ErrCount $i) -eq 1 -and (HasText $i 'StartupGraceSec=900'))
$i = Test-ConfigIssues ([pscustomobject]@{ StartupGraceSec=15 }) $catalog $null
Check 'legacy-ключ в диапазоне не ругается' ((ErrCount $i) -eq 0)

Write-Host '--- атомарная запись ---'
$tmpDir = Join-Path ([System.IO.Path]::GetTempPath()) ('aa-cfg-' + [guid]::NewGuid().ToString('N'))
New-Item -Path $tmpDir -ItemType Directory -Force | Out-Null
$cfgPath = Join-Path $tmpDir 'config.json'
$first = [pscustomobject]@{ activeClients=@('ngate'); startupGraceSec=5 }
$r1 = Save-ConfigAtomic $first $cfgPath
Check 'первая запись успешна' ($r1.Ok)
Check 'временный файл не остался' (-not (Test-Path ($cfgPath + '.tmp')))
$second = [pscustomobject]@{ activeClients=@('ngate','iva'); startupGraceSec=7 }
$r2 = Save-ConfigAtomic $second $cfgPath
Check 'вторая запись успешна' ($r2.Ok)
Check 'резервная копия создана' (Test-Path ($cfgPath + '.bak'))
$bak = Get-Content ($cfgPath + '.bak') -Raw | ConvertFrom-Json
Check 'в копии прежний состав' (($bak.activeClients -join ',') -eq 'ngate' -and $bak.startupGraceSec -eq 5)
$cur = Get-Content $cfgPath -Raw | ConvertFrom-Json
Check 'в файле новый состав' (($cur.activeClients -join ',') -eq 'ngate,iva' -and $cur.startupGraceSec -eq 7)
$read = Read-ConfigRaw $cfgPath
Check 'чтение сохранённого конфига' ($read.Ok -and $read.Data.startupGraceSec -eq 7)
Set-Content -Path $cfgPath -Value '{ "activeClients": ' -Encoding UTF8
$bad = Read-ConfigRaw $cfgPath
Check 'чтение битого JSON сообщает ошибку' (-not $bad.Ok -and $bad.Error)
Remove-Item $tmpDir -Recurse -Force


Write-Host '--- находка 18: Sync-ActiveClients не обнуляет состав; миграция v1 ---'
function Write-EditorLog([string]$Message) { $script:EdLog += [string]$Message }
$script:EdLog = @()

# v1-конфиг: schemaVersion 1, activeClients без groups
$script:Raw = [pscustomobject]@{ schemaVersion = 1; activeClients = @('ngate','happ') }
$n18 = Repair-ActiveClientsGroups $script:Raw $catalog
$gw = @(); $gp = @()
foreach ($g in @(Get-Prop $script:Raw 'groups')) { if ($g.id -eq 'work') { $gw = @($g.members) } elseif ($g.id -eq 'personal') { $gp = @($g.members) } }
Check 'v1: миграция добавила 2 id' ($n18 -eq 2)
Check 'v1: ngate — в work (defaultGroup каталога)' ($gw -contains 'ngate')
Check 'v1: happ — в personal' ($gp -contains 'happ')
Sync-ActiveClients
Check 'v1: Sync сохраняет activeClients' (((@(Get-Prop $script:Raw 'activeClients') | Sort-Object) -join ',') -eq 'happ,ngate')
Check 'v1: повторная миграция ничего не добавляет' ((Repair-ActiveClientsGroups $script:Raw $catalog) -eq 0)
Check 'v1: Sync после миграции — без потерь' (((@(Get-Prop $script:Raw 'activeClients') | Sort-Object) -join ',') -eq 'happ,ngate')

# своя программа вне групп → в work по customClients.group
$script:Raw = [pscustomobject]@{
    activeClients = @('myvpn')
    customClients = @([pscustomobject]@{ id='myvpn'; label='MyVPN'; group='work'; match=@([pscustomobject]@{ name='myvpn' }) })
}
$n18 = Repair-ActiveClientsGroups $script:Raw $catalog
$gw = @(); foreach ($g in @(Get-Prop $script:Raw 'groups')) { if ($g.id -eq 'work') { $gw = @($g.members) } }
Check 'custom вне групп: myvpn в work' (($n18 -eq 1) -and ($gw -contains 'myvpn'))

# две personal-группы: накопление, а не перезапись
$script:Raw = [pscustomobject]@{
    activeClients = @('halo','happ')
    groups = @([pscustomobject]@{ id='personal'; members=@('halo') }, [pscustomobject]@{ id='personal'; members=@('happ') })
}
$script:Raw.groups = @([pscustomobject]@{ id='personal'; members=@('ngate') }, [pscustomobject]@{ id='personal'; members=@('happ') })
$script:Raw.activeClients = @('ngate','happ')
Sync-ActiveClients
$gp = @(); foreach ($g in @(Get-Prop $script:Raw 'groups')) { if ($g.id -eq 'personal') { $gp = @($g.members) } }
Check 'две personal-группы: члены накоплены' (((@($gp) | Sort-Object) -join ',') -eq 'happ,ngate')
Check 'две personal-группы: activeClients оба' (((@(Get-Prop $script:Raw 'activeClients') | Sort-Object) -join ',') -eq 'happ,ngate')

# неизвестный id остаётся в activeClients, миграция пишет в лог, валидатор ругается
$script:Raw = [pscustomobject]@{
    activeClients = @('ngate','ghost')
    groups = @([pscustomobject]@{ id='work'; members=@('ngate') }, [pscustomobject]@{ id='personal'; members=@() })
}
$script:EdLog = @()
$n18 = Repair-ActiveClientsGroups $script:Raw $catalog
Sync-ActiveClients
Check 'неизвестный id: остаётся в activeClients' (@(Get-Prop $script:Raw 'activeClients') -contains 'ghost')
$allm = @(); foreach ($g in @(Get-Prop $script:Raw 'groups')) { $allm += @($g.members) }
Check 'неизвестный id: в группы не добавлен' ($allm -notcontains 'ghost')
Check 'неизвестный id: запись в лог' (($script:EdLog -join ' ') -match "неизвестный id 'ghost'")
$i18 = Test-ConfigIssues $script:Raw $catalog $null
Check 'неизвестный id: валидатор — ошибка' (HasText $i18 "неизвестная программа 'ghost'")

# v2-конфиг: activeClients вне групп после ручной правки — Sync его не выбрасывает
$script:Raw = [pscustomobject]@{
    activeClients = @('happ','ngate')
    groups = @([pscustomobject]@{ id='work'; members=@('ngate') }, [pscustomobject]@{ id='personal'; members=@() })
}
Sync-ActiveClients
Check 'id вне групп: Sync сохраняет в activeClients' (@(Get-Prop $script:Raw 'activeClients') -contains 'happ')
Check 'id вне групп: в группу сам не добавляется' (-not (@(@(Get-Prop $script:Raw 'groups') | ForEach-Object { $_.members }) -contains 'happ'))

# валидатор: дубль id группы — ошибка; activeClients вне групп — предупреждение
$i18 = Test-ConfigIssues ([pscustomobject]@{ activeClients=@('ngate','happ'); groups=@([pscustomobject]@{ id='work'; members=@('ngate') }, [pscustomobject]@{ id='work'; members=@('happ') }) }) $catalog $null
Check 'дубль группы: ошибка' (HasText $i18 "группа 'work' указана дважды")
$i18 = Test-ConfigIssues ([pscustomobject]@{ activeClients=@('ngate','happ'); groups=@([pscustomobject]@{ id='work'; members=@('ngate') }, [pscustomobject]@{ id='personal'; members=@() }) }) $catalog $null
Check 'activeClients вне групп: предупреждение' ((HasText $i18 "'happ' не входит ни в одну группу") -and ((ErrCount $i18) -eq 0))

Check 'миграция вызывается при загрузке до снимка OriginalJson' ($src.IndexOf('Repair-ActiveClientsGroups $script:Raw $script:Catalog') -lt $src.IndexOf('OriginalJson = ($script:Raw'))

Write-Host '--- правки групп и состава (живые Set-Program / Remove-Program / Set-ClientGroup) ---'
$script:Catalog = $catalog
$script:Raw = [pscustomobject]@{
    schemaVersion = 2; activeClients = @('ngate')
    groups = @([pscustomobject]@{ id='work'; members=@('ngate') }, [pscustomobject]@{ id='personal'; members=@() })
    customClients = @([pscustomobject]@{ id='myapp'; label='Моя'; group='personal'; match=@([pscustomobject]@{ name='myapp' }) })
    clientOverrides = [pscustomobject]@{ myapp=[pscustomobject]@{ label='x' } }
}
Set-ClientGroup 'iva' 'work'
Sync-ActiveClients
$gw = @(); foreach ($g in @(Get-Prop $script:Raw 'groups')) { if ($g.id -eq 'work') { $gw = @($g.members) } }
Check 'перевод в рабочую группу (и в activeClients)' (($gw -contains 'iva') -and (@(Get-Prop $script:Raw 'activeClients') -contains 'iva'))
Set-ClientGroup 'iva' 'personal'
Sync-ActiveClients
$gp = @(); $gw2 = @()
foreach ($g in @(Get-Prop $script:Raw 'groups')) { if ($g.id -eq 'personal') { $gp = @($g.members) } else { $gw2 = @($g.members) } }
Check 'перевод в личную убирает из рабочей' (($gp -contains 'iva') -and ($gw2 -notcontains 'iva'))
Remove-Program 'iva'
$all = @(); foreach ($g in @(Get-Prop $script:Raw 'groups')) { $all += @($g.members) }
Check 'удаление программы убирает из групп' ($all -notcontains 'iva')
Check 'удаление программы убирает из activeClients' (@(Get-Prop $script:Raw 'activeClients') -notcontains 'iva')
Remove-Program 'myapp'
Check 'удаление своей программы' (@(Get-Prop $script:Raw 'customClients').Count -eq 0)
Check 'удаление своей чистит clientOverrides' ((Get-Prop $script:Raw 'clientOverrides').PSObject.Properties.Match('myapp').Count -eq 0)
# вместо мёртвого Reset-Override — живой Set-Program: возврат каталожных процессов снимает match
$script:Raw = [pscustomobject]@{
    schemaVersion = 2; activeClients = @('ngate')
    groups = @([pscustomobject]@{ id='work'; members=@('ngate') }, [pscustomobject]@{ id='personal'; members=@() })
    customClients = @()
    clientOverrides = [pscustomobject]@{ ngate=[pscustomobject]@{ match=@([pscustomobject]@{ name='other' }) } }
}
Set-Program 'ngate' 'NGate' @('ngateclient') @('ngatetunservice') 'work'
$ovLive = Get-Prop (Get-Prop $script:Raw 'clientOverrides') 'ngate'
Check 'Set-Program: каталожные процессы снимают match из override' (-not ($ovLive.PSObject.Properties.Name -contains 'match'))
Check 'Set-Program: override не исчез целиком (label/services записаны)' ($null -ne $ovLive)
Check 'мёртвые функции удалены (Show-ClientDialog/Set-ClientEdit/Set-ClientActive/Remove-FromGroups/Remove-CustomClient/Reset-Override)' (-not ($src -match 'function (Show-ClientDialog|Set-ClientEdit|Set-ClientActive|Remove-FromGroups|Remove-CustomClient|Reset-Override)'))

Write-Host '--- находка 04: карточка не включает политику служб; «не трогать» не оставляет пустой override ---'
$spDef = $defs | Where-Object { $_.Name -eq 'Set-Program' }
Check 'Set-Program не назначает serviceStartup' ($spDef -and -not ($spDef.Extent.Text -match 'Add-Member -NotePropertyName serviceStartup'))
$script:Catalog = $catalog
$script:Raw = [pscustomobject]@{
    activeClients = @('ngate')
    groups = @([pscustomobject]@{ id='work'; members=@('ngate') }, [pscustomobject]@{ id='personal'; members=@() })
    customClients = @()
    clientOverrides = [pscustomobject]@{}
}
[void](Set-Program 'ngate' 'NGate переименован' @('ngateclient') @('ngatetunservice') 'work')
$ov0 = Get-Prop $script:Raw 'clientOverrides'
$ovN = Get-Prop $ov0 'ngate'
Check 'Set-Program: override создан (label)' ($null -ne $ovN -and [string](Get-Prop $ovN 'label') -eq 'NGate переименован')
Check 'Set-Program: serviceStartup НЕ добавляется' (-not ($ovN.PSObject.Properties.Name -contains 'serviceStartup'))
Check 'Set-Program: Get-ClientPolicy пуст' ((Get-ClientPolicy 'ngate') -eq '')
Set-ClientServicePolicy 'ngate' 'manual'
Check 'Set-ClientServicePolicy manual' ((Get-ClientPolicy 'ngate') -eq 'manual')
Set-ClientServicePolicy 'ngate' 'none'
Check 'Set-ClientServicePolicy none убирает ключ' ((Get-ClientPolicy 'ngate') -eq '' -and -not ((Get-Prop $ov0 'ngate').PSObject.Properties.Name -contains 'serviceStartup'))
Check 'none сохраняет прочие правки override (label)' ([string](Get-Prop (Get-Prop $ov0 'ngate') 'label') -eq 'NGate переименован')
$script:Raw = [pscustomobject]@{
    activeClients = @('iva')
    groups = @([pscustomobject]@{ id='work'; members=@('iva') }, [pscustomobject]@{ id='personal'; members=@() })
    customClients = @()
    clientOverrides = [pscustomobject]@{ iva = [pscustomobject]@{ serviceStartup = 'manual' } }
}
Set-ClientServicePolicy 'iva' 'none'
Check 'none: пустой override удалён из clientOverrides' (((Get-Prop $script:Raw 'clientOverrides').PSObject.Properties.Match('iva')).Count -eq 0)
Set-ClientServicePolicy 'iva' 'none'
Check 'none без override не создаёт пустой объект' (((Get-Prop $script:Raw 'clientOverrides').PSObject.Properties.Match('iva')).Count -eq 0)

Write-Host '--- находка 05: карточка сохраняет уточнения матчеров ---'
$script:Catalog = $catalog
$happM = @(Get-Prop $script:Catalog['happ'] 'match')
$happNames = @($happM | ForEach-Object { [string](Get-Prop $_ 'name') })
Check 'каталог Happ: xray с parentName' ((@($happM | Where-Object { [string](Get-Prop $_ 'name') -eq 'xray' -and [string](Get-Prop $_ 'parentName') -eq 'Happ' })).Count -eq 1)
$script:Raw = [pscustomobject]@{
    activeClients = @('happ')
    groups = @([pscustomobject]@{ id='personal'; members=@('happ') }, [pscustomobject]@{ id='work'; members=@() })
    customClients = @()
    clientOverrides = [pscustomobject]@{}
}
[void](Set-Program 'happ' 'Happ (рабочий)' $happNames @('HappService') 'personal')
$ovH = Get-Prop (Get-Prop $script:Raw 'clientOverrides') 'happ'
Check '05: смена названия не пишет match в override' (-not ($ovH.PSObject.Properties.Name -contains 'match'))
Check '05: label сохранён' ([string](Get-Prop $ovH 'label') -eq 'Happ (рабочий)')
Check '05: эффективные матчеры сохранили parentName' ((@(Get-EffectiveMatchers 'happ' | Where-Object { [string](Get-Prop $_ 'name') -eq 'xray' -and [string](Get-Prop $_ 'parentName') -eq 'Happ' })).Count -eq 1)
[void](Set-Program 'happ' 'Happ' @($happNames + 'happ-extra') @('HappService') 'personal')
$ovH2 = Get-Prop (Get-Prop $script:Raw 'clientOverrides') 'happ'
$m05 = @(Get-Prop $ovH2 'match')
$mx = @($m05 | Where-Object { [string](Get-Prop $_ 'name') -eq 'xray' })[0]
Check '05: добавлено имя — xray сохранил parentName' ($null -ne $mx -and [string](Get-Prop $mx 'parentName') -eq 'Happ')
$me = @($m05 | Where-Object { [string](Get-Prop $_ 'name') -eq 'happ-extra' })[0]
Check '05: добавлено имя — новое без уточнений' ($null -ne $me -and -not (Test-MatcherRefined $me))
$dropped = @(Get-DroppedRefinedMatchers $happM @($happNames | Where-Object { $_ -ne 'xray' }))
Check '05: удаление уточнённого xray — предупреждение' ($dropped -contains 'xray')
Check '05: без изменений предупреждений нет' (@(Get-DroppedRefinedMatchers $happM $happNames).Count -eq 0)
Check '05: merge тех же имён равен каталогу' (Test-MatchersSame (Merge-ProgramMatchers $happM $happNames) $happM)
$script:Raw = [pscustomobject]@{
    activeClients = @('myapp')
    groups = @([pscustomobject]@{ id='personal'; members=@('myapp') }, [pscustomobject]@{ id='work'; members=@() })
    customClients = @([pscustomobject]@{ id='myapp'; label='Моя'; group='personal'; match=@([pscustomobject]@{ name='myapp'; pathContains='\myapp\' }); services=@() })
    clientOverrides = [pscustomobject]@{}
}
[void](Set-Program 'myapp' 'Моя' @('myapp', 'myapp-helper') @() 'personal')
$cm = @(Get-Prop (@(Get-Prop $script:Raw 'customClients') | Where-Object { (Get-Prop $_ 'id') -eq 'myapp' })[0] 'match')
$c1 = @($cm | Where-Object { [string](Get-Prop $_ 'name') -eq 'myapp' })[0]
$c2 = @($cm | Where-Object { [string](Get-Prop $_ 'name') -eq 'myapp-helper' })[0]
Check '05: своя программа — pathContains сохранён' ($null -ne $c1 -and [string](Get-Prop $c1 'pathContains') -eq '\myapp\')
Check '05: своя программа — новое имя без уточнений' ($null -ne $c2 -and -not (Test-MatcherRefined $c2))

Write-Host '--- регресс 1.12.1: видимость запуска редактора, колонка статистики, тексты экранов ---'
$traySrc = Get-Content (Join-Path $repo 'TrayIcon.ps1') -Raw
$setupSrc = Get-Content (Join-Path $repo 'AppArbiterSetup.ps1') -Raw
Check 'трей: каталог зафиксирован на верхнем уровне' ($traySrc -match '(?m)^\$ScriptDir\s*=\s*\$PSScriptRoot')
Check 'трей: редактор ищется от $ScriptDir' ($traySrc -match 'Join-Path \$ScriptDir ''AppArbiterConfig\.ps1''')
Check 'трей: Start-Process с -ErrorAction Stop' ($traySrc -match 'Start-Process powershell -ErrorAction Stop')
Check 'трей: без -WindowStyle Hidden (иначе форма невидима)' ($traySrc -notmatch 'WindowStyle Hidden -ErrorAction Stop')
Check 'редактор: скрывает собственную консоль' ($src -match 'GetConsoleWindow')
Check 'редактор: перехват исключений UI в лог' ($src -match 'add_ThreadException')
Check 'редактор: лог «окно показано»' ($src -match 'окно показано')
Check 'редактор: перерисовка откладывается из ItemCheck' ($src -match 'function Queue-Refresh')
Check 'редактор: списки без галочек (нет ItemCheck)' ($src -notmatch 'add_ItemCheck')
Check 'редактор: перерисовка откладывается' ($src -match 'function Queue-Refresh')
Check 'редактор: сброс флага в finally' ($src -match '(?s)function Refresh-Ui \{.*?finally \{\s*\$script:Refreshing = \$false')
Check 'редактор: ошибки перерисовки в лог' ($src -match 'ОШИБКА Refresh-Ui')
Check 'редактор: журнал добавления/переноса программ' (($src -match 'добавлена программа') -and ($src -match 'перенесена программа'))
Check 'редактор: лог причины закрытия окна' ($src -match 'окно закрывается \(причина')
Check 'шаг 3: кнопка «Выбрать все»' ($setupSrc -match "\`$all3\.Text = 'Выбрать все'")
Check 'выбор клиентов: подпись «Выберите программы»' ($setupSrc -match "\`$hint\.Text = 'Выберите программы'")
Check 'выбор клиентов: метка «не тестировался»' ($setupSrc -match '\(не тестировался\)')
Check 'выбор клиентов: email для отклика' ($setupSrc -match 'apparbiterwg@gmail\.com')
Check 'выбор клиентов: старой метки «уточнить» нет' ($setupSrc -notmatch '\[уточнить\]')
Check 'установщик: «ярлыки с проверкой на VPN»' ($setupSrc -match 'ярлыки с проверкой на VPN перед запуском')
Check 'установщик: подпись про VPN на роутере' ($setupSrc -match 'Не спасёт от включения VPN на роутере')
Check 'шаг 3: галочка «Установить Конструктор»' ($setupSrc -match 'Установить Конструктор ярлыков')
Check 'шаг 3: описание Конструктора' ($setupSrc -match 'не трогая уже созданные ярлыки')
$ctorPath = Join-Path $repo 'AppArbiterShortcuts.ps1'
Check 'конструктор: файл в репозитории' (Test-Path $ctorPath)
$ctorSrc = ''
if (Test-Path $ctorPath) { $ctorSrc = Get-Content $ctorPath -Raw }
Check 'конструктор: режим -Validate' ($ctorSrc -match '\[switch\]\$Validate')
Check 'конструктор: пишет launchers.json версии 3' ($ctorSrc -match "\['version'\]\s*=\s*3")
Check 'конструктор: спрашивает «Если проверка не пройдена»' ($ctorSrc -match 'Если проверка не пройдена' -and $ctorSrc -notmatch 'Если проверка не прошла')
$buildSrc2 = Get-Content (Join-Path $repo 'tools/build-dist.py') -Raw
Check 'поставка: конструктор включён' ($buildSrc2 -match 'AppArbiterShortcuts.ps1')
Check 'трей: пункт «Конструктор ярлыков…»' ($traySrc -match 'Конструктор ярлыков…')
$gateSrc = Get-Content (Join-Path $repo 'Start-WorkApp.ps1') -Raw
Check 'gate: учитывает check.onFail (block/warn/allow в Get-GateAction)' ($gateSrc -match 'switch \(\$onFail\)' -and $gateSrc -match "'allow' \{ return 'override' \}" -and $gateSrc -match "'warn'  \{ return 'warn' \}")
Check 'gate: проверка страны включается флагом' ($gateSrc -match '\$checkCountry\.enabled')
Check 'gate: старый type=none поддержан' ($gateSrc -match "type -ne 'none'")
Check 'gate: выбор способа проверки хоста' (($gateSrc -match 'Test-TcpPort') -and ($gateSrc -match 'Test-IcmpHost') -and ($gateSrc -match 'Test-HttpHost'))
Check 'gate: попап на WinForms, без числовых артефактов' ($gateSrc -match 'MessageBoxIcon')
$consentFn = [regex]::Match($setupSrc, '(?s)function Show-ServiceStartupConsent[^\r\n]*\{.*?\r?\n\}').Value
Check 'согласие по службам: ListView вместо ListBox' ($consentFn -match "New-Object System\.Windows\.Forms\.ListView")
Check 'согласие по службам: подсветка предлагаемых строк' ($consentFn -match 'FromArgb\(192, 64, 0\)')
Check 'согласие по службам: легенда о выделении' ($consentFn -match 'будет переведено в «Вручную»')
Check 'шаг 3: кнопка снимает всё при повторном нажатии' ($setupSrc -match 'SetItemChecked\(\$i, \(-not \$allOn\)\)')
$all3Block = [regex]::Match($setupSrc, '(?s)\$all3\.add_Click\(\{.*?\r?\n    \}\)').Value
Check 'шаг 3: места ярлыков кнопкой не меняются' (($all3Block.Length -gt 0) -and ($all3Block -notmatch 'cbDesktop'))
Check 'трей: отказ запуска показывается окном' ($traySrc -match 'Не удалось запустить редактор конфигурации')
Check 'трей: запуск редактора логируется' ($traySrc -match 'editor: запуск')
Check 'редактор: trap на сбой запуска' ($src -match '(?m)^trap \{')
Check 'находка 68: редактор пишет editor.log в DataDir' ($src.Contains("`$EditorLogFile = Join-Path `$DataDir 'editor.log'"))
Check 'находка 68: trap до загрузки WinForms' (($src.IndexOf('trap {') -ge 0) -and ($src.IndexOf('trap {') -lt $src.IndexOf('Add-Type -AssemblyName System.Windows.Forms')))
Check 'редактор: сбой запуска показывается окном' ($src -match 'Редактор конфигурации не запустился')
$statFn = [regex]::Match($traySrc, '(?s)function Show-Statistics \{.*?\r?\n\}').Value
Check 'статистика: MessageBox заменён своим окном' (($statFn.Length -gt 0) -and ($statFn -notmatch 'MessageBox\]::Show'))
Check 'статистика: моноширинный шрифт' ($statFn -match "Font\('Consolas'")
Check 'статистика: колонка чисел сохранена' ($statFn -match '\{0,-14\}\{1,8\}')
Check 'знакомство: Watch в карточке сторожа' ($setupSrc -match '1\. Watch — сторож процессов')
Check 'знакомство: Gate в карточке проверки страны' ($setupSrc -match '2\. Gate — проверка страны')
Check 'шаг ярлыков: примечание про панель задач убрано' ($setupSrc -notmatch 'LauncherTaskbarNote')

Write-Host '--- регресс 1.12.2: INSTALL.cmd, «Выбрать все», тексты, точки запуска редактора ---'
$buildSrc = Get-Content (Join-Path $repo 'tools/build-dist.py') -Raw
Check 'поставка: вход INSTALL.cmd' ($buildSrc -match '"INSTALL\.cmd", "INSTALL\.cmd"')
Check 'поставка: кириллического входа нет' ($buildSrc -notmatch 'Установить\.cmd')
Check 'репозиторий: INSTALL.cmd существует' (Test-Path (Join-Path $repo 'INSTALL.cmd'))
Check 'репозиторий: кириллического входа нет' (-not (Test-Path (Join-Path $repo 'Установить.cmd')))
Check 'знакомство: пояснение про процесс/адаптер убрано' ($setupSrc -notmatch 'ни процесса, ни адаптера')
$selFn = [regex]::Match($setupSrc, '(?s)function Select-ClientsGui[^\r\n]*\{.*?\r?\n\}').Value
Check 'выбор клиентов: галочка «Выбрать все»' ($selFn -match "Text = 'Выбрать все'")
Check 'выбор клиентов: переключатель меняет все отметки' ($selFn -match 'SetItemChecked\(\$i, \$all\.Checked\)')
Check 'выбор клиентов: ручное снятие сбрасывает переключатель' ($selFn -match 'add_ItemCheck')
Check 'выбор клиентов: переключатель добавлен на форму' ($selFn -match 'AddRange\(@\(\$list, \$all,')
Check 'редактор: точка «каталог загружен»' ($src -match 'каталог загружен')
Check 'редактор: точка «конфиг прочитан»' ($src -match 'конфиг прочитан')
Check 'редактор: конфиг читается после объявлений' ($src.IndexOf('function Set-RawProp') -lt $src.IndexOf("`$script:Read = Read-ConfigRaw"))
Check 'редактор: точка «окно построено»' ($src -match 'окно построено')
Check 'редактор: точка «показ окна начат»' ($src -match 'показ окна начат')
Check 'трей: редактор запускается в STA' ($traySrc -match '-NoProfile -STA -ExecutionPolicy Bypass')

Write-Host '--- регресс 1.12.6: пустые id в activeClients, дефолт Happ ---'
$setupSrc3 = Get-Content (Join-Path $repo 'AppArbiterSetup.ps1') -Raw
Check 'дефолт личного VPN — только Happ' ($setupSrc3 -match "\`$DefaultPersonalActive = @\('happ'\)")
Check 'Build-Config чистит пустые и вложенные id' ($setupSrc3 -match 'activeClients   = @\(@\(\$workIds\) \+ @\(\$personalIds\)')

$setupParsed = [System.Management.Automation.Language.Parser]::ParseInput((Get-Content (Join-Path $repo 'AppArbiterSetup.ps1') -Raw), [ref]$null, [ref]$null)
$defs3 = $setupParsed.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)
foreach ($name in @('Get-SelectionValue','Build-Config')) {
    $f = $defs3 | Where-Object { $_.Name -eq $name }
    if (-not $f) { throw "функция не найдена: $name" }
    . ([ScriptBlock]::Create($f.Extent.Text))
}
$sel = @{
    active   = @(@(), 'ngate', '', 'ngate')
    work     = @(@(), 'ngate')
    personal = @()
}
$cfg = Build-Config $sel $null
Check 'Build-Config: в activeClients нет пустых id' (@($cfg.activeClients | Where-Object { -not ([string]$_).Trim() }).Count -eq 0)
Check 'Build-Config: activeClients без дублей' (@($cfg.activeClients).Count -eq 1 -and [string]$cfg.activeClients[0] -eq 'ngate')
Check 'Build-Config: work без пустых' (@($cfg.groups[0].members | Where-Object { -not ([string]$_).Trim() }).Count -eq 0)
Check 'Build-Config: personal пуст, но без null' (@($cfg.groups[1].members).Count -eq 0)

Write-Host '--- находка 08: Build-Config сохраняет свои программы из existing ---'
$ex08 = [pscustomobject]@{
    customClients = @([pscustomobject]@{ id = 'myvpn'; label = 'MyVPN'; group = 'personal'; match = @([pscustomobject]@{ name = 'myvpn' }) })
    activeClients = @('ngate', 'myvpn')
    groups = @(
        [pscustomobject]@{ id = 'work'; members = @('ngate') },
        [pscustomobject]@{ id = 'personal'; members = @('myvpn') }
    )
}
$cfg08 = Build-Config @{ active = @('ngate', 'happ'); work = @('ngate'); personal = @('happ') } $ex08
Check 'находка 08: своя программа остаётся в activeClients' (@($cfg08.activeClients) -contains 'myvpn')
Check 'находка 08: своя программа остаётся в personal' ((@($cfg08.groups[1].members) -contains 'myvpn') -and (@($cfg08.groups[0].members) -notcontains 'myvpn'))
Check 'находка 08: выбор установщика применён' ((@($cfg08.activeClients) -contains 'happ') -and (@($cfg08.activeClients) -contains 'ngate'))
$ex08w = [pscustomobject]@{
    customClients = @([pscustomobject]@{ id = 'mycorp'; label = 'MyCorp'; group = 'work'; match = @([pscustomobject]@{ name = 'mycorp' }) })
    activeClients = @('mycorp')
    groups = @(
        [pscustomobject]@{ id = 'work'; label = 'Рабочие'; members = @('mycorp') },
        [pscustomobject]@{ id = 'personal'; label = 'Личные'; members = @() }
    )
}
$cfg08w = Build-Config @{ active = @('ngate'); work = @('ngate'); personal = @() } $ex08w
Check 'находка 08: своя программа из work остаётся в work' (@($cfg08w.groups[0].members) -contains 'mycorp' -and (@($cfg08w.groups[1].members) -notcontains 'mycorp'))
Check 'находка 08: mycorp в activeClients' (@($cfg08w.activeClients) -contains 'mycorp')
$ex08n = [pscustomobject]@{
    customClients = @([pscustomobject]@{ id = 'myvpn'; label = 'MyVPN'; group = 'personal'; match = @([pscustomobject]@{ name = 'myvpn' }) })
    activeClients = @('ngate')
    groups = @([pscustomobject]@{ id = 'work'; members = @('ngate') }, [pscustomobject]@{ id = 'personal'; members = @() })
}
$cfg08n = Build-Config @{ active = @('ngate'); work = @('ngate'); personal = @() } $ex08n
Check 'находка 08: неактивная своя программа не добавляется' (@($cfg08n.activeClients) -notcontains 'myvpn')
$cfg08e = Build-Config @{ active = @('ngate', 'happ'); work = @('ngate'); personal = @('happ') } $null
Check 'находка 08: без existing результат как раньше' ((@($cfg08e.activeClients) -join ',') -eq 'ngate,happ')
Check 'находка 08: Save-Config сообщает число своих программ' ($setupSrc3.Contains('своих программ: $(@($cfg.customClients).Count)'))

# Get-Prop/Get-List/Set-RawProp/Remove-EmptyIds загружены выше через $want
$script:Raw = [pscustomobject]@{
    activeClients = @(@(), 'happ', '')
    groups = @(
        [pscustomobject]@{ id = 'work'; members = @(@(), 'ngate', ' ') },
        [pscustomobject]@{ id = 'personal'; members = @('happ') }
    )
}
$changed = Remove-EmptyIds
Check 'редактор: пустые id вычищаются при загрузке' ($changed -eq $true)
Check 'редактор: activeClients после чистки' (@($script:Raw.activeClients).Count -eq 1 -and [string]$script:Raw.activeClients[0] -eq 'happ')
Check 'редактор: members work после чистки' (@($script:Raw.groups[0].members).Count -eq 1)
Check 'редактор: повторная чистка ничего не меняет' ((Remove-EmptyIds) -eq $false)







Write-Host '--- находка 52: label групп сохраняется при пересборке ---'
$script:Raw = [pscustomobject]@{
    schemaVersion = 2; activeClients = @('ngate','happ')
    groups = @(
        [pscustomobject]@{ id='work'; label='Рабочие'; members=@('ngate') },
        [pscustomobject]@{ id='personal'; label='Личные'; members=@('happ') }
    )
}
Sync-ActiveClients
$g52w = @(Get-Prop $script:Raw 'groups' | Where-Object { $_.id -eq 'work' })[0]
$g52p = @(Get-Prop $script:Raw 'groups' | Where-Object { $_.id -eq 'personal' })[0]
Check 'Sync: label work сохранён' ($g52w.label -eq 'Рабочие')
Check 'Sync: label personal сохранён' ($g52p.label -eq 'Личные')
Check 'Sync: порядок ключей группы как у установщика (id, label, members)' (((@($g52w.PSObject.Properties.Name)) -join ',') -eq 'id,label,members')
Set-ClientGroup 'iva' 'work'
$g52w = @(Get-Prop $script:Raw 'groups' | Where-Object { $_.id -eq 'work' })[0]
$g52p = @(Get-Prop $script:Raw 'groups' | Where-Object { $_.id -eq 'personal' })[0]
Check 'Set-ClientGroup: label сохранены' (($g52w.label -eq 'Рабочие') -and ($g52p.label -eq 'Личные') -and ($g52w.members -contains 'iva'))
Sync-ActiveClients
Remove-Program 'iva'
$g52w = @(Get-Prop $script:Raw 'groups' | Where-Object { $_.id -eq 'work' })[0]
Check 'Remove-Program: label сохранён' ($g52w.label -eq 'Рабочие')

$script:Raw = [pscustomobject]@{
    schemaVersion = 2; activeClients = @('ngate','happ')
    groups = @(
        [pscustomobject]@{ id='work'; label='Рабочие'; members=@('ngate') },
        [pscustomobject]@{ id='personal'; label='Личные'; members=@() }
    )
}
$n52 = Repair-ActiveClientsGroups $script:Raw $catalog
$g52p = @(Get-Prop $script:Raw 'groups' | Where-Object { $_.id -eq 'personal' })[0]
Check 'Repair: happ добавлен в personal, label сохранён' (($n52 -eq 1) -and ($g52p.label -eq 'Личные') -and ($g52p.members -contains 'happ'))

$script:Raw = [pscustomobject]@{
    schemaVersion = 2; activeClients = @('happ')
    groups = @([pscustomobject]@{ id='personal'; members=@('happ') })
}
Sync-ActiveClients
$g52p = @(Get-Prop $script:Raw 'groups' | Where-Object { $_.id -eq 'personal' })[0]
Check 'без label: label не выдумывается' (-not (@($g52p.PSObject.Properties.Name) -contains 'label'))

Write-Host '--- находка 49: проблемные записи — видны и удаляются из UI ---'
$cfg49 = [pscustomobject]@{
    schemaVersion = 2
    activeClients = @('happ','ghost')
    groups = @([pscustomobject]@{ id='work'; members=@() }, [pscustomobject]@{ id='personal'; members=@('happ') })
    customClients = @([pscustomobject]@{ id='ngate'; label='Дубль'; group='personal'; match=@([pscustomobject]@{ name='x' }) })
    clientOverrides = [pscustomobject]@{ ghost = [pscustomobject]@{ label='x' } }
}
$p49 = @(Get-ProblemRecords $cfg49 $catalog)
Check 'проблемные: custom с каталожным id' (@($p49 | Where-Object { $_.Kind -eq 'custom' -and $_.Id -eq 'ngate' }).Count -eq 1)
Check 'проблемные: override неизвестной программы' (@($p49 | Where-Object { $_.Kind -eq 'override' -and $_.Id -eq 'ghost' }).Count -eq 1)
Check 'проблемные: неизвестный activeClients' (@($p49 | Where-Object { $_.Kind -eq 'active' -and $_.Id -eq 'ghost' }).Count -eq 1)
Check 'валидатор: те же записи — ошибки' (Test-HasErrors (Test-ConfigIssues $cfg49 $catalog $null))
foreach ($pr in @($p49 | Where-Object { $_.Kind -eq 'override' })) { Remove-ProblemRecord $cfg49 $pr | Out-Null }
Check 'удаление override: ghost убран' ((Get-Prop $cfg49 'clientOverrides').PSObject.Properties.Match('ghost').Count -eq 0)
$p49b = @(Get-ProblemRecords $cfg49 $catalog)
foreach ($pr in @($p49b | Where-Object { $_.Kind -eq 'custom' })) { Remove-ProblemRecord $cfg49 $pr | Out-Null }
foreach ($pr in @($p49b | Where-Object { $_.Kind -eq 'active' })) { Remove-ProblemRecord $cfg49 $pr | Out-Null }
Check 'после удаления проблемных не осталось' (@(Get-ProblemRecords $cfg49 $catalog).Count -eq 0)
Check 'валидатор после удаления: ошибок нет' ((ErrCount (Test-ConfigIssues $cfg49 $catalog $null)) -eq 0)

$cfg49b = [pscustomobject]@{
    schemaVersion = 2
    activeClients = @('happ')
    groups = @([pscustomobject]@{ id='work'; members=@() }, [pscustomobject]@{ id='personal'; members=@('happ') })
    customClients = @([pscustomobject]@{ id='myvpn'; label='Без процессов'; group='personal'; match=@() })
    clientOverrides = [pscustomobject]@{ happ = $null }
}
$p49 = @(Get-ProblemRecords $cfg49b $catalog)
Check 'проблемные: custom без имён процессов' (@($p49 | Where-Object { $_.Kind -eq 'custom' -and $_.Id -eq 'myvpn' }).Count -eq 1)
Check 'проблемные: пустая правка override' (@($p49 | Where-Object { $_.Kind -eq 'override' -and $_.Id -eq 'happ' }).Count -eq 1)
$cfg49ok = [pscustomobject]@{
    schemaVersion = 2; activeClients = @('happ')
    groups = @([pscustomobject]@{ id='work'; members=@() }, [pscustomobject]@{ id='personal'; members=@('happ') })
}
Check 'валидный конфиг: проблемных записей нет' (@(Get-ProblemRecords $cfg49ok $catalog).Count -eq 0)
Check 'UI: кнопка «Проблемные» и обработчик с Remove-ProblemRecord' ($src.Contains('$btnProblems.add_Click({') -and $src.Contains('Remove-ProblemRecord $script:Raw $prob[$i]'))
Check 'UI: Refresh-Ui обновляет кнопку проблемных' ($src.Contains('$btnProblems.Enabled = (@($prob).Count -gt 0)'))

Write-Host '--- находка 25: пустой activeClients — предупреждение о режиме ожидания ---'
$e25 = Test-ConfigIssues ([pscustomobject]@{ activeClients = @(); groups = @([pscustomobject]@{ id='work'; members=@() }, [pscustomobject]@{ id='personal'; members=@() }) }) $catalog $null
Check 'валидатор: пустой activeClients — предупреждение «режим ожидания»' (@($e25 | Where-Object { $_.Text -like '*режим ожидания*' }).Count -eq 1)
Check 'валидатор: старого текста про «состав по умолчанию» нет' (@($e25 | Where-Object { $_.Text -like '*состав по умолчанию*' }).Count -eq 0)

Write-Host '--- находка 47: вопрос о несохранённых изменениях при закрытии ---'
$script:Raw = [pscustomobject]@{
    schemaVersion = 2; activeClients = @('happ')
    groups = @([pscustomobject]@{ id='work'; members=@() }, [pscustomobject]@{ id='personal'; members=@('happ') })
}
$orig47 = ($script:Raw | ConvertTo-Json -Depth 12)
Check 'Test-Dirty: без правок — false' (-not (Test-Dirty $script:Raw $orig47))
Set-ClientGroup 'happ' 'work'
Check 'Test-Dirty: после правки — true' (Test-Dirty $script:Raw $orig47)
$script:Raw = [pscustomobject]@{
    schemaVersion = 2; activeClients = @('happ')
    groups = @([pscustomobject]@{ id='work'; members=@() }, [pscustomobject]@{ id='personal'; members=@('happ') })
}
Check 'Test-Dirty: правку вернули — false' (-not (Test-Dirty $script:Raw $orig47))
$script:Raw = [pscustomobject]@{
    schemaVersion = 2; activeClients = @('happ')
    groups = @([pscustomobject]@{ id='personal'; members=@('happ') }, [pscustomobject]@{ id='work'; members=@() })
}
Repair-ActiveClientsGroups $script:Raw $catalog | Out-Null
Sync-ActiveClients
$orig47b = ($script:Raw | ConvertTo-Json -Depth 12)
Sync-ActiveClients
Check 'Test-Dirty: Sync в Refresh-Ui не помечает конфиг изменённым' (-not (Test-Dirty $script:Raw $orig47b))

Check 'закрытие: FormClosing спрашивает о несохранённых изменениях' ($src.Contains('Есть несохранённые изменения. Сохранить их в config.json перед закрытием?'))
Check 'закрытие: YesNoCancel, «Отмена» отменяет закрытие' (($src.Contains("'YesNoCancel'")) -and ($src.Contains('$_.Cancel = $true')))
Check 'закрытие: «Да» вызывает кнопку «Сохранить»' ($src.Contains('$btnSave.PerformClick()'))
Check 'закрытие: проверка — Test-Dirty Raw против OriginalJson' ($src.Contains('if (-not (Test-Dirty $script:Raw $script:OriginalJson)) { return }'))
Check 'загрузка: Sync до снимка OriginalJson (без ложного «изменено»)' ($src -match 'Repair-ActiveClientsGroups \$script:Raw \$script:Catalog\r?\n(?:#[^\r\n]*\r?\n)*Sync-ActiveClients\r?\n\$script:OriginalJson')

Write-Host '--- находка 46: имена процессов без .exe ---'
Check 'нормализация: .exe срезан (регистр не важен)' ((Normalize-ProcessName 'Happ.EXE') -ceq 'Happ')
Check 'нормализация: пробелы убраны' ((Normalize-ProcessName ' foo.exe ') -ceq 'foo')
Check 'нормализация: без .exe — как есть' ((Normalize-ProcessName 'xray') -ceq 'xray')
Check 'нормализация: .exe не в конце не трогаем' ((Normalize-ProcessName 'my.exe.tool') -ceq 'my.exe.tool')
Check 'нормализация: одно «.exe» — пусто' ((Normalize-ProcessName '.exe') -ceq '')
$n46 = @(Get-NormalizedProcesses @('happ.exe','Happ.EXE',' foo ','','.exe'))
Check 'список: .exe снят, дубль по регистру, пустые убраны' ((@($n46) -join ',') -eq 'happ,foo')

$script:Catalog = $catalog
$script:Raw = [pscustomobject]@{
    schemaVersion = 2; activeClients = @()
    groups = @([pscustomobject]@{ id='work'; members=@() }, [pscustomobject]@{ id='personal'; members=@() })
    customClients = @()
}
$id46 = Set-Program '' 'Моя утилита' @('happ.exe','Happ.EXE',' foo ') @() 'personal'
$cc46 = @(Get-Prop $script:Raw 'customClients' | Where-Object { (Get-Prop $_ 'id') -eq $id46 })[0]
$m46 = @(Get-Prop $cc46 'match' | ForEach-Object { [string](Get-Prop $_ 'name') })
Check 'Set-Program: match = foo, happ (нормализовано, дубль снят)' (((@($m46) | Sort-Object) -join ',') -eq 'foo,happ')

$effTok = Eff ([pscustomobject]@{})
$c46 = Test-ProgramConflict 'Моя' @('xray.exe') 'personal' '' $effTok
Check 'Test-ProgramConflict: xray.exe нормализуется и не конфликтует' ((@($c46.Errors).Count -eq 0) -and (@($c46.Warnings).Count -eq 0))
$cfgTok = [pscustomobject]@{ activeClients = @('happ'); groups = @([pscustomobject]@{ id='work'; members=@() }, [pscustomobject]@{ id='personal'; members=@('happ') }) }
$effTok = Eff $cfgTok
$c46 = Test-ProgramConflict 'Моя' @('xray.exe') 'personal' '' $effTok
Check 'Test-ProgramConflict: xray.exe ловит уточнённое ядро Happ' ((@($c46.Errors).Count -eq 0) -and (($c46.Warnings -join ' ') -match 'ядро с уточнением'))

$cfg46 = [pscustomobject]@{
    activeClients = @('happ')
    groups = @([pscustomobject]@{ id='work'; members=@() }, [pscustomobject]@{ id='personal'; members=@('happ') })
    customClients = @([pscustomobject]@{ id='myvpn'; label='MyVPN'; group='personal'; match=@([pscustomobject]@{ name='happ.exe' }) })
    clientOverrides = [pscustomobject]@{ xray = [pscustomobject]@{ match = @([pscustomobject]@{ name='xray.exe' }) } }
}
$i46 = Test-ConfigIssues $cfg46 $catalog $null
Check 'валидатор: xray.exe в override — предупреждение' ((HasText $i46 "clientOverrides 'xray'") -and (HasText $i46 'с расширением .exe'))
Check 'валидатор: happ.exe в customClients — предупреждение' ((HasText $i46 "customClients 'myvpn'") -and (HasText $i46 'с расширением .exe'))
Check 'валидатор: это предупреждения, не ошибки' ((ErrCount $i46) -eq 0)
$i46 = Test-ConfigIssues $cfg45b $catalog $null
Check 'валидатор: чистые имена — без предупреждений про .exe' (-not (HasText $i46 'с расширением .exe'))

Check 'карточка: разбор процессов нормализует .exe (оба места)' (([regex]::Matches($src, 'Get-NormalizedProcesses \(\$tProc\.Text -split')).Count -ge 2)
Check 'карточка: add_Leave нормализует поле процессов' ($src.Contains('$tProc.add_Leave({') -and $src.Contains('$norm = @(Get-NormalizedProcesses ($tProc.Text -split'))
Check 'Edit: Set-Program использует Get-NormalizedProcesses' ($src.Contains('$wanted = @(Get-NormalizedProcesses $Processes)'))

Write-Host '--- находка 45: валидатор — пересечение процессов между группами ---'
$cfg45 = [pscustomobject]@{
    activeClients = @('ngate','happ')
    groups = @([pscustomobject]@{ id='work'; members=@('ngate') }, [pscustomobject]@{ id='personal'; members=@('happ') })
    clientOverrides = [pscustomobject]@{ ngate = [pscustomobject]@{ match = @([pscustomobject]@{ name='Happ' }) } }
}
$i45 = Test-ConfigIssues $cfg45 $catalog $null
Check 'пересечение work↔personal (override match): ошибка' ((HasText $i45 'указан и в рабочей') -and (Test-HasErrors $i45))
Check 'пересечение: сообщение называет процесс и обе программы' ((HasText $i45 "'Happ'") -and (HasText $i45 '«NGate»') -and (HasText $i45 '«Happ»'))
Check 'пересечение: объясняет приоритет рабочей группы' (HasText $i45 'монитор проверит рабочую группу первой')

$cfg45b = [pscustomobject]@{
    activeClients = @('ngate','happ')
    groups = @([pscustomobject]@{ id='work'; members=@('ngate') }, [pscustomobject]@{ id='personal'; members=@('happ') })
}
$i45 = Test-ConfigIssues $cfg45b $catalog $null
Check 'регрессия: валидный конфиг — без ошибок пересечения' (-not (HasText $i45 'указан и в рабочей'))

# уточнённый personal-матчер (Happ → xray parentName) и «голый» xray в рабочей своей программы
$cfg45c = [pscustomobject]@{
    activeClients = @('happ','workx')
    groups = @([pscustomobject]@{ id='work'; members=@('workx') }, [pscustomobject]@{ id='personal'; members=@('happ') })
    customClients = @([pscustomobject]@{ id='workx'; label='Рабочая X'; group='work'; match=@([pscustomobject]@{ name='xray' }) })
}
$i45 = Test-ConfigIssues $cfg45c $catalog $null
Check 'пересечение с уточнённым ядром personal: тоже ошибка' ((HasText $i45 "'xray'") -and (HasText $i45 'указан и в рабочей') -and (Test-HasErrors $i45))

# обе программы в рабочей группе с одним именем — не пересечение групп
$cfg45d = [pscustomobject]@{
    activeClients = @('ngate','iva')
    groups = @([pscustomobject]@{ id='work'; members=@('ngate','iva') }, [pscustomobject]@{ id='personal'; members=@() })
    clientOverrides = [pscustomobject]@{ iva = [pscustomobject]@{ match = @([pscustomobject]@{ name='ngateclient' }) } }
}
$i45 = Test-ConfigIssues $cfg45d $catalog $null
Check 'обе в рабочей с общим процессом: не ошибка пересечения' (-not (HasText $i45 'указан и в рабочей'))

# activeClients вне групп и дубль группы (находка 18) — на месте
$cfg45e = [pscustomobject]@{
    activeClients = @('ngate','iva')
    groups = @([pscustomobject]@{ id='work'; members=@('ngate') })
}
$i45 = Test-ConfigIssues $cfg45e $catalog $null
Check 'activeClients вне групп: предупреждение с текстом «не входит ни в одну группу»' (HasText $i45 "'iva' не входит ни в одну группу")
$cfg45f = [pscustomobject]@{
    activeClients = @('ngate','happ')
    groups = @([pscustomobject]@{ id='personal'; members=@('happ') }, [pscustomobject]@{ id='personal'; members=@('ngate') })
}
$i45 = Test-ConfigIssues $cfg45f $catalog $null
Check 'две группы personal: ошибка' ((HasText $i45 "группа 'personal' указана дважды") -and (Test-HasErrors $i45))

Write-Host '--- находка 19: конфликты только с наблюдаемыми (Active), уточнения матчеров ---'
$effEmpty = Eff ([pscustomobject]@{})
$c19 = Test-ProgramConflict 'My' @('xray') 'personal' '' $effEmpty
Check 'пустой конфиг: своя программа с xray — без ошибок и предупреждений' ((@($c19.Errors).Count -eq 0) -and (@($c19.Warnings).Count -eq 0))
$c19 = Test-ProgramConflict 'My' @('xray','sing-box','mihomo','openvpn','wireguard') 'personal' '' $effEmpty
Check 'пустой конфиг: набор общих ядер — не конфликт' ((@($c19.Errors).Count -eq 0) -and (@($c19.Warnings).Count -eq 0))
$c19 = Test-ProgramConflict 'Happ' @('Happ') 'personal' '' $effEmpty
Check 'Happ не наблюдается: название не блокирует' (@($c19.Errors).Count -eq 0)
Check 'Happ не наблюдается: подсказка «есть в каталоге»' (($c19.Warnings -join ' ') -match 'есть в каталоге, но не наблюдается')

$cfg19 = [pscustomobject]@{
    activeClients = @('happ','ngate')
    groups = @([pscustomobject]@{ id='work'; members=@('ngate') }, [pscustomobject]@{ id='personal'; members=@('happ') })
}
$eff19 = Eff $cfg19
$c19 = Test-ProgramConflict 'Happ' @('Happ') 'personal' '' $eff19
Check 'Happ наблюдается: название — ошибка' (@($c19.Errors).Count -gt 0)
$c19 = Test-ProgramConflict 'Моя' @('xray') 'personal' '' $eff19
Check 'xray в своей группе vs ядро Happ (parentName): предупреждение, не ошибка' ((@($c19.Errors).Count -eq 0) -and (($c19.Warnings -join ' ') -match 'ядро с уточнением') -and (($c19.Warnings -join ' ') -match 'Happ'))
$c19 = Test-ProgramConflict 'Моя' @('xray') 'work' '' $eff19
Check 'xray в чужой группе vs ядро Happ: ошибка' ((@($c19.Errors).Count -gt 0) -and (($c19.Errors -join ' ') -match 'ядро с уточнением'))
$c19 = Test-ProgramConflict 'Моя' @('ngateclient','myproc') 'personal' '' $eff19
Check 'ngateclient (активная рабочая, без уточнений) в личной: ошибка как раньше' ((@($c19.Errors).Count -gt 0) -and (($c19.Errors -join ' ') -match 'другой группе'))
$c19 = Test-ProgramConflict 'Моя' @('ngateclient','myproc') 'work' '' $eff19
Check 'ngateclient в рабочей группе: предупреждение, не ошибка' ((@($c19.Errors).Count -eq 0) -and (@($c19.Warnings).Count -gt 0))
$c19 = Test-ProgramConflict 'Моя' @('ngateclient') 'work' '' $eff19
Check 'ngateclient один: те же процессы — ошибка (как раньше)' ((@($c19.Errors).Count -gt 0) -and (($c19.Errors -join ' ') -match 'Те же процессы'))
$c19 = Test-ProgramConflict 'Моя' @('sing-box') 'personal' '' $eff19
Check 'sing-box не наблюдается (v2rayn не активен): не конфликт' ((@($c19.Errors).Count -eq 0) -and (@($c19.Warnings).Count -eq 0))
$c19 = Test-ProgramConflict 'Моя' @('happ','happd') 'personal' '' $eff19
Check 'Happ-процессы в личной: частичное совпадение — ошибка или предупреждение' ((@($c19.Errors).Count + @($c19.Warnings).Count) -gt 0)

Write-Host '--- регресс 1.13.0: проверки конфликтов и службы ---'
$eff = @(
    [pscustomobject]@{ Id='happ'; Label='Happ'; Group='personal'; Active=$true; Names=@('Happ','xray'); Services=@('HappService'); Matchers=@([pscustomobject]@{name='Happ'}, [pscustomobject]@{name='xray'; parentName='Happ'}) },
    [pscustomobject]@{ Id='ngate'; Label='NGate'; Group='work'; Active=$true; Names=@('ngateclient'); Services=@('ngatetunservice'); Matchers=@([pscustomobject]@{name='ngateclient'}) },
    [pscustomobject]@{ Id='onexray'; Label='OneXray'; Group='personal'; Active=$true; Names=@('OneXray','xray'); Services=@(); Matchers=@([pscustomobject]@{name='OneXray'}, [pscustomobject]@{name='xray'}) }
)
$c1 = Test-ProgramConflict 'Happ' @('Happ') 'personal' '' $eff
Check 'конфликт: дубликат названия в своём списке' (@($c1.Errors).Count -gt 0)
$c2 = Test-ProgramConflict 'NGate' @('other') 'personal' '' $eff
Check 'конфликт: программа из другого списка' (@($c2.Errors).Count -gt 0)
$c3 = Test-ProgramConflict 'Новая' @() 'personal' '' $eff
Check 'конфликт: пустые процессы' (@($c3.Errors).Count -gt 0)
$c4 = Test-ProgramConflict 'Новая' @('myproc') 'personal' 'happ' $eff
Check 'конфликт: своя запись не считается дубликатом' (@($c4.Errors).Count -eq 0)
$c5 = Test-ProgramConflict 'Новая' @('myproc','xray') 'personal' '' $eff
Check 'конфликт: частичное совпадение в своей группе — предупреждение' ((@($c5.Errors).Count -eq 0) -and (@($c5.Warnings).Count -gt 0))
$c6 = Test-ProgramConflict 'Новая' @('myproc','ngateclient') 'personal' '' $eff
Check 'конфликт: пересечение с другой группой — ошибка' (@($c6.Errors).Count -gt 0)
$c7 = Test-ProgramConflict 'Новая' @('Happ','xray') 'personal' '' $eff
Check 'конфликт: ядро xray с уточнением — предупреждения, не ошибка (находка 19)' ((@($c7.Errors).Count -eq 0) -and (@($c7.Warnings).Count -gt 0))
Check 'конфликт: предупреждение называет уточнение (ядро)' (($c7.Warnings -join ' ') -match 'ядро с уточнением')

$script:Raw = [pscustomobject]@{
    schemaVersion = 2
    activeClients = @('happ')
    groups = @([pscustomobject]@{ id='work'; members=@() }, [pscustomobject]@{ id='personal'; members=@('happ','custom-1') })
    customClients = @([pscustomobject]@{ id='custom-1'; label='Мой VPN'; group='personal'; match=@([pscustomobject]@{name='myvpn'}); services=@('myvpn-svc','openvpn') })
}
$eff2 = Get-EffectiveClients $script:Raw $catalog
$mine = One $eff2 'custom-1'
Check 'модель: у своей программы две службы' (@($mine.Services).Count -eq 2)
$happC = One $eff2 'happ'
Check 'модель: каталожная служба попала в Services' ((@($happC.Services).Count -eq 1) -and ($happC.Services[0] -eq 'HappService'))

$script:Raw.activeClients = @('happ','ngate','')
Sync-ActiveClients
Check 'модель: activeClients = объединение групп + id вне групп (находка 18)' ((@($script:Raw.activeClients) -join ',') -eq 'happ,custom-1,ngate')

Write-Host ''

# --- раскладка вкладок (по исходнику): кнопки не должны выходить за страницу ---
# Страница вкладки = tabs.Height (470) − шапка (~23) − рамки (2) ≈ 445.
$cfgSrc = [System.IO.File]::ReadAllText((Join-Path $repo 'AppArbiterConfig.ps1'))
$btnY = [int][regex]::Match($cfgSrc, 'Point \$X, (\d+)').Groups[1].Value
$listH = [int][regex]::Match($cfgSrc, 'Size 852, (\d+)').Groups[1].Value
$pageH = 470 - 25
Check 'вкладки: кнопки не выходят за нижнюю кромку' (($btnY + 30) -le $pageH)
Check 'вкладки: список не наезжает на кнопки' ((8 + $listH + 8) -le $btnY)
$svcBtnY = [int][regex]::Match($cfgSrc, '\$btnSvcManual\.Location = New-Object System\.Drawing\.Point 8, (\d+)').Groups[1].Value
$graceY = [int][regex]::Match($cfgSrc, '\$numGrace\.Location = New-Object System\.Drawing\.Point 250, (\d+)').Groups[1].Value
$svcFieldY = [int][regex]::Match($cfgSrc, '\$numSvcCheck\.Location = New-Object System\.Drawing\.Point 640, (\d+)').Groups[1].Value
Check 'вкладка Службы: кнопки не наезжают на поля' (($svcBtnY + 30) -le $graceY)
Check 'вкладка Службы: поля не ниже кромки' (([Math]::Max($graceY, $svcFieldY) + 24) -le $pageH)

Write-Host ("итог: {0}/{1}" -f $script:pass, ($script:pass + $script:fail))
if ($script:fail) { exit 1 }
exit 0