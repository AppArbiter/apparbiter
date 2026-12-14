## ADDED Requirements

### Requirement: Host probes bypass .curlrc and proxy

Проверки хоста и гео-пробы SHALL идти мимо пользовательских настроек прокси: `curl` SHALL вызываться с `-q` (первым аргументом — не читать `.curlrc`) и `--noproxy '*'`; Windows `HttpWebRequest` — с `Proxy = $null`; fallback гео-пробы без curl SHALL выполняться при снятом `DefaultWebProxy` с восстановлением после запроса.

#### Scenario: macOS HTTP host probe flags

- **WHEN** `gate_host_probe http` вызывает curl
- **THEN** первым аргументом передан `-q`, присутствуют `--noproxy '*'`, `-L`, `--max-redirs 5`, `-4`

#### Scenario: Windows HttpWebRequest without proxy

- **WHEN** `Test-HttpHost` создаёт запрос
- **THEN** у запроса `Proxy = $null` (системный прокси не подменяет результат)

#### Scenario: Geo fallback without curl

- **WHEN** `curl.exe` недоступен и гео-проба идёт через `Invoke-RestMethod`
- **THEN** на время запроса `DefaultWebProxy` снят, после запроса восстанавливается

### Requirement: Uniform host probe timeout default

Таймаут проверки хоста по умолчанию SHALL быть единым — 3 секунды: в лаунчере, установщике (`New-GuardCheck` и обычные ярлыки) и карточке конструктора. Карточка SHALL сохранять `timeoutSec` существующей записи, а не переписывать его.

#### Scenario: Installer guard default

- **WHEN** установщик создаёт сторож через `New-GuardCheck`
- **THEN** `host.timeoutSec = 3`

#### Scenario: Card keeps entry timeout

- **WHEN** карточка сохраняет существующую запись с `timeoutSec = 2` или `4`
- **THEN** значение записи сохраняется; для новой записи — 3
