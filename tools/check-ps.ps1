#Requires -Version 7.0
<#
.SYNOPSIS
    Проверка PowerShell-файлов AppArbiter перед отдачей.

.DESCRIPTION
    Парсит каждый .ps1 (синтаксис) и гоняет PSScriptAnalyzer с
    PSScriptAnalyzerSettings.psd1 (профиль совместимости Windows PowerShell 5.1).
    Запускается в pwsh 7 на Linux; проверяемый код остаётся 5.1.

    Код возврата: 0 — чисто, 1 — есть синтаксические ошибки или находки анализатора.

.EXAMPLE
    pwsh tools/check-ps.ps1
#>
[CmdletBinding()]
param(
    [string]$Root = (Split-Path -Parent $PSScriptRoot)
)

$ErrorActionPreference = 'Stop'

if (-not (Get-Module -ListAvailable -Name PSScriptAnalyzer)) {
    throw 'PSScriptAnalyzer не установлен. Установка: Install-PSResource PSScriptAnalyzer -Scope CurrentUser'
}

$settingsPath = Join-Path $Root 'PSScriptAnalyzerSettings.psd1'
if (-not (Test-Path $settingsPath)) {
    throw "Не найден файл настроек анализатора: $settingsPath"
}

$skip = '[\\/]\.(worktrees|git)[\\/]|[\\/](dist|dist-macos)[\\/]'
$files = @(Get-ChildItem -Path $Root -Filter *.ps1 -File -Recurse |
        Where-Object { $_.FullName -notmatch $skip })

$code = 0

Write-Host "Синтаксис (файлов: $($files.Count)):" -ForegroundColor Cyan
foreach ($file in $files) {
    $errors = $null
    [void][System.Management.Automation.Language.Parser]::ParseFile($file.FullName, [ref]$null, [ref]$errors)
    if ($errors.Count -gt 0) {
        $code = 1
        Write-Host ("  FAIL  {0}" -f $file.Name) -ForegroundColor Red
        foreach ($e in $errors) {
            Write-Host ("        строка {0}: {1}" -f $e.Extent.StartLineNumber, $e.Message) -ForegroundColor Red
        }
    } else {
        Write-Host ("  ok    {0}" -f $file.Name) -ForegroundColor DarkGreen
    }
}

Write-Host ''
Write-Host 'PSScriptAnalyzer (профиль Windows PowerShell 5.1):' -ForegroundColor Cyan
$findings = @(Invoke-ScriptAnalyzer -Path $Root -Recurse -Settings $settingsPath |
        Where-Object { $_.ScriptPath -notmatch $skip })

if ($findings.Count -eq 0) {
    Write-Host '  находок нет' -ForegroundColor DarkGreen
} else {
    $code = 1
    foreach ($finding in $findings) {
        Write-Host ("  {0}:{1}  [{2}] {3}" -f (Split-Path $finding.ScriptPath -Leaf), $finding.Line, $finding.RuleName, $finding.Message) -ForegroundColor Yellow
    }
    Write-Host ("  всего находок: {0}" -f $findings.Count) -ForegroundColor Yellow
}

exit $code
