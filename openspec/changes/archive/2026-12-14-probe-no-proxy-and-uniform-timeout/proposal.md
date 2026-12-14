# Почему

Находка 56 аудита (три пункта):
1. `curl` без `-q` читает `.curlrc` пользователя (`proxy=`, `insecure=`). Гео-пробы уже
   исправлены в 1.20.13 (находка 02): `-q … --noproxy '*'` на Windows и macOS. Но
   HTTP-проверка хоста на macOS (`gate_host_probe http`) всё ещё звала curl без `-q`
   и `--noproxy` — прокси/`.curlrc` подменяли результат.
2. `Test-HttpHost` (`HttpWebRequest`) шёл через системный/пользовательский прокси;
   fallback гео-пробы без curl (`Invoke-RestMethod`) — тоже.
3. `timeoutSec` расходился: сторож установщика (`New-GuardCheck`) — 2, лаунчер/карточка/
   обычные ярлыки — 3; карточка переписывала значение записи на 3.

# Что меняется

- macOS `gate_host_probe http`: `curl -q … --noproxy '*' -L --max-redirs 5 -4 …`.
- Windows `Test-HttpHost`: `$req.Proxy = $null`; `Invoke-GeoProbe` без curl: на время
  запроса `[System.Net.WebRequest]::DefaultWebProxy = $null` (и восстановление).
- Единый дефолт `timeoutSec = 3`: `New-GuardCheck` (было 2), карточка сохраняет
  `timeoutSec` существующей записи, новым — 3.
- Спека `geo-launcher`: ADDED «Host probes bypass .curlrc and proxy» и «Uniform host
  probe timeout default».

# Риски

- Сторож, созданный старой версией с `timeoutSec = 2`, сохраняет 2 при правке в карточке
  (значение записи уважается); новые — 3.
- Пробы без прокси: если у пользователя интернет только через прокси, проверки вернут
  «нет ответа» — это осознанное требование (проверять реальный маршрут, а не прокси).
