## ADDED Requirements

### Requirement: Startup observation window

Монитор SHALL при своём старте планировать отложенный запуск службы (`PendingStart`) только для клиента, запущенного не ранее чем за 60 с до старта монитора (по самому раннему из его процессов, кроме процессов служб); клиента, работающего дольше, SHALL только наблюдать — его служба запускается лишь на переходе «запустилось». Недоступное время старта процесса SHALL считаться «запущен недавно». Судьба правила SHALL писаться в строку `service rule:`.

#### Scenario: Client already running at monitor start

- **WHEN** монитор перезапускается, `ngateclient` работает дольше 60 с, `ngatetunservice` остановлена самим клиентом (VPN отключён)
- **THEN** после grace служба не запускается и Wi-Fi не мигает; в `monitor.log` строка `service rule: ngateclient -> ngatetunservice (initially running, up <N>s — observe only, service untouched)`

#### Scenario: Client started just before monitor

- **WHEN** монитор стартует, `ngateclient` запущен за 5 с до этого
- **THEN** после grace `ngatetunservice` запускается при необходимости, как при переходе «запустилось»; строка `service rule: ngateclient -> ngatetunservice (initially running, up 5s — service start pending after grace)`

#### Scenario: Client start time unreadable

- **WHEN** время старта процесса клиента недоступно (`StartTime` бросает исключение)
- **THEN** правило ведёт себя как до 1.20.92: после grace служба запускается при необходимости; строка `service rule: ngateclient -> ngatetunservice (initially running, start time unknown — service start pending after grace)`
