# Задачи

## 1. Модель проверки

- [x] 1.1 `New-GuardCheck`: страна off, хост on, expect down, таймаут 2, onFail block
- [x] 1.2 Откат мусорных значений к tcp/443

## 2. Windows

- [x] 2.1 Окно шага ярлыков: галочка, программа, способ, хост, порт
- [x] 2.2 Консольный вопрос `Resolve-PersonalGuardConsole`
- [x] 2.3 Тихие параметры `-PersonalGuard/-GuardMethod/-GuardHost/-GuardPort/-GuardUrl`
- [x] 2.4 Поиск exe личного VPN в типовых папках
- [x] 2.5 Подсказка в отказе: «Похоже, рабочий VPN включён…»
- [x] 2.6 INCY в `clients.catalog.json`

## 3. macOS

- [x] 3.1 Каталог: Happ и INCY как личный VPN
- [x] 3.2 Вопрос про сторожа при установке из каталога
- [x] 3.3 Флаги `--guard-host/-method/-port/-url` для `--app`
- [x] 3.4 Проверка пользователя не перекрывается слиянием конфига

## 4. Проверки и документы

- [x] 4.1 `tools/gate-test.ps1` — 41 проверка
- [x] 4.2 `install-test.sh` — 57 проверок
- [x] 4.3 USER_INSTRUCTIONS, QUICKSTART, ARCHITECTURE, VPN_CLIENT_CATALOG, CHANGELOG
- [ ] 4.4 Живая проверка: Happ/INCY с реальным рабочим хостом на Windows и macOS

## 5. Признак записи и отказ (1.20.9)

- [x] 5.1 Слияние `launchers.json` пишет `guard: true` для записи сторожа
- [x] 5.2 Конструктор читает и сохраняет `guard`, карточка требует `expect = down`
- [x] 5.3 Список и CLI-режим помечают такую запись «личный VPN»
- [x] 5.4 Неудача создания ярлыка сторожа — ошибка с подсказкой, а не молчание
- [x] 5.5 `launcher-guard-test.ps1`: сквозной прогон `Install-Launchers` (38 проверок)
