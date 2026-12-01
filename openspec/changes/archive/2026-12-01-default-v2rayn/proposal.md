## Why

v2rayN — популярный OSS VPN-клиент (№1 в каталоге), но не входил в дефолтный отслеживаемый набор личного VPN. Пользователь хочет, чтобы он был отмечен по умолчанию при установке.

## What Changes

- Дефолтный personal-набор (`$DefaultPersonalActive`) дополняется `v2rayn`: преднажатые флажки шага 1, тихий `-Clients default`, fallback монитора/трея.
- Из `docs/QUICKSTART.md` убрано упоминание тихого режима.
- Версия 1.6.

## Impact

- Affected specs: process-conflict-guard (Default group membership).
- Affected code: AppArbiterSetup.ps1, AppArbiter.ps1, TrayIcon.ps1, docs/QUICKSTART.md.
