# Задачи

- [x] 1.1 macOS: `gate_host_probe http` — `-L --max-redirs 5 -4`, коды 2xx/3xx, 4xx/5xx
      для `down`, вызывается с `$G_H_EXPECT`
- [x] 1.2 Windows: `Test-HttpHost -ExpectDown`, `MaximumAutomaticRedirections = 5`,
      `Test-HostCheck` передаёт `expect`
- [x] 1.3 Тесты: `gate-test.ps1` 115 → 126 (локальный мини-HTTP-сервер: 302→200, 403, 500,
      нет соединения); macOS `gate-test.sh` 143 → 157 (заглушка curl + сквозной сторож)
- [x] 1.4 Спека `geo-launcher` ADDED «Host check over HTTP», USER_INSTRUCTIONS, ARCHITECTURE
- [ ] 1.5 Живая проверка: портал с 302→200 считается доступен; сторож при 403 блокирует
