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
foreach ($f in @('README.md', 'USER_INSTRUCTIONS.md', 'docs/QUICKSTART.md', 'macos/QUICKSTART.md', 'macos/USER_INSTRUCTIONS.md', 'macos/AGENT-GUIDE.md', 'docs/TESTING-macOS.md', 'docs/AGENT-GUIDE.md')) {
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
                    '-PersonalGuard', 'launcher.log', 'НЕ ДОЛЖНЫ', 'macOS (только Gate)')) {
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

Write-Host '--- агентские команды ---'
$setup = Read-Text 'AppArbiterSetup.ps1'
Check 'параметр -Json'              ($setup -match '\[switch\]\$Json')
Check 'действие Validate'           ($setup -match "'Validate'  \{ Invoke-Validate \}")
Check 'функция Get-StatusReport'    ($setup -match 'function Get-StatusReport')
Check 'функция Test-LaunchersFile'  ($setup -match 'function Test-LaunchersFile')

# чистые функции проверяем на данных, без Windows-командлетов
$ast = [System.Management.Automation.Language.Parser]::ParseInput($setup, [ref]$null, [ref]$null)
foreach ($name in @('Test-LaunchersFile', 'Get-LauncherStatusSummary', 'Get-EntryValue')) {
    $def = $ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true) |
        Where-Object { $_.Name -eq $name } | Select-Object -First 1
    if ($def) { . ([ScriptBlock]::Create($def.Extent.Text)) } else { Check "функция $name найдена" $false }
}

$tmpBase = [System.IO.Path]::GetTempPath()
if (-not $tmpBase) { $tmpBase = '/tmp' }
$tmp = Join-Path $tmpBase ('arb-docs-' + [guid]::NewGuid().ToString('N'))
New-Item -Path $tmp -ItemType Directory -Force | Out-Null
$exe = Join-Path $tmp 'app.exe'
Set-Content -LiteralPath $exe -Value 'x' -Encoding ASCII
$good = Join-Path $tmp 'good.json'
@{ version = 3; apps = @(@{ id = 'happ'; label = 'Happ'; exePath = $exe; locations = @('desktop');
    check = @{ country = @{ enabled = $false; mode = 'allow'; code = 'RU' };
               host = @{ enabled = $true; method = 'tcp'; host = 'corp.local'; port = 443; url = ''; expect = 'down'; timeoutSec = 2 };
               onFail = 'block' } }) } | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $good -Encoding UTF8
$r = Test-LaunchersFile $good
Check 'валидатор: хороший файл ok'   ([bool]$r.ok)
Check 'валидатор: одна запись'       ($r.apps -eq 1)
Check 'валидатор: версия 3'          ($r.version -eq 3)

$bad = Join-Path $tmp 'bad.json'
@{ version = 3; apps = @(
    @{ id = 'a'; label = 'A'; exePath = $exe; check = @{ host = @{ enabled = $true; method = 'dig'; host = 'h'; expect = 'up' }; onFail = 'block' } },
    @{ id = 'a'; label = 'A2'; exePath = $exe; check = @{ country = @{ enabled = $true; mode = 'allow'; code = 'RUS' }; onFail = 'maybe' } }
) } | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $bad -Encoding UTF8
$rb = Test-LaunchersFile $bad
Check 'валидатор: плохой файл не ok' ([bool]$rb.ok -eq $false)
$texts = (@($rb.issues) | ForEach-Object { $_.text }) -join ' | '
Check 'валидатор: ловит дубликат id' ($texts -match 'дубликат')
Check 'валидатор: ловит method dig'  ($texts -match 'host.method')
Check 'валидатор: ловит код RUS'     ($texts -match 'country.code')
Check 'валидатор: ловит onFail maybe' ($texts -match 'onFail')

$argsNoExe = Join-Path $tmp 'args-noexe.json'
@{ version = 3; apps = @(@{ id = 'c'; label = 'C'; args = '--x'; check = @{ onFail = 'block' } }) } | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $argsNoExe -Encoding UTF8
$rwe = Test-LaunchersFile $argsNoExe
$warns = @($rwe.issues | Where-Object { $_.level -eq 'warn' -and $_.text -match 'args' })
Check 'валидатор: args без exePath — предупреждение' ($warns.Count -ge 1)

$sum = Get-LauncherStatusSummary (@{ version = 3; apps = @(
    @{ id = 'happ'; label = 'Happ'; exePath = $exe; locations = @('desktop');
       check = @{ country = @{ enabled = $false }; host = @{ enabled = $true; method = 'tcp'; host = 'corp.local'; port = 443; expect = 'down' }; onFail = 'block' } },
    @{ id = 'ngate'; label = 'NGate'; exePath = $exe; locations = @('desktop');
       check = @{ country = @{ enabled = $true; mode = 'allow'; code = 'RU' }; host = @{ enabled = $false }; onFail = 'block' } }
) }.apps)
Check 'сводка: две записи'                    (@($sum).Count -eq 2)
Check 'сводка: сторож личного VPN распознан'  ($sum[0].personalVpnGuard -eq $true)
Check 'сводка: у NGate сторожа нет'           ($sum[1].personalVpnGuard -eq $false)
Check 'сводка: страна NGate RU'               ($sum[1].country.code -eq 'RU')
Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue

Write-Host '--- дрейф версий ---'
$macVer = [regex]::Match((Read-Text 'macos/AppArbiterGate.sh'), "G_VERSION='([^']+)'").Groups[1].Value
Check 'macOS: версия найдена' ($macVer -match '^macos-\d+\.\d+$')
Check 'README: macOS-версия' ((Read-Text 'README.md').Contains("$macVer (macOS"))
Check 'USER_INSTRUCTIONS: заголовок текущей версии' ((Read-Text 'USER_INSTRUCTIONS.md') -match ('(?m)^# AppArbiter ' + [regex]::Escape($ver)))
Check 'ARCHITECTURE: версия' ((Read-Text 'docs/ARCHITECTURE.md').Contains("**Версия:** $ver"))
Check 'ARCHITECTURE: без номера macOS в заголовках' (-not ((Read-Text 'docs/ARCHITECTURE.md') -match 'macos-\d+\.\d+'))

$sec = Read-Text 'SECURITY.md'
Check 'SECURITY: без номера Windows-версии' (-not ($sec -match '\b1\.\d+\.\d+\b'))
Check 'SECURITY: без номера macOS-версии' (-not ($sec -match 'macos-\d+\.\d+'))
$iss = Read-Text '.github/ISSUE_TEMPLATE/bug_report.yml'
Check 'шаблон issue: без конкретной версии' (-not ($iss -match '\b1\.\d+\.\d+\b'))

foreach ($f in @('README.md', 'docs/QUICKSTART.md', 'macos/QUICKSTART.md', 'docs/TESTING-macOS.md',
                 'docs/AGENT-GUIDE.md', 'USER_INSTRUCTIONS.md')) {
    $found = [regex]::Matches((Read-Text $f), 'AppArbiter-(\d+\.\d+\.\d+)-(win|macos)')
    $bad = @($found | Where-Object { $_.Groups[1].Value -ne $ver })
    Check "${f}: имена архивов актуальны" ($bad.Count -eq 0)
}

$scan = Get-ChildItem -Path $repo -Recurse -File -Include *.md, *.ps1, *.sh, *.yml, *.json, *.cmd |
    Where-Object { $_.FullName -notmatch 'dist|openspec|docs/plans|macos/tests|tools/.*test|\.git|CHANGELOG' }
$stale = @()
foreach ($f in $scan) {
    $text = Get-Content -LiteralPath $f.FullName -Raw -Encoding UTF8
    foreach ($m in [regex]::Matches($text, 'macos-\d+\.\d+')) {
        if ($m.Value -ne $macVer) { $stale += ("{0}: {1}" -f $f.Name, $m.Value) }
    }
}
Check ('нет старых macos-версий в файлах' + $(if ($stale.Count -gt 0) { ': ' + (($stale | Select-Object -First 3) -join '; ') } else { '' })) ($stale.Count -eq 0)

Write-Host '--- macOS: руководство для агента ---'
$macAgent = Read-Text 'macos/AGENT-GUIDE.md'
foreach ($need in @('set-AppArbiterGateCheck.sh', 'launchers.conf', '--guard-host', 'UNKNOWN:', 'uninstall-AppArbiterGate.sh', 'agent-manifest.json')) {
    Check ("macOS AGENT-GUIDE: " + $need) ($macAgent.Contains($need))
}
Check 'macOS AGENT-GUIDE: не длиннее 150 строк' (@($macAgent -split "`n").Count -le 150)
Check 'macOS USER_INSTRUCTIONS ссылается на агента' ((Read-Text 'macos/USER_INSTRUCTIONS.md').Contains('AGENT-GUIDE.md'))
Check 'macOS QUICKSTART ссылается на агента' ((Read-Text 'macos/QUICKSTART.md').Contains('AGENT-GUIDE.md'))
$distSrc = Read-Text 'tools/build-dist.py'
Check 'в macOS-архив входит AGENT-GUIDE' ($distSrc.Contains('macos/AGENT-GUIDE.md'))
Check 'в macOS-архив входит agent-manifest' ($distSrc.Contains('docs/agent-manifest.json", "agent-manifest.json'))

Write-Host '--- подсказки шага личного VPN ---'
$setupGuard = Read-Text 'AppArbiterSetup.ps1'
Check 'окно: пояснение шага'      ($setupGuard.Contains('Ярлык не запустит личный VPN'))
Check 'окно: кнопка «Что это?»'   ($setupGuard.Contains("'Что это?'"))
Check 'окно: разбор способов'     ($setupGuard.Contains('TCP host:port — надёжнее'))
Check 'консоль: объяснение'       ($setupGuard.Contains('Хост доступен  -> рабочий VPN включён'))
Check 'итог: строка проверки'     ($setupGuard -match 'проверка: \{0\} — \{1\}')
Check 'подсказка: откуда список'   ($setupGuard.Contains('Список программ — установленные поддерживаемые личные VPN из каталога'))
Check 'список из каталога'         ($setupGuard -match 'function Build-PersonalLauncherList')

Write-Host '--- документация macOS: кратко и полно ---'
$macQs = Read-Text 'macos/QUICKSTART.md'
Check 'macOS QUICKSTART: не длиннее 60 строк' (@($macQs -split "`n").Count -le 60)
Check 'macOS QUICKSTART: установка --app'      ($macQs.Contains('--app'))
Check 'macOS QUICKSTART: ссылка на USER_INSTRUCTIONS' ($macQs.Contains('USER_INSTRUCTIONS.md'))
$macUi = Read-Text 'macos/USER_INSTRUCTIONS.md'
foreach ($need in @('Сторож рабочего VPN', 'launchers.conf', 'host_method', 'onFail', 'Диагностика', 'uninstall-AppArbiterGate.sh')) {
    Check ("macOS USER_INSTRUCTIONS: " + $need) ($macUi.Contains($need))
}

Write-Host '--- всплывающее окно ярлыка ---'
$launcherSrc = Read-Text 'Start-WorkApp.ps1'
Check 'нет WScript.Popup (служебные числа)' (-not ($launcherSrc -match '\$ws\.Popup|New-Object -ComObject WScript\.Shell'))
Check 'своё окно Show-Popup'                  ($launcherSrc -match 'function Show-Popup')

Write-Host '--- заголовок и подзаголовок репозитория ---'
$readmeHead = Read-Text 'README.md'
Check 'README: подзаголовок под названием' ($readmeHead -match '(?m)^# AppArbiter\r?\n\r?\nУтилита для Windows и macOS')
$metaPath = Join-Path $repo '.github/repo-meta.json'
Check 'repo-meta.json существует' (Test-Path -LiteralPath $metaPath)
if (Test-Path -LiteralPath $metaPath) {
    $meta = Get-Content -LiteralPath $metaPath -Raw -Encoding UTF8 | ConvertFrom-Json
    Check 'repo-meta: описание 10..350 символов' (($meta.description.Length -ge 10) -and ($meta.description.Length -le 350))
    Check 'repo-meta: сайт задан' ([bool]$meta.homepage)
    Check 'repo-meta: темы не пусты' (@($meta.topics).Count -gt 0)
}
Check 'USER_INSTRUCTIONS: один ярлык личного VPN' ((Read-Text 'USER_INSTRUCTIONS.md').Contains('один ярлык — на рабочем столе'))
Check 'AGENT-GUIDE: один ярлык личного VPN' ((Read-Text 'docs/AGENT-GUIDE.md').Contains('один ярлык на рабочем столе'))
Check 'USER_INSTRUCTIONS: пауза между окнами объяснена' ((Read-Text 'USER_INSTRUCTIONS.md').Contains('установка не зависла'))
Check 'AGENT-GUIDE: служебные строки поиска' ((Read-Text 'docs/AGENT-GUIDE.md').Contains('Ищу установленные программы'))
Check 'USER_INSTRUCTIONS: раздел об общих ядрах' ((Read-Text 'USER_INSTRUCTIONS.md').Contains('## Общие ядра VPN и неопознанные процессы'))
Check 'USER_INSTRUCTIONS: «Статус приложений» описан' ((Read-Text 'USER_INSTRUCTIONS.md').Contains('«Статус приложений»** — окно со списком'))
Check 'AGENT-GUIDE: неоднозначные ядра, kill-first и learnedRules' ((Read-Text 'docs/AGENT-GUIDE.md').Contains('[ambiguous, kill-first]'))
Check 'AGENT-GUIDE: пример строки conflict — фактический формат' ((Read-Text 'docs/AGENT-GUIDE.md').Contains("conflict: victim='xray' (pid=5312) [newcomer]"))
Check 'AGENT-GUIDE: диагностика «рабочая программа закрывается без VPN»' ((Read-Text 'docs/AGENT-GUIDE.md').Contains('запущен неопознанный процесс с именем ядра'))
Check 'ACL: единая схема AppArbiter.Acl.ps1 описана в ARCHITECTURE' ((Read-Text 'docs/ARCHITECTURE.md').Contains('Схема ACL — единый `AppArbiter.Acl.ps1`'))
Check 'ACL: USER_INSTRUCTIONS перечисляет все защищённые скрипты' ((Read-Text 'USER_INSTRUCTIONS.md').Contains('`AppArbiter.Acl.ps1`, `TrayIcon.ps1`, `AppArbiterConfig.ps1`,'))
Check 'ACL: AGENT-GUIDE — строка про AppArbiter.Acl.ps1' ((Read-Text 'docs/AGENT-GUIDE.md').Contains('| `AppArbiter.Acl.ps1` |'))
Check 'ACL: README — состав включает AppArbiter.Acl.ps1 и AppArbiterShortcuts.ps1' ((Read-Text 'README.md').Contains('`AppArbiter.Acl.ps1`, `AppArbiterSetup.ps1`,') -and (Read-Text 'README.md').Contains('`AppArbiterShortcuts.ps1`, `Start-WorkApp.ps1`'))
Check 'ACL: AppArbiter.Acl.ps1 входит в LAYOUT дистрибутива' ((Read-Text 'tools/build-dist.py').Contains('("AppArbiter.Acl.ps1", "AppArbiter.Acl.ps1")'))
Check 'ACL: AppArbiter.Acl.ps1 в обязательном составе релиза' ((Read-Text '.github/workflows/release.yml').Contains("'AppArbiter.Acl.ps1'"))
Check 'находка 21: USER_INSTRUCTIONS — установка «только ярлыки» требует админа' ((Read-Text 'USER_INSTRUCTIONS.md').Contains('Установка, как и у остальных составов, требует прав администратора') -and -not (Read-Text 'USER_INSTRUCTIONS.md').Contains('без ярлыка в автозапуске и без прав администратора'))
Check 'находка 21: QUICKSTART — установка только ярлыков требует админа' ((Read-Text 'docs/QUICKSTART.md').Contains('установка требует прав администратора') -and -not (Read-Text 'docs/QUICKSTART.md').Contains('без сторожа, без прав администратора'))
Check 'находка 21: ARCHITECTURE — чек-лист раннего отказа без админа' ((Read-Text 'docs/ARCHITECTURE.md').Contains("ранний отказ «Действие 'Install' требует запуска от администратора…»"))
Check 'находка 40: ARCHITECTURE — отмена в окне выбора прерывает установку' ((Read-Text 'docs/ARCHITECTURE.md').Contains('«Отмена» в окне выбора состава или клиентов → «Установка отменена.», консольного вопроса нет'))
Check 'находка 40: USER_INSTRUCTIONS — отмена в окне выбора прерывает установку' ((Read-Text 'USER_INSTRUCTIONS.md').Contains('**Отмена** в окне выбора состава или клиентов прерывает установку'))
Check 'находка 41: ARCHITECTURE — карточка отвечает при поиске exe' ((Read-Text 'docs/ARCHITECTURE.md').Contains('во время поиска карточка «AppArbiter — установка» отвечает'))
Check 'находка 42: ARCHITECTURE — source в launchers.json и удаление снятых записей' ((Read-Text 'docs/ARCHITECTURE.md').Contains('`source: "installer" | "ctor"` — источник записи (находка 42)'))
Check 'находка 42: USER_INSTRUCTIONS — source в launchers.json' ((Read-Text 'USER_INSTRUCTIONS.md').Contains('`source: "installer" | "ctor"` — кто создал запись'))
Check 'находка 50: ARCHITECTURE — конструктор сохраняет неизвестные поля и пишет атомарно' ((Read-Text 'docs/ARCHITECTURE.md').Contains('сохраняет неизвестные поля записей/`check`/верхнего уровня и `version`'))
Check 'находка 50: USER_INSTRUCTIONS — конструктор сохраняет неизвестные поля' ((Read-Text 'USER_INSTRUCTIONS.md').Contains('Конструктор ярлыков сохраняет неизвестные поля записей'))
Check 'находка 51: ARCHITECTURE — диапазоны port/timeoutSec' ((Read-Text 'docs/ARCHITECTURE.md').Contains('Диапазоны (находка 51): `host.port` 1..65535 (иначе 443), `host.timeoutSec` 1..30 (иначе 3)'))
Check 'находка 51: USER_INSTRUCTIONS — диапазоны port/timeoutSec' ((Read-Text 'USER_INSTRUCTIONS.md').Contains('Порт проверяется в диапазоне'))
Check 'находка 14: macOS USER_INSTRUCTIONS — уникальный id не-ASCII приложений' ((Read-Text 'macos/USER_INSTRUCTIONS.md').Contains('Для не-ASCII имени — `app-<8 hex>`'))
Check 'находка 14: macOS AGENT-GUIDE — уникальный id при --app' ((Read-Text 'macos/AGENT-GUIDE.md').Contains('для не-ASCII имени или коллизии слагов'))
$ctor16 = Read-Text 'AppArbiterShortcuts.ps1'
Check 'находка 16: trap в конструкторе' ($ctor16 -match '(?m)^\s*trap\s*\{')
Check 'находка 16: чтение launchers.json в try' ($ctor16 -match '(?s)try\s*\{\s*\$script:Apps\s*=\s*@\(Read-Launchers \$ConfigPath\)')
Check 'находка 16: MessageBox про ошибку чтения' ($ctor16.Contains('Не удалось прочитать launchers.json'))
Check 'находка 16: запись без id показывается как «(без id)»' ($ctor16.Contains("' (без id)'"))
Check 'находка 16: ARCHITECTURE — ошибка чтения launchers.json в конструкторе' ((Read-Text 'docs/ARCHITECTURE.md').Contains('Ошибка чтения `launchers.json` показывает MessageBox'))
Check 'находка 17: ARCHITECTURE — -Validate и Test-LaunchersIssues' ((Read-Text 'docs/ARCHITECTURE.md').Contains('Режим `-Validate` проверяет файл `Test-LaunchersIssues`'))
Check 'находка 06: тест сборки дистрибутива есть' (Test-Path (Join-Path $repo 'tools/build-dist-test.py'))
Check 'находка 06: CI запускает тест сборки' ((Read-Text '.github/workflows/docs.yml').Contains('tools/build-dist-test.py'))
Check 'находка 06: маркер сборки в build-dist' ((Read-Text 'tools/build-dist.py').Contains('DIST_MARKER'))
Check 'находка 43: AGENT-GUIDE — Update на чистой машине отказывает' ((Read-Text 'docs/AGENT-GUIDE.md').Contains('На чистой машине (нет задачи сторожа и папки `launchers`) `-Action Update` отказывает'))
Check 'находка 44: параметр -Gui убран из установщика' (-not (Read-Text 'AppArbiterSetup.ps1').Contains('[switch]$Gui'))
Check 'находка 44: AGENT-GUIDE без -Gui' (-not (Read-Text 'docs/AGENT-GUIDE.md').Contains('-Gui'))
Check 'находка 44: Show-Menu упоминает Validate' ((Read-Text 'AppArbiterSetup.ps1').Contains('Validate   — проверить config.json и launchers.json'))
Check 'находка 44: ProgramData проверяется внутри try' ((Read-Text 'AppArbiterSetup.ps1').Contains('if ($env:ProgramData) {') -and (Read-Text 'AppArbiterSetup.ps1').Contains('Переменная окружения ProgramData не задана'))
Check 'находка 57: macOS plist экранируется' ((Read-Text 'macos/install-AppArbiterGate.sh').Contains('gate_xml_escape()') -and (Read-Text 'macos/install-AppArbiterGate.sh').Contains('_w_xml=$(gate_xml_escape "$_w_name")'))
Check 'находка 58: macOS поля проверяются на | и перевод строки' ((Read-Text 'macos/install-AppArbiterGate.sh').Contains('gate_bad_field()') -and (Read-Text 'macos/set-AppArbiterGateCheck.sh').Contains('fail_field()') -and (Read-Text 'macos/AppArbiterGate.sh').Contains('вместо 15'))
Check 'находка 59: --help в set-AppArbiterGateCheck до conf_read_all' ((Read-Text 'macos/set-AppArbiterGateCheck.sh').Contains("'-h'|'--help') usage; exit 0 ;;") -and ((Read-Text 'macos/set-AppArbiterGateCheck.sh').IndexOf("'-h'|'--help') usage; exit 0 ;;") -lt (Read-Text 'macos/set-AppArbiterGateCheck.sh').LastIndexOf('conf_read_all')))
Check 'находка 60: show legacy-записи показывает onFail=warn' ((Read-Text 'macos/set-AppArbiterGateCheck.sh').Contains('[ -n "$_i_of" ] || _i_of=warn'))
Check 'находка 61: порт и таймаут валидируются' ((Read-Text 'macos/set-AppArbiterGateCheck.sh').Contains('int_in_range "$2" 1 65535') -and (Read-Text 'macos/install-AppArbiterGate.sh').Contains('gate_valid_port()') -and (Read-Text 'macos/AppArbiterGate.sh').Contains("G_H_PORT='443'"))
Check 'находка 62: запасной запуск по пути из конфига' ((Read-Text 'macos/AppArbiterGate.sh').Contains('if "$G_OPEN" "$2" 2>/dev/null; then'))
Check 'находка 63: APPARBITER_CONF во всех скриптах macOS' ((Read-Text 'macos/install-AppArbiterGate.sh').Contains('G_CONF="${APPARBITER_CONF:-$G_DATA_DIR/launchers.conf}"') -and (Read-Text 'macos/uninstall-AppArbiterGate.sh').Contains('G_CONF="${APPARBITER_CONF:-$G_DATA_DIR/launchers.conf}"'))
Check 'находка 31: ARCHITECTURE — службы установщика/Status по правилам монитора' ((Read-Text 'docs/ARCHITECTURE.md').Contains('(`Get-ClientServices`) вычисляются по той же логике, что `Resolve-AppConfig` монитора'))
Check 'находка 32: ARCHITECTURE — уже «Вручную» пропускаются до Set-Service' ((Read-Text 'docs/ARCHITECTURE.md').Contains('`Apply-ServiceStartup` пропускает до `Set-Service`: тип не меняется, служба не останавливается'))
Check 'находка 32: USER_INSTRUCTIONS — службы уже «Вручную» не трогаются' ((Read-Text 'USER_INSTRUCTIONS.md').Contains('Службы, которые уже стоят «Вручную», установщик не трогает: тип не меняется и служба'))
Check 'находка 33: ARCHITECTURE — общая служба и guis всех владельцев' ((Read-Text 'docs/ARCHITECTURE.md').Contains('`Get-ClientServices` кладёт в `guis` GUI-имена всех владельцев'))
Check 'находка 33: USER_INSTRUCTIONS — общая служба не останавливается при живом GUI владельца' ((Read-Text 'USER_INSTRUCTIONS.md').Contains('не останавливается, пока запущен GUI хотя бы одного из них'))
Check 'находка 34: USER_INSTRUCTIONS — «только конструктор» ставится без программ и мест' ((Read-Text 'USER_INSTRUCTIONS.md').Contains('Отмечен только «Установить Конструктор ярлыков» (ни программ, ни мест) — установщик всё'))
Check 'находка 18: примеры конфига — схема v2 (не v1)' ((Read-Text 'USER_INSTRUCTIONS.md').Contains('`config.json` (схема v2):') -and (Read-Text 'docs/ARCHITECTURE.md').Contains('`config.json` (схема v2):') -and -not (Read-Text 'USER_INSTRUCTIONS.md').Contains('"schemaVersion": 1'))
Check 'находка 18: USER_INSTRUCTIONS — миграция состава при открытии' ((Read-Text 'USER_INSTRUCTIONS.md').Contains('дополняет группами (по `customClients.group`, иначе по группе каталога по умолчанию)'))
Check 'находка 18: ARCHITECTURE — Repair-ActiveClientsGroups и накопление Sync' ((Read-Text 'docs/ARCHITECTURE.md').Contains('`Repair-ActiveClientsGroups`, находка 18'))
Check 'находка 19: USER_INSTRUCTIONS — конфликты только с наблюдаемыми программами' ((Read-Text 'USER_INSTRUCTIONS.md').Contains('карточка проверяет конфликты только с наблюдаемыми'))
Check 'находка 19: ARCHITECTURE — Test-ProgramConflict только Active и уточнения' ((Read-Text 'docs/ARCHITECTURE.md').Contains('`Test-ProgramConflict` | Проверка перед добавлением/правкой программы: только наблюдаемые (`Active`) записи'))
Check 'находка 45: USER_INSTRUCTIONS — валидатор ловит пересечение процессов между группами' ((Read-Text 'USER_INSTRUCTIONS.md').Contains('пересечение имён процессов между рабочей и личной группами (ошибка'))
Check 'находка 45: ARCHITECTURE — Test-ConfigIssues и пересечение work↔personal' ((Read-Text 'docs/ARCHITECTURE.md').Contains('пересечение имён процессов активных клиентов'))
Check 'находка 46: USER_INSTRUCTIONS — редактор сам срезает .exe' ((Read-Text 'USER_INSTRUCTIONS.md').Contains('Редактор и карточка программы сами срезают `.exe` и пробелы'))
Check 'находка 46: ARCHITECTURE — нормализация имён процессов' ((Read-Text 'docs/ARCHITECTURE.md').Contains('имена процессов в редакторе нормализуются (`Normalize-ProcessName`'))
Check 'находка 47: USER_INSTRUCTIONS — вопрос при закрытии с несохранёнными изменениями' ((Read-Text 'USER_INSTRUCTIONS.md').Contains('Сохранить изменения в config.json перед закрытием?'))
Check 'находка 47: ARCHITECTURE — Test-Dirty и FormClosing' ((Read-Text 'docs/ARCHITECTURE.md').Contains('`Test-Dirty` | Несохранённые изменения'))
Check 'находка 48: ARCHITECTURE — мёртвые функции удалены, таблица на живых путях' ((Read-Text 'docs/ARCHITECTURE.md').Contains('| `Set-Program` / `Remove-Program` | Живые пути карточки') -and -not (Read-Text 'docs/ARCHITECTURE.md').Contains('`Set-ClientActive` / `Set-ClientGroup`'))
Check 'находка 49: USER_INSTRUCTIONS — кнопка «Проблемные (N)»' ((Read-Text 'USER_INSTRUCTIONS.md').Contains('**Проблемные (N)** — записи конфига, которые валидатор считает ошибкой'))
Check 'находка 49: ARCHITECTURE — Get-ProblemRecords / Remove-ProblemRecord' ((Read-Text 'docs/ARCHITECTURE.md').Contains('`Get-ProblemRecords` / `Remove-ProblemRecord` | Записи, которые валидатор считает ошибкой'))
Check 'находка 52: USER_INSTRUCTIONS — label групп сохраняется редактором' ((Read-Text 'USER_INSTRUCTIONS.md').Contains('Подпись группы `label` (установщик пишет «Рабочие»/«Личные») редактор сохраняет'))
Check 'находка 52: ARCHITECTURE — New-GroupsCanonical и label' ((Read-Text 'docs/ARCHITECTURE.md').Contains('`New-GroupsCanonical`/`Get-GroupLabel`/`New-GroupCanonical` (находка 52)'))
Check 'находка 28: USER_INSTRUCTIONS — auto держит «Автоматически»' ((Read-Text 'USER_INSTRUCTIONS.md').Contains('`auto` — держать «Автоматически»'))
Check 'находка 28: ARCHITECTURE — auto применяется монитором' ((Read-Text 'docs/ARCHITECTURE.md').Contains('находка 28: раньше значение принималось редактором, но монитор его не применял'))
Check 'находка 07: ARCHITECTURE — customClients с services[] и Get-ServiceList' ((Read-Text 'docs/ARCHITECTURE.md').Contains('Монитор (`Get-ServiceList`) читает те же `services[]`, что пишет редактор'))
Check 'находка 07: USER_INSTRUCTIONS — пример customClients с services' ((Read-Text 'USER_INSTRUCTIONS.md').Contains('"services": ["MyVpnSvc"]'))
Check 'находка 08: ARCHITECTURE — Build-Config сохраняет свои программы' ((Read-Text 'docs/ARCHITECTURE.md').Contains('даже если выбор установщика (он строится по каталогу) их не'))
Check 'находка 08: USER_INSTRUCTIONS — свои программы сохраняются при Configure' ((Read-Text 'USER_INSTRUCTIONS.md').Contains('Свои программы, добавленные в редакторе, при `Install` и `Configure` сохраняются'))
Check 'находка 10: ARCHITECTURE — живое перечитывание learned-rules' ((Read-Text 'docs/ARCHITECTURE.md').Contains('`Test-LearnedFileChanged` → `[ProcessGuard]::ReloadLearned`'))
Check 'находка 10: USER_INSTRUCTIONS — перечитывание в течение 5 секунд' ((Read-Text 'USER_INSTRUCTIONS.md').Contains('в течение 5 секунд после ответа (в `monitor.log` строка'))
Check 'находка 10: AGENT-GUIDE — перезапуск не нужен' ((Read-Text 'docs/AGENT-GUIDE.md').Contains('файл на ходу (watchdog каждые 5 с, `learned rules reloaded: N`), перезапуск не нужен'))
Check 'находка 26: ARCHITECTURE — CheckInitialState после каждой переподписки' ((Read-Text 'docs/ARCHITECTURE.md').Contains('После каждой (пере)подписки `RestartWatcher` сам вызывает `CheckInitialState()`'))
Check 'находка 27: ARCHITECTURE — _lock только состояние, операции служб вне lock' ((Read-Text 'docs/ARCHITECTURE.md').Contains('**Блокировка (находка 27):** `_lock` защищает только состояние правил'))
Check 'находка 27: ARCHITECTURE — StartupGraceSec не пауза перед остановкой' ((Read-Text 'docs/ARCHITECTURE.md').Contains('`StartupGraceSec` — только стартовый grace, не пауза перед остановкой после выхода GUI'))
Check 'находка 25: ARCHITECTURE — явный пустой activeClients = режим ожидания' ((Read-Text 'docs/ARCHITECTURE.md').Contains('Явный `[]` — «ничего не наблюдать»: монитор в режиме ожидания'))
Check 'находка 25: USER_INSTRUCTIONS — пустой список = режим ожидания' ((Read-Text 'USER_INSTRUCTIONS.md').Contains('Пустой список `[]` — осознанное «ничего не наблюдать»'))
$arb30 = Read-Text 'AppArbiter.ps1'
$fbMatch30 = [regex]::Match($arb30, "(?s)# >>> fallback-catalog.*?@'\r?\n(.*?)\r?\n'@")
$fbClients30 = @()
if ($fbMatch30.Success) { $fbClients30 = @($fbMatch30.Groups[1].Value | ConvertFrom-Json) }
$catClients30 = @((Read-Text 'clients.catalog.json' | ConvertFrom-Json).clients)
Check 'находка 30: встроенный fallback-каталог совпадает с clients.catalog.json' (($fbClients30.Count -gt 0) -and (($fbClients30 | ConvertTo-Json -Depth 10 -Compress) -eq ($catClients30 | ConvertTo-Json -Depth 10 -Compress)))
$fbIds30 = @($fbClients30 | ForEach-Object { $_.id })
Check 'находка 30: дефолтный набор ⊆ встроенного каталога' (@(@('ngate','iva','onyx','citrix','happ','flclash','v2rayn') | Where-Object { $fbIds30 -notcontains $_ }).Count -eq 0)
Check 'находка 30: ARCHITECTURE — work-матчеры с уточнениями' ((Read-Text 'docs/ARCHITECTURE.md').Contains('Уточнения матчеров'))
Check 'находка 30: USER_INSTRUCTIONS — уточнения действуют для обеих групп' ((Read-Text 'USER_INSTRUCTIONS.md').Contains('Уточнения действуют для обеих групп: рабочая') -and (Read-Text 'USER_INSTRUCTIONS.md').Contains('процесс с тем же именем из другой папки рабочим не считается (находка 30)'))
Check 'находка 09: ARCHITECTURE — Get-ElevatedCommand и ожидание мьютекса' ((Read-Text 'docs/ARCHITECTURE.md').Contains('`Get-ElevatedCommand($action)` (находка 09)'))
Check 'находка 09: USER_INSTRUCTIONS — помощник останавливает только задачу' ((Read-Text 'USER_INSTRUCTIONS.md').Contains('Повышенный помощник останавливает только процесс задачи монитора (не сам себя)'))
Check 'находка 11: ARCHITECTURE — Enter-Modal и «прочитал — удалил»' ((Read-Text 'docs/ARCHITECTURE.md').Contains('`Enter-Modal`/`Exit-Modal` (находка 11) не дают 2-секундному таймеру открыть второй диалог'))
Check 'находка 11: USER_INSTRUCTIONS — окно вопроса одно' ((Read-Text 'USER_INSTRUCTIONS.md').Contains('Окно вопроса одно (повторные тики'))
Check 'находка 20: ARCHITECTURE — Get-RawConfig null и Save-RawConfig File.Replace' ((Read-Text 'docs/ARCHITECTURE.md').Contains('`Get-RawConfig` различает «файла нет»') -and (Read-Text 'docs/ARCHITECTURE.md').Contains('`Save-RawConfig`: `.tmp` → `File.Replace'))
Check 'находка 20: USER_INSTRUCTIONS — битый config не затирается' ((Read-Text 'USER_INSTRUCTIONS.md').Contains('трей не сохраняет настройки поверх него'))
Check 'находка 53: ARCHITECTURE — Get-StatusProcesses и learned/уточнения' ((Read-Text 'docs/ARCHITECTURE.md').Contains('`Get-StatusProcesses`: `Get-TrackedMatchers` + `Get-TrackedLearned` + `Select-TrackedProcesses`'))
Check 'находка 53: USER_INSTRUCTIONS — статус по атрибуции монитора' ((Read-Text 'USER_INSTRUCTIONS.md').Contains('Отбор тот же, что при атрибуции монитора'))
Check 'находка 54: ARCHITECTURE — Get-NewLogEvents, firstPass, хвост 64 КБ' ((Read-Text 'docs/ARCHITECTURE.md').Contains('`Get-NewLogEvents($Lines, $Seen, $FirstPass)`') -and (Read-Text 'docs/ARCHITECTURE.md').Contains('последние 64 КБ, Seek с конца'))
Check 'находка 55: ARCHITECTURE — ignore без пути не действует' ((Read-Text 'docs/ARCHITECTURE.md').Contains('Находка 55: `ignore` без `pathContains`'))
Check 'находка 55: USER_INSTRUCTIONS — предупреждение о неизвестном пути' ((Read-Text 'USER_INSTRUCTIONS.md').Contains('Если путь процесса неизвестен'))
Check 'находка 35: ARCHITECTURE — Get-MergedLauncherCheck и тип проверки' ((Read-Text 'docs/ARCHITECTURE.md').Contains('`Get-MergedLauncherCheck`, находка 35'))
Check 'находка 35: USER_INSTRUCTIONS — смена типа ярлыка при переустановке' ((Read-Text 'USER_INSTRUCTIONS.md').Contains('При переустановке тип проверки ярлыка определяется тем, что выбрано сейчас (находка 35)'))
Check 'находка 36: ARCHITECTURE — Get-MergedLauncherLocations' ((Read-Text 'docs/ARCHITECTURE.md').Contains('`Get-MergedLauncherLocations` (находка 36)'))
Check 'находка 36: USER_INSTRUCTIONS — места ярлыков из этого запуска' ((Read-Text 'USER_INSTRUCTIONS.md').Contains('Места ярлыков при переустановке определяются тем, что выбрано в этом запуске (находка 36)'))
Check 'харнесс индекса программ' (Test-Path (Join-Path $repo 'tools/exe-index-test.ps1'))
Check 'CI: харнесс индекса программ' ((Read-Text '.github/workflows/docs.yml').Contains('exe-index-test.ps1'))
Check 'харнесс хода установки' (Test-Path (Join-Path $repo 'tools/install-flow-test.ps1'))
Check 'CI: харнесс хода установки' ((Read-Text '.github/workflows/docs.yml').Contains('install-flow-test.ps1'))
Check 'харнесс сторожа ярлыков' (Test-Path (Join-Path $repo 'tools/launcher-guard-test.ps1'))
Check 'CI: харнесс сторожа ярлыков' ((Read-Text '.github/workflows/docs.yml').Contains('launcher-guard-test.ps1'))
Check 'харнесс ACL' (Test-Path (Join-Path $repo 'tools/acl-test.ps1'))
Check 'CI: харнесс ACL' ((Read-Text '.github/workflows/docs.yml').Contains('acl-test.ps1'))
Check 'находка 64: CI запускает gate-test.ps1' ((Read-Text '.github/workflows/docs.yml').Contains('gate-test.ps1'))
Check 'находка 64: CI запускает config-editor-test.ps1' ((Read-Text '.github/workflows/docs.yml').Contains('config-editor-test.ps1'))
Check 'находка 64: CI запускает service-policy-test.ps1' ((Read-Text '.github/workflows/docs.yml').Contains('service-policy-test.ps1'))
Check 'находка 64: CI запускает monitor-guard-test.ps1' ((Read-Text '.github/workflows/docs.yml').Contains('monitor-guard-test.ps1'))
Check 'находка 64: CI собирает дистрибутив и проверяет broken links' ((Read-Text '.github/workflows/docs.yml').Contains('tools/build-dist.py --out') -and (Read-Text '.github/workflows/docs.yml').Contains('broken links: NONE'))
Check 'находка 64: actions запинены по SHA' ((Read-Text '.github/workflows/docs.yml').Contains('actions/checkout@11d5960a326750d5838078e36cf38b85af677262') -and -not (Read-Text '.github/workflows/docs.yml').Contains('actions/checkout@v4'))
Check 'находка 64: PSScriptAnalyzer зафиксирован' ((Read-Text '.github/workflows/docs.yml').Contains('-RequiredVersion 1.25.0'))
Check 'находка 64: macos.yml даёт ::error:: аннотации' (([regex]::Matches((Read-Text '.github/workflows/macos.yml'), '::error::')).Count -ge 6)
Check 'находка 64: gate-test без env:TEMP' (-not (Read-Text 'tools/gate-test.ps1').Contains('$env:TEMP'))
Check 'находка 64: манифест локализуется в архиве' ((Read-Text 'tools/build-dist.py').Contains('def localize_manifest'))
Check 'находка 67: .gitignore игнорирует байткод Python' ((Read-Text '.gitignore').Contains('__pycache__/') -and (Read-Text '.gitignore').Contains('*.pyc'))
Check 'находка 67: CI проверяет отсутствие .pyc в git' ((Read-Text '.github/workflows/docs.yml').Contains("git ls-files | grep -E '__pycache__") -and (Read-Text '.github/workflows/docs.yml').Contains('git check-ignore -q tools/__pycache__/probe.pyc'))
# находка 68: confidence каталога = маркеру таблицы (✅ verified, 🟡 check, ⚠️ varies)
$cat68 = (Read-Text 'clients.catalog.json' | ConvertFrom-Json).clients
$alias68 = @{ 'v2rayN'='v2rayn'; 'Clash Verge Rev'='clash-verge'; 'Hiddify'='hiddify'; 'FlClash'='flclash'; 'Throne (Nekoray)'='throne'; 'NekoBox'='nekobox'; 'Karing'='karing'; 'sing-box (CLI)'='singbox'; 'Xray-core (CLI)'='xray'; 'Shadowsocks-windows'='shadowsocks'; 'Mihomo Party'='mihomo-party'; 'GUI.for.Clash'='gui-for-clash'; 'v2rayA'='v2raya'; 'Trojan-Qt5'='trojan-qt5'; 'Qv2ray'='qv2ray'; 'OneXray'='onexray'; 'INCY'='incy'; 'WireGuard'='wireguard'; 'OpenVPN GUI'='openvpn-gui'; 'Tailscale'='tailscale'; 'NetBird'='netbird'; 'Mullvad VPN'='mullvad'; 'Proton VPN'='protonvpn'; 'IVPN'='ivpn'; 'SoftEther VPN Client'='softether'; 'AmneziaVPN'='amnezia'; 'Outline Client'='outline'; 'Pritunl Client'='pritunl'; "eduVPN / Let's Connect"='eduvpn'; 'Windscribe'='windscribe'; 'Eddie (AirVPN)'='eddie' }
$bad68 = @()
foreach ($line68 in ((Read-Text 'docs/VPN_CLIENT_CATALOG.md') -split "`n")) {
    if ($line68 -notmatch '^\|\s*\d+[a-z]?\s*\|') { continue }
    $cells68 = @($line68.Trim().Trim('|') -split '\|' | ForEach-Object { $_.Trim() })
    if ($cells68.Count -lt 9) { continue }
    $name68 = $cells68[1]; $mark68 = $cells68[-1]
    if (-not $alias68.ContainsKey($name68)) { continue }
    $exp68 = if ($mark68 -match '⚠️') { 'varies' } elseif ($mark68 -match '🟡') { 'check' } else { 'verified' }
    $cl68 = @($cat68 | Where-Object { $_.id -eq $alias68[$name68] })
    if ($cl68.Count -eq 0 -or $cl68[0].confidence -ne $exp68) { $bad68 += ($name68 + ':' + $cl68[0].confidence + '!=' + $exp68) }
}
Check 'находка 68: confidence каталога = маркеру таблицы' (@($bad68).Count -eq 0)
Check 'находка 68: AmneziaVPN-service в документе' ((Read-Text 'docs/VPN_CLIENT_CATALOG.md').Contains('`AmneziaVPN-service`'))
Check 'находка 68: serviceOnly в каталоге (6 матчеров, включая happd и ivpn-service)' (([regex]::Matches((Read-Text 'clients.catalog.json'), '"serviceOnly": true')).Count -eq 6 -and (Read-Text 'clients.catalog.json').Contains('"name": "happd", "serviceOnly": true') -and (Read-Text 'clients.catalog.json').Contains('"name": "ivpn-service", "serviceOnly": true'))
Check 'находка 68: нет мёртвых MaxLogBytes/StartupGraceSec' (-not (Read-Text 'AppArbiter.ps1').Contains('$MaxLogBytes') -and -not (Read-Text 'AppArbiter.ps1').Contains("Match('StartupGraceSec')") -and -not (Read-Text 'AppArbiterSetup.ps1').Contains("-contains 'StartupGraceSec'"))
Check 'находка 68: редактор пишет editor.log в DataDir' ((Read-Text 'AppArbiterConfig.ps1').Contains("Join-Path `$DataDir 'editor.log'"))
Check 'находка 68: ARCHITECTURE — мутекс трея Local' ((Read-Text 'docs/ARCHITECTURE.md').Contains('Local\AppArbiterTray_v1'))
Check 'находка 69: INSTALL.cmd экранирует апостроф в пути' ((Read-Text 'INSTALL.cmd').Contains("%HERE:'=''%") -and (Read-Text 'INSTALL.cmd').Contains("%SELF:'=''%"))
Check 'находка 69: обёртки возвращают код' ((Read-Text 'Install-AppArbiter.ps1').Contains('exit $LASTEXITCODE') -and (Read-Text 'Install-Tray.ps1').Contains('exit $LASTEXITCODE'))
# находка 22: USER_INSTRUCTIONS — фактура, UI, логи и ссылки сверяются с кодом
$ui22 = Read-Text 'USER_INSTRUCTIONS.md'
$tray22 = Read-Text 'TrayIcon.ps1'
$menuLabels22 = @([regex]::Matches($tray22, "ToolStripMenuItem\s+'([^']+)'") | ForEach-Object { $_.Groups[1].Value } | Sort-Object -Unique)
$menuMissing22 = @($menuLabels22 | Where-Object { $_.Length -gt 0 -and -not $ui22.Contains($_) })
Check 'находка 22: все пункты меню трея описаны в руководстве' (@($menuMissing22).Count -eq 0)
Check 'находка 22: вкладки редактора — Личное ПО / Рабочее ПО / Службы' ($ui22.Contains('**Личное ПО**') -and $ui22.Contains('**Рабочее ПО**') -and $ui22.Contains('**Службы**') -and -not $ui22.Contains('Галочка «наблюдать» включает'))
Check 'находка 22: onFail=block без кнопки Да' ($ui22.Contains('только кнопка OK, без «Да»') -and -not $ui22.Contains('«Да» — осознанный запуск (пишется в лог)'))
Check 'находка 22: stats.log — фактический формат' ($ui22.Contains('2026-10-15 12:34:56  Happ') -and -not $ui22.Contains('12:34:56.789'))
Check 'находка 22: оценка stats.log ≈0,95 МБ' ($ui22.Contains('0,95 МБ в год') -and -not $ui22.Contains('40 КБ в год'))
Check 'находка 22: строка запуска без v и фиксированной версии' (-not $ui22.Contains('AppArbiter v1.15.0') -and $ui22.Contains('AppArbiter <версия> started'))
Check 'находка 22: пять файлов версии' ($ui22.Contains('в пяти файлах') -and $ui22.Contains('AppArbiterShortcuts.ps1'))
Check 'находка 22: логи служб — реальные строки' ($ui22.Contains('service: Happ exited, will stop HappService in 2s') -and -not $ui22.Contains('detected as stopped') -and -not $ui22.Contains('stop skipped') -and -not $ui22.Contains('status query failed: Access denied'))
Check 'находка 22: members — id клиентов, не службы' (-not $ui22.Contains('**нет** имён служб') -and $ui22.Contains('`groups[].members` содержит **id клиентов**'))
Check 'находка 22: ручное удаление — через Uninstall, не Remove-Item' (-not $ui22.Contains('Remove-Item C:\ProgramData\AppArbiter -Recurse -Force') -and $ui22.Contains('-Action Uninstall'))
Check 'находка 22: USER без dev-ссылок' (-not $ui22.Contains('openspec/') -and -not $ui22.Contains('tools/') -and -not $ui22.Contains('macos/tests'))
Check 'находка 22: защищённые скрипты — пять' ($ui22.Contains('пять скриптов') -and $ui22.Contains('AppArbiterShortcuts.ps1'))
Check 'находка 22: каталог — пометка (не тестировался)' ((Read-Text 'docs/VPN_CLIENT_CATALOG.md').Contains('(не тестировался)') -and -not (Read-Text 'docs/VPN_CLIENT_CATALOG.md').Contains('«не проверялся»'))
Check 'находка 22: VPN_CLIENT_CATALOG без dev-пути' (-not (Read-Text 'docs/VPN_CLIENT_CATALOG.md').Contains('openspec/'))
Check 'находка 22: ARCH — stats.log без миллисекунд/40 КБ' (-not (Read-Text 'docs/ARCHITECTURE.md').Contains('12:34:56.789') -and -not (Read-Text 'docs/ARCHITECTURE.md').Contains('~40 КБ в год') -and (Read-Text 'docs/ARCHITECTURE.md').Contains('0,95 МБ в год'))
Check 'находка 22: build-dist не делает само-ссылок' ((Read-Text 'tools/build-dist.py').Contains('candidates[0].resolve() == md.resolve()'))
# находка 23: ARCHITECTURE соответствует коду текущей версии
$arch23 = Read-Text 'docs/ARCHITECTURE.md'
Check 'находка 23: ARCH без schemaVersion 1' (-not $arch23.Contains('"schemaVersion": 1') -and $arch23.Contains('"schemaVersion": 2') -and $arch23.Contains('| `schemaVersion` | int | 2 |'))
Check 'находка 23: ARCH без устаревших UI/логов' (-not $arch23.Contains('WScript.Shell.Popup') -and -not $arch23.Contains('дебаунс') -and -not $arch23.Contains('самый молодой') -and -not $arch23.Contains('macos-latest') -and -not $arch23.Contains("app 'X' detected as started"))
Check 'находка 23: ARCH — вкладки редактора актуальные' ($arch23.Contains('«Личное ПО» и «Рабочее ПО»') -and -not $arch23.Contains('Вкладки: «Программы»'))
Check 'находка 23: ARCH — редактор без WindowStyle Hidden' (-not $arch23.Contains('отдельным процессом (`Start-Process powershell -WindowStyle Hidden`)') -and $arch23.Contains('-NoProfile -STA -ExecutionPolicy Bypass'))
Check 'находка 23: ARCH — стартовая проверка убивает все личные' ($arch23.Contains('завершаются обнаруженные процессы личной группы'))
Check 'находка 23: ARCH — customClients реализовано' (-not $arch23.Contains('добавить нельзя вообще') -and -not $arch23.Contains('дизайн, не реализовано'))
Check 'находка 23: ARCH — числа проверок убраны' (-not $arch23.Contains('57 проверок') -and -not $arch23.Contains('94 проверки') -and $arch23.Contains('macos-15-intel'))
Check 'находка 23: ARCH — примеры логов фактические' ($arch23.Contains('AppArbiter <версия> started (event-driven; active: …, services: …)') -and $arch23.Contains('service: <App> exited, will stop <Service> in 2s') -and $arch23.Contains('appStartSettle=') -and -not $arch23.Contains('settle=Ns'))
Check 'находка 23: ARCH — default personal Happ/FlClash/v2rayN' ($arch23.Contains('personal = Happ, FlClash, v2rayN'))
Check 'находка 23: ARCH — статистика без .789' (-not $arch23.Contains('12:34:56.789'))
# находка 24: состав поставки, манифест, AGENTS, macOS-доки и шаблон issue
$bd24 = Read-Text 'tools/build-dist.py'
$lay24 = @([regex]::Matches(([regex]::Match($bd24, '(?s)LAYOUT\s*=\s*\[(.*?)\n\]').Groups[1].Value), '\(\s*"[^"]+"\s*,\s*"([^"]+)"\s*\)') | ForEach-Object { $_.Groups[1].Value } | Sort-Object)
$mac24 = @([regex]::Matches(([regex]::Match($bd24, '(?s)MACOS_LAYOUT\s*=\s*\[(.*?)\n\]').Groups[1].Value), '\(\s*"[^"]+"\s*,\s*"([^"]+)"\s*\)') | ForEach-Object { $_.Groups[1].Value } | Sort-Object)
$readme24 = Read-Text 'README.md'
$winLine24 = @($readme24 -split "`n" | Where-Object { $_.Contains('Состав `AppArbiter-<версия>-win.zip`') }) -join ' '
$macLine24 = @($readme24 -split "`n" | Where-Object { $_.Contains('Состав `AppArbiter-<версия>-macos.tar.gz`') }) -join ' '
$winRead24 = @([regex]::Matches($winLine24, '`([^`]+)`') | ForEach-Object { $_.Groups[1].Value } | Where-Object { $_ -notlike '*<версия>*' } | Sort-Object)
$macRead24 = @([regex]::Matches($macLine24, '`([^`]+)`') | ForEach-Object { $_.Groups[1].Value } | Where-Object { $_ -notlike '*<версия>*' } | Sort-Object)
Check 'находка 24: состав Windows в README = LAYOUT' (($winRead24 -join ',') -eq ($lay24 -join ','))
Check 'находка 24: состав macOS в README = MACOS_LAYOUT' (($macRead24 -join ',') -eq ($mac24 -join ','))
$agents24 = Read-Text 'AGENTS.md'
$rootPs24 = @(Get-ChildItem -LiteralPath $repo -Filter '*.ps1' -File | ForEach-Object { $_.Name })
$missingPs24 = @($rootPs24 | Where-Object { -not $agents24.Contains($_) })
Check 'находка 24: AGENTS перечисляет все корневые .ps1' ($missingPs24.Count -eq 0)
Check 'находка 24: CHANGELOG без заглушки' (-not (Read-Text 'CHANGELOG.md').Contains('(опишите изменение)'))
Check 'находка 24: README — вкладки редактора и без 94 проверок' ($readme24.Contains('«Личное ПО», «Рабочее ПО», «Службы»') -and -not $readme24.Contains('отдельные вкладки «Программы», «Группы»') -and -not $readme24.Contains('94 проверки'))
$macUi24 = Read-Text 'macos/USER_INSTRUCTIONS.md'
Check 'находка 24: macOS USER без команд из архива' (-not $macUi24.Contains('sh macos/tests/') -and -not $macUi24.Contains('sh tools/check-sh.sh'))
$macAg24 = Read-Text 'macos/AGENT-GUIDE.md'
Check 'находка 24: macOS AGENT-GUIDE — формат host=tcp' ($macAg24.Contains('host=tcp:corp.local:443:down') -and -not $macAg24.Contains('host=TCP'))
$bug24 = Read-Text '.github/ISSUE_TEMPLATE/bug_report.yml'
Check 'находка 24: bug_report — версия macOS через G_VERSION' ($bug24.Contains('grep G_VERSION AppArbiterGate.sh') -and -not $bug24.Contains('macos/QUICKSTART.md'))
Check 'находка 24: манифест локализуется и пути существуют в архиве' ((Read-Text 'tools/build-dist.py').Contains('def localize_manifest') -and (Read-Text 'tools/build-dist-test.py').Contains('пути манифеста Windows существуют в архиве') -and (Read-Text 'tools/build-dist-test.py').Contains('пути манифеста macOS существуют в архиве'))
# находка 66: OpenSpec витки заархивированы, спеки актуальны
$osCh35 = @(Get-ChildItem (Join-Path $repo 'openspec/changes') -Directory | Where-Object { $_.Name -ne 'archive' })
Check 'находка 66: незаархивированных витков OpenSpec нет' ($osCh35.Count -eq 0)
$macSpec35 = Read-Text 'openspec/specs/macos-gate/spec.md'
Check 'находка 66: macos-gate спека с Purpose и 15 полями' ($macSpec35.Contains('## Purpose') -and $macSpec35.Contains('15 полей') -and $macSpec35.Contains('Guard installer options'))
$cliSpec35 = Read-Text 'openspec/specs/client-configuration/spec.md'
Check 'находка 66: client-configuration — редактор, свои клиенты, группы' ($cliSpec35.Contains('### Requirement: Config editor process') -and $cliSpec35.Contains('### Requirement: Custom client definitions') -and $cliSpec35.Contains('### Requirement: Program list by group') -and $cliSpec35.Contains('«Личное ПО»'))
$geoSepc35 = Read-Text 'openspec/specs/geo-launcher/spec.md'
Check 'находка 66: geo-launcher — проверки и конструктор в спеке' ($geoSepc35.Contains('### Requirement: Host availability check') -and $geoSepc35.Contains('### Requirement: Shortcut builder') -and $geoSepc35.Contains('Unknown country plus host failure'))
Check 'находка 66: ARCH фиксирует восстановление спек' ((Read-Text 'docs/ARCHITECTURE.md').Contains('архивы восстановлены задним числом'))
Check 'находка 66: AGENTS — openspec list пуст перед тегом' ((Read-Text 'AGENTS.md').Contains('openspec list') -and (Read-Text 'AGENTS.md').Contains('release-check.py'))

Check 'инструмент repo-meta' (Test-Path (Join-Path $repo 'tools/repo-meta.py'))
Check 'CI: шаг метаданных' ((Read-Text '.github/workflows/docs.yml').Contains('repo-meta.py'))
Check 'leak-check: --history батчевый и кэширует строки' ((Read-Text 'tools/leak-check.py').Contains('["git", "cat-file", "--batch"]') -and (Read-Text 'tools/leak-check.py').Contains('_LINE_CACHE') -and (Read-Text 'tools/leak-check.py').Contains('def _word_regex'))
Check 'release.yml: сборка dist вне репозитория (RUNNER_TEMP)' ((Read-Text '.github/workflows/release.yml').Contains('--out "$RUNNER_TEMP/dist"') -and (Read-Text '.github/workflows/release.yml').Contains('ASSETS="$RUNNER_TEMP/AppArbiter-${VER}-win.zip'))

Write-Host '--- релизы ---'
$readmeSrc = Read-Text 'README.md'
Check 'README: «опубликованный релиз»' ($readmeSrc.Contains('Последний опубликованный релиз'))
Check 'README: пояснение про отставание' ($readmeSrc.Contains('ещё не публиковались'))
Check 'инструмент release-check' (Test-Path (Join-Path $repo 'tools/release-check.py'))
Check 'CI: шаг сверки релиза' ((Read-Text '.github/workflows/docs.yml').Contains('release-check.py'))
Check 'инструмент openspec-check' (Test-Path (Join-Path $repo 'tools/openspec-check.py'))
Check 'CI: строгая валидация OpenSpec' ((Read-Text '.github/workflows/docs.yml').Contains('openspec@2.4.1 validate'))
Check 'CI: локальные проверки OpenSpec' ((Read-Text '.github/workflows/docs.yml').Contains('openspec-check.py'))
Check 'CI: самотест openspec-check' ((Read-Text '.github/workflows/docs.yml').Contains('openspec-check.py --self-test'))
Check 'release-check: незаархивированные витки' ((Read-Text 'tools/release-check.py').Contains('pendingChanges'))
Check 'release.yml: гейт пустых витков OpenSpec' ((Read-Text '.github/workflows/release.yml').Contains('release-check.py --fail-on-pending'))
Check 'openspec-check: пересечение витков' ((Read-Text 'tools/openspec-check.py').Contains('несколько незаархивированных витков'))
Check 'openspec-check: ссылки на файлы' ((Read-Text 'tools/openspec-check.py').Contains('не найден в репозитории'))
Check 'openspec-check: маркеры решений' ((Read-Text 'tools/openspec-check.py').Contains('маркер нерешённого решения'))
Check 'конструктор: личный VPN помечается guard' ((Read-Text 'AppArbiterShortcuts.ps1').Contains('$Entry.guard'))
Check 'пример хоста: подсказка Конструктора и руководство — mob22.example.com' ((Read-Text 'AppArbiterShortcuts.ps1').Contains('Например: mob22.example.com или https://mob22.example.com/health') -and (Read-Text 'USER_INSTRUCTIONS.md').Contains('mob22.example.com') -and -not (Read-Text 'USER_INSTRUCTIONS.md').Contains('host22.example.com'))
Check 'руководства: личный ярлык — из списка поддерживаемых личных VPN (например, Happ)' ((Read-Text 'USER_INSTRUCTIONS.md').Contains('списка поддерживаемых') -and (Read-Text 'USER_INSTRUCTIONS.md').Contains('например, Happ') -and (Read-Text 'docs/QUICKSTART.md').Contains('поддерживаемых личных VPN') -and -not (Read-Text 'USER_INSTRUCTIONS.md').Contains('Happ или INCY') -and -not (Read-Text 'docs/QUICKSTART.md').Contains('Happ или INCY'))
Check 'macOS руководство: без хоста ярлык личного VPN не создаётся' ((Read-Text 'macos/USER_INSTRUCTIONS.md').Contains('а рабочий хост не указан (три пустых ввода)') -and -not (Read-Text 'macos/USER_INSTRUCTIONS.md').Contains('или не указать хост'))
Check 'руководство: таймаут сторожа — 3 с (как New-GuardCheck)' ((Read-Text 'USER_INSTRUCTIONS.md').Contains('таймаут проверки — 3 с'))
Check 'удаление снимает ярлык конструктора' ((Read-Text 'AppArbiterSetup.ps1').Contains('Конструктор ярлыков.lnk'))
Check 'трей: пункт конструктора привязан к Gate' ((Read-Text 'TrayIcon.ps1').Contains('ScriptDir ''launchers'''))
Check 'лог установщика пишется' ((Read-Text 'AppArbiterSetup.ps1').Contains('Write-InstallLog'))
Check 'лог установщика описан' ((Read-Text 'USER_INSTRUCTIONS.md').Contains('install.log'))
Check 'каталог: CLI-ядра помечены noLauncher' ((Read-Text 'clients.catalog.json').Contains('noLauncher'))

Write-Host '--- машинный манифест ---'
$manPath = Join-Path $repo 'docs/agent-manifest.json'
Check 'манифест: файл есть' ($(Test-Path -LiteralPath $manPath))
$man = $null
try { $man = Get-Content -LiteralPath $manPath -Raw -Encoding UTF8 | ConvertFrom-Json } catch { $man = $null }
Check 'манифест: JSON разбирается' ($null -ne $man)
if ($man) {
    Check 'манифест: schemaVersion 1' ($man.schemaVersion -eq 1)
    Check 'манифест: имя AppArbiter' ($man.name -eq 'AppArbiter')
    Check 'манифест: ссылка на последнюю версию' ($man.links.latest -eq $LATEST)
    Check 'манифест: почта' ($man.links.email -eq $EMAIL)
    Check 'манифест: windows.statusJson' ($man.platforms.windows.actions.statusJson -match 'Status -Json')
    Check 'манифест: windows.validate' ($man.platforms.windows.actions.validate -match 'Action Validate')
    Check 'манифест: отсутствие launchers.json не ошибка для «только Watch»' ((@($man.verification.windows) -join ' ').Contains('отсутствие launchers.json при установке только Watch — не ошибка'))
    Check 'манифест: shortcutsValidate команда' ($man.platforms.windows.shortcutsValidate.command -match 'AppArbiterShortcuts\.ps1 -Validate')
    Check 'манифест: shortcutsValidate коды 0/1' (($man.platforms.windows.shortcutsValidate.exitCodes.'0' -match 'ошибок нет') -and ($man.platforms.windows.shortcutsValidate.exitCodes.'1' -match 'ошибки'))
    Check 'манифест: конструктор -Validate в verification' ((@($man.verification.windows) -join ' ').Contains('AppArbiterShortcuts.ps1 -Validate'))
    Check 'находка 43: манифест — Update на чистой машине' ((@($man.verification.windows) -join ' ').Contains('Update на чистой машине') -or ($man.verification.windows -join ' ').Contains('Update на чистой машине'))
    Check 'манифест: macos guard' ($man.platforms.macos.actions.installPersonalVpnGuard -match '--guard-host')
    Check 'манифест: коды выхода описаны' ($null -ne $man.platforms.windows.exitCodes.'1')
    Check 'манифест: unknown заполнен' (@($man.unknown).Count -gt 0)
    foreach ($key in @('agent', 'user', 'quickstartWindows', 'quickstartMacos', 'architecture')) {
        $rel = $man.docs.$key
        Check "манифест: $key существует ($rel)" (Test-Path -LiteralPath (Join-Path $repo $rel))
    }
}

$guide2 = Read-Text 'docs/AGENT-GUIDE.md'
Check 'guide: Status -Json'   ($guide2.Contains('-Action Status -Json'))
Check 'guide: Action Validate' ($guide2.Contains('-Action Validate'))
Check 'guide: конструктор -Validate' ($guide2.Contains('AppArbiterShortcuts.ps1 -Validate'))
Check 'находка 17: конструктор имеет Test-LaunchersIssues' ((Read-Text 'AppArbiterShortcuts.ps1').Contains('function Test-LaunchersIssues'))
Check 'guide: отсутствие launchers.json не ошибка' ($guide2.Contains('launchers.present = false') -and $guide2.Contains('установка «только Watch»'))
Check 'guide: Update -Silent восстанавливает трей' ($guide2.Contains('Тихий `-Action Update -Silent` восстанавливает ранее запущенный трей'))
Check 'guide: манифест'       ($guide2.Contains('agent-manifest.json'))
Check 'guide: метка UNKNOWN'  ($guide2.Contains('UNKNOWN:'))

Write-Host '--- фидбек 16.12.2026: UI, документация, happd ---'
$setup70 = Read-Text 'AppArbiterSetup.ps1'
Check 'фидбек: легенда согласия служб не обрезается' ($setup70.Contains('$legend.Size = New-Object System.Drawing.Size(496, 36)') -and $setup70.Contains('ClientSize = New-Object System.Drawing.Size(520, 372)'))
Check 'фидбек: установщик копирует QUICKSTART/LICENSE/docs' ($setup70.Contains('function Copy-Documentation') -and $setup70.Contains("foreach (`$name in @('QUICKSTART.md', 'LICENSE'))") -and ([regex]::Matches($setup70, 'Copy-Documentation')).Count -ge 3)
Check 'фидбек: трей — Открыть папку программы и QUICKSTART.md' ($tray.Contains("ToolStripMenuItem 'Открыть папку программы'") -and $tray.Contains("ToolStripMenuItem 'Открыть QUICKSTART.md'"))
Check 'фидбек: меню QUICKSTART над О программе' ($tray.IndexOf('$itemQuickstart.add_Click') -ge 0 -and $tray.IndexOf('$itemQuickstart.add_Click') -lt $tray.IndexOf('$itemAbout = New-Object'))
Check 'фидбек: статус с заголовками и группами' ($tray.Contains('function Format-StatusProcesses') -and $tray.Contains("'Рабочее ПО'") -and $tray.Contains("'Личное ПО'") -and $tray.Contains('Group = $grp'))
Check 'фидбек: About — автор и MIT' ($tray.Contains('Автор: Emvylton') -and $tray.Contains('Лицензия: MIT'))
$ctor70 = Read-Text 'AppArbiterShortcuts.ps1'
Check 'фидбек: карточка начинается с типа программы (блок другого типа скрыт)' ($ctor70.Contains('$blkCountry.Visible = $isWork') -and $ctor70.Contains('$blkHost.Visible = (-not $isWork)'))
$qs70 = Read-Text 'docs/QUICKSTART.md'
Check 'фидбек: QUICKSTART — документация в папке программы' ($qs70.Contains('## 3.1. Документация в папке программы') -and $qs70.Contains('подпапка `docs\`'))
$ui70 = Read-Text 'USER_INSTRUCTIONS.md'
Check 'фидбек: руководство — меню, статус, автор/MIT' ($ui70.Contains('Открыть папку программы') -and $ui70.Contains('Открыть QUICKSTART.md') -and $ui70.Contains('«Рабочее ПО»') -and $ui70.Contains('лицензия MIT') -and $ui70.Contains('«Личное ПО»'))
Check 'фидбек: happd serviceOnly и fallback' ((Read-Text 'clients.catalog.json').Contains('"name": "happd", "serviceOnly": true') -and $tray.Contains('-and $m.serviceOnly') -and (Read-Text 'docs/ARCHITECTURE.md').Contains('happd` в каталоге помечен `serviceOnly: true'))
Check 'фидбек: ARCH — новые пункты, статус, docs' ((Read-Text 'docs/ARCHITECTURE.md').Contains('Открыть папку программы') -and (Read-Text 'docs/ARCHITECTURE.md').Contains('Copy-Documentation') -and (Read-Text 'docs/ARCHITECTURE.md').Contains('Format-StatusProcesses'))
Check 'фидбек: AGENT-GUIDE и каталог обновлены' ((Read-Text 'docs/AGENT-GUIDE.md').Contains('«Рабочее ПО»') -and (Read-Text 'docs/VPN_CLIENT_CATALOG.md').Contains('Happ `happd`'))

Write-Host '--- 1.20.86: процессы служб (Session 0) не убиваются ---'
$mon86 = Read-Text 'AppArbiter.ps1'
Check '1.20.86: IsServiceSession проверяет SessionId == 0' ($mon86.Contains('private static bool IsServiceSession(int pid)') -and $mon86.Contains('return p.SessionId == 0;'))
Check '1.20.86: NoteServiceProcess — лог один раз на имя' ($mon86.Contains('private static void NoteServiceProcess(string name, int pid)') -and $mon86.Contains("_serviceSkipLogged.Add(name)") -and $mon86.Contains("service-process: пропуск '"))
Check '1.20.86: guard в OnProcessStart/HandlePersonal/KillNewcomer/KillAndWarn/KillFirstAmbiguous/CheckInitialState' (([regex]::Matches($mon86, 'if \(IsServiceSession\(pid\)\)')).Count -ge 6)
Check '1.20.86: PersonalRunning/WorkRunning/IsRunning игнорируют Session 0' ($mon86.Contains('if (IsServiceSession(p)) continue;') -and $mon86.Contains('if (IsServiceSession(pid)) continue;') -and $mon86.Contains('if (!IsServiceSession(pid)) return true;'))
Check '1.20.86: ivpn-service в каталоге serviceOnly' ((Read-Text 'clients.catalog.json').Contains('"name": "ivpn-service", "serviceOnly": true'))
Check '1.20.86: документация про Session 0 guard' ((Read-Text 'docs/ARCHITECTURE.md').Contains('Процессы служб (Session 0) не убиваются') -and (Read-Text 'docs/VPN_CLIENT_CATALOG.md').Contains('IVPN `ivpn-service`') -and (Read-Text 'USER_INSTRUCTIONS.md').Contains('service-process: пропуск'))

Write-Host '--- окно отчёта: кнопка «Запустить» и обратный отсчёт ---'
$arch90 = Read-Text 'docs/ARCHITECTURE.md'
Check 'ARCHITECTURE: кнопка «Запустить» и Format-ReportCountdown в §12.4' ($arch90.Contains('Format-ReportCountdown') -and $arch90.Contains('кнопкой «Запустить»') -and $arch90.Contains('обратным'))
Check 'USER_INSTRUCTIONS: кнопка «Запустить» и обратный отсчёт' ((Read-Text 'USER_INSTRUCTIONS.md').Contains('в нём есть кнопка «Запустить»') -and (Read-Text 'USER_INSTRUCTIONS.md').Contains('обратный отсчёт'))
Check 'macOS USER_INSTRUCTIONS: кнопка «Запустить»' ((Read-Text 'macos/USER_INSTRUCTIONS.md').Contains('есть кнопка «Запустить»'))
Check 'TESTING-macOS: кнопка «Запустить»' ((Read-Text 'docs/TESTING-macOS.md').Contains('и кнопка «Запустить»'))
Check 'AGENT-GUIDE: onSuccess launch с кнопкой и отсчётом' ((Read-Text 'docs/AGENT-GUIDE.md').Contains('с кнопкой «Запустить» и обратным'))
Check 'macOS AGENT-GUIDE: кнопка «Запустить»' ((Read-Text 'macos/AGENT-GUIDE.md').Contains('имеет кнопку «Запустить»'))

Write-Host '--- поставка ---'
$dist = Read-Text 'tools/build-dist.py'
Check 'в архив входит AGENT-GUIDE'   ($dist.Contains('docs/AGENT-GUIDE.md'))
Check 'в архив входит agent-manifest' ($dist.Contains('docs/agent-manifest.json'))
Check 'в macOS-архив входит USER_INSTRUCTIONS' ($dist.Contains('macos/USER_INSTRUCTIONS.md'))
Check 'в архив входит ARCHITECTURE' ($dist.Contains('docs/ARCHITECTURE.md'))

Write-Host ''
Write-Host '--- 1.20.92: окно старта и балуны трея ---'
$arb92 = Read-Text 'AppArbiter.ps1'
$ui92  = Read-Text 'USER_INSTRUCTIONS.md'
$arch92 = Read-Text 'docs/ARCHITECTURE.md'
Check '1.20.92: AppArbiter — окно старта 60 с и OldestStartUtc' ($arb92.Contains('private const int _startupWindowSec = 60;') -and $arb92.Contains('private static DateTime? OldestStartUtc(string appName)') -and -not $arb92.Contains('PendingStart = running'))
Check '1.20.92: TrayIcon — события svc и monitor' ($tray.Contains("Kind = 'svc'") -and $tray.Contains("Kind = 'monitor'") -and $tray.Contains('Монитор запущен ($($ev.Text))'))
Check '1.20.92: USER_INSTRUCTIONS — окно старта в описании grace' ($ui92.Contains('стартовал менее чем за 60 секунд до старта монитора (окно старта)'))
Check '1.20.92: USER_INSTRUCTIONS — устранение неполадок: сеть падает при рестарте' ($ui92.Contains('**При рестарте монитора сеть падает совсем') -and $ui92.Contains('**При рестарте монитора мигает Wi-Fi (2–5 секунд, потом возвращается).**'))
Check '1.20.92: USER_INSTRUCTIONS — балуны трея после запуска/рестарта' ($ui92.Contains('балун «Монитор запущен (<версия>)», операции'))
Check '1.20.92: ARCHITECTURE — окно старта в §3 и §10' ($arch92.Contains('- **Окно старта (1.20.92)**') -and $arch92.Contains('| **Окно старта 60 с (1.20.92)** |'))
Check '1.20.92: ARCHITECTURE — регрессия §11.5 и балуны §4.4' ($arch92.Contains('1.20.92, рестарт при давно работающем клиенте') -and $arch92.Contains('балун «Монитор запущен (<версия>)» под заголовком приложения'))
Check '1.20.92: AGENT-GUIDE — судьба правила в service rule' ((Read-Text 'docs/AGENT-GUIDE.md').Contains('observe only, service untouched') -and (Read-Text 'docs/AGENT-GUIDE.md').Contains('service: <служба> started|stopped'))
Check '1.20.92: manifest — критерий проверки окна старта' ((Read-Text 'docs/agent-manifest.json').Contains('observe only, service untouched'))

Write-Host ''
Write-Host '--- 1.20.96: антивирус и умолчание шага ярлыков ---'
$ui96 = Read-Text 'USER_INSTRUCTIONS.md'
$qs96 = Read-Text 'docs/QUICKSTART.md'
Check '1.20.96: USER_INSTRUCTIONS — раздел про антивирус и ложное срабатывание' ($ui96.Contains('Антивирус может ругаться') -and $ui96.Contains('ложное срабатывание') -and $ui96.Contains('Компонент **Watch**') -and $ui96.Contains('доверия автору') -and $ui96.Contains('с помощью ИИ'))
Check '1.20.96: QUICKSTART — врезка про антивирус и доверие' ($qs96.Contains('Антивирус и доверие') -and $qs96.Contains('ложное срабатывание') -and $qs96.Contains('доверия автору') -and $qs96.Contains('с помощью ИИ'))
Check '1.20.96: USER_INSTRUCTIONS — шаг ярлыков по умолчанию отмечает все программы' ($ui96.Contains('по умолчанию отмечены все найденные программы') -and -not $ui96.Contains('по умолчанию ничего не выбрано'))
$arch96 = Read-Text 'docs/ARCHITECTURE.md'
Check '1.20.96: ARCHITECTURE §11 — умолчание шага ярлыков и консольный fallback' ($arch96.Contains('Шаг 3: все найденные программы отмечены по умолчанию') -and $arch96.Contains('консольный fallback'))

Write-Host ''
Write-Host ("итог: {0}/{1}" -f $script:pass, ($script:pass + $script:fail))
if ($script:fail -gt 0) { exit 1 }
exit 0