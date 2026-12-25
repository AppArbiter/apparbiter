# AppArbiter Gate на macOS — что проверить

Страница проекта: <https://github.com/AppArbiter/apparbiter> · последняя версия:
<https://github.com/AppArbiter/apparbiter/releases/latest> (последний опубликованный) · почта:
<apparbiterwg@gmail.com>

Спасибо, что согласился. Ниже короткая инструкция и список проверок: 25–35 минут.
Права администратора не нужны, в систему ничего не ставится — создаются только
ярлыки-обёртки, которые удаляются одной командой. Версия линии: **macos-1.105**
(архив `AppArbiter-<версия>-macos.tar.gz`).

## Что это

Утилита-обёртка для запуска программ. При запуске через обёртку она:

1. спрашивает три публичных сервиса, в какой стране находится твой выходной IP;
2. сравнивает результат с настройкой: страна «должна быть» такой-то или «должна
   быть НЕ» такой-то;
3. при желании проверяет доступность хоста — TCP-порт, ping или HTTP-ответ 200;
4. если условие не выполнено — не запускает программу или спрашивает, в
   зависимости от настройки.

Данных никуда не передаёт: только читает ответы сервисов. Логи пишет локально.

## Требования

- macOS 13 или новее, процессор любой;
- интернет;
- приложение, которое будем оборачивать. Подойдёт любое — «Заметки», Safari.

## Установка

```sh
mkdir -p ~/AppArbiterGate
tar -xzf ~/Downloads/AppArbiter-<версия>-macos.tar.gz -C ~/AppArbiterGate
cd ~/AppArbiterGate
sh install-AppArbiterGate.sh --app /Applications/Notes.app
```

На рабочем столе появится «AppArbiter Gate — Notes». Дальше запускай «Заметки»
**через эту обёртку**, а не напрямую.

Так установщик работает с флагами. Без флагов (`sh install-AppArbiterGate.sh`) он
печатает списки рабочего ПО и личного VPN, находит все подходящие `.app` (при
нескольких совпадениях спрашивает номер) и после каталога предлагает в диалоге
сделать ярлык для любой другой программы: список `.app` или ручной путь, тип проверки
(страна RU / сторож рабочего VPN / без проверок), место размещения.

Если macOS скажет, что разработчик не подтверждён: правый клик по обёртке →
«Открыть» → «Открыть». Если и это не помогает, сними карантин:

```sh
xattr -dr com.apple.quarantine ~/Desktop/"AppArbiter Gate — Notes.app"
```

Проверить, что установилось, и посмотреть настройки:

```sh
grep G_VERSION ~/AppArbiterGate/AppArbiterGate.sh   # версия ядра
sh set-AppArbiterGateCheck.sh                       # список записей
sh set-AppArbiterGateCheck.sh notes                 # проверки записи notes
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

## Сторож рабочего VPN (главное новое)

Сценарий: есть рабочий VPN и личный. Личный нельзя поднимать, пока включён
рабочий. Признак включённого рабочего VPN — доступность рабочего хоста, который
виден только из-под него.

Установщик умеет сразу сделать такой ярлык для Happ, INCY, Pepper VPN или HitVPN (если они стоят):

```sh
sh install-AppArbiterGate.sh --app "/Applications/Happ.app" \
    --guard-host corp.local --guard-method tcp --guard-port 443
```

У тебя рабочего хоста нет, поэтому проверим логику на подставных адресах:

- `1.1.1.1:443` — заведомо **доступный** хост. Это имитация «рабочий VPN включён».
- `192.0.2.1` — тестовый адрес из RFC 5737, он **не отвечает**. Это имитация
  «рабочий VPN выключен».

## Что проверить (по пунктам)

Отмечай «ок / не ок». Если не ок — пришли скриншот окна и лог, этого достаточно.

### 1. Базовый запуск

Настройки по умолчанию (`allow RU`), VPN выключен, ты в России.

- Запусти «AppArbiter Gate — Notes».
- **Ожидается:** окно-отчёт «✔ Проверка страны пройдена: регион RU.» + значения сервисов и кнопка «Запустить», закрывается само через 5 секунд,
  «Заметки» открываются. В логе `action=launch`. Нажми ещё раз и сразу нажми «Запустить» —
  «Заметки» должны открыться мгновенно, без ожидания 5 секунд.

### 2. Запрет по стране

```sh
sh set-AppArbiterGateCheck.sh notes --country deny --code RU --on-fail block
```

- Запусти обёртку без VPN.
- **Ожидается:** окно «✘ Страна выхода: RU. Ожидалось: НЕ должна быть RU. … Запуск Notes
  отменён: проверка не пройдена.», программа не открывается, в логе `action=cancel`.
- Включи любой VPN с зарубежным выходом и запусти снова.
- **Ожидается:** программа запускается (`action=launch`).

### 3. Несовпадающая страна

```sh
sh set-AppArbiterGateCheck.sh notes --country allow --code NL
```

- **Ожидается:** блокировка с текстом «Ожидалось: должна быть NL» — проверяется
  именно выбранный код, а не «Россия / не Россия».

### 4. «Спросить» вместо блокировки

```sh
sh set-AppArbiterGateCheck.sh notes --country deny --code RU --on-fail warn
```

- Запусти без VPN.
- **Ожидается:** окно с кнопками «Отмена» и «Всё равно запустить». Первая — не
  открывает (`action=cancel`), вторая — открывает (`action=override`).

### 5. «Пускать всегда»

```sh
sh set-AppArbiterGateCheck.sh notes --country deny --code RU --on-fail allow
```

- **Ожидается:** программа открывается без вопросов, но в логе видно, что проверка
  не прошла (`action=override`).

### 6. Проверка хоста: TCP

```sh
sh set-AppArbiterGateCheck.sh notes --country off --host tcp --host-name 1.1.1.1 --host-port 443 --host-expect up --on-fail block
```

- **Ожидается:** программа открывается.
- Теперь закрытый порт:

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

- **Ожидается:** блокировка: адрес не отвечает.

```sh
sh set-AppArbiterGateCheck.sh notes --host ping --host-name 1.1.1.1 --host-expect down
```

- **Ожидается:** блокировка: хост доступен, а ожидалось «недоступен».

### 8. Проверка хоста: HTTP-ответ 2xx/3xx

```sh
sh set-AppArbiterGateCheck.sh notes --host http --host-name example.com --host-port 80 \
    --host-url http://example.com/ --host-expect up
```

- **Ожидается:** программа открывается (ответ 2xx/3xx; 4xx/5xx при ожидании `up` — не пройдено).

```sh
sh set-AppArbiterGateCheck.sh notes --host http --host-name example.com --host-port 80 \
    --host-url http://example.com/nonexistent-page --host-expect up
```

- **Ожидается:** блокировка (ответ 404, а не 200).

### 9. Обе проверки вместе

```sh
sh set-AppArbiterGateCheck.sh notes --country allow --code RU \
    --host tcp --host-name 1.1.1.1 --host-port 443 --host-expect up --on-fail block
```

- Без VPN (российский выход) → программа открывается.
- С зарубежным VPN → блокировка по стране, хотя хост доступен.

### 10. Нет ответа от сервисов

- Выключи Wi-Fi, запусти обёртку.
- **Ожидается:** окно «Нет ответа от сервисов проверки гео-IP» с просьбой подтвердить
  запуск вручную; без нажатия кнопки программа не открывается.

### 11. Сторож: хост доступен → запуск отменён

```sh
sh set-AppArbiterGateCheck.sh notes --country off --on-fail block \
    --host tcp --host-name 1.1.1.1 --host-port 443 --host-expect down
```

- Запусти обёртку.
- **Ожидается:** блокировка. В тексте — «Проверка хоста tcp 1.1.1.1:443: доступен,
  ожидалось — недоступен» и подсказка про включённый рабочий VPN. В логе `action=cancel`.

### 12. Сторож: хост недоступен → запуск проходит

```sh
sh set-AppArbiterGateCheck.sh notes --host tcp --host-name 192.0.2.1 --host-port 443 --host-expect down
```

- Запусти обёртку.
- **Ожидается:** программа открывается, в логе `action=launch`. Это и есть «рабочий
  VPN выключен, личный можно».

### 13. Тот же сторож через установщик (как для Happ)

Проверим, что установщик сразу пишет такую проверку:

```sh
sh install-AppArbiterGate.sh --app /Applications/Notes.app --to desktop --yes \
    --guard-host 1.1.1.1 --guard-method tcp --guard-port 443
sh set-AppArbiterGateCheck.sh notes
```

- **Ожидается:** в выводе «страна не проверяется; хост tcp 1.1.1.1:443 — ожидается down;
  onFail=block», а запуск блокируется (хост доступен).

### 14. Переустановка не сбивает настройки

- Задай настройку, например `--country deny --code NL`, и сторож из пункта 12.
- Запусти установщик снова:

```sh
cd ~/AppArbiterGate
sh install-AppArbiterGate.sh --app /Applications/Notes.app --yes
```

- **Ожидается:** и страна (`deny NL`), и сторож сохранились
  (`sh set-AppArbiterGateCheck.sh notes`), обёртка работает как раньше.

### 15. Удаление

```sh
cd ~/AppArbiterGate
sh uninstall-AppArbiterGate.sh
```

- **Ожидается:** обёртки «AppArbiter Gate — …» исчезли с рабочего стола,
  `~/Library/Application Support/AppArbiter/launchers.conf` больше нет, сами «Заметки»
  и их данные не тронуты.

## Что прислать

1. `sw_vers` и `uname -m`.
2. `grep G_VERSION ~/AppArbiterGate/AppArbiterGate.sh`.
3. Лог `~/Library/Logs/AppArbiter/launcher.log` (можно файлом).
4. Конфиг `~/Library/Application Support/AppArbiter/launchers.conf`.
5. По каждому пункту «ок / не ок»; если не ок — что ожидал, что увидел, скриншот окна.

Если обёртка вообще не открывает окно:

```sh
log show --last 5m --predicate 'process == "AppArbiterGate"' --info
```

## Границы: чего эта версия не делает

- Не следит за процессами: сторож (Watch) есть только в Windows-версии.
- Не мешает запустить программу напрямую, минуя обёртку.
- Не поймает VPN, включённый уже после старта программы. Сторож рабочего VPN
  проверяет хост только в момент запуска.
- Не отличает VPN с российским выходом и split-routing на роутере.
- Пинг часто режется файрволами — поэтому способ проверки выбирается вручную.
- Меню трея и пункта «О программе» на macOS нет: это часть Windows-версии.

## Если что-то пошло не так

Ничего страшного: удаление одной командой (пункт 15), права администратора не
запрашиваются, системные настройки не меняются. Всё лежит в трёх местах:
`~/AppArbiterGate` (скрипты), `~/Library/Application Support/AppArbiter` (настройки),
`~/Library/Logs/AppArbiter` (лог).