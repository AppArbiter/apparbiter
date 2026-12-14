# Почему

1. `Normalize-Country` (Windows) и `gate_normalize` (macOS) знали только
   `russia | russian federation`; `api.ipapi.is` отдаёт полное имя (`"country":"Poland"`),
   поэтому любая не-RU страна превращалась в псевдо-код (`POLAND`) и вердикт
   становился `mixed` → вопрос вместо `onFail=block`. «Все не-RU → блокировка»
   не работала никогда.
2. curl запускался без `-f`: тело HTTP-ошибки (429/5xx) считалось ответом.
   `ipinfo.io/country` отдаёт 429 с JSON — этот JSON уходил в «страну» и давал
   `mixed` даже в России; в `launcher.log` попадал JSON на 200+ символов.

# Что меняется

- Нормализация: 2 латинские буквы → ISO-код в верхнем регистре; полное имя → ISO по
  встроенной таблице (~335 имён ISO 3166-1 + варианты, одинаковая в обоих скриптах);
  всё нераспознанное (JSON ошибки, HTML, текст) → пусто = «нет ответа», не страна.
- JSON-ответ: предпочитать `country_code` полю `country`.
- curl в гео-пробе: `-q -4 -s -S -f --noproxy '*' --max-time 2` (Windows и macOS).
- Спека `geo-launcher`: новые требования о нормализации значений и обработке
  HTTP-ошибок; доки DOCS/ARCHITECTURE §12.3, USER_INSTRUCTIONS.

# Риски

- Таблица имён дублируется в `Start-WorkApp.ps1` и `macos/AppArbiterGate.sh`
  (единый источник — комментарий «ISO 3166-1»); тесты обеих платформ проверяют
  одинаковые пары (Poland/Germany/United States/Russian Federation).
- Однословные имена (`Georgia` — страна, не штат; `Chad` и т.п.) — обычное поведение GeoIP.
