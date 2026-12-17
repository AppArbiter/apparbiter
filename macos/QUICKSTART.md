# AppArbiter Gate для macOS — быстрый старт

Проверка перед запуском: страна выходного IP и, если настроено, доступность хоста.
Ставится только Gate; сторож процессов (Watch) есть в Windows-версии.

Проект: <https://github.com/AppArbiter/apparbiter>
Последний опубликованный релиз: <https://github.com/AppArbiter/apparbiter/releases/latest>
Почта: <apparbiterwg@gmail.com>

## Установка

Нужны macOS 13+, `/bin/sh` и `curl`. Права администратора не требуются.

```sh
mkdir -p ~/AppArbiterGate
tar -xzf ~/Downloads/AppArbiter-<версия>-macos.tar.gz -C ~/AppArbiterGate
cd ~/AppArbiterGate
sh install-AppArbiterGate.sh --app /Applications/Notes.app
```

На рабочем столе появится «AppArbiter Gate — Notes». Запускайте программу **через
эту обёртку**. Без `--app` установщик сам ищет каталог (рабочее ПО: CryptoPro NGate,
IVA Connect, Onyx; личный VPN: Happ, INCY, Pepper VPN, HitVPN) и после этого
предлагает в диалоге сделать ярлык для любой другой программы. Если macOS не
подтверждает разработчика: правый клик → «Открыть».

## Проверки

По умолчанию страна должна быть RU. Посмотреть и изменить:

```sh
sh set-AppArbiterGateCheck.sh                      # список записей
sh set-AppArbiterGateCheck.sh notes                # текущие проверки
sh set-AppArbiterGateCheck.sh notes --country deny --code RU
sh set-AppArbiterGateCheck.sh notes --host tcp --host-name corp.local --host-port 443 --host-expect down
```

Сторож рабочего VPN для личного VPN (Happ, INCY, Pepper VPN, HitVPN):

```sh
sh install-AppArbiterGate.sh --app "/Applications/Happ.app" \
    --guard-host corp.local --guard-method tcp --guard-port 443
```

## Удаление

```sh
sh uninstall-AppArbiterGate.sh
```

## Подробнее

- `USER_INSTRUCTIONS.md` — все параметры, форматы файлов, ограничения, диагностика.
- `TESTING.md` — сценарии проверки на живом Mac.
- `AGENT-GUIDE.md` — настройка агентом, без диалогов.
- Windows-версия — отдельный архив `AppArbiter-<версия>-win.zip`.