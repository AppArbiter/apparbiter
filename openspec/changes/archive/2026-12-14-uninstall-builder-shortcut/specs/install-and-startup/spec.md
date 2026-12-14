## ADDED Requirements

### Requirement: Uninstall removes the shortcut builder link

Удаление SHALL снимать ярлык «Конструктор ярлыков» с рабочего стола и из меню Пуск вместе с остальными ярлыками AppArbiter.

#### Scenario: Builder link was created by the installer

- **WHEN** пользователь удаляет AppArbiter, а установщик создавал ярлык «Конструктор ярлыков»
- **THEN** ярлык удалён с рабочего стола и из меню Пуск; пустая папка меню Пуск удалена
