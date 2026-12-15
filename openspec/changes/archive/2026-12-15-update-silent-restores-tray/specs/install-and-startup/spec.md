## MODIFIED Requirements

### Requirement: Update

Установщик SHALL поддерживать обновление повторным запуском `Install-AppArbiter.ps1` (от админа). При обновлении с компонентом Watch установщик SHALL запоминать, был ли запущен трей (`*TrayIcon.ps1*`), останавливать его и после обновления SHALL запускать трей, если он был запущен, даже при `-Silent`; без `-Silent` трей SHALL запускаться как прежде.

#### Scenario: Update

- **WHEN** установщик запущен повторно
- **THEN** монитор и задача обновлены

#### Scenario: Silent update restores running tray

- **WHEN** трей `TrayIcon.ps1` запущен, выполняется `-Action Update -Silent`
- **THEN** трей остановлен на время обновления и снова запущен после него

#### Scenario: Silent update without tray

- **WHEN** трей не запущен, выполняется `-Action Update -Silent`
- **THEN** трей не запускается
