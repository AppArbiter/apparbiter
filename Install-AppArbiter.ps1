#Requires -RunAsAdministrator
$ErrorActionPreference = 'Stop'

$destDir    = Join-Path $env:ProgramData 'AppArbiter'
$destScript = Join-Path $destDir 'AppArbiter.ps1'
New-Item -Path $destDir -ItemType Directory -Force | Out-Null

# Даём группе Users право писать в папку — нужно трею для правки config.json и stats.log
try {
    $usersSid = New-Object System.Security.Principal.SecurityIdentifier(
        [System.Security.Principal.WellKnownSidType]::BuiltinUsersSid, $null)
    $acl  = Get-Acl $destDir
    $rule = New-Object System.Security.AccessControl.FileSystemAccessRule(
        $usersSid, 'Modify', 'ContainerInherit,ObjectInherit', 'None', 'Allow')
    $acl.AddAccessRule($rule)
    Set-Acl -Path $destDir -AclObject $acl
    Write-Host "ACL: Users modify granted on $destDir" -ForegroundColor Green
} catch {
    Write-Host "ACL grant failed: $($_.Exception.Message)" -ForegroundColor Yellow
}

$src = Join-Path $PSScriptRoot 'AppArbiter.ps1'
if (-not (Test-Path $src)) {
    throw "File not found: $src. Put Install-AppArbiter.ps1 next to AppArbiter.ps1."
}

Stop-ScheduledTask -TaskName 'AppArbiterMonitor' -ErrorAction SilentlyContinue

Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" -ErrorAction SilentlyContinue |
    Where-Object { $_.ProcessId -ne $PID -and $_.CommandLine -like '*AppArbiter.ps1*' } |
    ForEach-Object {
        Write-Host ("Stopping old monitor PID {0}" -f $_.ProcessId)
        Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue
    }
Start-Sleep -Milliseconds 500

Copy-Item $src $destScript -Force
Write-Host "Script copied to: $destScript" -ForegroundColor Green

$action = New-ScheduledTaskAction -Execute 'powershell.exe' `
    -Argument "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$destScript`""

$trigger = New-ScheduledTaskTrigger -AtLogOn -User "$env:USERDOMAIN\$env:USERNAME"

$principal = New-ScheduledTaskPrincipal `
    -UserId "$env:USERDOMAIN\$env:USERNAME" `
    -LogonType Interactive `
    -RunLevel Highest

$settings = New-ScheduledTaskSettingsSet `
    -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries `
    -ExecutionTimeLimit ([TimeSpan]::Zero) `
    -RestartCount 3 -RestartInterval (New-TimeSpan -Minutes 1)

Register-ScheduledTask -TaskName 'AppArbiterMonitor' `
    -Action $action -Trigger $trigger -Principal $principal -Settings $settings -Force | Out-Null
Write-Host "Task 'AppArbiterMonitor' registered." -ForegroundColor Green

Start-ScheduledTask -TaskName 'AppArbiterMonitor'
Start-Sleep -Seconds 3

$state = (Get-ScheduledTask -TaskName 'AppArbiterMonitor').State
Write-Host "Task state: $state"

if ($state -ne 'Running') {
    Write-Host "Task is not running. Info:" -ForegroundColor Yellow
    Get-ScheduledTaskInfo -TaskName 'AppArbiterMonitor' | Format-List
} else {
    Write-Host "Done. AppArbiter is active." -ForegroundColor Green
    Write-Host ""
    Write-Host "Config file: C:\ProgramData\AppArbiter\config.json" -ForegroundColor Cyan
    Write-Host "Log file:    C:\ProgramData\AppArbiter\monitor.log"  -ForegroundColor Cyan
    Write-Host "Stats file:  C:\ProgramData\AppArbiter\stats.log"    -ForegroundColor Cyan
}