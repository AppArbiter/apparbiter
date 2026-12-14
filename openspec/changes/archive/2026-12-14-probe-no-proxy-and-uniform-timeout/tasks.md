# Задачи

- [x] 1.1 macOS `gate_host_probe http`: `-q` первым, `--noproxy '*'`
- [x] 1.2 Windows `Test-HttpHost`: `Proxy = $null`; fallback `Invoke-GeoProbe` без прокси
- [x] 1.3 Единый `timeoutSec = 3`: `New-GuardCheck`, карточка сохраняет значение записи
- [x] 1.4 Тесты: `gate-test.ps1` 126 → 131; macOS `gate-test.sh` 157 → 159
- [x] 1.5 Спека `geo-launcher` ADDED ×2
- [ ] 1.6 Живая проверка: `.curlrc` с `proxy=http://127.0.0.1:9` → гео и хост-пробы работают
