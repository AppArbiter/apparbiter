# Tasks

- [x] 1.1 `Start-StepNotice`: `ControlBox = $false`, `$script:StepPump`; `Stop-StepNotice` сбрасывает
- [x] 1.2 `Get-ExeIndex`: `param($Pump = $null)`, fallback на `$script:StepPump`, вызов каждые 50 папок
- [x] 1.3 `tools/exe-index-test.ps1`: 34 → 42 (pump на 60 папках, StepPump, статические проверки)
- [x] 1.4 OpenSpec ADDED «Step notice pumps messages during index scan»
- [ ] 1.5 Живая проверка на Windows: чистый профиль без кэша → карточка не «Не отвечает», двигается, крестика нет
