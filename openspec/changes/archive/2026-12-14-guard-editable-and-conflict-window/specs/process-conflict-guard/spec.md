## MODIFIED Requirements

### Requirement: Kill the newcomer

Монитор SHALL, если стартующий процесс принадлежит одной группе, а процесс противоположной группы уже запущен, завершить новичка через `taskkill /F /T /PID` (дерево процессов), записать `monitor.log` и `stats.log` и показать `MessageBox` в отдельном STA-потоке. Серия убийств одного конфликта SHALL показываться одним окном со списком жертв: жертвы копятся ~0,7 с, пока окно открыто, новых окон нет; повторные события по тому же PID окно не дублируют.

#### Scenario: Conflict kill

- **WHEN** `ngateclient` работает и стартует `Happ`
- **THEN** `Happ` убивается через `taskkill /F /T`, пишется строка `conflict:`, в `stats.log` добавляется строка, показывается предупреждение

#### Scenario: Work newcomer is the victim

- **WHEN** `Happ` работает и стартует `ngateclient` (или другая программа рабочей группы)
- **THEN** убивается `ngateclient` через `taskkill /F /T`, в лог пишется `conflict: victim='ngateclient' (pid=…) [newcomer]`, в `stats.log` добавляется строка, показывается предупреждение; `Happ` продолжает работу

#### Scenario: Burst of victims in one window

- **WHEN** в течение долей секунды убиты `Happ`, `happd` и `xray`
- **THEN** показывается одно окно «Закрыто: Happ, happd, xray» (в `stats.log` — три строки), а не три отдельных окна

#### Scenario: While the window is open

- **WHEN** окно конфликта ещё на экране, а Watch убивает ещё один процесс
- **THEN** новое окно не открывается; накопленные жертвы показываются следующим окном после закрытия текущего

#### Scenario: MessageBox debounce

- **WHEN** по одному и тому же PID приходят повторные события конфликта, пока предупреждение по нему ещё обрабатывается
- **THEN** окно не дублируется: дедупликация по PID и по активному окну

#### Scenario: Kill without admin rights

- **WHEN** монитор запущен без прав администратора и происходит конфликт
- **THEN** `taskkill` возвращает `exit=5` (Access denied), это пишется в лог, процесс не убит
