## ADDED Requirements

### Requirement: Country value normalization

Лаунчер SHALL нормализовать значение страны к ISO 3166-1 alpha-2: две латинские буквы → верхний регистр; полное английское имя из встроенной таблицы (одинаковой на Windows и macOS) → ISO-код; нераспознанное значение SHALL трактоваться как «нет ответа», а не страна.

#### Scenario: Full country names

- **WHEN** `ipapi` вернул `Poland`, `Germany`, `United States`, `Russian Federation`
- **THEN** нормализуется в `PL`, `DE`, `US`, `RU`; пробелы по краям и двойные пробелы внутри срезаются/схлопываются

#### Scenario: ISO codes and lowercase

- **WHEN** сервис вернул `de` или `RU`
- **THEN** результат `DE` или `RU` (две буквы — это всегда ISO-код)

#### Scenario: Garbage is not a country

- **WHEN** в ответе тело HTTP-ошибки (`{"status":429,…}`), HTML или текст (`Rate limit exceeded`), либо слово не из таблицы (`Somewhere`)
- **THEN** нормализованное значение пустое → сервис считается «нет ответа»; три таких ответа дают `noanswer`, а не `mixed`

#### Scenario: All non-RU by name

- **WHEN** `cf=DE`, `ipapi=Germany`, `ipinfo=DE`
- **THEN** вердикт `DE` (не `mixed`); при `allow RU` и `onFail=block` запуск блокируется

#### Scenario: country_code preferred

- **WHEN** JSON-ответ содержит и `country_code`, и `country`
- **THEN** используется `country_code`, если он не пуст

### Requirement: Geo probe treats HTTP errors as no answer

Запрос к гео-сервису SHALL выполняться curl с `-f`: HTTP-статус ≥ 400 — ошибка запроса, тело ответа ошибки SHALL NOT разбираться как страна и SHALL считаться «нет ответа».

#### Scenario: Rate limit 429

- **WHEN** `ipinfo.io/country` отвечает 429 с JSON-телом
- **THEN** curl завершается с ошибкой (`-f`), сервис пишется как `none`, тело JSON в лог и в вердикт не попадает

#### Scenario: Transport flags

- **WHEN** выполняется гео-проба
- **THEN** curl вызывается с `-q` (не читать `.curlrc`), `-4` (IPv4), `-s -S`, `-f`, `--noproxy '*' --max-time <секунды>` — и на Windows, и на macOS

#### Scenario: Success unchanged

- **WHEN** сервис ответил 200
- **THEN** тело разбирается как раньше (`trace`: `loc=`/`ip=`; `json`: `country_code`/`country`, `ip`; `text`: код или имя)
