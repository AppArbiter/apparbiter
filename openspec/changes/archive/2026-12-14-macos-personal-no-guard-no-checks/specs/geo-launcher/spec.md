## ADDED Requirements

### Requirement: Personal VPN without guard has no checks

Установщик macOS SHALL создавать обёртку личного VPN, для которой сторож не выбран (пользователь отказался или хост не указан), без проверок: `country.enabled = false` и `host.enabled = false`. Личный VPN меняет страну выхода, поэтому проверка RU и `onFail = block` не должны ему назначаться.

#### Scenario: User declines guard

- **WHEN** пользователь отвечает «нет» на вопрос сторожа для Happ или INCY
- **THEN** запись в `launchers.conf` — `…|0|allow|RU|0|tcp||443||up|3|block` (страна и хост выключены), обёртка запускает программу после обычного отчёта

#### Scenario: Guard selected

- **WHEN** сторож выбран (ответ «да» с хостом или ключи `--guard-host`)
- **THEN** `country.enabled = false`, `host.enabled = true`, `host.expect = down`, `onFail = block`
