# Почему

Находка 15 аудита: HTTP-проверка хоста на macOS (`curl` без `-L`, успех только при
`200`) не шла по редиректам — корпоративный health-URL, отвечающий `302 → 200`, давал
`down`. Windows (`HttpWebRequest.AllowAutoRedirect = true`) по редиректу шёл — платформы
расходились. Дополнительно: на обеих платформах ответ 401/403/5xx считался «недоступен»,
и сторож личного VPN (ожидание `down`) при поднятом рабочем VPN с порталом за SSO
(302→403) видел «хост недоступен» → пропускал личный VPN (fail-open).

# Что меняется

- macOS `gate_host_probe http`: `curl -s -L --max-redirs 5 -4 -o /dev/null -w '%{http_code}'`.
- macOS и Windows: 2xx/3xx → «доступен»; 4xx/5xx → «доступен» только при ожидании `down`
  (сторож); для ожидания `up` — «недоступен»; нет ответа/таймаут → «недоступен».
- Windows `Test-HttpHost`: `MaximumAutomaticRedirections = 5`, параметр `-ExpectDown`,
  в `WebException.Response` код 2xx/3xx → up, 4xx/5xx → up при expect down;
  `Test-HostCheck` передаёт ожидание (`expect`).
- Спека `geo-launcher`: ADDED «Host check over HTTP» (паритет платформ).
- Доки: USER_INSTRUCTIONS (описание способа HTTP 200), ARCHITECTURE.

# Риски

- Сторож с HTTP-методом теперь блокирует запуск при любом ответе портала (это и есть
  исправление fail-open). Ярлыки с ожиданием «доступен» и кодом 403/5xx по-прежнему
  считают хост недоступным.
