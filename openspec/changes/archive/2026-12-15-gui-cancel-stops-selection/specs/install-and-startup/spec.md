## ADDED Requirements

### Requirement: GUI cancel stops selection

Отмена (`Cancel`/Esc/крестик) в GUI-окнах выбора состава и клиентов SHALL бросать управляемую отмену с сообщением «Установка отменена.» и кодом выхода 0, SHALL NOT запускать консольный `Read-Host` и SHALL NOT вносить изменения. `$null` от GUI-функции SHALL означать только недоступность WinForms и SHALL переключать на консольный выбор.

#### Scenario: Cancel component selection

- **WHEN** пользователь нажимает «Отмена» в окне выбора состава
- **THEN** установка отменяется сообщением «Установка отменена.» с кодом выхода 0, `Read-Host` не вызывается, изменения не вносятся

#### Scenario: Cancel client selection

- **WHEN** пользователь нажимает «Отмена» в окне выбора VPN-клиентов или рабочей группы
- **THEN** действие отменяется сообщением «Установка отменена.», `Read-Host` не вызывается

#### Scenario: WinForms unavailable falls back to console

- **WHEN** GUI-функция вернула `$null` (WinForms не загрузился)
- **THEN** установщик предупреждает «GUI недоступен» и переключается на консольный выбор
