# Харнесс ACL (находки 03, 29): единая схема AppArbiter.Acl.ps1.
# Статические проверки — на любой ОС; разбор эталонных правил (SecurityIdentifier
# недоступен на Linux) и живая проверка наследования через Get-Acl/Set-Acl — только
# на Windows.
# Запуск: pwsh -NoProfile -File tools/acl-test.ps1
$ErrorActionPreference = 'Stop'
$repo = Split-Path $PSScriptRoot -Parent

$script:pass = 0
$script:fail = 0
function Check([string]$name, $cond) {
    if ($cond) { $script:pass++; Write-Host "ok   $name" }
    else { $script:fail++; Write-Host "FAIL $name" }
}
function Get-FunctionText([string]$File, [string[]]$Names) {
    $src = Get-Content (Join-Path $repo $File) -Raw
    $ast = [System.Management.Automation.Language.Parser]::ParseInput($src, [ref]$null, [ref]$null)
    $defs = $ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)
    $out = @()
    foreach ($name in $Names) {
        $f = $defs | Where-Object { $_.Name -eq $name }
        if (-not $f) { throw "функция не найдена: $name в $File" }
        $out += $f.Extent.Text
    }
    return $out
}
function Read-RepoText([string]$Rel) { return [System.IO.File]::ReadAllText((Join-Path $repo $Rel)) }

Write-Host '--- ACL: единая схема (находка 29) ---'
$monSrc   = Read-RepoText 'AppArbiter.ps1'
$setupSrc = Read-RepoText 'AppArbiterSetup.ps1'
$shared   = Read-RepoText 'AppArbiter.Acl.ps1'
$aclFn    = @(Get-FunctionText 'AppArbiter.ps1' @('Update-DataFileAcl'))[0]
$setFn    = @(Get-FunctionText 'AppArbiterSetup.ps1' @('Set-DataAcl'))[0]
$protFn   = @(Get-FunctionText 'AppArbiterSetup.ps1' @('Protect-RuntimeFiles'))[0]
$unprFn   = @(Get-FunctionText 'AppArbiterSetup.ps1' @('Unprotect-RuntimeFile'))[0]
$copyFn   = @(Get-FunctionText 'AppArbiterSetup.ps1' @('Copy-LauncherRuntime'))[0]
$isbFn    = @(Get-FunctionText 'AppArbiterSetup.ps1' @('Install-ShortcutBuilder'))[0]

Check 'монитор подключает AppArbiter.Acl.ps1' ($monSrc.Contains(". (Join-Path `$PSScriptRoot 'AppArbiter.Acl.ps1')"))
Check 'установщик подключает AppArbiter.Acl.ps1' ($setupSrc.Contains(". (Join-Path `$InstallDir 'AppArbiter.Acl.ps1')"))
Check 'установщик: $RuntimeFiles из общего списка' ($setupSrc.Contains('$RuntimeFiles  = @($script:ArbRuntimeFiles)'))
Check 'ни в мониторе, ни в установщике нет своего списка скриптов' (-not (($monSrc + $setupSrc) -match "'TrayIcon\.ps1', 'AppArbiterConfig\.ps1'"))
Check 'общий список включает AppArbiterShortcuts.ps1 и сам файл схемы' ($shared.Contains("'AppArbiterShortcuts.ps1'") -and $shared.Contains("'AppArbiter.Acl.ps1'"))
Check 'защита: Protect-ArbScripts покрывает runtime-файлы и лаунчер' ($shared.Contains('foreach ($n in @($script:ArbRuntimeFiles)) { $paths += (Join-Path $root $n) }') -and $shared.Contains('$paths += (Get-ArbLauncherScriptPath $root)'))
Check 'защита: Deny только для Users, наследуемые Deny не считаются' ($shared.Contains("if (`$r.AccessControlType -ne 'Deny' -or `$r.IsInherited) { continue }") -and $shared.Contains('if (Test-UsersRule $r) { $has = $true }'))
Check 'лаунчер: RX и Deny чинятся (Update-ArbLauncherScriptAcl)' ($shared.Contains('${rel}: Users чтение/выполнение') -and $shared.Contains('${rel}: запрет записи для Users'))
Check 'лаунчер: путь — launchers\Start-WorkApp.ps1' ($shared.Contains("Join-Path (Join-Path `$DataDir 'launchers') `$script:ArbLauncherScript"))

Check 'монитор: правила папки — Get-ArbDataFolderRules' ($aclFn.Contains('$desired = @(Get-ArbDataFolderRules $users)'))
Check 'монитор: защита скриптов — Protect-ArbScripts' ($aclFn.Contains('Protect-ArbScripts $LogDir'))
Check 'монитор: лаунчер — Update-ArbLauncherScriptAcl' ($aclFn.Contains('Update-ArbLauncherScriptAcl $LogDir'))
Check 'монитор: сверка с эталоном и снятие через RemoveAccessRuleSpecific' ($aclFn.Contains('Test-AclRuleSame') -and $aclFn.Contains('RemoveAccessRuleSpecific'))
Check 'монитор: папка — Get-Acl $LogDir, без $DataDir' ($aclFn.Contains('Get-Acl -Path $LogDir') -and -not ($aclFn -match '\$DataDir'))
Check 'установщик: Set-DataAcl берёт правила из общего файла' ($setFn.Contains('foreach ($d in @(Get-ArbDataFolderRules $usersSid)) { $acl.AddAccessRule($d) }'))
Check 'установщик: Protect-RuntimeFiles — обёртка над Protect-ArbScripts' ($protFn.Contains('Protect-ArbScripts $DataDir'))
Check 'установщик: Unprotect-RuntimeFile — обёртка над Unprotect-ArbFile' ($unprFn.Contains('Unprotect-ArbFile $Path'))
Check 'установщик: Copy-LauncherRuntime снимает запрет перед копированием' ($copyFn.Contains('Unprotect-RuntimeFile $target'))
Check 'установщик: Copy-LauncherRuntime защищает после копирования' ($copyFn.Contains('Protect-RuntimeFiles'))
Check 'установщик: Install-ShortcutBuilder защищает скрипт после копирования' ($isbFn -match 'Copy-Item -LiteralPath \$src -Destination \$dst -Force\r?\n\s*(#[^\r\n]*\r?\n\s*)*Protect-RuntimeFiles')

Write-Host '--- ACL: общие списки и пути (любая ОС) ---'
. (Join-Path $repo 'AppArbiter.Acl.ps1')
Check 'список защищаемых: 6 runtime-файлов' (@($script:ArbRuntimeFiles).Count -eq 6)
Check 'список защищаемых: монитор, схема, трей, редактор, конструктор, каталог' ((@($script:ArbRuntimeFiles) -join ',') -eq 'AppArbiter.ps1,AppArbiter.Acl.ps1,TrayIcon.ps1,AppArbiterConfig.ps1,AppArbiterShortcuts.ps1,clients.catalog.json')
$fakeRoot = Join-Path $repo 'acl-probe'
Check 'лаунчер: launchers\Start-WorkApp.ps1' ((Get-ArbLauncherScriptPath $fakeRoot) -eq (Join-Path (Join-Path $fakeRoot 'launchers') 'Start-WorkApp.ps1'))

Write-Host '--- ACL: сборка и поставка ---'
$distSrc = Read-RepoText 'tools/build-dist.py'
Check 'дистрибутив: AppArbiter.Acl.ps1 входит в LAYOUT' ($distSrc.Contains('("AppArbiter.Acl.ps1", "AppArbiter.Acl.ps1")'))
$relYml = Read-RepoText '.github/workflows/release.yml'
Check 'релиз: AppArbiter.Acl.ps1 в обязательном составе' ($relYml.Contains("'AppArbiter.Acl.ps1'"))

$onWin = $true
if (Get-Variable -Name IsWindows -ErrorAction SilentlyContinue) { $onWin = [bool]$IsWindows }
if (-not $onWin) {
    Write-Host '--- живая проверка ACL пропущена (не Windows) ---'
} else {
Write-Host '--- ACL: эталонные правила Users ---'
    $sid = Get-ArbUsersSid
    Check 'SID BUILTIN\Users' ([string]$sid -eq 'S-1-5-32-545')
    Check 'лаунчер: ProgramData\launchers\Start-WorkApp.ps1' ((Get-ArbLauncherScriptPath 'C:\ProgramData\AppArbiter') -eq 'C:\ProgramData\AppArbiter\launchers\Start-WorkApp.ps1')
    $rules = @(Get-ArbDataFolderRules $sid)
    Check 'правила: ровно три' ($rules.Count -eq 3)
    $allUsers = $true
    foreach ($r in $rules) {
        try { if ($r.IdentityReference.Translate([System.Security.Principal.SecurityIdentifier]).Value -ne 'S-1-5-32-545' -or $r.AccessControlType -ne 'Allow') { $allUsers = $false } } catch { $allUsers = $false }
    }
    Check 'правила: все для Users, Allow' $allUsers
    Check 'правила: папка — RX + CreateFiles, без наследования' ([string]$rules[0].InheritanceFlags -eq 'None' -and [string]$rules[0].PropagationFlags -eq 'None' -and
        (([int]$rules[0].FileSystemRights -band [int][System.Security.AccessControl.FileSystemRights]::CreateFiles) -ne 0) -and
        (([int]$rules[0].FileSystemRights -band [int][System.Security.AccessControl.FileSystemRights]::ReadAndExecute) -ne 0))
    Check 'правила: файлы данных — Modify, (OI)(IO)' ([string]$rules[1].InheritanceFlags -eq 'ObjectInherit' -and [string]$rules[1].PropagationFlags -eq 'InheritOnly' -and [string]$rules[1].FileSystemRights -eq 'Modify')
    Check 'правила: подпапки и файлы в них — RX, (CI)(OI), без InheritOnly (находка 03)' ([string]$rules[2].InheritanceFlags -eq 'ContainerInherit, ObjectInherit' -and [string]$rules[2].PropagationFlags -eq 'None' -and [string]$rules[2].FileSystemRights -eq 'ReadAndExecute')
    Check 'правила: Modify не наследуется подпапками' ([string]$rules[1].InheritanceFlags -notmatch 'ContainerInherit')
    $deny = [int](Get-ScriptWriteDenyRights)
    Check 'запрет записи: WriteData и Delete' ((($deny -band [int][System.Security.AccessControl.FileSystemRights]::WriteData) -ne 0) -and (($deny -band [int][System.Security.AccessControl.FileSystemRights]::Delete) -ne 0))
    Check 'Test-UsersRule: SID Users' (Test-UsersRule ([pscustomobject]@{ IdentityReference = [System.Security.Principal.SecurityIdentifier]'S-1-5-32-545' }))
    Check 'Test-AclRuleSame: флаги наследования влияют' (-not (Test-AclRuleSame $rules[1] $rules[2]))
    Write-Host '--- живая проверка: Protect-ArbScripts / Update-DataFileAcl на временной папке ---'
    Add-Type -TypeDefinition @'
using System.Collections.Generic;
public static class ProcessGuard {
    public static readonly List<string> Lines = new List<string>();
    public static void Log(string s) { lock (Lines) { Lines.Add(s); } }
}
'@
    foreach ($t in @(Get-FunctionText 'AppArbiter.ps1' @('Update-DataFileAcl'))) {
        . ([ScriptBlock]::Create($t))
    }
    $tmp = Join-Path ([System.IO.Path]::GetTempPath()) ('arb-acl-' + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path (Join-Path $tmp 'launchers') -Force | Out-Null
    foreach ($f in @('config.json', 'AppArbiter.ps1', 'AppArbiter.Acl.ps1', 'TrayIcon.ps1', 'AppArbiterConfig.ps1', 'AppArbiterShortcuts.ps1', 'clients.catalog.json')) {
        Set-Content -LiteralPath (Join-Path $tmp $f) -Value '# test' -Encoding UTF8
    }
    $lps = Join-Path (Join-Path $tmp 'launchers') 'Start-WorkApp.ps1'
    Set-Content -LiteralPath $lps -Value '# test' -Encoding UTF8

    $usersSidT = 'S-1-5-32-545'
    function Test-UsersAceOn($acl, [string]$type) {
        return @($acl.Access | Where-Object {
            $_.AccessControlType -eq $type -and
            $_.IdentityReference.Translate([System.Security.Principal.SecurityIdentifier]).Value -eq $usersSidT
        })
    }
    function Test-UsersRxOn($acl) {
        return @($acl.Access | Where-Object {
            $_.AccessControlType -eq 'Allow' -and
            $_.IdentityReference.Translate([System.Security.Principal.SecurityIdentifier]).Value -eq $usersSidT -and
            (($_.FileSystemRights -band [System.Security.AccessControl.FileSystemRights]::ReadAndExecute) -eq [System.Security.AccessControl.FileSystemRights]::ReadAndExecute)
        })
    }

    # Защита скриптов (как Install-ShortcutBuilder после копирования): Deny на всех,
    # включая конструктор и лаунчер; повторный вызов ничего не меняет.
    $prot = @(Protect-ArbScripts $tmp $null)
    Check 'Windows: Protect-ArbScripts защищает AppArbiterShortcuts.ps1' ($prot -contains 'AppArbiterShortcuts.ps1')
    Check 'Windows: Protect-ArbScripts защищает лаунчер' ($prot -contains 'launchers\Start-WorkApp.ps1')
    Check 'Windows: Protect-ArbScripts защищает 7 файлов' ($prot.Count -eq 7)
    Check 'Windows: повторный вызов ничего не делает' (@(Protect-ArbScripts $tmp $null).Count -eq 0)
    $aSb = Get-Acl -LiteralPath (Join-Path $tmp 'AppArbiterShortcuts.ps1')
    Check 'Windows: у AppArbiterShortcuts.ps1 есть Users Deny' ((Test-UsersAceOn $aSb 'Deny').Count -ge 1)
    [void](Unprotect-ArbFile (Join-Path $tmp 'AppArbiterShortcuts.ps1') $null)
    $aSb2 = Get-Acl -LiteralPath (Join-Path $tmp 'AppArbiterShortcuts.ps1')
    Check 'Windows: Unprotect-ArbFile снимает Deny' ((Test-UsersAceOn $aSb2 'Deny').Count -eq 0)

    # Тик монитора на той же папке: лаунчер, папка launchers, файл данных,
    # возвращение Deny на конструктор после снятия.
    $LogDir = $tmp
    $DataFileNames = @('config.json')
    [ProcessGuard]::Lines.Clear()
    Update-DataFileAcl
    $aFile = Get-Acl -Path $lps
    Check 'Windows: у launchers\Start-WorkApp.ps1 есть Users RX' ((Test-UsersRxOn $aFile).Count -ge 1)
    Check 'Windows: у launchers\Start-WorkApp.ps1 есть Deny записи' ((Test-UsersAceOn $aFile 'Deny').Count -ge 1)
    $aDir = Get-Acl -Path (Join-Path $tmp 'launchers')
    Check 'Windows: папка launchers доступна Users (RX)' ((Test-UsersRxOn $aDir).Count -ge 1)
    $aCfg = Get-Acl -Path (Join-Path $tmp 'config.json')
    Check 'Windows: config.json — Users Allow (Modify)' ((Test-UsersAceOn $aCfg 'Allow').Count -ge 1)
    Check 'Windows: тик вернул Deny на AppArbiterShortcuts.ps1' ((Test-UsersAceOn (Get-Acl -LiteralPath (Join-Path $tmp 'AppArbiterShortcuts.ps1')) 'Deny').Count -ge 1)

    [ProcessGuard]::Lines.Clear()
    Update-DataFileAcl
    Check 'Windows: повторный тик ничего не меняет' ([ProcessGuard]::Lines.Count -eq 0)

    # Сценарий поломки 1.20.21: у лаунчера нет ни одного Users-Allow (файл защищён от
    # наследования и без явных правил). Тик монитора обязан вернуть RX.
    $broken = Get-Acl -Path $lps
    if (-not $broken.AreAccessRulesProtected) { $broken.SetAccessRuleProtection($true, $true) }
    foreach ($r in @($broken.Access)) {
        $isU = $false
        try { $isU = ($r.IdentityReference.Translate([System.Security.Principal.SecurityIdentifier]).Value -eq $usersSidT) } catch { $isU = $false }
        if ($isU -and $r.AccessControlType -eq 'Allow') { [void]$broken.RemoveAccessRuleSpecific($r) }
    }
    Set-Acl -Path $lps -AclObject $broken
    [ProcessGuard]::Lines.Clear()
    Update-DataFileAcl
    $fixed = Get-Acl -Path $lps
    Check 'Windows: тик возвращает лаунчеру Users RX' ((Test-UsersRxOn $fixed).Count -ge 1)
    Check 'Windows: тик сообщает о починке в лог' ([ProcessGuard]::Lines.Count -ge 1)

    Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
}

Write-Host "итог: $script:pass ok, $script:fail FAIL"
if ($script:fail -gt 0) { exit 1 }
exit 0
