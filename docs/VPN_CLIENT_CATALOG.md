# Каталог VPN/прокси-клиентов Windows (исследование)

Дата: 1 декабря 2026. Основание — конфигурируемый AppArbiter (каталог `clients.catalog.json` и `config.json`).

Цель: какие открытые клиенты есть под Windows, какие **процессы** и **службы** они запускают, и как их различать. Это исследовательский документ, не нормативная спека.

## Легенда достоверности

- ✅ подтверждено по коду/докам проекта (ссылка в тексте исследования);
- 🟡 типичное имя, проверить на хосте (`Get-Process`, `Get-CimInstance Win32_Service`);
- ⚠️ имя плавает между версиями / требует уточнения.

В установщике и редакторе записи с 🟡 и ⚠️ помечаются припиской **«(не тестировался)»**: поддержка
добавлена, но на практике этот клиент ещё не проверяли. Просим отклик — если клиент
работает у вас, поддержку уточним и переведём в проверенные.

Демоны/процессы служб (`serviceOnly: true` в `match`) не входят в матчеры монитора:
их гасит и перезапускает собственная служба (Happ `happd`, IVPN `ivpn-service`, Tailscale
`tailscaled`, Mullvad `mullvad-gui`/`mullvad-daemon`, ZeroTier `zerotier-one_x64`).
Кроме того, `ProcessGuard` не убивает процессы служб в Session 0 даже при совпадении имени
с GUI-матчером (`IsServiceSession`): службами управляет только `ServiceManager` через
`ServiceController`, поэтому восстановление службы (recovery) не запускается.

Имена процессов даны **без `.exe`** (как их видит `Get-ProcessesByName`). Службы — короткое имя (Name), не DisplayName.

## Ключевая проблема: общие ядра (item 4)

Многие клиенты — это GUI-обёртки над **одним и тем же ядром**. Имя процесса ядра НЕ уникально:

| Ядро (process name) | Кто использует |
|---|---|
| `xray` | Happ, v2rayN, NekoBox/Throne, Karing, OneXray, Qv2ray, Xray-core CLI |
| `sing-box` | v2rayN, Hiddify (как `HiddifyCli`/`hiddify-core`), Throne, NekoBox, Karing, sing-box CLI |
| `mihomo` / `verge-mihomo` / `FlClashCore` | Clash Verge Rev (`verge-mihomo`), FlClash (`FlClashCore`), Mihomo Party, GUI.for.Clash |
| `openvpn` | OpenVPN GUI, SoftEther, Pritunl, eduVPN, Eddie, Amnezia |
| `wireguard` | WireGuard, AmneziaWG, Pritunl |
| `tun2socks` | Outline, ряд sing-box сборок |

Вывод: **матчинг только по имени ломается** при поддержке >1 клиента. Нужны доп. признаки: путь exe, родительский процесс, командная строка. См. design.md change'а.

## Топ-30 (по популярности + релевантности конфликту TUN)

### A. Прокси/антицензурные клиенты (основной сценарий AppArbiter)

| # | Клиент | Репозиторий | Лицензия | GUI-процесс | Ядро/субпроцессы | Служба | TUN | Дост. |
|---|---|---|---|---|---|---|---|---|
| 1 | v2rayN | 2dust/v2rayN | GPL-3.0 | `v2rayN` | `xray`,`v2ray`,`sing-box`,`mihomo` | нет (TUN от админа) | да | ✅/🟡 |
| 2 | Clash Verge Rev | clash-verge-rev/clash-verge-rev | GPL-3.0 | `clash-verge` | `verge-mihomo`,`clash-core-service` | `clash_verge_service` | да | ✅ |
| 3 | Hiddify | hiddify/hiddify-app | GPL-3.0 | `Hiddify` | `HiddifyCli` (hiddify-core) | ⚠️ TUN-хелпер | да | ✅/⚠️ |
| 4 | FlClash | chen08209/FlClash | GPL-3.0 | `FlClash` | `FlClashCore` | `FlClashHelperService` | да | ✅ |
| 5 | Throne (бывш. Nekoray) | MatsuriDayo/nekoray → Throne | GPL-3.0 | `throne`/`nekoray` | `sing-box`,`xray` | 🟡 | да | 🟡 |
| 6 | NekoBox / NyameBox | qr243vbi/nekobox | GPL-3.0 | `nekobox` | `nekobox_core`,`xray` | 🟡 | да | 🟡 |
| 7 | Karing | KaringX/karing | GPL-3.0 | `karing` | sing-box (встроен) | 🟡 | да | 🟡 |
| 8 | sing-box (CLI) | SagerNet/sing-box | GPL-3.0 | — | `sing-box` | нет (можно winsw) | да | ✅ |
| 9 | Xray-core (CLI) | XTLS/Xray-core | MPL-2.0 | — | `xray` | нет | через TUN-обвязку | ✅ |
| 10 | Shadowsocks-windows | shadowsocks/shadowsocks-windows | GPL-3.0 | `Shadowsocks` | `ss-local`,плагины | нет | нет (system proxy) | 🟡 |
| 11 | Mihomo Party | mihomo-party-org/mihomo-party | GPL-3.0 | `mihomo-party` | `mihomo` | 🟡 `mihomo-party-service` | да | 🟡 |
| 12 | GUI.for.Clash | GUI-for-Cores/GUI.for.Clash | GPL-3.0 | `GUI.for.Clash` | `mihomo`/clash | 🟡 | да | 🟡 |
| 13 | v2rayA | v2rayA/v2rayA | AGPL-3.0 | `v2rayA` (web+svc) | `v2ray`,`xray` | `v2rayA` | да | 🟡 |
| 14 | Trojan-Qt5 | Trojan-Qt5/Trojan-Qt5 | GPL-3.0 | `trojan-qt5` | `trojan` | нет | нет | 🟡 |
| 15 | Qv2ray (архив) | Qv2ray/Qv2ray | GPL-3.0 | `qv2ray` | `v2ray`,`xray` | нет | через плагин | 🟡 |
| 16 | OneXray | OneXray (Flutter) | открытая | `OneXray` | xray | 🟡 | да | ⚠️ |
| 16a | INCY | INCY-DEV/incy-platforms (клиент закрыт, релизы открыты) | клиент бесплатный | `incy` | `incy-worker` (туннель) | 🟡 нет данных | да (wintun) | 🟡 |

### B. Классические VPN-клиенты

| # | Клиент | Репозиторий | Лицензия | GUI-процесс | Демон/субпроцессы | Служба | TUN | Дост. |
|---|---|---|---|---|---|---|---|---|
| 17 | WireGuard | WireGuard/wireguard-windows | MIT | `wireguard` | `wireguard` (туннель) | `WireGuardManager` + `WireGuardTunnel$<имя>` | да | ✅ |
| 18 | OpenVPN GUI | OpenVPN/openvpn-gui | GPL-2.0 | `openvpn-gui` | `openvpn` | `OpenVPNService`,`OpenVPNServiceInteractive` | да (TAP) | ✅/🟡 |
| 19 | Tailscale | tailscale/tailscale | BSD-3 | `tailscale-ipn` | `tailscaled`,`tailscale` | `Tailscale` | да | ✅ |
| 20 | NetBird | netbirdio/netbird | BSD-3 | `netbird` | `netbird` | `NetBird` | да | 🟡 |
| 21 | Mullvad VPN | mullvad/mullvadvpn-app | GPL-3.0 | `mullvad-gui` | `mullvad-daemon` | `MullvadVPN` | да | ✅/🟡 |
| 22 | Proton VPN | ProtonVPN/win-app | GPL-3.0 | `ProtonVPN.Client` | `ProtonVPNService`,`ProtonVPN.WireGuardService` | `ProtonVPN Service` | да | 🟡 |
| 23 | IVPN | ivpn/ivpn-desktop-client | GPL-3.0 | `ivpn` | `ivpn-service` | `IVPN` | да | 🟡 |
| 24 | SoftEther VPN Client | SoftEther/SoftEtherVPN | Apache-2.0 | `vpncmgr` | `vpnclient` | `SEVPNCLIENT` | да | 🟡 |
| 25 | AmneziaVPN | amnezia-vpn/amnezia-client | GPL-3.0 | `AmneziaVPN` | openvpn/wireguard/amneziawg | `AmneziaVPN-service`,`AmneziaVPNSplitTunnel` | да | 🟡/⚠️ |
| 26 | Outline Client | Jigsaw-Code/outline-client | Apache-2.0 | `Outline` | `tun2socks` | ⚠️ `OutlineService` | да | ⚠️ |
| 27 | Pritunl Client | pritunl/pritunl-client-electron | GPL | `pritunl-client` | openvpn/wireguard | `pritunl-client-service` | да | 🟡 |
| 28 | eduVPN / Let's Connect | eduVPN | GPL-3.0 | `eduVPN` | `openvpn` | 🟡 | да | 🟡 |
| 29 | Windscribe | Windscribe/Desktop-App | GPL-3.0 | `Windscribe` | `WindscribeService` | `WindscribeService` | да | 🟡 |
| 30 | Eddie (AirVPN) | AirVPN/Eddie | GPL-3.0 | `Eddie` | `openvpn` | 🟡 | да | 🟡 |

### Запасные / пограничные (не вошли в 30)

- **tinc** (`tincd`, служба `tinc.<net>`), **Freelan** (`freelan`, служба `freelan`) — классические mesh-VPN, нишевые.
- **AmneziaWG for Windows** — форк WireGuard, `AmneziaWG`, служба по образцу `WireGuardTunnel$`.
- **ZeroTier One** — `zerotier-one_x64`, служба `ZeroTierOneService`; ⚠️ лицензия стала BUSL (source-available, не чистый OSS) — формально вне критерия «открытый».
- **Happ** — уже в конфиге AppArbiter (`Happ`,`xray`,`HappService`), но ⚠️ открытость лицензии не подтверждена; оставить как есть, не считать OSS.
- **Clash for Windows** — удалён в 2023, был закрытым; вне списка.
- **OpenVPN Connect** (официальный) — проприетарный; открыт только `openvpn-gui`.
- **NekoBox for Android**, **v2rayNG**, **sing-box SFA** — Android, не Windows.

## Как проверять на хосте (Windows)

```powershell
Get-Process | Where-Object { $_.Name -match 'xray|sing-box|mihomo|clash|verge|openvpn|wireguard|tailscale|vpn' } |
    Select-Object Name, Id, Path
Get-CimInstance Win32_Service |
    Where-Object { $_.Name -match 'wireguard|openvpn|tailscale|clash|flclash|happ|mullvad|proton|ivpn|netbird|zerotier|softether|amnezia|outline|pritunl|windscribe' } |
    Select-Object Name, DisplayName, State, PathName
# родитель/командная строка для разрешения общих ядер:
Get-CimInstance Win32_Process -Filter "Name='xray.exe'" |
    Select-Object ProcessId, ParentProcessId, ExecutablePath, CommandLine
```

## Источники

- WireGuard manager/tunnel service: github.com/WireGuard/wireguard-windows/blob/master/docs/enterprise.md, manager/install.go.
- Clash Verge service `clash_verge_service`, `verge-mihomo.exe`, `clash-verge-service.exe`: github.com/clash-verge-rev/clash-verge-rev/issues/7477.
- Tailscale 1.6: `tailscaled.exe`/`tailscale-ipn.exe`, служба «Tailscale»: github.com/tailscale/tailscale/wiki (Tailscale 1.6).
- Hiddify core `HiddifyCli.exe` (Windows): hiddify.com/core, /core/cli.
- FlClash `FlClashCore.exe`, helper: github.com/chen08209/FlClash (issues/3035, services/helper).
- ProtonVPN `ProtonVPN.Client.exe`/`ProtonVPNService.exe`/`ProtonVPN.WireGuardService.exe`: github.com/cybha22/wfp-killswitch (пример конфигурации).
- Amnezia split-tunnel `AmneziaVPNSplitTunnel`, отсылка к `MullvadVPN`: github.com/amnezia-vpn/amnezia-client (windowssplittunnel.cpp).
- Списки/рейтинги: sourceforge.net/directory/vpn/windows, faun.dev/toolbox/compare-proxy-client-apps, awesome-sing-box.