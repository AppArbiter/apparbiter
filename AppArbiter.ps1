#Requires -Version 5.0
$ErrorActionPreference = 'SilentlyContinue'

$AppVersion = '1.11.0'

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
$MaxLogBytes = 1MB

# ---------- разрешение конфигурации (каталог + config.json) ----------
# Дефолтный набор отслеживаемых клиентов задан ДВУМЯ списками по группам.
# Это список «кого мониторить» (activeClients), а не принадлежность к группе:
# группа каждого клиента берётся из его defaultGroup в clients.catalog.json.
$DefaultWorkActive     = @('ngate', 'iva', 'onyx', 'citrix')  # рабочая группа
$DefaultPersonalActive = @('happ', 'flclash', 'v2rayn')       # личный VPN (Happ, FlClash, v2rayN)
$DefaultActive = @($DefaultWorkActive + $DefaultPersonalActive)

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
        $result.Logs += 'config: каталог недоступен, использую встроенный дефолтный набор'
        $catalog = @(
            [pscustomobject]@{ id='ngate'; label='NGate'; defaultGroup='work'; service='ngatetunservice'; match=@([pscustomobject]@{name='ngateclient'}) },
            [pscustomobject]@{ id='iva'; label='IVA Connect'; defaultGroup='work'; service=$null; match=@([pscustomobject]@{name='IVA Connect'}) },
            [pscustomobject]@{ id='onyx'; label='Onyx'; defaultGroup='work'; service=$null; match=@([pscustomobject]@{name='Onyx'}) },
            [pscustomobject]@{ id='citrix'; label='Citrix Workspace'; defaultGroup='work'; service=$null; match=@([pscustomobject]@{name='Citrix.DesktopViewer.App'},[pscustomobject]@{name='Citrix.EngineUI.App'}) },
            [pscustomobject]@{ id='happ'; label='Happ'; defaultGroup='personal'; service='HappService'; match=@([pscustomobject]@{name='Happ'},[pscustomobject]@{name='happd'},[pscustomobject]@{name='xray';parentName='Happ'}) },
            [pscustomobject]@{ id='flclash'; label='FlClash'; defaultGroup='personal'; service='FlClashHelperService'; match=@([pscustomobject]@{name='FlClashX'},[pscustomobject]@{name='FlClash'},[pscustomobject]@{name='FlClashCore'}) }
        )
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
            $csvc = $null
            if ($cc.PSObject.Properties.Match('service').Count -gt 0 -and $cc.service) { $csvc = $cc.service }
            $byId[$cid] = [pscustomobject]@{ id=$cid; label=$clbl; defaultGroup=$cgrp; service=$csvc; match=$cm }
            $result.Logs += "config: пользовательский клиент '$cid' ($cgrp)"
        }
    }

    # grace period (новый ключ startupGraceSec, legacy StartupGraceSec)
    $grace = 10
    if ($user) {
        $g = $null
        if ($user.PSObject.Properties.Match('startupGraceSec').Count -gt 0) { $g = $user.startupGraceSec }
        elseif ($user.PSObject.Properties.Match('StartupGraceSec').Count -gt 0) { $g = $user.StartupGraceSec }
        if ($null -ne $g) {
            $gi = [int]$g
            if ($gi -ge 0 -and $gi -le 600) { $grace = $gi }
            else { $result.Logs += "config: startupGraceSec=$g вне диапазона 0..600, использую 10" }
        }
    }
    $result.GraceSec = $grace

    # активные клиенты
    $active = $null
    if ($user -and $user.PSObject.Properties.Match('activeClients').Count -gt 0 -and $user.activeClients) {
        $active = @($user.activeClients)
    }
    if (-not $active) { $active = $DefaultActive }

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
    $matcherSpecs = @(); $serviceApps = @(); $serviceNames = @(); $activeLabels = @()

    foreach ($id in $active) {
        if (-not $byId.ContainsKey($id)) { $result.Logs += "config: неизвестный клиент '$id' пропущен"; continue }
        $c = $byId[$id]
        $match = $c.match; $service = $c.service; $label = $c.label
        if ($overrides -and $overrides.PSObject.Properties.Match($id).Count -gt 0) {
            $o = $overrides.$id
            if ($o.PSObject.Properties.Match('match').Count -gt 0 -and $o.match) { $match = $o.match }
            if ($o.PSObject.Properties.Match('service').Count -gt 0) { $service = $o.service }
            if ($o.PSObject.Properties.Match('label').Count -gt 0 -and $o.label) { $label = $o.label }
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
            $pc = ''; $pn = ''; $cc = ''
            if ($m.PSObject.Properties.Match('pathContains').Count -gt 0 -and $m.pathContains) { $pc = $m.pathContains }
            if ($m.PSObject.Properties.Match('parentName').Count -gt 0 -and $m.parentName) { $pn = $m.parentName }
            if ($m.PSObject.Properties.Match('cmdlineContains').Count -gt 0 -and $m.cmdlineContains) { $cc = $m.cmdlineContains }
            if ($group -eq 'work') { [void]$workNames.Add($nm) }
            else {
                [void]$personalNames.Add($nm)
                $matcherSpecs += ($id + "`t" + 'personal' + "`t" + $nm + "`t" + $pc + "`t" + $pn + "`t" + $cc)
            }
        }
        if ($service -and $guiName) { $serviceApps += $guiName; $serviceNames += $service }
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
            $learnedSpecs += ($r.action + "`t" + $cid + "`t" + $grp + "`t" + $r.name + "`t" + $pc + "`t" + $pn)
        }
    }

    $result.WorkNames     = @($workNames)
    $result.PersonalNames = @($personalNames)
    $result.MatcherSpecs  = $matcherSpecs
    $result.LearnedSpecs  = $learnedSpecs
    $result.ServiceApps   = $serviceApps
    $result.ServiceNames  = $serviceNames
    $result.ActiveLabels  = $activeLabels
    return $result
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
    private class Matcher { public string ClientId, Name, PathContains, ParentName, CmdlineContains; }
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

    // Живое перечитывание обученных правил (трей обновляет файл при ответе пользователя).
    private static void LoadLearned()
    {
        var list = new List<Learned>();
        try
        {
            if (File.Exists(_learnedPath))
            {
                foreach (var line in File.ReadAllLines(_learnedPath))
                {
                    if (string.IsNullOrWhiteSpace(line)) continue;
                    var p = line.Split('\t');
                    if (p.Length < 6) continue;
                    list.Add(new Learned { Action = p[0], ClientId = p[1], Group = p[2], Name = p[3], PathContains = p[4], ParentName = p[5] });
                }
            }
        }
        catch { }
        _learned = list;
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
                _matchers.Add(new Matcher { ClientId = p[0], Name = p[2], PathContains = p[3], ParentName = p[4], CmdlineContains = p[5] });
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
        RestartWatcher("start");
        CheckInitialState();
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
                try { _watcher.Stop(); } catch { }
                try { _watcher.EventArrived -= OnProcessStart; } catch { }
                try { _watcher.Stopped -= OnWatcherStopped; } catch { }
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
            CheckInitialState();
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
        foreach (var r in _learned) if (r.Action == "ignore" && LearnedMatches(r, name, path, parentName)) return "ignore";
        foreach (var r in _learned) if (r.Action == "monitor" && LearnedMatches(r, name, path, parentName)) return "personal";
        foreach (var m in _matchers) if (MatcherMatches(m, name, path, parentName, cmdline)) return "personal";
        return "ambiguous";
    }

    private static bool IsRunning(string processName)
    {
        try { return Process.GetProcessesByName(processName).Length > 0; }
        catch { return false; }
    }

    private static bool WorkRunning()
    {
        foreach (var n in _workNames) if (IsRunning(n)) return true;
        return false;
    }

    private static void OnProcessStart(object sender, EventArrivedEventArgs e)
    {
        try
        {
            string name = GetBaseName(Convert.ToString(e.NewEvent.Properties["ProcessName"].Value));
            int pid = Convert.ToInt32(e.NewEvent.Properties["ProcessID"].Value);

            if (_workNames.Contains(name))
            {
                Log("start: " + name + " (pid=" + pid + ")");
                CheckInitialState();
                return;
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
        string attr = Attribute(pid, name);
        if (attr == "ignore") { Log("learned-ignore: '" + name + "' (pid=" + pid + ")"); return; }
        if (attr == "ambiguous") { KillFirstAmbiguous(pid, name); return; }
        KillAndWarn(pid, name);
    }

    private static void KillFirstAmbiguous(int pid, string name)
    {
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
            ShowWarningAsync(name + " (неоднозначное ядро)");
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
                    HandlePersonal(pid, name);
                }
            }
        }
        catch (Exception ex) { Log("ERROR in initial check: " + ex.Message); }
    }

    private static void KillAndWarn(int pid, string name)
    {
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
            ShowWarningAsync(name);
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

    private static void ShowWarningAsync(string victimName)
    {
        var t = new Thread(() =>
        {
            try
            {
                string msg = "Обнаружен конфликт рабочей и личной сети." + Environment.NewLine + Environment.NewLine
                    + "Закрыто: " + victimName + Environment.NewLine + Environment.NewLine
                    + "Если конфликт повторится — перезапустите рабочий клиент.";
                MessageBox.Show(msg, "AppArbiter", MessageBoxButtons.OK, MessageBoxIcon.Warning,
                    MessageBoxDefaultButton.Button1, (MessageBoxOptions)0x40000);
            }
            catch { }
        });
        t.SetApartmentState(ApartmentState.STA);
        t.IsBackground = true;
        t.Start();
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
    }

    private static List<Rule> _rules = new List<Rule>();
    private static int _graceSec;
    private static int _stopDelaySec;
    private static int _appStartSettleSec;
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
            _rules.Add(new Rule
            {
                AppName = appNames[i],
                ServiceName = serviceNames[i],
                WasRunning = running,
                LastChangeTime = DateTime.MinValue,
                PendingStop = false,
                PendingStart = running
            });
            ProcessGuard.Log("service rule: " + appNames[i] + " -> " + serviceNames[i]
                + " (initially " + (running ? "running" : "stopped") + ")");
        }
        _running = true;
        var t = new Thread(PollLoop);
        t.IsBackground = true;
        t.Start();
        ProcessGuard.Log("ServiceManager started (grace=" + graceSec + "s, stopDelay=" + stopDelaySec + "s, appStartSettle=" + appStartSettleSec + "s)");
    }

    public static void Stop() { _running = false; }

    private static bool IsProcessRunning(string name)
    {
        try { return Process.GetProcessesByName(name).Length > 0; }
        catch { return false; }
    }

    private static void PollLoop()
    {
        while (_running)
        {
            try
            {
                lock (_lock)
                {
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
                        if (rule.PendingStart && (DateTime.Now - rule.LastChangeTime).TotalSeconds >= _appStartSettleSec)
                        {
                            rule.PendingStart = false;
                            ControlService(rule.ServiceName, true);
                        }
                        if (rule.PendingStop && (DateTime.Now - rule.LastChangeTime).TotalSeconds >= _stopDelaySec)
                        {
                            rule.PendingStop = false;
                            if (_graceSec > 0)
                            {
                                ProcessGuard.Log("service: grace period " + _graceSec + "s before stopping " + rule.ServiceName);
                                Thread.Sleep(_graceSec * 1000);
                                if (IsProcessRunning(rule.AppName))
                                {
                                    ProcessGuard.Log("service: " + rule.AppName + " restarted during grace, cancelling stop of " + rule.ServiceName);
                                    rule.WasRunning = true;
                                    rule.PendingStart = true;
                                    rule.LastChangeTime = DateTime.Now;
                                    continue;
                                }
                            }
                            ControlService(rule.ServiceName, false);
                        }
                    }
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
[ServiceManager]::Start([string[]]$cfg.ServiceApps, [string[]]$cfg.ServiceNames, $ConfigGraceSec, 2, 1)

[ProcessGuard]::Log("AppArbiter $AppVersion started (event-driven; active: $($cfg.ActiveLabels -join ', '); services: $($cfg.ServiceNames -join ', '))")

try {
    # Watchdog — основная страховка от «отваливания» WMI-подписки после сна/гибернации:
    # подписка может умереть молча, без события Stopped, а SystemEvents.PowerModeChanged
    # требует message pump, которого в консольном хосте нет. Переподписка раз в 60 с
    # ограничивает окно неработающего мониторинга одной минутой.
    while ($true) {
        Start-Sleep -Seconds 60
        [ProcessGuard]::RestartWatcher('watchdog')
    }
} finally {
    [ServiceManager]::Stop()
    $mutex.ReleaseMutex()
    $mutex.Dispose()
}