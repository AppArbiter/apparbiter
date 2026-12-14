# Задачи

- [x] 1.1 Windows: `Get-GateAction`; main переведён на неё (ветка manual только без определённого провала)
- [x] 1.2 macOS: `gate_decide`; `gate_main` переведён на неё
- [x] 1.3 `tools/gate-test.ps1` 93 → 110 (15 строк матрицы + main-проверки)
- [x] 1.4 `macos/tests/gate-test.sh` 123 → 139 (13 строк матрицы + сквозной noanswer+провал хоста+block → cancel)
- [x] 1.5 Спека `geo-launcher` MODIFIED «Launch decision matrix», ARCHITECTURE §12.4, USER_INSTRUCTIONS
- [ ] 1.6 Живая проверка: отключить сеть (сервисы молчат), выключить рабочий хост, ярлык `allow RU + block` → блок
