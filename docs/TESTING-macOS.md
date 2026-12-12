# AppArbiter Gate на macOS — что проверить

Страница проекта: <https://github.com/AppArbiter/apparbiter> · последняя версия:
<https://github.com/AppArbiter/apparbiter/releases/latest> · почта:
<apparbiterwg@gmail.com>

Спасибо, что согласился. Ниже — короткая инструкция и список проверок. Всё
занимает 20–30 минут, права администратора не нужны, ставить ничего в систему
не надо: создаются только ярлыки-обёртки, которые можно удалить одной командой.

## Что это

Утилита-обёртка для запуска программ. При запуске через обёртку она:

1. спрашивает три публичных сервиса, в какой стране находится твой выходной IP;
2. сравнивает результат с настройкой: страна «должна быть» такой-то или
   «должна быть НЕ» такой-то;
3. по желанию проверяет доступность хоста — TCP-порт, ping или HTTP-ответ 200;
4. если условие не выполнено — не запускает программу (или спрашивает, в
   зависимости от настройки).

Данных никуда не передаёт: только читает ответы сервисов. Логи пишет локально.

## Требования

- macOS 13 или новее, процессор любой (Apple Silicon и Intel проверялись);
- интернет;
- установленное приложение, которое будем оборачивать (подойдёт любое —
  «Заметки», Safari, что угодно).

## Установка

```sh
mkdir -p ~/AppArbiterGate
tar -xzf ~/Downloads/AppArbiter-<версия>-macos.tar.gz -C ~/AppArbiterGate
cd ~/AppArbiterGate
sh install-AppArbiterGate.sh --app /Applications/Notes.app
```

На рабочем столе появится «AppArbiter Gate — Notes». Дальше запускай «Заметки»
**через эту обёртку**, а не напрямую.

Если macOS скажет, что разработчик не подтверждён: правый клик по обёртке →
«Открыть» → «Открыть». Если и это не помогает, сними карантин с папки:

```sh
xattr -dr com.apple.quarantine ~/Desktop/"AppArbiter Gate — Notes.app"
```

Проверить, что установилось, и посмотреть настройки:

```sh
sh set-AppArbiterGateCheck.sh          # список записей (id и программа)
sh set-AppArbiterGateCheck.sh notes    # текущие проверки
```

## Как менять проверки

```sh
sh set-AppArbiterGateCheck.sh notes --country allow --code RU     # страна должна быть RU (по умолчанию)
sh set-AppArbiterGateCheck.sh notes --country deny  --code RU     # страна должна быть НЕ RU
sh set-AppArbiterGateCheck.sh notes --country off                 # страну не проверять
sh set-AppArbiterGateCheck.sh notes --host tcp  --host-name 1.1.1.1 --host-port 443 --host-expect up
sh set-AppArbiterGateCheck.sh notes --host ping --host-name 1.1.1.1 --host-expect up
sh set-AppArbiterGateCheck.sh notes --host http --host-name example.com --host-port 80 \
    --host-url http://example.com/ --host-expect up
sh set-AppArbiterGateCheck.sh notes --host off
sh set-AppArbiterGateCheck.sh notes --on-fail block|warn|allow
```

## Что проверить (по пунктам)

Отмечай, что получилось, а что нет. Если что-то ведёт себя не так — пришли
скриншот окна и лог, этого достаточно.

### 1. Базовый запуск

Настройки по умолчанию (`allow RU`), VPN выключен, ты в России.

- Запусти обёртку «AppArbiter Gate — Notes».
- **Ожидается:** окно «Регион RU — запускаю Notes», само закрывается через 3 секунды,
  «Заметки» открываются. В логе строка `action=launch`.

### 2. Запрет по стране

```sh
sh set-AppArbiterGateCheck.sh notes --country deny --code RU
```

- Запусти обёртку без VPN (выход российский).
- **Ожидается:** окно «Страна выхода: RU. Ожидалось: НЕ должна быть RU. Запуск
  Notes заблокирован», программа не открывается. В логе `action=cancel`.
- Включи любой VPN с зарубежным выходом и запусти снова.
- **Ожидается:** программа запускается (`action=launch`).

### 3. Несовпадающая страна

```sh
sh set-AppArbiterGateCheck.sh notes --country allow --code NL
```

- Запусти обёртку.
- **Ожидается:** блокировка с текстом «Ожидалось: должна быть NL» — то есть
  проверяется именно выбранный код, а не «Россия/не Россия».

### 4. «Спросить» вместо блокировки

```sh
sh set-AppArbiterGateCheck.sh notes --country deny --code RU --on-fail warn
```

- Запусти без VPN.
- **Ожидается:** окно с текстом про страну и кнопками «Отмена» / «Всё равно запустить».
  «Всё равно запустить» → программа открывается, в логе `action=override`;
  «Отмена» → не открывается, `action=cancel`.

### 5. «Пускать всегда»

```sh
sh set-AppArbiterGateCheck.sh notes --country deny --code RU --on-fail allow
```

- Запусти без VPN.
- **Ожидается:** программа запускается без вопросов, но в логе видно, что проверка
  не прошла (`action=override`).

### 6. Проверка хоста: TCP

```sh
sh set-AppArbiterGateCheck.sh notes --country off --host tcp --host-name 1.1.1.1 --host-port 443 --host-expect up --on-fail block
```

- Запусти обёртку.
- **Ожидается:** программа открывается (порт 443 у 1.1.1.1 открыт).

```sh
sh set-AppArbiterGateCheck.sh notes --host tcp --host-name 1.1.1.1 --host-port 9 --host-expect up
```

- **Ожидается:** блокировка «Проверка хоста tcp 1.1.1.1:9: недоступен, ожидалось — доступен».

### 7. Проверка хоста: ping

```sh
sh set-AppArbiterGateCheck.sh notes --host ping --host-name 1.1.1.1 --host-expect up
```

- **Ожидается:** программа открывается.

```sh
sh set-AppArbiterGateCheck.sh notes --host ping --host-name 192.0.2.1 --host-expect up
```

- **Ожидается:** блокировка (192.0.2.1 — тестовый адрес, он не отвечает).

```sh
sh set-AppArbiterGateCheck.sh notes --host ping --host-name 1.1.1.1 --host-expect down
```

- **Ожидается:** блокировка, потому что хост доступен, а ожидалось «недоступен».
  Это тоже правильное поведение — важно убедиться, что оно работает.

### 8. Проверка хоста: HTTP 200

```sh
sh set-AppArbiterGateCheck.sh notes --host http --host-name example.com --host-port 80 --host-url http://example.com/ --host-expect up
```

- **Ожидается:** программа открывается (сервер отвечает 200).

```sh
sh set-AppArbiterGateCheck.sh notes --host http --host-name example.com --host-port 80 --host-url http://example.com/nonexistent-page --host-expect up
```

- **Ожидается:** блокировка (ответ 404, а не 200).

### 9. Обе проверки вместе

```sh
sh set-AppArbiterGateCheck.sh notes --country allow --code RU --host tcp --host-name 1.1.1.1 --host-port 443 --host-expect up --on-fail block
```

- Без VPN (российский выход) → программа открывается.
- С зарубежным VPN → блокировка по стране, хотя хост доступен.

### 10. Нет ответа от сервисов

- Выключи Wi-Fi (или отключи интернет), запусти обёртку.
- **Ожидается:** окно «Нет ответа от сервисов проверки гео-IP» с просьбой
  подтвердить запуск вручную; без нажатия кнопки программа не открывается.

### 11. Переустановка не сбивает настройки

- Задай какую-нибудь настройку, например `--country deny --code RU`.
- Снова запусти установщик:

```sh
cd ~/AppArbiterGate
sh install-AppArbiterGate.sh --app /Applications/Notes.app --yes
```

- **Ожидается:** настройка `deny RU` на месте (`sh set-AppArbiterGateCheck.sh notes`),
  обёртка на рабочем столе работает как раньше.

### 12. Удаление

```sh
cd ~/AppArbiterGate
sh uninstall-AppArbiterGate.sh
```

- **Ожидается:** обёртки «AppArbiter Gate — …» исчезли с рабочего стола, файла
  `~/Library/Application Support/AppArbiter/launchers.conf` больше нет, сами
  «Заметки» и их данные не тронуты.

## Что прислать

1. Версию системы: `sw_vers` и `uname -m`.
2. Лог: `~/Library/Logs/AppArbiter/launcher.log` (можно просто приложить файл).
3. Конфиг: `~/Library/Application Support/AppArbiter/launchers.conf`.
4. По каждому пункту — «ок / не ок», а если не ок: что ожидал и что увидел,
   по возможности скриншот окна.

Если обёртка вообще не открывает окно — пришли ещё вывод:

```sh
log show --last 5m --predicate 'process == "AppArbiterGate"' --info
```

## Границы: чего эта версия не делает

- Не следит за процессами: сторож (Watch) есть только в Windows-версии.
- Не мешает запустить программу напрямую, минуя обёртку.
- Не поймает VPN, включённый уже после запуска программы.
- Не отличает VPN с российским выходом и split-routing на роутере.
- Пинг может не проходить из-за файрвола — это не баг, поэтому способ проверки
  выбирается вручную.

## Если что-то пошло не так

Ничего страшного: удаление одной командой (пункт 12), права администратора
не запрашиваются, системные настройки не меняются. Все файлы — в двух папках:
`~/AppArbiterGate` (скрипты), `~/Library/Application Support/AppArbiter` (настройки),
`~/Library/Logs/AppArbiter` (лог).