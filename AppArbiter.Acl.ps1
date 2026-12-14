# AppArbiter.Acl.ps1 — единая схема ACL папки данных AppArbiter (находка 29).
# Подключается dot-source из AppArbiter.ps1 (монитор) и AppArbiterSetup.ps1 (установщик):
# один список защищаемых скриптов, один набор правил Users на папку данных, одни функции
# защиты/снятия защиты. До 1.20.27 схема была двумя ручными зеркалами (Set-DataAcl в
# установщике, Update-DataFileAcl в мониторе) и разошлась: монитор не защищал
# AppArbiterShortcuts.ps1, Install-ShortcutBuilder не возвращал Deny после копирования,
# правило подпапок потеряло ObjectInherit (находки 03, 29).
#
# Функции, которые пишут в лог, принимают $Log — scriptblock { param($msg) … } или $null.

# Файлы, которые нельзя редактировать из-под Users: исполняются с повышением (задача
# планировщика) или от имени пользователя через -ExecutionPolicy Bypass.
$script:ArbRuntimeFiles = @(
    'AppArbiter.ps1', 'AppArbiter.Acl.ps1', 'TrayIcon.ps1', 'AppArbiterConfig.ps1',
    'AppArbiterShortcuts.ps1', 'clients.catalog.json'
)
# Лаунчер Gate лежит в подпапке launchers\ — его запускают ярлыки «(проверка VPN)».
$script:ArbLauncherScript = 'Start-WorkApp.ps1'

function Get-ArbUsersSid {
    # SID строкой: не зависит от локализации имени группы и от способа разрешения
    # WellKnownSidType; BUILTIN\Users всегда S-1-5-32-545.
    return (New-Object System.Security.Principal.SecurityIdentifier('S-1-5-32-545'))
}

function Get-ArbLauncherScriptPath([string]$DataDir) {
    return (Join-Path (Join-Path $DataDir 'launchers') $script:ArbLauncherScript)
}

# Правило относится к BUILTIN\Users (S-1-5-32-545)?
function Test-UsersRule($Rule) {
    try { return ($Rule.IdentityReference.Translate([System.Security.Principal.SecurityIdentifier]).Value -eq 'S-1-5-32-545') }
    catch { return $false }
}

function Test-RuleForSid($rule, $sid) {
    try { return ($rule.IdentityReference.Translate([System.Security.Principal.SecurityIdentifier]).Value -eq $sid.Value) }
    catch { return $false }
}

# Запрет записи скриптов для Users; смену ACL (WriteDAC) не запрещаем: иначе установщик,
# работающий под тем же пользователем с админ-правами, не смог бы снять запрет при
# обновлении файлов, а удаление папки — снять его вовсе.
function Get-ScriptWriteDenyRights {
    return ([System.Security.AccessControl.FileSystemRights]::WriteData -bor
            [System.Security.AccessControl.FileSystemRights]::AppendData -bor
            [System.Security.AccessControl.FileSystemRights]::WriteAttributes -bor
            [System.Security.AccessControl.FileSystemRights]::WriteExtendedAttributes -bor
            [System.Security.AccessControl.FileSystemRights]::Delete)
}

# Сравнение правил доступа: бит Synchronize (0x100000) не входит в наши маски и может
# появляться при чтении ACL, поэтому перед сравнением его отбрасываем.
function Test-AclRuleSame($a, $b) {
    $mask = 0xEFFFFF
    if (([int]$a.FileSystemRights -band $mask) -ne ([int]$b.FileSystemRights -band $mask)) { return $false }
    if ([string]$a.InheritanceFlags -ne [string]$b.InheritanceFlags) { return $false }
    if ([string]$a.PropagationFlags -ne [string]$b.PropagationFlags) { return $false }
    return $true
}

# Эталонные правила Users на папку данных — единственное место, где они заданы:
#  1) папка — чтение/выполнение и создание файлов (новые данные создаёт трей без админа);
#  2) файлы данных наследуют Modify (конфиг, логи, learned-rules, pending-decision);
#  3) подпапки (launchers) И файлы в них — чтение/выполнение: ObjectInherit обязателен,
#     иначе Start-WorkApp.ps1 остаётся без RX и ярлыки Gate молча не запускаются
#     (находка 03); без InheritOnly — папка launchers тоже доступна Users.
function Get-ArbDataFolderRules($UsersSid) {
    return @(
        (New-Object System.Security.AccessControl.FileSystemAccessRule($UsersSid,
            ([System.Security.AccessControl.FileSystemRights]::ReadAndExecute -bor [System.Security.AccessControl.FileSystemRights]::CreateFiles),
            [System.Security.AccessControl.InheritanceFlags]::None,
            [System.Security.AccessControl.PropagationFlags]::None,
            [System.Security.AccessControl.AccessControlType]::Allow)),
        (New-Object System.Security.AccessControl.FileSystemAccessRule($UsersSid,
            [System.Security.AccessControl.FileSystemRights]::Modify,
            [System.Security.AccessControl.InheritanceFlags]::ObjectInherit,
            [System.Security.AccessControl.PropagationFlags]::InheritOnly,
            [System.Security.AccessControl.AccessControlType]::Allow)),
        (New-Object System.Security.AccessControl.FileSystemAccessRule($UsersSid,
            [System.Security.AccessControl.FileSystemRights]::ReadAndExecute,
            ([System.Security.AccessControl.InheritanceFlags]::ContainerInherit -bor [System.Security.AccessControl.InheritanceFlags]::ObjectInherit),
            [System.Security.AccessControl.PropagationFlags]::None,
            [System.Security.AccessControl.AccessControlType]::Allow))
    )
}

# Явный Deny записи/удаления для Users на все runtime-скрипты и лаунчер (идемпотентно).
# Возвращает относительные пути защищённых файлов; пусто — всё уже было защищено.
function Protect-ArbScripts([string]$DataDir, $Log) {
    $protected = @()
    $users = Get-ArbUsersSid
    $root = $DataDir.TrimEnd('\')
    $paths = @()
    foreach ($n in @($script:ArbRuntimeFiles)) { $paths += (Join-Path $root $n) }
    $paths += (Get-ArbLauncherScriptPath $root)
    foreach ($p in $paths) {
        if (-not (Test-Path -LiteralPath $p)) { continue }
        try {
            $acl = Get-Acl -LiteralPath $p
            $has = $false
            foreach ($r in @($acl.Access)) {
                if ($r.AccessControlType -ne 'Deny' -or $r.IsInherited) { continue }
                if (Test-UsersRule $r) { $has = $true }
            }
            if (-not $has) {
                $acl.AddAccessRule((New-Object System.Security.AccessControl.FileSystemAccessRule($users, (Get-ScriptWriteDenyRights),
                    [System.Security.AccessControl.InheritanceFlags]::None,
                    [System.Security.AccessControl.PropagationFlags]::None,
                    [System.Security.AccessControl.AccessControlType]::Deny)))
                Set-Acl -LiteralPath $p -AclObject $acl
                $protected += $p.Substring($root.Length).TrimStart('\')
            }
        } catch { if ($Log) { & $Log "ERROR: acl $p : $($_.Exception.Message)" } }
    }
    return $protected
}

# Снятие запрета с одного файла перед перезаписью/удалением установщиком.
function Unprotect-ArbFile([string]$Path, $Log) {
    if (-not (Test-Path -LiteralPath $Path)) { return $false }
    try {
        $users = Get-ArbUsersSid
        $acl = Get-Acl -LiteralPath $Path
        $dirty = $false
        foreach ($r in @($acl.Access)) {
            if ($r.AccessControlType -ne 'Deny') { continue }
            if (-not (Test-RuleForSid $r $users)) { continue }
            [void]$acl.RemoveAccessRule($r); $dirty = $true
        }
        if ($dirty) { Set-Acl -LiteralPath $Path -AclObject $acl }
        return $dirty
    } catch { if ($Log) { & $Log "ERROR: unprotect $Path : $($_.Exception.Message)" }; return $false }
}

# Лаунчер в launchers\ (находка 03): Users должен иметь RX (наследуемый или явный) и
# Deny записи. Монитор вызывает на каждом тике; возвращает строки изменений для лога.
function Update-ArbLauncherScriptAcl([string]$DataDir, $Log) {
    $changes = @()
    $lps = Get-ArbLauncherScriptPath $DataDir
    if (-not (Test-Path -LiteralPath $lps)) { return $changes }
    $users = Get-ArbUsersSid
    $rel = 'launchers\' + $script:ArbLauncherScript
    try {
        $lacl = Get-Acl -LiteralPath $lps
        $dirty = $false
        $hasRx = $false
        $hasDeny = $false
        foreach ($r in @($lacl.Access)) {
            if (-not (Test-UsersRule $r)) { continue }
            if ($r.AccessControlType -eq 'Allow' -and
                (($r.FileSystemRights -band [System.Security.AccessControl.FileSystemRights]::ReadAndExecute) -eq [System.Security.AccessControl.FileSystemRights]::ReadAndExecute)) { $hasRx = $true }
            if ($r.AccessControlType -eq 'Deny' -and -not $r.IsInherited) { $hasDeny = $true }
        }
        if (-not $hasRx) {
            $lacl.AddAccessRule((New-Object System.Security.AccessControl.FileSystemAccessRule($users,
                [System.Security.AccessControl.FileSystemRights]::ReadAndExecute,
                [System.Security.AccessControl.InheritanceFlags]::None,
                [System.Security.AccessControl.PropagationFlags]::None,
                [System.Security.AccessControl.AccessControlType]::Allow)))
            $dirty = $true
            $changes += "${rel}: Users чтение/выполнение"
        }
        if (-not $hasDeny) {
            $lacl.AddAccessRule((New-Object System.Security.AccessControl.FileSystemAccessRule($users, (Get-ScriptWriteDenyRights),
                [System.Security.AccessControl.InheritanceFlags]::None,
                [System.Security.AccessControl.PropagationFlags]::None,
                [System.Security.AccessControl.AccessControlType]::Deny)))
            $dirty = $true
            $changes += "${rel}: запрет записи для Users"
        }
        if ($dirty) { Set-Acl -LiteralPath $lps -AclObject $lacl }
    } catch { if ($Log) { & $Log "ERROR: acl $lps : $($_.Exception.Message)" } }
    return $changes
}
