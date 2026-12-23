#Requires -Version 5.0
$ErrorActionPreference = 'SilentlyContinue'

$AppVersion = '1.20.93'

# Один экземпляр монитора (имя совпадает с проверкой в TrayIcon.ps1)
$mutex = New-Object System.Threading.Mutex($false, 'Global\AppArbiterMonitor_v1')
if (-not $mutex.WaitOne(0)) { exit }

$LogDir    = Join-Path $env:ProgramData 'AppArbiter'
if (-not (Test-Path $LogDir)) { New-Item -Path $LogDir -ItemType Directory -Force | Out-Null }
$LogPath   = Join-Path $LogDir 'monitor.log'
$StatsPath = Join-Path $LogDir 'stats.log'
$ConfigPath  = Join-Path $LogDir 'config.json'
$LearnedPath = Join-Path $LogDir 'learned-rules.txt'
$PendingPath = Join-Path $LogDir 'pending-decision.json'
$CatalogPath = Join-Path $PSScriptRoot 'clients.catalog.json'
# Единая схема ACL (находка 29): список защищаемых скриптов, правила Users на папку
# данных и функции защиты — в AppArbiter.Acl.ps1, общем для монитора и установщика.
. (Join-Path $PSScriptRoot 'AppArbiter.Acl.ps1')

# ---------- разрешение конфигурации (каталог + config.json) ----------
# Дефолтный набор отслеживаемых клиентов задан ДВУМЯ списками по группам.
# Это список «кого мониторить» (activeClients), а не принадлежность к группе:
# группа каждого клиента берётся из его defaultGroup в clients.catalog.json.
$DefaultWorkActive     = @('ngate', 'iva', 'onyx', 'citrix')  # рабочая группа
$DefaultPersonalActive = @('happ', 'flclash', 'v2rayn')       # личный VPN (Happ, FlClash, v2rayN)
$DefaultActive = @($DefaultWorkActive + $DefaultPersonalActive)

# Находка 07: службы записи конфига (каталожной, customClients или override) — список
# services (приоритет), с откатом к одиночному legacy-полю service; пустые значения
# отбрасываются. Явный services: [] означает «служб нет» (к service не откатываемся).
function Get-ServiceList($Obj) {
    $out = @()
    if (-not $Obj) { return $out }
    if ($Obj.PSObject.Properties.Match('services').Count -gt 0) {
        foreach ($s in @($Obj.services)) { if ($s -and ([string]$s).Trim()) { $out += [string]$s } }
    } elseif ($Obj.PSObject.Properties.Match('service').Count -gt 0 -and $Obj.service) {
        $out += [string]$Obj.service
    }
    return $out
}

function Resolve-AppConfig {
    $result = @{
        GraceSec = 10; Logs = @(); WorkNames = @(); PersonalNames = @()
        MatcherSpecs = @(); LearnedSpecs = @()
        ServiceApps = @(); ServiceNames = @(); ActiveLabels = @()
    }

    # каталог клиентов (read-only, поставляется с программой)
    $catalog = $null
    if (Test-Path $CatalogPath) {
        try { $catalog = (Get-Content $CatalogPath -Raw -Encoding UTF8 | ConvertFrom-Json).clients }
        catch { $result.Logs += "config: не удалось прочитать каталог $CatalogPath ($($_.Exception.Message))" }
    }
    if (-not $catalog) {
        $result.Logs += 'config: каталог недоступен, использую встроенный дефолтный набор (копия clients.catalog.json)'
        # Находка 30: встроенный набор — полная копия clients.catalog.json (генерируется
        # tools/sync-fallback.py; docs-test проверяет совпадение). Раньше здесь был ручной
        # список из 6 клиентов, отставший от каталога (v2rayn, incy и др. терялись).
        # >>> fallback-catalog
$fallbackJson = @'
[
 {
  "id": "ngate",
  "label": "NGate",
  "category": "work",
  "defaultGroup": "work",
  "confidence": "verified",
  "match": [
   {
    "name": "ngateclient"
   }
  ],
  "service": "ngatetunservice"
 },
 {
  "id": "iva",
  "label": "IVA Connect",
  "category": "work",
  "defaultGroup": "work",
  "confidence": "verified",
  "match": [
   {
    "name": "IVA Connect"
   }
  ],
  "service": null
 },
 {
  "id": "onyx",
  "label": "Onyx",
  "category": "work",
  "defaultGroup": "work",
  "confidence": "verified",
  "match": [
   {
    "name": "Onyx"
   }
  ],
  "service": null
 },
 {
  "id": "citrix",
  "label": "Citrix Workspace",
  "category": "work",
  "defaultGroup": "work",
  "confidence": "verified",
  "match": [
   {
    "name": "Citrix.DesktopViewer.App"
   },
   {
    "name": "Citrix.EngineUI.App"
   }
  ],
  "service": null
 },
 {
  "id": "happ",
  "label": "Happ",
  "category": "proxy",
  "defaultGroup": "personal",
  "confidence": "verified",
  "match": [
   {
    "name": "Happ"
   },
   {
    "name": "happd",
    "serviceOnly": true
   },
   {
    "name": "xray",
    "parentName": "Happ"
   }
  ],
  "service": "HappService"
 },
 {
  "id": "incy",
  "label": "INCY",
  "category": "proxy",
  "defaultGroup": "personal",
  "confidence": "check",
  "match": [
   {
    "name": "incy"
   },
   {
    "name": "incy-worker"
   }
  ],
  "service": null
 },
 {
  "id": "flclash",
  "label": "FlClash",
  "category": "proxy",
  "defaultGroup": "personal",
  "confidence": "verified",
  "match": [
   {
    "name": "FlClashX"
   },
   {
    "name": "FlClash"
   },
   {
    "name": "FlClashCore"
   }
  ],
  "service": "FlClashHelperService"
 },
 {
  "id": "v2rayn",
  "label": "v2rayN",
  "category": "proxy",
  "defaultGroup": "personal",
  "confidence": "check",
  "match": [
   {
    "name": "v2rayN"
   },
   {
    "name": "xray",
    "parentName": "v2rayN"
   },
   {
    "name": "v2ray",
    "parentName": "v2rayN"
   },
   {
    "name": "sing-box",
    "parentName": "v2rayN"
   },
   {
    "name": "mihomo",
    "parentName": "v2rayN"
   }
  ],
  "service": null
 },
 {
  "id": "clash-verge",
  "label": "Clash Verge Rev",
  "category": "proxy",
  "defaultGroup": "personal",
  "confidence": "verified",
  "match": [
   {
    "name": "clash-verge"
   },
   {
    "name": "verge-mihomo"
   }
  ],
  "service": "clash_verge_service"
 },
 {
  "id": "hiddify",
  "label": "Hiddify",
  "category": "proxy",
  "defaultGroup": "personal",
  "confidence": "varies",
  "match": [
   {
    "name": "Hiddify"
   },
   {
    "name": "HiddifyCli"
   }
  ],
  "service": null
 },
 {
  "id": "throne",
  "label": "Throne (Nekoray)",
  "category": "proxy",
  "defaultGroup": "personal",
  "confidence": "check",
  "match": [
   {
    "name": "throne"
   },
   {
    "name": "nekoray"
   },
   {
    "name": "sing-box",
    "parentName": "throne"
   },
   {
    "name": "xray",
    "parentName": "throne"
   }
  ],
  "service": null
 },
 {
  "id": "nekobox",
  "label": "NekoBox",
  "category": "proxy",
  "defaultGroup": "personal",
  "confidence": "check",
  "match": [
   {
    "name": "nekobox"
   },
   {
    "name": "nekobox_core"
   }
  ],
  "service": null
 },
 {
  "id": "karing",
  "label": "Karing",
  "category": "proxy",
  "defaultGroup": "personal",
  "confidence": "check",
  "match": [
   {
    "name": "karing"
   },
   {
    "name": "sing-box",
    "parentName": "karing"
   }
  ],
  "service": null
 },
 {
  "id": "singbox",
  "label": "sing-box CLI",
  "category": "proxy",
  "defaultGroup": "personal",
  "confidence": "verified",
  "noLauncher": true,
  "match": [
   {
    "name": "sing-box"
   }
  ],
  "service": null
 },
 {
  "id": "xray",
  "label": "Xray-core CLI",
  "category": "proxy",
  "defaultGroup": "personal",
  "confidence": "verified",
  "noLauncher": true,
  "match": [
   {
    "name": "xray"
   }
  ],
  "service": null
 },
 {
  "id": "shadowsocks",
  "label": "Shadowsocks",
  "category": "proxy",
  "defaultGroup": "personal",
  "confidence": "check",
  "match": [
   {
    "name": "Shadowsocks"
   },
   {
    "name": "ss-local"
   }
  ],
  "service": null
 },
 {
  "id": "mihomo-party",
  "label": "Mihomo Party",
  "category": "proxy",
  "defaultGroup": "personal",
  "confidence": "check",
  "match": [
   {
    "name": "mihomo-party"
   },
   {
    "name": "mihomo",
    "parentName": "mihomo-party"
   }
  ],
  "service": null
 },
 {
  "id": "gui-for-clash",
  "label": "GUI.for.Clash",
  "category": "proxy",
  "defaultGroup": "personal",
  "confidence": "check",
  "match": [
   {
    "name": "GUI.for.Clash"
   },
   {
    "name": "mihomo",
    "parentName": "GUI.for.Clash"
   }
  ],
  "service": null
 },
 {
  "id": "v2raya",
  "label": "v2rayA",
  "category": "proxy",
  "defaultGroup": "personal",
  "confidence": "check",
  "match": [
   {
    "name": "v2rayA"
   }
  ],
  "service": "v2rayA"
 },
 {
  "id": "trojan-qt5",
  "label": "Trojan-Qt5",
  "category": "proxy",
  "defaultGroup": "personal",
  "confidence": "check",
  "match": [
   {
    "name": "trojan-qt5"
   },
   {
    "name": "trojan"
   }
  ],
  "service": null
 },
 {
  "id": "qv2ray",
  "label": "Qv2ray",
  "category": "proxy",
  "defaultGroup": "personal",
  "confidence": "check",
  "match": [
   {
    "name": "qv2ray"
   },
   {
    "name": "xray",
    "parentName": "qv2ray"
   },
   {
    "name": "v2ray",
    "parentName": "qv2ray"
   }
  ],
  "service": null
 },
 {
  "id": "onexray",
  "label": "OneXray",
  "category": "proxy",
  "defaultGroup": "personal",
  "confidence": "varies",
  "match": [
   {
    "name": "OneXray"
   },
   {
    "name": "xray",
    "parentName": "OneXray"
   }
  ],
  "service": null
 },
 {
  "id": "wireguard",
  "label": "WireGuard",
  "category": "vpn",
  "defaultGroup": "personal",
  "confidence": "verified",
  "match": [
   {
    "name": "wireguard"
   }
  ],
  "service": "WireGuardManager"
 },
 {
  "id": "openvpn-gui",
  "label": "OpenVPN GUI",
  "category": "vpn",
  "defaultGroup": "personal",
  "confidence": "check",
  "match": [
   {
    "name": "openvpn-gui"
   },
   {
    "name": "openvpn",
    "parentName": "openvpn-gui"
   }
  ],
  "service": "OpenVPNServiceInteractive"
 },
 {
  "id": "tailscale",
  "label": "Tailscale",
  "category": "vpn",
  "defaultGroup": "personal",
  "confidence": "verified",
  "match": [
   {
    "name": "tailscale-ipn"
   },
   {
    "name": "tailscaled",
    "serviceOnly": true
   }
  ],
  "service": "Tailscale"
 },
 {
  "id": "netbird",
  "label": "NetBird",
  "category": "vpn",
  "defaultGroup": "personal",
  "confidence": "check",
  "match": [
   {
    "name": "netbird"
   }
  ],
  "service": "NetBird"
 },
 {
  "id": "mullvad",
  "label": "Mullvad VPN",
  "category": "vpn",
  "defaultGroup": "personal",
  "confidence": "check",
  "match": [
   {
    "name": "mullvad-gui",
    "serviceOnly": true
   },
   {
    "name": "mullvad-daemon",
    "serviceOnly": true
   }
  ],
  "service": "MullvadVPN"
 },
 {
  "id": "protonvpn",
  "label": "Proton VPN",
  "category": "vpn",
  "defaultGroup": "personal",
  "confidence": "check",
  "match": [
   {
    "name": "ProtonVPN.Client"
   }
  ],
  "service": "ProtonVPNService"
 },
 {
  "id": "ivpn",
  "label": "IVPN",
  "category": "vpn",
  "defaultGroup": "personal",
  "confidence": "check",
  "match": [
   {
    "name": "ivpn"
   },
   {
    "name": "ivpn-service",
    "serviceOnly": true
   }
  ],
  "service": "IVPN"
 },
 {
  "id": "softether",
  "label": "SoftEther VPN Client",
  "category": "vpn",
  "defaultGroup": "personal",
  "confidence": "check",
  "match": [
   {
    "name": "vpncmgr"
   },
   {
    "name": "vpnclient"
   }
  ],
  "service": "SEVPNCLIENT"
 },
 {
  "id": "amnezia",
  "label": "AmneziaVPN",
  "category": "vpn",
  "defaultGroup": "personal",
  "confidence": "varies",
  "match": [
   {
    "name": "AmneziaVPN"
   },
   {
    "name": "openvpn",
    "parentName": "AmneziaVPN"
   },
   {
    "name": "wireguard",
    "parentName": "AmneziaVPN"
   }
  ],
  "service": "AmneziaVPN-service"
 },
 {
  "id": "outline",
  "label": "Outline",
  "category": "vpn",
  "defaultGroup": "personal",
  "confidence": "varies",
  "match": [
   {
    "name": "Outline"
   },
   {
    "name": "tun2socks"
   }
  ],
  "service": "OutlineService"
 },
 {
  "id": "pritunl",
  "label": "Pritunl Client",
  "category": "vpn",
  "defaultGroup": "personal",
  "confidence": "check",
  "match": [
   {
    "name": "pritunl-client"
   }
  ],
  "service": "pritunl-client-service"
 },
 {
  "id": "eduvpn",
  "label": "eduVPN",
  "category": "vpn",
  "defaultGroup": "personal",
  "confidence": "check",
  "match": [
   {
    "name": "eduVPN"
   },
   {
    "name": "openvpn",
    "parentName": "eduVPN"
   }
  ],
  "service": null
 },
 {
  "id": "windscribe",
  "label": "Windscribe",
  "category": "vpn",
  "defaultGroup": "personal",
  "confidence": "check",
  "match": [
   {
    "name": "Windscribe"
   }
  ],
  "service": "WindscribeService"
 },
 {
  "id": "eddie",
  "label": "Eddie (AirVPN)",
  "category": "vpn",
  "defaultGroup": "personal",
  "confidence": "check",
  "match": [
   {
    "name": "Eddie"
   },
   {
    "name": "openvpn",
    "parentName": "Eddie"
   }
  ],
  "service": null
 },
 {
  "id": "zerotier",
  "label": "ZeroTier One",
  "category": "vpn",
  "defaultGroup": "personal",
  "confidence": "check",
  "match": [
   {
    "name": "zerotier-one_x64",
    "serviceOnly": true
   }
  ],
  "service": "ZeroTierOneService"
 },
 {
  "id": "tinc",
  "label": "tinc",
  "category": "vpn",
  "defaultGroup": "personal",
  "confidence": "check",
  "match": [
   {
    "name": "tincd"
   }
  ],
  "service": null
 },
 {
  "id": "freelan",
  "label": "Freelan",
  "category": "vpn",
  "defaultGroup": "personal",
  "confidence": "check",
  "match": [
   {
    "name": "freelan"
   }
  ],
  "service": "freelan"
 },
 {
  "id": "amneziawg",
  "label": "AmneziaWG",
  "category": "vpn",
  "defaultGroup": "personal",
  "confidence": "varies",
  "match": [
   {
    "name": "AmneziaWG"
   }
  ],
  "service": null
 }
]
'@
        # <<< fallback-catalog
        $catalog = @($fallbackJson | ConvertFrom-Json)
    }
    $byId = @{}
    foreach ($c in $catalog) { $byId[$c.id] = $c }

    # пользовательский конфиг
    $user = $null
    if (Test-Path $ConfigPath) {
        try { $user = Get-Content $ConfigPath -Raw -Encoding UTF8 | ConvertFrom-Json }
        catch { $result.Logs += "config: не удалось прочитать $ConfigPath, использую дефолты ($($_.Exception.Message))" }
    }

    # пользовательские клиенты (customClients): слой поверх каталога, под clientOverrides
    if ($user -and $user.PSObject.Properties.Match('customClients').Count -gt 0 -and $user.customClients) {
        foreach ($cc in @($user.customClients)) {
            if (-not $cc -or -not $cc.id) { $result.Logs += 'config: запись customClients без id пропущена'; continue }
            $cid = [string]$cc.id
            if ($cid -notmatch '^[a-z0-9][a-z0-9-]{0,31}$') {
                $result.Logs += "config: customClients id '$cid' недопустим (нужны a-z, 0-9, дефис; до 32 символов), пропущен"
                continue
            }
            if ($byId.ContainsKey($cid)) {
                $result.Logs += "config: customClients id '$cid' совпадает с каталожным, пропущен (для правки каталожного клиента используйте clientOverrides)"
                continue
            }
            $cm = @()
            if ($cc.PSObject.Properties.Match('match').Count -gt 0) {
                foreach ($m in @($cc.match)) { if ($m -and $m.name) { $cm += $m } }
            }
            if (-not $cm) { $result.Logs += "config: customClients '$cid' без имён процессов в match, пропущен"; continue }
            $cgrp = 'personal'
            if ($cc.PSObject.Properties.Match('group').Count -gt 0 -and $cc.group -eq 'work') { $cgrp = 'work' }
            $clbl = $cid
            if ($cc.PSObject.Properties.Match('label').Count -gt 0 -and $cc.label) { $clbl = $cc.label }
            # Находка 07: редактор пишет services[] — монитор раньше читал только service
            $csvcs = @()
            if ($cc.PSObject.Properties.Match('services').Count -gt 0) {
                foreach ($s in @($cc.services)) { if ($s -and ([string]$s).Trim()) { $csvcs += [string]$s } }
            }
            $csvc = $null
            if (-not $csvcs -and $cc.PSObject.Properties.Match('service').Count -gt 0 -and $cc.service) { $csvc = $cc.service }
            $rec = [pscustomobject]@{ id=$cid; label=$clbl; defaultGroup=$cgrp; service=$csvc; match=$cm }
            if ($csvcs.Count -gt 0) { $rec | Add-Member -NotePropertyName services -NotePropertyValue $csvcs -Force }
            $byId[$cid] = $rec
            $result.Logs += "config: пользовательский клиент '$cid' ($cgrp)"
        }
    }

    # период сверки служб: 0 — только при старте, иначе 10..600
    $svcCheck = 60
    if ($user -and $user.PSObject.Properties.Match('serviceCheckSec').Count -gt 0 -and $null -ne $user.serviceCheckSec) {
        try {
            $sc = [int]$user.serviceCheckSec
            if ($sc -eq 0 -or ($sc -ge 10 -and $sc -le 600)) { $svcCheck = $sc }
            else { $result.Logs += "config: serviceCheckSec=$sc вне диапазона (0 или 10..600), применено 60" }
        } catch { $result.Logs += "config: serviceCheckSec не число, применено 60" }
    }
    $result.ServiceCheckSec = $svcCheck

    # grace period (новый ключ startupGraceSec, legacy StartupGraceSec)
    $grace = 10
    if ($user) {
        $g = $null
        if ($user.PSObject.Properties.Match('startupGraceSec').Count -gt 0) { $g = $user.startupGraceSec }
        if ($null -ne $g) {
            $gi = [int]$g
            if ($gi -ge 0 -and $gi -le 600) { $grace = $gi }
            else { $result.Logs += "config: startupGraceSec=$g вне диапазона 0..600, использую 10" }
        }
    }
    $result.GraceSec = $grace

    # активные клиенты (находка 25): явный пустой массив — «ничего не наблюдать»
    # (режим ожидания), состав по умолчанию — только если ключа activeClients нет вовсе
    # (старый конфиг) или конфига нет/не читается.
    $active = @()
    $hasActiveProp = $false
    if ($user -and $user.PSObject.Properties.Match('activeClients').Count -gt 0) {
        $hasActiveProp = $true
        foreach ($aid in @($user.activeClients)) { if ($aid -and ([string]$aid).Trim()) { $active += [string]$aid } }
    }
    if (-not $hasActiveProp) { $active = @($DefaultActive) }
    if ($active.Count -eq 0) {
        $result.Logs += 'config: наблюдаемых клиентов нет (activeClients пуст) — монитор в режиме ожидания'
    }

    # карта групп из config.groups
    $groupMap = @{}
    if ($user -and $user.PSObject.Properties.Match('groups').Count -gt 0 -and $user.groups) {
        foreach ($grp in $user.groups) {
            if ($grp.members) { foreach ($m in $grp.members) { $groupMap[$m] = $grp.id } }
        }
    }
    $overrides = $null
    if ($user -and $user.PSObject.Properties.Match('clientOverrides').Count -gt 0) { $overrides = $user.clientOverrides }

    $workNames     = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
    $personalNames = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
    $matcherSpecs = @(); $serviceApps = @(); $serviceNames = @(); $activeLabels = @(); $servicePolicies = @()

    foreach ($id in $active) {
        if (-not $byId.ContainsKey($id)) { $result.Logs += "config: неизвестный клиент '$id' пропущен"; continue }
        $c = $byId[$id]
        $match = $c.match; $label = $c.label
        # служб у программы может быть несколько: catalogue service + services, override заменяет список
        $services = @(Get-ServiceList $c)
        if ($overrides -and $overrides.PSObject.Properties.Match($id).Count -gt 0) {
            $o = $overrides.$id
            if ($o.PSObject.Properties.Match('match').Count -gt 0 -and $o.match) { $match = $o.match }
            if ($o.PSObject.Properties.Match('services').Count -gt 0 -or $o.PSObject.Properties.Match('service').Count -gt 0) {
                $services = @(Get-ServiceList $o)
            }
            if ($o.PSObject.Properties.Match('label').Count -gt 0 -and $o.label) { $label = $o.label }
        }
        # политика типа запуска службы: none — не трогать без явного согласия установщика
        $svcPolicy = 'none'
        if ($overrides -and $overrides.PSObject.Properties.Match($id).Count -gt 0) {
            $op = $overrides.$id
            if ($op.PSObject.Properties.Match('serviceStartup').Count -gt 0 -and $op.serviceStartup) { $svcPolicy = ([string]$op.serviceStartup).ToLowerInvariant() }
        }
        if ($svcPolicy -ne 'manual' -and $svcPolicy -ne 'auto' -and $svcPolicy -ne 'none') {
            $result.Logs += "config: недопустимая политика службы '$svcPolicy' у '$id', применена none"
            $svcPolicy = 'none'
        }
        $group = $null
        if ($groupMap.ContainsKey($id)) { $group = $groupMap[$id] }
        elseif ($c.defaultGroup) { $group = $c.defaultGroup }
        else { $group = 'personal' }
        if ($group -ne 'work' -and $group -ne 'personal') { $group = 'personal' }
        $activeLabels += $label

        $guiName = $null
        foreach ($m in $match) {
            $nm = $m.name
            if (-not $nm) { continue }
            if (-not $guiName) { $guiName = $nm }
            # Находка 68: serviceOnly-процессы (демоны служб) не идут в матчеры/имена —
            # иначе монитор гасит их, а служба перезапускает (kill-цикл).
            if ($m.PSObject.Properties.Match('serviceOnly').Count -gt 0 -and $m.serviceOnly) { continue }
            $pc = ''; $pn = ''; $cc = ''
            if ($m.PSObject.Properties.Match('pathContains').Count -gt 0 -and $m.pathContains) { $pc = $m.pathContains }
            if ($m.PSObject.Properties.Match('parentName').Count -gt 0 -and $m.parentName) { $pn = $m.parentName }
            if ($m.PSObject.Properties.Match('cmdlineContains').Count -gt 0 -and $m.cmdlineContains) { $cc = $m.cmdlineContains }
            # Находка 30: уточнения матчеров (pathContains/parentName/cmdlineContains)
            # действуют для обеих групп — work-матчеры тоже передаются в монитор.
            if ($group -eq 'work') {
                [void]$workNames.Add($nm)
                $matcherSpecs += ($id + "`t" + 'work' + "`t" + $nm + "`t" + $pc + "`t" + $pn + "`t" + $cc)
            } else {
                [void]$personalNames.Add($nm)
                $matcherSpecs += ($id + "`t" + 'personal' + "`t" + $nm + "`t" + $pc + "`t" + $pn + "`t" + $cc)
            }
        }
        foreach ($svc in @($services)) {
            if (-not $svc) { continue }
            if (-not $guiName) { continue }
            $serviceApps += $guiName; $serviceNames += [string]$svc; $servicePolicies += $svcPolicy
        }
    }

    # обученные правила
    $learnedSpecs = @()
    if ($user -and $user.PSObject.Properties.Match('learnedRules').Count -gt 0 -and $user.learnedRules) {
        foreach ($r in $user.learnedRules) {
            if (-not $r.action -or -not $r.name) { continue }
            $cid = ''; $grp = 'personal'; $pc = ''; $pn = ''
            if ($r.PSObject.Properties.Match('clientId').Count -gt 0 -and $r.clientId) { $cid = $r.clientId }
            if ($r.PSObject.Properties.Match('group').Count -gt 0 -and $r.group) { $grp = $r.group }
            if ($r.PSObject.Properties.Match('pathContains').Count -gt 0 -and $r.pathContains) { $pc = $r.pathContains }
            if ($r.PSObject.Properties.Match('parentName').Count -gt 0 -and $r.parentName) { $pn = $r.parentName }
            # Находка 55: ignore без pathContains матчил бы любой процесс с этим именем —
            # такое правило не передаём в монитор (monitor по имени — можно)
            if ([string]$r.action -eq 'ignore' -and -not ([string]$pc).Trim()) {
                $result.Logs += "config: learned ignore без pathContains для '$($r.name)' пропущен (матчил бы любой процесс с этим именем)"
                continue
            }
            $learnedSpecs += ($r.action + "`t" + $cid + "`t" + $grp + "`t" + $r.name + "`t" + $pc + "`t" + $pn)
        }
    }

    $result.WorkNames     = @($workNames)
    $result.PersonalNames = @($personalNames)
    $result.MatcherSpecs  = $matcherSpecs
    $result.LearnedSpecs  = $learnedSpecs
    $result.ServiceApps   = $serviceApps
    $result.ServiceNames  = $serviceNames
    $result.ServicePolicies = $servicePolicies
    $result.ActiveLabels  = $activeLabels
    return $result
}

# --- Политика служб: чистая логика (проверяется харнессом tools/service-policy-test.ps1) ---

# Значение реестра Start -> имя типа запуска: 2=авто, 3=вручную, 4=отключена.
function Convert-ServiceStartValue {
    param([int]$Start, [int]$Delayed = 0)
    switch ($Start) {
        2 { if ($Delayed -eq 1) { 'AutomaticDelayed' } else { 'Automatic' } }
        3 { 'Manual' }
        4 { 'Disabled' }
        default { 'Unknown' }
    }
}

# Антифлап: не более Limit попыток за WindowSec; после исчерпания — пауза до последней попытки + WindowSec.
function Test-ServiceAttemptAllowed {
    param([double[]]$Attempts, [double]$Now, [int]$Limit = 3, [int]$WindowSec = 600)
    $recent = @($Attempts | Where-Object { ($Now - $_) -lt $WindowSec })
    if ($recent.Count -lt $Limit) { return @{ Allowed = $true; RetryAfterSec = 0; Recent = $recent.Count } }
    $last = [double](($recent | Measure-Object -Maximum).Maximum)
    $wait = [int][Math]::Ceiling($WindowSec - ($Now - $last))
    if ($wait -lt 0) { $wait = 0 }
    return @{ Allowed = $false; RetryAfterSec = $wait; Recent = $recent.Count }
}

# Тип запуска из реестра службы; 'Missing' — службы нет.
function Get-ServiceStartupType {
    param([string]$Name)
    try {
        $p = Get-ItemProperty -Path "HKLM:\SYSTEM\CurrentControlSet\Services\$Name" -ErrorAction Stop
        $delayed = 0
        if ($p.PSObject.Properties.Match('DelayedAutostart').Count -gt 0 -and $p.DelayedAutostart) { $delayed = [int]$p.DelayedAutostart }
        return Convert-ServiceStartValue -Start ([int]$p.Start) -Delayed $delayed
    } catch { return 'Missing' }
}

$DataFileNames = @('config.json', 'config.json.bak', 'config.json.tmp', 'launchers.json',
                  'learned-rules.txt', 'pending-decision.json', 'monitor.log', 'stats.log', 'tray.log', 'editor.log')

# Test-UsersRule, Get-ScriptWriteDenyRights, Test-AclRuleSame — в AppArbiter.Acl.ps1 (общая схема ACL, находка 29).

function Update-DataFileAcl {
    $changes = @()
    $users = $null
    try { $users = New-Object System.Security.Principal.SecurityIdentifier 'S-1-5-32-545' } catch { return }
    try {
        $acl = Get-Acl -Path $LogDir
        $dirty = $false
        # Эталонный набор прав Users на папку данных. Сверяемся с ним, а не «ищем
        # право записи по битам»: CreateFiles входит в маску Write, поэтому прежняя
        # проверка снимала собственное правило «чтение + создание файлов» и добавляла
        # его заново каждый тик (в monitor.log — бесконечные строки acl:).
        # Эталонный набор — из AppArbiter.Acl.ps1 (один для монитора и установщика).
        $desired = @(Get-ArbDataFolderRules $users)
        $current = @()
        foreach ($r in @($acl.Access)) {
            if ($r.AccessControlType -eq 'Allow' -and -not $r.IsInherited -and (Test-UsersRule $r)) { $current += $r }
        }
        $inOrder = $acl.AreAccessRulesProtected -and (@($current).Count -eq @($desired).Count)
        if ($inOrder) {
            foreach ($d in $desired) {
                $found = $false
                foreach ($c in $current) { if (Test-AclRuleSame $c $d) { $found = $true; break } }
                if (-not $found) { $inOrder = $false; break }
            }
        }
        if (-not $inOrder) {
            # наследуемые ACE снимаются только после отключения наследования с копированием
            if (-not $acl.AreAccessRulesProtected) { $acl.SetAccessRuleProtection($true, $true) }
            foreach ($r in @($acl.Access)) {
                if ($r.AccessControlType -eq 'Allow' -and (Test-UsersRule $r)) { [void]$acl.RemoveAccessRuleSpecific($r) }
            }
            foreach ($d in $desired) { $acl.AddAccessRule($d) }
            $dirty = $true
            $changes += 'папка: права Users приведены к эталону (чтение+создание, записи в скрипты нет)'
        }
        if ($dirty) { Set-Acl -Path $LogDir -AclObject $acl }
    } catch { [ProcessGuard]::Log("ERROR: acl папки данных: $($_.Exception.Message)"); return }

    # Deny записи на runtime-скрипты (включая AppArbiterShortcuts.ps1) и на лаунчер,
    # затем проверка RX/Deny лаунчера (находка 03) — обе в AppArbiter.Acl.ps1.
    foreach ($n in @(Protect-ArbScripts $LogDir { param($m) [ProcessGuard]::Log($m) })) {
        $changes += "$n : запрет записи для Users"
    }
    foreach ($c in @(Update-ArbLauncherScriptAcl $LogDir { param($m) [ProcessGuard]::Log($m) })) { $changes += $c }

    $files = @()
    foreach ($n in $DataFileNames) { $files += (Join-Path $LogDir $n) }
    $files += @(Get-ChildItem -Path $LogDir -Filter '*.log' -File -ErrorAction SilentlyContinue | ForEach-Object { $_.FullName })
    foreach ($f in $files) {
        if (-not (Test-Path -LiteralPath $f)) { continue }
        try {
            $facl = Get-Acl -Path $f
            $hasMod = $false
            foreach ($r in @($facl.Access)) {
                if ($r.AccessControlType -eq 'Allow' -and (Test-UsersRule $r) -and
                    (($r.FileSystemRights -band [System.Security.AccessControl.FileSystemRights]::Modify) -eq [System.Security.AccessControl.FileSystemRights]::Modify)) { $hasMod = $true }
            }
            if (-not $hasMod) {
                $rule = New-Object System.Security.AccessControl.FileSystemAccessRule($users,
                    [System.Security.AccessControl.FileSystemRights]::Modify,
                    [System.Security.AccessControl.InheritanceFlags]::None,
                    [System.Security.AccessControl.PropagationFlags]::None,
                    [System.Security.AccessControl.AccessControlType]::Allow)
                $facl.AddAccessRule($rule)
                Set-Acl -Path $f -AclObject $facl
                $changes += "$(Split-Path $f -Leaf): Users Modify"
            }
        } catch { [ProcessGuard]::Log("ERROR: acl $f : $($_.Exception.Message)") }
    }
    foreach ($c in $changes) { [ProcessGuard]::Log("acl: $c") }
}

$script:SvcAttempts = @{}
$script:SvcWarned = @{}

# Чистое решение по службе (находка 28): какой тип запуска держать при политике.
#   manual — держать «Вручную» (и гасить без клиента: idle-политика);
#   auto   — держать «Автоматически» (AutomaticDelayed тоже считается автозапуском;
#            idle-политика к auto НЕ применяется — служба стартует с системой);
#   none / прочее — не трогать.
# Возвращает '' (ничего не делать) или целевой тип: 'Manual' | 'Automatic'.
function Get-ServicePolicyTarget {
    param([string]$Policy, [string]$CurrentType)
    if ($CurrentType -eq 'Missing') { return '' }
    if ($Policy -eq 'manual') {
        if ($CurrentType -eq 'Manual') { return '' }
        return 'Manual'
    }
    if ($Policy -eq 'auto') {
        if ($CurrentType -eq 'Automatic' -or $CurrentType -eq 'AutomaticDelayed') { return '' }
        return 'Automatic'
    }
    return ''
}

# Сверка типа запуска служб с политикой (manual и auto; none не трогает).
function Invoke-ServicePolicySweep {
    $names = @($cfg.ServiceNames)
    $policies = @($cfg.ServicePolicies)
    for ($i = 0; $i -lt $names.Count; $i++) {
        $name = $names[$i]
        $policy = 'none'
        if ($i -lt $policies.Count) { $policy = $policies[$i] }
        if ($policy -ne 'manual' -and $policy -ne 'auto') { continue }
        $type = Get-ServiceStartupType -Name $name
        $target = Get-ServicePolicyTarget $policy $type
        if (-not $target) { continue }
        $wantRu = '«Вручную»'
        if ($target -eq 'Automatic') { $wantRu = '«Автоматически»' }
        if (-not $script:SvcAttempts.ContainsKey($name)) { $script:SvcAttempts[$name] = New-Object 'System.Collections.Generic.List[double]' }
        $now = [double](Get-Date -UFormat %s)
        $chk = Test-ServiceAttemptAllowed -Attempts @($script:SvcAttempts[$name]) -Now $now
        if (-not $chk.Allowed) {
            if (-not $script:SvcWarned.ContainsKey($name)) {
                $script:SvcWarned[$name] = $true
                [ProcessGuard]::Log("service-policy: не удалось удержать тип $wantRu для $name (клиент сбрасывает его), пауза $($chk.RetryAfterSec) с")
            }
            continue
        }
        $script:SvcAttempts[$name].Add($now)
        [void]$script:SvcWarned.Remove($name)
        try {
            Set-Service -Name $name -StartupType $target -ErrorAction Stop
            [ProcessGuard]::Log("service-policy: $name тип запуска $type -> $target")
        } catch {
            [ProcessGuard]::Log("ERROR: service-policy $name не удалось задать ${target}: $($_.Exception.Message)")
        }
    }
    [void][ServiceManager]::ReconcileIdle()
}

# Находка 10: изменился ли файл обученных правил относительно сохранённого штампа.
function Test-LearnedFileChanged([string]$Path, [DateTime]$CachedStamp) {
    if (-not $Path) { return $false }
    if (-not (Test-Path -LiteralPath $Path)) { return $false }
    try { $stamp = (Get-Item -LiteralPath $Path).LastWriteTimeUtc } catch { return $false }
    return ($stamp -ne $CachedStamp)
}

# Находка 10: живое перечитывание learned-rules.txt (трей обновляет файл при ответе на
# диалог «неоднозначное ядро»). Вызывается из watchdog-цикла каждые 5 секунд.
$script:LearnedStamp = [DateTime]::MinValue
function Update-LearnedRules {
    if (-not (Test-LearnedFileChanged $LearnedPath $script:LearnedStamp)) { return $false }
    try { $script:LearnedStamp = (Get-Item -LiteralPath $LearnedPath).LastWriteTimeUtc } catch { return $false }
    $n = [ProcessGuard]::ReloadLearned()
    [ProcessGuard]::Log("learned rules reloaded: $n")
    return $true
}

$cfg = Resolve-AppConfig
$ConfigGraceSec = $cfg.GraceSec
# кэш обученных правил для живого перечитывания монитором (трей обновляет его при ответе)
try { $cfg.LearnedSpecs | Set-Content -Path $LearnedPath -Encoding UTF8 }
catch { $cfg.Logs += "config: не удалось записать $LearnedPath ($($_.Exception.Message))" }

Add-Type -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Management;
using System.Text;
using System.Threading;
using System.Windows.Forms;
using System.ServiceProcess;

public static class ProcessGuard
{
    private class Matcher { public string Group, ClientId, Name, PathContains, ParentName, CmdlineContains; }
    private class Learned { public string Action, ClientId, Group, Name, PathContains, ParentName; }

    private static HashSet<string> _workNames;
    private static HashSet<string> _personalNames;
    private static List<Matcher> _matchers = new List<Matcher>();
    private static List<Learned> _learned = new List<Learned>();
    private static string _pendingPath;
    private static string _learnedPath;
    private static ManagementEventWatcher _watcher;
    private static readonly object _watcherLock = new object();
    private static bool _powerHooked;
    private static readonly object _logLock = new object();
    private static readonly object _learnedLock = new object();
    private static readonly object _fileLock = new object();
    private static HashSet<int> _reportInProgress = new HashSet<int>();

    public static void Log(string message)
    {
        string logDir = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.CommonApplicationData), "AppArbiter");
        string logPath = Path.Combine(logDir, "monitor.log");
        string line = DateTime.Now.ToString("yyyy-MM-dd HH:mm:ss.fff") + "  [arb]  " + message + Environment.NewLine;
        lock (_logLock)
        {
            try
            {
                if (!Directory.Exists(logDir)) Directory.CreateDirectory(logDir);
                var fi = new FileInfo(logPath);
                if (fi.Exists && fi.Length > 1048576)
                {
                    string stamp = DateTime.Now.ToString("yyyyMMdd-HHmmss");
                    File.Move(logPath, Path.Combine(logDir, "monitor-" + stamp + ".log"));
                }
                File.AppendAllText(logPath, line, new UTF8Encoding(true));
            }
            catch { }
        }
    }

    public static void LogStat(string victim)
    {
        string logDir = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.CommonApplicationData), "AppArbiter");
        string statsPath = Path.Combine(logDir, "stats.log");
        string line = DateTime.Now.ToString("yyyy-MM-dd HH:mm:ss") + "  " + victim + Environment.NewLine;
        lock (_logLock)
        {
            try
            {
                if (!Directory.Exists(logDir)) Directory.CreateDirectory(logDir);
                File.AppendAllText(statsPath, line, new UTF8Encoding(true));
            }
            catch { }
        }
    }

    private static string GetBaseName(string fileName)
    {
        return fileName.EndsWith(".exe", StringComparison.OrdinalIgnoreCase)
            ? fileName.Substring(0, fileName.Length - 4) : fileName;
    }

    // Перечитывание обученных правил из learned-rules.txt (находка 10): вызывается при
    // старте и живо из watchdog-цикла, когда трей дописал файл после ответа пользователя.
    // Ссылка _learned заменяется под _learnedLock; читатели (события WMI) видят либо
    // старый, либо новый неизменяемый список — без гонок.
    private static int LoadLearned()
    {
        var list = new List<Learned>();
        try
        {
            if (File.Exists(_learnedPath))
            {
                DateTime before = File.GetLastWriteTimeUtc(_learnedPath);
                for (int attempt = 0; attempt < 3; attempt++)
                {
                    list.Clear();
                    foreach (var line in File.ReadAllLines(_learnedPath))
                    {
                        if (string.IsNullOrWhiteSpace(line)) continue;
                        var p = line.Split('\t');
                        if (p.Length < 6) continue;
                        list.Add(new Learned { Action = p[0], ClientId = p[1], Group = p[2], Name = p[3], PathContains = p[4], ParentName = p[5] });
                    }
                    // файл могли дописывать во время чтения — перечитаем, если штамп сменился
                    if (!File.Exists(_learnedPath) || File.GetLastWriteTimeUtc(_learnedPath) == before) break;
                    before = File.GetLastWriteTimeUtc(_learnedPath);
                }
            }
        }
        catch { }
        lock (_learnedLock) { _learned = list; }
        return list.Count;
    }

    // Живое перечитывание по запросу (watchdog-цикл PS-части). Возвращает число правил.
    public static int ReloadLearned()
    {
        return LoadLearned();
    }

    public static void Start(string[] workNames, string[] personalNames, string[] matcherSpecs, string[] learnedSpecs, string pendingPath, string learnedPath)
    {
        _pendingPath = pendingPath;
        _learnedPath = learnedPath;
        _workNames = new HashSet<string>(workNames ?? new string[0], StringComparer.OrdinalIgnoreCase);
        _personalNames = new HashSet<string>(personalNames ?? new string[0], StringComparer.OrdinalIgnoreCase);

        _matchers = new List<Matcher>();
        if (matcherSpecs != null)
        {
            foreach (var s in matcherSpecs)
            {
                var p = s.Split('\t');
                if (p.Length < 6) continue;
                _matchers.Add(new Matcher { Group = p[1], ClientId = p[0], Name = p[2], PathContains = p[3], ParentName = p[4], CmdlineContains = p[5] });
            }
        }
        // Находка 30: у рабочих имён без матчеров (старый формат matcherSpecs) синтезируем
        // голый матчер — имя без уточнений совпадает с процессом при любом пути.
        if (workNames != null)
        {
            foreach (var wn in workNames)
            {
                bool hasWork = false;
                foreach (var m in _matchers)
                {
                    if (string.Equals(m.Group, "work", StringComparison.OrdinalIgnoreCase) && string.Equals(m.Name, wn, StringComparison.OrdinalIgnoreCase)) { hasWork = true; break; }
                }
                if (!hasWork) _matchers.Add(new Matcher { Group = "work", ClientId = "", Name = wn, PathContains = "", ParentName = "", CmdlineContains = "" });
            }
        }

        LoadLearned();
        if (_learned.Count == 0 && learnedSpecs != null)
        {
            foreach (var s in learnedSpecs)
            {
                var p = s.Split('\t');
                if (p.Length < 6) continue;
                _learned.Add(new Learned { Action = p[0], ClientId = p[1], Group = p[2], Name = p[3], PathContains = p[4], ParentName = p[5] });
            }
        }

        HookPowerEvents();
        // CheckInitialState вызывается внутри RestartWatcher после каждой (пере)подписки
        // (находка 26: старты в «мёртвом» окне подписки не проверялись).
        RestartWatcher("start");
    }

    // Пересоздание WMI-подписки из текущих активных имён.
    // Нужно после сна/гибернации и при неожиданной остановке подписки:
    // ManagementEventWatcher переживает suspend, но события больше не доставляются.
    public static void RestartWatcher(string reason)
    {
        lock (_watcherLock)
        {
            var all = new HashSet<string>(_workNames ?? new HashSet<string>(), StringComparer.OrdinalIgnoreCase);
            if (_personalNames != null) foreach (var n in _personalNames) all.Add(n);

            bool hadWatcher = (_watcher != null);
            if (_watcher != null)
            {
                // Обработчики снимаем ДО Stop(): иначе штатная остановка приходит
                // в OnWatcherStopped как авария (CallCanceled) и запускает второе
                // восстановление, оставляя в памяти лишний вотчер.
                try { _watcher.Stopped -= OnWatcherStopped; } catch { }
                try { _watcher.EventArrived -= OnProcessStart; } catch { }
                try { _watcher.Stop(); } catch { }
                try { _watcher.Dispose(); } catch { }
                _watcher = null;
            }

            if (all.Count == 0) { Log("guard: нет активных клиентов, WMI-подписка не создана"); return; }

            var parts = new List<string>();
            foreach (var n in all) parts.Add("ProcessName='" + n.Replace("'", "''") + ".exe'");
            string wql = "SELECT * FROM Win32_ProcessStartTrace WHERE " + string.Join(" OR ", parts);
            try
            {
                var w = new ManagementEventWatcher(new WqlEventQuery(wql));
                w.EventArrived += OnProcessStart;
                w.Stopped += OnWatcherStopped;
                w.Start();
                _watcher = w;
                // Штатный цикл watchdog не логируем: иначе строка раз в минуту
                // вытесняет конфликты из 100-строчного окна, которое читает трей.
                if (reason != "watchdog" || !hadWatcher)
                    Log("WMI subscription active (" + all.Count + " process names; reason=" + reason + ")");
                // Находка 26: между смертью подписки и пересозданием (watchdog — до 60 с)
                // события старта терялись; после пересоздания сверяем текущее состояние,
                // иначе запущенный в этом окне личный VPN выживал неопределённо долго.
                CheckInitialState();
                if (reason != "watchdog")
                    Log("watchdog: resubscribed (" + reason + "), initial check done");
            }
            catch (Exception ex) { Log("ERROR: WMI subscription failed (" + reason + "): " + ex.Message); }
        }
    }

    // Подписка умерла (например, перезапущен WMI-сервис) — пересоздаём.
    private static void OnWatcherStopped(object sender, StoppedEventArgs e)
    {
        Log("WMI subscription stopped unexpectedly: " + (e != null ? Convert.ToString(e.Status) : "unknown"));
        try { RestartWatcher("stopped-event"); }
        catch (Exception ex) { Log("ERROR: watcher restart failed: " + ex.Message); }
    }

    // Выход из сна: подписка не переживает suspend, восстанавливаем её и закрываем окно конфликта.
    private static void HookPowerEvents()
    {
        if (_powerHooked) return;
        try
        {
            Microsoft.Win32.SystemEvents.PowerModeChanged += OnPowerModeChanged;
            _powerHooked = true;
            Log("power-mode hook installed (resume recovery)");
        }
        catch (Exception ex) { Log("ERROR: power-mode hook failed: " + ex.Message); }
    }

    private static void OnPowerModeChanged(object sender, Microsoft.Win32.PowerModeChangedEventArgs e)
    {
        try
        {
            if (e.Mode != Microsoft.Win32.PowerModes.Resume) return;
            Log("power: resume detected, rebuilding WMI subscription");
            RestartWatcher("resume");
        }
        catch (Exception ex) { Log("ERROR in resume handler: " + ex.Message); }
    }

    // Признаки процесса из Win32_Process (только при совпадении имени).
    private static void ResolveProcess(int pid, out string path, out string parentName, out string cmdline)
    {
        path = ""; parentName = ""; cmdline = "";
        try
        {
            using (var s = new ManagementObjectSearcher("SELECT ExecutablePath,ParentProcessId,CommandLine FROM Win32_Process WHERE ProcessId=" + pid))
            using (var col = s.Get())
            {
                foreach (ManagementObject mo in col)
                {
                    path = Convert.ToString(mo["ExecutablePath"] ?? "");
                    cmdline = Convert.ToString(mo["CommandLine"] ?? "");
                    int ppid = 0;
                    int.TryParse(Convert.ToString(mo["ParentProcessId"] ?? "0"), out ppid);
                    if (ppid > 0) parentName = GetProcessNameById(ppid);
                    break;
                }
            }
        }
        catch { }
    }

    private static string GetProcessNameById(int pid)
    {
        try
        {
            using (var s = new ManagementObjectSearcher("SELECT Name FROM Win32_Process WHERE ProcessId=" + pid))
            using (var col = s.Get())
            {
                foreach (ManagementObject mo in col) return GetBaseName(Convert.ToString(mo["Name"] ?? ""));
            }
        }
        catch { }
        return "";
    }

    private static bool FieldMatch(string constraint, string value, bool isContains)
    {
        if (string.IsNullOrEmpty(constraint)) return true;
        if (value == null) value = "";
        if (isContains) return value.IndexOf(constraint, StringComparison.OrdinalIgnoreCase) >= 0;
        return string.Equals(value, constraint, StringComparison.OrdinalIgnoreCase);
    }

    private static bool MatcherMatches(Matcher m, string name, string path, string parentName, string cmdline)
    {
        if (!string.Equals(m.Name, name, StringComparison.OrdinalIgnoreCase)) return false;
        return FieldMatch(m.PathContains, path, true)
            && FieldMatch(m.ParentName, parentName, false)
            && FieldMatch(m.CmdlineContains, cmdline, true);
    }

    private static bool LearnedMatches(Learned r, string name, string path, string parentName)
    {
        if (!string.Equals(r.Name, name, StringComparison.OrdinalIgnoreCase)) return false;
        return FieldMatch(r.PathContains, path, true) && FieldMatch(r.ParentName, parentName, false);
    }

    // Атрибуция личного процесса: "ignore" | "personal" | "ambiguous".
    private static string Attribute(int pid, string name)
    {
        string path, parentName, cmdline;
        ResolveProcess(pid, out path, out parentName, out cmdline);
        // Находка 55: ignore без пути не действует — иначе правило по одному имени
        // отключило бы защиту для всех процессов с таким именем
        foreach (var r in _learned) if (r.Action == "ignore" && !string.IsNullOrEmpty(r.PathContains) && LearnedMatches(r, name, path, parentName)) return "ignore";
        foreach (var r in _learned) if (r.Action == "monitor" && LearnedMatches(r, name, path, parentName)) return "personal";
        foreach (var m in _matchers) if (!string.Equals(m.Group, "work", StringComparison.OrdinalIgnoreCase) && MatcherMatches(m, name, path, parentName, cmdline)) return "personal";
        return "ambiguous";
    }

    // 1.20.86: процесс службы (Session 0) никогда не убивается ProcessGuard и не
    // считается запущенным GUI-клиентом. Убийство процесса службы SCM воспринимает
    // как сбой и (при recovery) перезапускает службу — получался цикл «конфликт →
    // taskkill → рестарт службы через минуту → конфликт». Службами управляет только
    // ServiceManager через ServiceController (Start/Stop).
    private static readonly HashSet<string> _serviceSkipLogged = new HashSet<string>(StringComparer.OrdinalIgnoreCase);

    private static bool IsServiceSession(int pid)
    {
        try
        {
            using (var p = Process.GetProcessById(pid))
            {
                return p.SessionId == 0;
            }
        }
        catch { return false; }
    }

    private static void NoteServiceProcess(string name, int pid)
    {
        lock (_serviceSkipLogged)
        {
            if (!_serviceSkipLogged.Add(name)) return;
        }
        Log("service-process: пропуск '" + name + "' (pid=" + pid + ") — процесс службы (Session 0), им управляет ServiceManager");
    }

    private static bool IsRunning(string processName)
    {
        try
        {
            foreach (var proc in Process.GetProcessesByName(processName))
            {
                int pid = proc.Id;
                proc.Dispose();
                if (!IsServiceSession(pid)) return true;
            }
            return false;
        }
        catch { return false; }
    }

    // Находка 30: процесс считается рабочим, только если подходит под work-матчер
    // (имя + уточнения); голое имя без уточнений совпадает с любым путём.
    private static bool GroupMatchersMatch(string group, string name, string path, string parentName, string cmdline)
    {
        foreach (var m in _matchers)
        {
            if (!string.Equals(m.Group, group, StringComparison.OrdinalIgnoreCase)) continue;
            if (MatcherMatches(m, name, path, parentName, cmdline)) return true;
        }
        return false;
    }

    private static bool WorkProcessMatches(int pid, string name)
    {
        string path, parentName, cmdline;
        ResolveProcess(pid, out path, out parentName, out cmdline);
        return GroupMatchersMatch("work", name, path, parentName, cmdline);
    }

    private static bool WorkRunning()
    {
        foreach (var n in _workNames)
        {
            Process[] procs;
            try { procs = Process.GetProcessesByName(n); } catch { continue; }
            foreach (var proc in procs)
            {
                int pid = proc.Id;
                proc.Dispose();
                if (IsServiceSession(pid)) continue;
                if (WorkProcessMatches(pid, n)) return true;
            }
        }
        return false;
    }

    private static void OnProcessStart(object sender, EventArrivedEventArgs e)
    {
        try
        {
            string name = GetBaseName(Convert.ToString(e.NewEvent.Properties["ProcessName"].Value));
            int pid = Convert.ToInt32(e.NewEvent.Properties["ProcessID"].Value);
            if (IsServiceSession(pid)) { NoteServiceProcess(name, pid); return; }

            if (_workNames.Contains(name))
            {
                // Находка 30: для work уточнения матчера тоже обязательны.
                if (WorkProcessMatches(pid, name))
                {
                    Log("start: " + name + " (pid=" + pid + ")");
                    // Новичок — жертва: если личная группа уже работает, закрываем рабочий запуск, а не гасим уже работающий личный VPN (приоритет у запущенной группы).
                    if (PersonalRunning()) { KillNewcomer(pid, name); return; }
                    CheckInitialState();
                    return;
                }
                if (!_personalNames.Contains(name))
                {
                    Log("start: " + name + " (pid=" + pid + ") — не совпал с уточнениями рабочего матчера");
                    CheckInitialState();
                    return;
                }
            }
            if (_personalNames.Contains(name))
            {
                Log("start: " + name + " (pid=" + pid + ")");
                if (WorkRunning()) HandlePersonal(pid, name);
                CheckInitialState();
            }
        }
        catch (Exception ex) { Log("ERROR in event handler: " + ex.Message); }
    }

    // Личный процесс при активной рабочей группе: убить (конфликт) либо kill-first для неоднозначного.
    private static void HandlePersonal(int pid, string name)
    {
        if (IsServiceSession(pid)) { NoteServiceProcess(name, pid); return; }
        string attr = Attribute(pid, name);
        if (attr == "ignore") { Log("learned-ignore: '" + name + "' (pid=" + pid + ")"); return; }
        if (attr == "ambiguous") { KillFirstAmbiguous(pid, name); return; }
        KillAndWarn(pid, name);
    }

    private static void KillFirstAmbiguous(int pid, string name)
    {
        if (IsServiceSession(pid)) { NoteServiceProcess(name, pid); return; }
        lock (_reportInProgress)
        {
            if (_reportInProgress.Contains(pid)) return;
            _reportInProgress.Add(pid);
        }
        try
        {
            string path, parentName, cmdline;
            ResolveProcess(pid, out path, out parentName, out cmdline);
            bool killed = KillTree(pid);
            if (!killed) { Log("kill-first: could not kill ambiguous '" + name + "' pid=" + pid); return; }
            Log("conflict: victim='" + name + "' (pid=" + pid + ") [ambiguous, kill-first]");
            LogStat(name);
            WritePending(pid, name, path, parentName);
            ReportConflict(name);
        }
        finally { lock (_reportInProgress) { _reportInProgress.Remove(pid); } }
    }

    private static string JsonEsc(string s)
    {
        if (s == null) return "";
        var sb = new StringBuilder();
        foreach (char c in s)
        {
            switch (c)
            {
                case '"': sb.Append("\\\""); break;
                case '\\': sb.Append("\\\\"); break;
                case '\b': sb.Append("\\b"); break;
                case '\f': sb.Append("\\f"); break;
                case '\n': sb.Append("\\n"); break;
                case '\r': sb.Append("\\r"); break;
                case '\t': sb.Append("\\t"); break;
                default:
                    if (c < 32) sb.Append("\\u").Append(((int)c).ToString("x4"));
                    else sb.Append(c);
                    break;
            }
        }
        return sb.ToString();
    }

    private static void WritePending(int pid, string name, string path, string parentName)
    {
        try
        {
            lock (_fileLock)
            {
                if (File.Exists(_pendingPath)) return; // одно решение за раз
                string folder = "";
                try { if (!string.IsNullOrEmpty(path)) folder = Path.GetDirectoryName(path); } catch { }
                string json = "{\n"
                    + "  \"name\": \"" + JsonEsc(name) + "\",\n"
                    + "  \"pid\": " + pid + ",\n"
                    + "  \"path\": \"" + JsonEsc(path) + "\",\n"
                    + "  \"folder\": \"" + JsonEsc(folder) + "\",\n"
                    + "  \"parentName\": \"" + JsonEsc(parentName) + "\",\n"
                    + "  \"time\": \"" + DateTime.Now.ToString("yyyy-MM-dd HH:mm:ss") + "\"\n"
                    + "}\n";
                File.WriteAllText(_pendingPath, json, new UTF8Encoding(true));
                Log("pending-decision записан для '" + name + "' (pid=" + pid + ")");
            }
        }
        catch (Exception ex) { Log("ERROR: не удалось записать pending-decision: " + ex.Message); }
    }

    private static void CheckInitialState()
    {
        try
        {
            if (!WorkRunning()) return;
            foreach (var name in _personalNames)
            {
                Process[] procs;
                try { procs = Process.GetProcessesByName(name); } catch { continue; }
                foreach (var proc in procs)
                {
                    int pid = proc.Id;
                    proc.Dispose();
                    if (IsServiceSession(pid)) { NoteServiceProcess(name, pid); continue; }
                    HandlePersonal(pid, name);
                }
            }
        }
        catch (Exception ex) { Log("ERROR in initial check: " + ex.Message); }
    }

    // Личная группа уже работает? (learned-ignore не считается — это не наш клиент.)
    private static bool PersonalRunning()
    {
        foreach (var name in _personalNames)
        {
            Process[] procs;
            try { procs = Process.GetProcessesByName(name); } catch { continue; }
            foreach (var proc in procs)
            {
                int p = proc.Id;
                proc.Dispose();
                if (IsServiceSession(p)) continue;
                if (Attribute(p, name) == "ignore") continue;
                return true;
            }
        }
        return false;
    }

    // Программа рабочей группы стартует при работающем личном VPN: новичок — жертва.
    private static void KillNewcomer(int pid, string name)
    {
        if (IsServiceSession(pid)) { NoteServiceProcess(name, pid); return; }
        lock (_reportInProgress)
        {
            if (_reportInProgress.Contains(pid)) return;
            _reportInProgress.Add(pid);
        }
        try
        {
            bool killed = KillTree(pid);
            if (!killed) { Log("ERROR: could not kill newcomer '" + name + "' pid=" + pid); return; }
            Log("conflict: victim='" + name + "' (pid=" + pid + ") [newcomer]");
            LogStat(name);
            ReportConflict(name);
        }
        finally { lock (_reportInProgress) { _reportInProgress.Remove(pid); } }
    }

    private static void KillAndWarn(int pid, string name)
    {
        if (IsServiceSession(pid)) { NoteServiceProcess(name, pid); return; }
        lock (_reportInProgress)
        {
            if (_reportInProgress.Contains(pid)) return;
            _reportInProgress.Add(pid);
        }
        try
        {
            bool killed = KillTree(pid);
            if (!killed) { Log("ERROR: could not kill '" + name + "' pid=" + pid); return; }
            Log("conflict: victim='" + name + "' (pid=" + pid + ")");
            LogStat(name);
            ReportConflict(name);
        }
        finally { lock (_reportInProgress) { _reportInProgress.Remove(pid); } }
    }

    private static bool KillTree(int pid)
    {
        try
        {
            var psi = new ProcessStartInfo("taskkill.exe", "/F /T /PID " + pid)
            {
                CreateNoWindow = true, UseShellExecute = false,
                RedirectStandardOutput = true, RedirectStandardError = true
            };
            using (var p = Process.Start(psi))
            {
                p.WaitForExit(5000);
                return p.HasExited && p.ExitCode == 0;
            }
        }
        catch { return false; }
    }

    // Одно окно на серию убийств одного конфликта: жертвы копятся ~0,7 с и
    // перечисляются в одном MessageBox; пока окно на экране, новых окон нет.
    private static readonly object _warnLock = new object();
    private static readonly List<string> _warnVictims = new List<string>();
    private static bool _warnLoopActive;

    private static void ReportConflict(string victim)
    {
        lock (_warnLock)
        {
            if (!_warnVictims.Contains(victim)) _warnVictims.Add(victim);
            if (_warnLoopActive) return;
            _warnLoopActive = true;
        }
        var t = new Thread(WarnLoop);
        t.SetApartmentState(ApartmentState.STA);
        t.IsBackground = true;
        t.Start();
    }

    private static void WarnLoop()
    {
        try
        {
            Thread.Sleep(700);
            while (true)
            {
                List<string> victims;
                lock (_warnLock)
                {
                    if (_warnVictims.Count == 0) { _warnLoopActive = false; return; }
                    victims = new List<string>(_warnVictims);
                    _warnVictims.Clear();
                }
                try
                {
                    string msg = "Обнаружен конфликт рабочей и личной сети." + Environment.NewLine + Environment.NewLine
                        + "Закрыто: " + string.Join(", ", victims.ToArray()) + Environment.NewLine + Environment.NewLine
                        + "Одновременно могут работать программы только одной группы. "
                        + "Приоритет у уже запущенной группы — новая программа закрывается.";
                    MessageBox.Show(msg, "AppArbiter", MessageBoxButtons.OK, MessageBoxIcon.Warning,
                        MessageBoxDefaultButton.Button1, (MessageBoxOptions)0x40000);
                }
                catch { }
            }
        }
        catch
        {
            lock (_warnLock) { _warnLoopActive = false; }
        }
    }
}

public static class ServiceManager
{
    private class Rule
    {
        public string AppName;
        public string ServiceName;
        public bool WasRunning;
        public DateTime LastChangeTime;
        public bool PendingStop;
        public bool PendingStart;
        public bool EnforceIdle;
        public bool ServiceMissing;
        public DateTime NextMissingCheck;
    }

    private static List<Rule> _rules = new List<Rule>();
    private static int _graceSec;
    private static DateTime _startedAt;
    private static int _stopDelaySec;
    private static int _appStartSettleSec;
    // Окно старта (1.20.92): сколько секунд после своего старта процесс клиента считается
    // «новичком», для которого монитор запускает службу после grace. Покрывает гонку на входе
    // в Windows (клиент из автозагрузки стартует раньше подписки монитора) и не задевает
    // рестарт монитора при давно работающем клиенте. Константа: настраивать нечего.
    private const int _startupWindowSec = 60;
    private static volatile bool _running;
    private static readonly object _lock = new object();

    public static void Start(string[] appNames, string[] serviceNames, int graceSec, int stopDelaySec, int appStartSettleSec)
    {
        _graceSec = graceSec;
        _stopDelaySec = stopDelaySec;
        _appStartSettleSec = appStartSettleSec;
        _rules = new List<Rule>();
        for (int i = 0; i < appNames.Length && i < serviceNames.Length; i++)
        {
            bool running = IsProcessRunning(appNames[i]);
            // Окно старта (1.20.92): отложенный старт службы после grace планируется только
            // «новичку» — клиенту, самый ранний процесс которого стартовал не позже чем за
            // _startupWindowSec до старта монитора (гонка на входе в Windows: клиент успел
            // стартовать до подписки). Клиент, работающий дольше, только наблюдается: его
            // служба могла быть остановлена им самим (NGate глушит TUN-службу при отключении
            // VPN), и принудительный старт при каждом рестарте монитора ронял сеть.
            // Время старта не прочитано — поведение прежнее (старт после grace).
            bool adopt;
            string fate;
            if (!running)
            {
                adopt = false;
                fate = "initially stopped";
            }
            else
            {
                DateTime? oldest = OldestStartUtc(appNames[i]);
                if (oldest == null)
                {
                    adopt = true;
                    fate = "initially running, start time unknown — service start pending after grace";
                }
                else
                {
                    int upSec = (int)Math.Max(0, (DateTime.UtcNow - oldest.Value).TotalSeconds);
                    adopt = upSec < _startupWindowSec;
                    fate = "initially running, up " + upSec + "s — "
                         + (adopt ? "service start pending after grace" : "observe only, service untouched");
                }
            }
            _rules.Add(new Rule
            {
                AppName = appNames[i],
                ServiceName = serviceNames[i],
                WasRunning = running,
                LastChangeTime = DateTime.MinValue,
                PendingStop = false,
                PendingStart = adopt
            });
            ProcessGuard.Log("service rule: " + appNames[i] + " -> " + serviceNames[i] + " (" + fate + ")");
        }
        _startedAt = DateTime.UtcNow;
        _running = true;
        var t = new Thread(PollLoop);
        t.IsBackground = true;
        t.Start();
        ProcessGuard.Log("ServiceManager started (grace=" + graceSec + "s, stopDelay=" + stopDelaySec + "s, appStartSettle=" + appStartSettleSec + "s)");
    }

    public static void Stop() { _running = false; }

    private static volatile bool _idleCheckRequested;

    // Политика manual: этим службам нельзя работать без запущенного клиента.
    public static void SetIdlePolicy(string[] manualServices)
    {
        var set = new HashSet<string>(manualServices ?? new string[0], StringComparer.OrdinalIgnoreCase);
        lock (_lock) { foreach (var r in _rules) r.EnforceIdle = set.Contains(r.ServiceName); }
    }

    // Запрос сверки, выставленный после остановки службы по событию закрытия клиента.
    public static bool TakeIdleCheckRequest()
    {
        bool v = _idleCheckRequested;
        _idleCheckRequested = false;
        return v;
    }

    // Останавливает службы с политикой manual, работающие без клиента (загрузочный автозапуск).
    public static List<string> ReconcileIdle()
    {
        var stopped = new List<string>();
        var candidates = new List<Rule>();
        lock (_lock)
        {
            // Находка 27: стартовый grace (_graceSec) — только первые секунды после старта
            // монитора; после последнего перехода — окно StopDelay, а не grace.
            bool inStartupGrace = _graceSec > 0 && (DateTime.UtcNow - _startedAt).TotalSeconds < _graceSec;
            if (!inStartupGrace)
            {
                foreach (var rule in _rules)
                {
                    if (!rule.EnforceIdle || rule.PendingStart || rule.PendingStop) continue;
                    if (rule.ServiceMissing)
                    {
                        if (DateTime.Now < rule.NextMissingCheck) continue;
                        rule.ServiceMissing = false;
                    }
                    if ((DateTime.Now - rule.LastChangeTime).TotalSeconds < _stopDelaySec) continue;
                    if (IsProcessRunning(rule.AppName)) continue;
                    if (AnyOwnerRunning(rule.ServiceName, rule.AppName)) continue;
                    candidates.Add(rule);
                }
            }
        }
        // Находка 27: Stop() и WaitForStatus (до 15 с) — ВНЕ _lock, иначе PollLoop и
        // остальные сверки замирают на время ожидания службы.
        foreach (var rule in candidates)
        {
            try
            {
                // повторная проверка вне блокировки: клиент мог успеть запуститься
                if (IsProcessRunning(rule.AppName)) continue;
                if (AnyOwnerRunning(rule.ServiceName, rule.AppName)) continue;
                using (var sc = new ServiceController(rule.ServiceName))
                {
                    if (sc.Status == ServiceControllerStatus.Running || sc.Status == ServiceControllerStatus.StartPending)
                    {
                        sc.Stop();
                        sc.WaitForStatus(ServiceControllerStatus.Stopped, TimeSpan.FromSeconds(15));
                        stopped.Add(rule.ServiceName);
                        ProcessGuard.Log("service-policy: " + rule.ServiceName + " остановлена (клиент " + rule.AppName + " не запущен)");
                    }
                }
            }
            catch (InvalidOperationException)
            {
                lock (_lock)
                {
                    rule.ServiceMissing = true;
                    rule.NextMissingCheck = DateTime.Now.AddMinutes(5);
                }
                ProcessGuard.Log("service-policy: rule disabled: " + rule.ServiceName + " not found");
            }
            catch (Exception ex) { ProcessGuard.Log("ERROR: service-policy reconcile " + rule.ServiceName + ": " + ex.Message); }
        }
        return stopped;
    }

    private static bool IsProcessRunning(string name)
    {
        try { return Process.GetProcessesByName(name).Length > 0; }
        catch { return false; }
    }

    // Самое раннее время старта GUI-процессов клиента (процессы служб, Session 0, не в счёт)
    // в UTC. null — время не прочитано (клиент только что закрылся, защищённый процесс,
    // чужой сеанс); вызывающий трактует null как «запущен недавно» — прежнее поведение.
    private static DateTime? OldestStartUtc(string appName)
    {
        DateTime? oldest = null;
        try
        {
            foreach (var p in Process.GetProcessesByName(appName))
            {
                try
                {
                    if (p.SessionId == 0) continue;
                    DateTime st = p.StartTime.ToUniversalTime();
                    if (oldest == null || st < oldest) oldest = st;
                }
                catch { return null; }
                finally { p.Dispose(); }
            }
        }
        catch { return null; }
        return oldest;
    }

    // Служба может принадлежать нескольким программам: пока жива хоть одна другая,
    // гасить службу нельзя (общий OpenVPNService у двух клиентов).
    private static bool AnyOwnerRunning(string serviceName, string exceptApp)
    {
        foreach (var r in _rules)
        {
            if (!string.Equals(r.ServiceName, serviceName, StringComparison.OrdinalIgnoreCase)) continue;
            if (string.Equals(r.AppName, exceptApp, StringComparison.OrdinalIgnoreCase)) continue;
            if (IsProcessRunning(r.AppName)) return true;
        }
        return false;
    }

    private static void PollLoop()
    {
        while (_running)
        {
            try
            {
                var toStart = new List<string>();
                var toStop = new List<string>();
                var kept = new List<string>();
                lock (_lock)
                {
                    // Startup grace: первые _graceSec секунд после старта монитора только
                    // наблюдаем за службами и не запускаем/не останавливаем их (спека service-sync).
                    bool inStartupGrace = _graceSec > 0 && (DateTime.UtcNow - _startedAt).TotalSeconds < _graceSec;
                    foreach (var rule in _rules)
                    {
                        bool isRunning = IsProcessRunning(rule.AppName);
                        if (isRunning != rule.WasRunning)
                        {
                            rule.WasRunning = isRunning;
                            rule.LastChangeTime = DateTime.Now;
                            if (isRunning)
                            {
                                rule.PendingStart = true;
                                rule.PendingStop = false;
                                ProcessGuard.Log("service: " + rule.AppName + " started, will start " + rule.ServiceName + " in " + _appStartSettleSec + "s");
                            }
                            else
                            {
                                rule.PendingStop = true;
                                rule.PendingStart = false;
                                ProcessGuard.Log("service: " + rule.AppName + " exited, will stop " + rule.ServiceName + " in " + _stopDelaySec + "s");
                            }
                        }
                        if (!inStartupGrace && rule.PendingStart && (DateTime.Now - rule.LastChangeTime).TotalSeconds >= _appStartSettleSec)
                        {
                            rule.PendingStart = false;
                            toStart.Add(rule.ServiceName);
                        }
                        if (!inStartupGrace && rule.PendingStop && (DateTime.Now - rule.LastChangeTime).TotalSeconds >= _stopDelaySec)
                        {
                            rule.PendingStop = false;
                            if (AnyOwnerRunning(rule.ServiceName, rule.AppName))
                            {
                                kept.Add(rule.ServiceName);
                            }
                            else
                            {
                                toStop.Add(rule.ServiceName);
                            }
                        }
                    }
                }
                // Находка 27: под _lock только решения по состоянию; Start()/Stop() и
                // WaitForStatus (до 15 с) — ВНЕ блокировки, иначе ReconcileIdle и остальные
                // правила ждут окончания операции службы.
                foreach (var svc in kept) ProcessGuard.Log("service: " + svc + " kept by another owner, not stopping");
                foreach (var svc in toStart) ControlService(svc, true);
                foreach (var svc in toStop)
                {
                    ControlService(svc, false);
                    _idleCheckRequested = true;
                }
            }
            catch (Exception ex) { ProcessGuard.Log("ERROR in ServiceManager: " + ex.Message); }
            Thread.Sleep(1000);
        }
    }

    private static void ControlService(string serviceName, bool start)
    {
        try
        {
            using (var sc = new ServiceController(serviceName))
            {
                if (start)
                {
                    if (sc.Status == ServiceControllerStatus.Running || sc.Status == ServiceControllerStatus.StartPending)
                    {
                        ProcessGuard.Log("service: " + serviceName + " already running");
                        return;
                    }
                    sc.Start();
                    sc.WaitForStatus(ServiceControllerStatus.Running, TimeSpan.FromSeconds(15));
                    ProcessGuard.Log("service: " + serviceName + " started");
                }
                else
                {
                    if (sc.Status == ServiceControllerStatus.Stopped || sc.Status == ServiceControllerStatus.StopPending)
                    {
                        ProcessGuard.Log("service: " + serviceName + " already stopped");
                        return;
                    }
                    sc.Stop();
                    sc.WaitForStatus(ServiceControllerStatus.Stopped, TimeSpan.FromSeconds(15));
                    ProcessGuard.Log("service: " + serviceName + " stopped");
                }
            }
        }
        catch (Exception ex)
        {
            ProcessGuard.Log("ERROR: service " + serviceName + " " + (start ? "start" : "stop") + " failed: " + ex.Message);
        }
    }
}
'@ -ReferencedAssemblies @('System.Management', 'System.Windows.Forms', 'System.ServiceProcess')

foreach ($m in $cfg.Logs) { [ProcessGuard]::Log($m) }

[ProcessGuard]::Start([string[]]$cfg.WorkNames, [string[]]$cfg.PersonalNames, [string[]]$cfg.MatcherSpecs, [string[]]$cfg.LearnedSpecs, $PendingPath, $LearnedPath)
if (Test-Path -LiteralPath $LearnedPath) { $script:LearnedStamp = (Get-Item -LiteralPath $LearnedPath).LastWriteTimeUtc }
[ServiceManager]::Start([string[]]$cfg.ServiceApps, [string[]]$cfg.ServiceNames, $ConfigGraceSec, 2, 1)
$manualServices = @()
for ($i = 0; $i -lt @($cfg.ServiceNames).Count; $i++) {
    if (@($cfg.ServicePolicies)[$i] -eq 'manual') { $manualServices += @($cfg.ServiceNames)[$i] }
}
[ServiceManager]::SetIdlePolicy([string[]]$manualServices)

[ProcessGuard]::Log("AppArbiter $AppVersion started (event-driven; active: $($cfg.ActiveLabels -join ', '); services: $($cfg.ServiceNames -join ', '))")

# Стартовая сверка служб — после grace, чтобы не мешать запуску клиента.
if ($ConfigGraceSec -gt 0) { Start-Sleep -Seconds $ConfigGraceSec }
Update-DataFileAcl
Invoke-ServicePolicySweep
[ProcessGuard]::Log("service-policy: стартовая сверка выполнена (период $($cfg.ServiceCheckSec) с)")

try {
    # Watchdog — основная страховка от «отваливания» WMI-подписки после сна/гибернации:
    # подписка может умереть молча, без события Stopped, а SystemEvents.PowerModeChanged
    # требует message pump, которого в консольном хосте нет. Переподписка раз в 60 с
    # ограничивает окно неработающего мониторинга одной минутой.
    # Тик укорочен до периода сверки служб; сон 5-секундными шагами, чтобы сразу
    # отреагировать на запрос сверки после остановки службы.
    $tickSec = 60
    if ($cfg.ServiceCheckSec -gt 0) { $tickSec = [Math]::Min(60, [int]$cfg.ServiceCheckSec) }
    $lastWatcher = Get-Date
    $nextSvcCheck = (Get-Date).AddSeconds([int]$cfg.ServiceCheckSec)
    while ($true) {
        $slept = 0
        $requested = $false
        while ($slept -lt $tickSec) {
            Start-Sleep -Seconds ([Math]::Min(5, $tickSec - $slept))
            $slept += 5
            [void](Update-LearnedRules)
            if ([ServiceManager]::TakeIdleCheckRequest()) { $requested = $true; break }
        }
        if (((Get-Date) - $lastWatcher).TotalSeconds -ge 60) {
            [ProcessGuard]::RestartWatcher('watchdog')
            $lastWatcher = Get-Date
        }
        Update-DataFileAcl
        if ($requested -or ($cfg.ServiceCheckSec -gt 0 -and (Get-Date) -ge $nextSvcCheck)) {
            Invoke-ServicePolicySweep
            $nextSvcCheck = (Get-Date).AddSeconds([int]$cfg.ServiceCheckSec)
        }
    }
} finally {
    [ServiceManager]::Stop()
    $mutex.ReleaseMutex()
    $mutex.Dispose()
}