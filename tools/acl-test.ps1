# Харнесс ACL (находка 03): статические проверки — на любой ОС, живая проверка
# наследования прав — только на Windows (на Linux Get-Acl для файлов не работает).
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

Write-Host '--- ACL (находка 03): статические проверки ---'
$aclFn = @(Get-FunctionText 'AppArbiter.ps1' @('Update-DataFileAcl'))[0]
$setFn = @(Get-FunctionText 'AppArbiterSetup.ps1' @('Set-DataAcl'))[0]
$protFn = @(Get-FunctionText 'AppArbiterSetup.ps1' @('Protect-RuntimeFiles'))[0]
$copyFn = @(Get-FunctionText 'AppArbiterSetup.ps1' @('Copy-LauncherRuntime'))[0]

Check 'установщик: подпапки наследуют файлы (ContainerInherit, ObjectInherit)' ($setFn.Contains("'ContainerInherit, ObjectInherit'"))
Check 'установщик: подпапки без InheritOnly' (-not ($setFn -match "'ContainerInherit', 'InheritOnly'"))
Check 'монитор: подпапки наследуют файлы (ObjectInherit)' ($aclFn -match 'ContainerInherit -bor \[System\.Security\.AccessControl\.InheritanceFlags\]::ObjectInherit')
Check 'монитор: подпапки без InheritOnly' (-not ($aclFn -match 'InheritanceFlags\]::ContainerInherit,\s*\r?\n'))
Check 'монитор: чинит ACE launchers\Start-WorkApp.ps1 каждый тик' ($aclFn.Contains("Join-Path (Join-Path `$LogDir 'launchers') 'Start-WorkApp.ps1'"))
Check 'монитор: Users RX на лаунчере' ($aclFn.Contains('launchers\Start-WorkApp.ps1: Users чтение/выполнение'))
Check 'монитор: Deny записи на лаунчере' ($aclFn.Contains('launchers\Start-WorkApp.ps1: запрет записи для Users'))
Check 'установщик: Protect-RuntimeFiles защищает лаунчер' ($protFn.Contains("Join-Path (Join-Path `$DataDir 'launchers') `$LauncherScript"))
Check 'установщик: Copy-LauncherRuntime снимает запрет перед копированием' ($copyFn.Contains('Unprotect-RuntimeFile $target'))
Check 'установщик: Copy-LauncherRuntime защищает после копирования' ($copyFn.Contains('Protect-RuntimeFiles'))

$onWin = $true
if (Get-Variable -Name IsWindows -ErrorAction SilentlyContinue) { $onWin = [bool]$IsWindows }
if (-not $onWin) {
    Write-Host '--- живая проверка ACL пропущена (не Windows) ---'
} else {
    Write-Host '--- живая проверка: Update-DataFileAcl на временной папке ---'
    Add-Type -TypeDefinition @'
using System.Collections.Generic;
public static class ProcessGuard {
    public static readonly List<string> Lines = new List<string>();
    public static void Log(string s) { lock (Lines) { Lines.Add(s); } }
}
'@
    foreach ($t in @(Get-FunctionText 'AppArbiter.ps1' @('Test-UsersRule', 'Get-ScriptWriteDenyRights', 'Test-AclRuleSame', 'Update-DataFileAcl'))) {
        . ([ScriptBlock]::Create($t))
    }
    $tmp = Join-Path ([System.IO.Path]::GetTempPath()) ('arb-acl-' + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path (Join-Path $tmp 'launchers') -Force | Out-Null
    Set-Content -LiteralPath (Join-Path $tmp 'config.json') -Value '{}' -Encoding UTF8
    Set-Content -LiteralPath (Join-Path $tmp 'AppArbiter.ps1') -Value '# test' -Encoding UTF8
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

    $LogDir = $tmp
    $DataFileNames = @('config.json')
    $RuntimeScriptNames = @('AppArbiter.ps1')
    Update-DataFileAcl

    $aFile = Get-Acl -Path $lps
    Check 'Windows: у launchers\Start-WorkApp.ps1 есть Users RX' ((Test-UsersRxOn $aFile).Count -ge 1)
    Check 'Windows: у launchers\Start-WorkApp.ps1 есть Deny записи' ((Test-UsersAceOn $aFile 'Deny').Count -ge 1)
    $aDir = Get-Acl -Path (Join-Path $tmp 'launchers')
    Check 'Windows: папка launchers доступна Users (RX)' ((Test-UsersRxOn $aDir).Count -ge 1)
    $aCfg = Get-Acl -Path (Join-Path $tmp 'config.json')
    Check 'Windows: config.json — Users Allow (Modify)' ((Test-UsersAceOn $aCfg 'Allow').Count -ge 1)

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
