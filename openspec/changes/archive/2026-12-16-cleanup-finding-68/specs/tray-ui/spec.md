## MODIFIED Requirements

### Requirement: Tray single instance

Трей SHALL удерживать локальный мутекс `Local\AppArbiterTray_v1` для единственного экземпляра трея в сеансе пользователя; мутекс монитора остаётся `Global\AppArbiterMonitor_v1` (для определения статуса без прав администратора).

#### Scenario: Second tray

- **WHEN** стартует второй экземпляр трея в том же сеансе пользователя
- **THEN** он завершается (мутекс `Local\AppArbiterTray_v1` уже удерживается)

#### Scenario: Fast user switch

- **WHEN** второй пользователь входит в систему при работающем трее первого
- **THEN** трей второго запускается со своим локальным мутексом и не выходит молча
