# Харнесс документации и страницы «О программе».
# Проверяет, что ссылки, контакты и номера версий не расходятся по файлам.
# Запуск: pwsh -NoProfile -File tools/docs-test.ps1
$ErrorActionPreference = 'Stop'
$repo = Split-Path $PSScriptRoot -Parent

$script:pass = 0
$script:fail = 0
function Check([string]$Name, [bool]$Cond) {
    if ($Cond) { $script:pass++; Write-Host ("  ok   {0}" -f $Name) }
    else { $script:fail++; Write-Host ("  FAIL {0}" -f $Name) -ForegroundColor Red }
}
function Read-Text([string]$rel) {
    return (Get-Content (Join-Path $repo $rel) -Raw -Encoding UTF8)
}

$REPO_URL  = 'https://github.com/AppArbiter/apparbiter'
$LATEST    = 'https://github.com/AppArbiter/apparbiter/releases/latest'
$EMAIL     = 'apparbiterwg@gmail.com'

Write-Host '--- ссылки и контакты в документации ---'
foreach ($f in @('README.md', 'USER_INSTRUCTIONS.md', 'docs/QUICKSTART.md', 'macos/QUICKSTART.md', 'docs/TESTING-macOS.md', 'docs/AGENT-GUIDE.md')) {
    $t = Read-Text $f
    Check "${f}: ссылка на проект"      ($t.Contains($REPO_URL))
    Check "${f}: ссылка на последнюю"   ($t.Contains($LATEST))
}
foreach ($f in @('README.md', 'USER_INSTRUCTIONS.md', 'docs/AGENT-GUIDE.md')) {
    Check "${f}: почта" (Read-Text $f).Contains($EMAIL)
}

Write-Host '--- трей: пункт «О программе» ---'
$tray = Read-Text 'TrayIcon.ps1'
Check 'функция Show-About'            ($tray -match 'function Show-About')
Check 'пункт меню «О программе»'      ($tray -match "ToolStripMenuItem 'О программе'")
Check 'вызов Show-About из меню'      ($tray -match '\$itemAbout\.add_Click\(\{ Show-About \}\)')
Check 'константа ссылки на проект'    ($tray -match [regex]::Escape("`$AppRepoUrl      = '$REPO_URL'"))
Check 'константа последней версии'    ($tray -match [regex]::Escape("`$AppLatestUrl    = '$LATEST'"))
Check 'константа почты'               ($tray -match [regex]::Escape("`$AppEmail        = '$EMAIL'"))
Check 'в окне есть пояснение Watch'   ($tray -match 'сторож процессов')
Check 'в окне есть пояснение Gate'    ($tray -match 'ярлыки с проверкой')

Write-Host '--- инструкция для агентов ---'
$guide = Read-Text 'docs/AGENT-GUIDE.md'
foreach ($need in @('-Action Install', '-Action Status', '-Validate', 'launchers.json',
                    '-PersonalGuard', 'launcher.log', 'НЕЛЬЗЯ', 'macOS (только Gate)')) {
    Check ("guide: " + $need) $guide.Contains($need)
}

Write-Host '--- согласованность версий ---'
$ver = [regex]::Match((Read-Text 'AppArbiter.ps1'), "\`$AppVersion\s*=\s*'([^']+)'").Groups[1].Value
Check 'AppArbiter.ps1: версия найдена' ($ver -match '^\d+\.\d+\.\d+$')
foreach ($f in @('TrayIcon.ps1', 'AppArbiterSetup.ps1', 'AppArbiterConfig.ps1', 'AppArbiterShortcuts.ps1')) {
    Check "${f}: версия $ver" ((Read-Text $f) -match [regex]::Escape("'$ver'"))
}
Check 'README: версия' ((Read-Text 'README.md').Contains("**Текущая версия:** $ver"))
Check 'CHANGELOG: раздел версии' ((Read-Text 'CHANGELOG.md').Contains("## [$ver]"))

Write-Host '--- поставка ---'
$dist = Read-Text 'tools/build-dist.py'
Check 'в архив входит AGENT-GUIDE'   ($dist.Contains('docs/AGENT-GUIDE.md'))
Check 'в архив входит ARCHITECTURE' ($dist.Contains('docs/ARCHITECTURE.md'))

Write-Host ''
Write-Host ("итог: {0}/{1}" -f $script:pass, ($script:pass + $script:fail))
if ($script:fail -gt 0) { exit 1 }
exit 0