## ADDED Requirements

### Requirement: Installer merge respects check type chosen

Слияние `check` при переустановке (`Get-MergedLauncherCheck`) SHALL учитывать тип проверки, выбранный на шаге установки: сторож → обычный собирает обычный check (страна RU, хост выключен) и наследует только `onFail`; обычный/новая запись → сторож берёт guard-check (`New-GuardCheck`) с прежним `onFail`; сторож → сторож дополнительно наследует `country` и `host.timeoutSec`; обычный → обычный сохраняет прежний check целиком. Прежний сторож — `guard: true` или `host.enabled` с `expect = down`.

#### Scenario: Guard reinstalled as ordinary shortcut

- **WHEN** прежняя запись — сторож (`host.enabled`, `expect=down`, `onFail='warn'`), переустановка без галочки личного VPN
- **THEN** у новой записи `check.country.enabled=true`, `check.host.enabled=false`, `onFail='warn'`, признака `guard` нет

#### Scenario: Ordinary reinstalled as guard

- **WHEN** прежняя обычная запись (`onFail='warn'`, `country.code='DE'`) и выбран сторож
- **THEN** guard-check из выбора (`host.expect=down`), `onFail='warn'`; страна — как у сторожа (выключена)

#### Scenario: Ordinary stays ordinary

- **WHEN** обычный ярлык переустанавливается обычным
- **THEN** прежний check сохранён целиком (`onFail`, `country`, `timeoutSec`)

#### Scenario: Guard to guard keeps edits

- **WHEN** оба раза сторож, у прежнего `country` включена/`DE` и `timeoutSec=7`
- **THEN** новый guard-check наследует `country` и `timeoutSec=7`, `onFail` прежний

#### Scenario: Legacy guard record without flag

- **WHEN** прежняя запись без `guard: true`, но с `host.enabled` и `expect=down`
- **THEN** она считается сторожем при слиянии
