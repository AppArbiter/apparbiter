# Почему

Находка 46 аудита (средняя). Подсказка карточки требует имена без `.exe`, но ни карточка,
ни `Set-Program`, ни валидатор не нормализовали ввод. Монитор сравнивает имя процесса уже
без расширения (`GetBaseName`), поэтому сохранённое `happ.exe` не совпало бы никогда —
программа молча не наблюдается (типичный случай — имя скопировано из диспетчера задач).

# Что меняется

- `Normalize-ProcessName` (`Trim`, срез завершающего `.exe` без учёта регистра) и
  `Get-NormalizedProcesses` (плюс дедупликация без учёта регистра).
- `Set-Program`, `Test-ProgramConflict`, разбор поля карточки в «Найти службы» и «OK»
  используют `Get-NormalizedProcesses`; у `$tProc` — `add_Leave` с нормализацией поля.
- `Test-ConfigIssues`: предупреждение об именах с `.exe` в `customClients[].match` и
  `clientOverrides.<id>.match`.
- USER_INSTRUCTIONS (§валидатор/имена процессов), ARCHITECTURE §6.3.

# Тесты

`tools/config-editor-test.ps1` 216 → 232: нормализация (Happ.EXE, ' foo.exe ', '.exe',
my.exe.tool); `Set-Program` с `.exe` и пробелами → `match` = `foo,happ`;
`Test-ProgramConflict` с `xray.exe`; валидатор — предупреждения про `.exe` в override и
customClients, чистые имена — без предупреждений; статика карточки (`add_Leave`, оба
места разбора) и `Set-Program`.
