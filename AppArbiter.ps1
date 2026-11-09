#Requires -Version 5.0
$ErrorActionPreference = 'SilentlyContinue'

$AppVersion = '1.3'

$mutex = New-Object System.Threading.Mutex($false, 'Global\AppArbiterMonitor_v1')
if (-not $mutex.WaitOne(0)) { exit }

# ============ GROUP CONFIGURATION ============
# Только пользовательские приложения. Службы — ниже, в $ServiceRules.
$Group1 = @(
    'IVA Connect',
    'ngateclient',
    'Onyx'
)
$Group2 = @(
    'Happ',
    'xray',
    'FlClashX',
    'FlClashCore'
)
# =============================================

# ============ SERVICE RULES ============
# При старте пользовательского приложения — запустить службу.
# При остановке — остановить (с задержкой).
# Если служба не установлена — правило автоматически отключается,
# пока служба не появится (проверяется раз в 5 минут).
$ServiceRules = @(
    @{ App = 'Happ';        Service = 'HappService' },
    @{ App = 'ngateclient'; Service = 'ngatetunservice' },
    @{ App = 'FlClashX';    Service = 'FlClashHelperService' }
)
# =======================================

# ---------- log path ----------
$LogDir = Join-Path $env:ProgramData 'AppArbiter'
if (-not (Test-Path $LogDir)) {
    New-Item -Path $LogDir -ItemType Directory -Force | Out-Null
}
$LogFile   = Join-Path $LogDir 'monitor.log'
$StatsFile = Join-Path $LogDir 'stats.log'

if ((Test-Path $LogFile) -and ((Get-Item $LogFile).Length -gt 1MB)) {
    $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
    Move-Item $LogFile (Join-Path $LogDir "monitor-$stamp.log") -Force -ErrorAction SilentlyContinue
}

# ---------- config ----------
$ConfigPath      = Join-Path $LogDir 'config.json'
$DefaultGraceSec = 10

$ConfigGraceSec = $DefaultGraceSec
$ConfigLoadError = ''
if (Test-Path $ConfigPath) {
    try {
        $raw = Get-Content $ConfigPath -Raw -Encoding UTF8 | ConvertFrom-Json
        if ($raw.PSObject.Properties.Match('StartupGraceSec').Count -gt 0) {
            $v = [int]$raw.StartupGraceSec
            if ($v -ge 0 -and $v -le 600) { $ConfigGraceSec = $v }
        }
    } catch {
        $ConfigLoadError = "config: не удалось прочитать $ConfigPath, использую StartupGraceSec=$DefaultGraceSec ($($_.Exception.Message))"
    }
} else {
    try {
        [pscustomobject]@{ StartupGraceSec = $DefaultGraceSec } |
            ConvertTo-Json | Set-Content -Path $ConfigPath -Encoding UTF8
    } catch {
        $ConfigLoadError = "config: не удалось создать $ConfigPath ($($_.Exception.Message))"
    }
}

# ---------- C# classes ----------
$csharp = @'
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Management;
using System.ServiceProcess;
using System.Text;
using System.Threading;
using System.Windows.Forms;

public static class Logger
{
    public static string LogPath;
    public static string StatsPath;
    private static readonly object Lock = new object();

    public static void Write(string m)
    {
        if (string.IsNullOrEmpty(LogPath)) return;
        lock (Lock)
        {
            try
            {
                string line = DateTime.Now.ToString("yyyy-MM-dd HH:mm:ss.fff") +
                              "  [arb]  " + m + Environment.NewLine;
                byte[] bytes = Encoding.UTF8.GetBytes(line);
                using (FileStream fs = new FileStream(
                           LogPath, FileMode.Append, FileAccess.Write, FileShare.ReadWrite))
                {
                    if (fs.Length == 0)
                    {
                        byte[] bom = new byte[] { 0xEF, 0xBB, 0xBF };
                        fs.Write(bom, 0, bom.Length);
                    }
                    fs.Write(bytes, 0, bytes.Length);
                }
            }
            catch { }
        }
    }

    public static void WriteStats(string victim, string conflict)
    {
        if (string.IsNullOrEmpty(StatsPath)) return;
        lock (Lock)
        {
            try
            {
                string line = DateTime.Now.ToString("yyyy-MM-dd HH:mm:ss.fff") +
                              "  " + victim + "  " + conflict + Environment.NewLine;
                byte[] bytes = Encoding.UTF8.GetBytes(line);
                using (FileStream fs = new FileStream(
                           StatsPath, FileMode.Append, FileAccess.Write, FileShare.ReadWrite))
                {
                    fs.Write(bytes, 0, bytes.Length);
                }
            }
            catch { }
        }
    }
}

public static class ProcessGuard
{
    private static string[] Group1;
    private static string[] Group2;
    private static ManagementEventWatcher Watcher;

    private static readonly object WarnLock = new object();
    private static DateTime LastWarning = DateTime.MinValue;

    public static void Start(string[] group1, string[] group2)
    {
        Group1 = group1;
        Group2 = group2;

        CheckInitialState();

        List<string> conds = new List<string>();
        foreach (var n in group1) conds.Add("ProcessName='" + n + ".exe'");
        foreach (var n in group2) conds.Add("ProcessName='" + n + ".exe'");
        string wql = "SELECT * FROM Win32_ProcessStartTrace WHERE " + string.Join(" OR ", conds);

        Watcher = new ManagementEventWatcher(new WqlEventQuery(wql));
        Watcher.EventArrived += OnProcessStart;
        Watcher.Start();

        Logger.Write("guard started. G1=[" + string.Join(", ", group1) + "]  G2=[" + string.Join(", ", group2) + "]");
        Logger.Write("guard WQL: " + wql);
    }

    public static void Stop()
    {
        if (Watcher != null) { try { Watcher.Stop(); } catch { } }
    }

    private static void OnProcessStart(object sender, EventArrivedEventArgs e)
    {
        try
        {
            string procName = Convert.ToString(e.NewEvent.Properties["ProcessName"].Value);
            int    pid      = Convert.ToInt32(e.NewEvent.Properties["ProcessID"].Value);

            string baseName = procName;
            if (baseName.EndsWith(".exe", StringComparison.OrdinalIgnoreCase))
                baseName = baseName.Substring(0, baseName.Length - 4);

            bool inG1 = ContainsIgnoreCase(Group1, baseName);
            bool inG2 = ContainsIgnoreCase(Group2, baseName);

            if (inG1)
            {
                string other = FindFirstRunning(Group2);
                if (other != null) KillAndWarn(procName, pid, other);
            }
            else if (inG2)
            {
                string other = FindFirstRunning(Group1);
                if (other != null) KillAndWarn(procName, pid, other);
            }
        }
        catch (Exception ex)
        {
            Logger.Write("guard handler error: " + ex.Message);
        }
    }

    private static bool ContainsIgnoreCase(string[] arr, string v)
    {
        foreach (var a in arr)
            if (string.Equals(a, v, StringComparison.OrdinalIgnoreCase)) return true;
        return false;
    }

    private static string FindFirstRunning(string[] group)
    {
        foreach (var n in group)
        {
            try { if (Process.GetProcessesByName(n).Length > 0) return n; }
            catch { }
        }
        return null;
    }

    private static void KillAndWarn(string victimExe, int victimPid, string conflictName)
    {
        string victimBase = Path.GetFileNameWithoutExtension(victimExe);
        Logger.Write("conflict: victim='" + victimExe + "' (pid=" + victimPid +
                     "), conflict-with='" + conflictName + "'");
        Logger.WriteStats(victimBase, conflictName);

        KillTree(victimPid);

        Thread.Sleep(150);
        bool alive = false;
        try { alive = (Process.GetProcessById(victimPid) != null); } catch { }

        if (alive)
            Logger.Write("warning: pid " + victimPid + " still alive after taskkill");
        else
            Logger.Write("pid " + victimPid + " terminated");

        string msg = "Cannot run '" + victimBase + "' and '" + conflictName +
                     "' at the same time. '" + victimBase + "' was closed.";
        ShowWarningAsync(msg);
        Logger.Write("warning shown: " + msg);
    }

    private static void KillTree(int pid)
    {
        try
        {
            ProcessStartInfo psi = new ProcessStartInfo("taskkill", "/F /T /PID " + pid);
            psi.CreateNoWindow         = true;
            psi.UseShellExecute        = false;
            psi.RedirectStandardOutput = true;
            psi.RedirectStandardError  = true;

            Process p = Process.Start(psi);
            p.StandardOutput.ReadToEnd();
            p.StandardError.ReadToEnd();

            if (p.WaitForExit(3000))
                Logger.Write("taskkill exit=" + p.ExitCode + " (0=success)");
            else
                Logger.Write("taskkill timeout");
        }
        catch (Exception ex)
        {
            Logger.Write("taskkill failed: " + ex.Message);
        }
    }

    private static void ShowWarningAsync(string text)
    {
        lock (WarnLock)
        {
            if ((DateTime.Now - LastWarning).TotalSeconds < 2) return;
            LastWarning = DateTime.Now;
        }

        Thread t = new Thread(() =>
        {
            try
            {
                MessageBox.Show(text, "AppArbiter",
                    MessageBoxButtons.OK, MessageBoxIcon.Warning);
            }
            catch { }
        });
        t.SetApartmentState(ApartmentState.STA);
        t.IsBackground = true;
        t.Start();
    }

    private static void CheckInitialState()
    {
        List<Tuple<Process, int>> running = new List<Tuple<Process, int>>();
        foreach (var n in Group1)
            foreach (var p in Process.GetProcessesByName(n))
                running.Add(Tuple.Create(p, 1));
        foreach (var n in Group2)
            foreach (var p in Process.GetProcessesByName(n))
                running.Add(Tuple.Create(p, 2));

        bool has1 = false, has2 = false;
        foreach (var r in running) { if (r.Item2 == 1) has1 = true; else has2 = true; }
        if (!(has1 && has2)) return;

        Tuple<Process, int> youngest = running[0];
        DateTime youngestTime = DateTime.MinValue;
        foreach (var r in running)
        {
            try
            {
                DateTime t = r.Item1.StartTime;
                if (t > youngestTime) { youngestTime = t; youngest = r; }
            }
            catch { }
        }

        Logger.Write("initial conflict: killing '" + youngest.Item1.ProcessName +
                     "' (pid=" + youngest.Item1.Id + ")");
        KillTree(youngest.Item1.Id);
    }
}

public static class ServiceManager
{
    private class Rule
    {
        public string   App;
        public string   Service;
        public bool     WasRunning;
        public bool     ServiceMissing;
        public DateTime NextRetryAt;
        public DateTime AppStoppedAt;
        public DateTime AppStartedAt;
    }

    private enum SvcState
    {
        Running, Stopped,
        StartPending, StopPending, ContinuePending,
        Paused, PausedPending,
        Missing, Error
    }

    private static List<Rule> Rules;
    private static Thread LoopThread;
    private static volatile bool StopRequested;

    private const int PollIntervalMs = 1000;

    private static int StopDelayMs    = 2000;
    private static int AppStartSettle = 1000;
    private static int StartupGraceMs = 10000;

    private static readonly TimeSpan MissingServiceRetry = TimeSpan.FromMinutes(5);

    public static void Start(string[] apps, string[] services,
                             int graceSec, int stopDelaySec, int appStartSettleSec)
    {
        StartupGraceMs = graceSec          * 1000;
        StopDelayMs    = stopDelaySec      * 1000;
        AppStartSettle = appStartSettleSec * 1000;

        Rules = new List<Rule>();
        for (int i = 0; i < apps.Length && i < services.Length; i++)
        {
            Rule r = new Rule { App = apps[i], Service = services[i] };

            SvcState st = GetServiceState(r.Service);
            if (st == SvcState.Missing)
            {
                r.ServiceMissing = true;
                r.NextRetryAt    = DateTime.Now + MissingServiceRetry;
                Logger.Write("rule disabled: service '" + r.Service +
                             "' is not installed (" + r.App + "->" + r.Service + ")");
            }
            else if (st == SvcState.Error)
            {
                Logger.Write("warning: service '" + r.Service +
                             "' status query failed at startup (" + r.App + "->" + r.Service + ")");
            }

            Rules.Add(r);
        }

        foreach (var r in Rules)
        {
            bool appRunning = Process.GetProcessesByName(r.App).Length > 0;
            r.WasRunning   = appRunning;
            r.AppStartedAt = appRunning ? DateTime.Now      : DateTime.MaxValue;
            r.AppStoppedAt = appRunning ? DateTime.MaxValue : DateTime.Now;

            Logger.Write("initial: app='" + r.App + "' running=" + appRunning +
                         (r.ServiceMissing ? ", service '" + r.Service + "' missing" : "") +
                         ", service state left as-is (grace period)");
        }

        string rulesList = string.Join(", ", Rules.ConvertAll(r =>
            r.App + "->" + r.Service + (r.ServiceMissing ? " [missing]" : "")).ToArray());

        Logger.Write("service manager started (grace=" + graceSec + "s, stopDelay=" +
                     stopDelaySec + "s, settle=" + appStartSettleSec + "s). Rules: " + rulesList);

        StopRequested = false;
        LoopThread = new Thread(Loop) { IsBackground = true };
        LoopThread.Start();
    }

    public static void Stop()
    {
        StopRequested = true;
    }

    private static SvcState GetServiceState(string serviceName)
    {
        try
        {
            using (var sc = new ServiceController(serviceName))
            {
                switch (sc.Status)
                {
                    case ServiceControllerStatus.Running:         return SvcState.Running;
                    case ServiceControllerStatus.Stopped:         return SvcState.Stopped;
                    case ServiceControllerStatus.StartPending:    return SvcState.StartPending;
                    case ServiceControllerStatus.StopPending:     return SvcState.StopPending;
                    case ServiceControllerStatus.ContinuePending: return SvcState.ContinuePending;
                    case ServiceControllerStatus.Paused:          return SvcState.Paused;
                    case ServiceControllerStatus.PausePending:    return SvcState.PausedPending;
                }
                return SvcState.Error;
            }
        }
        catch (InvalidOperationException ex)
        {
            string msg = ex.Message ?? "";
            if (msg.IndexOf("was not found", StringComparison.OrdinalIgnoreCase) >= 0 ||
                msg.IndexOf("not found",     StringComparison.OrdinalIgnoreCase) >= 0 ||
                msg.IndexOf("не найдена",    StringComparison.OrdinalIgnoreCase) >= 0)
            {
                return SvcState.Missing;
            }
            return SvcState.Error;
        }
        catch
        {
            return SvcState.Error;
        }
    }

    private static void Loop()
    {
        DateTime startedAt = DateTime.Now;
        bool graceLogged = false;

        while (!StopRequested)
        {
            bool inGrace = (DateTime.Now - startedAt).TotalMilliseconds < StartupGraceMs;

            if (!inGrace && !graceLogged)
            {
                Logger.Write("startup grace period ended, entering normal operation");
                graceLogged = true;
            }

            try
            {
                foreach (var r in Rules)
                {
                    // Служба помечена как отсутствующая — периодически перепроверяем
                    if (r.ServiceMissing)
                    {
                        if (DateTime.Now < r.NextRetryAt) continue;

                        SvcState stRetry = GetServiceState(r.Service);
                        if (stRetry == SvcState.Missing)
                        {
                            r.NextRetryAt = DateTime.Now + MissingServiceRetry;
                            continue;
                        }

                        Logger.Write("service '" + r.Service + "' became available — rule re-enabled (" +
                                     r.App + "->" + r.Service + ")");
                        r.ServiceMissing = false;
                    }

                    bool running = Process.GetProcessesByName(r.App).Length > 0;

                    if (running && !r.WasRunning)
                    {
                        r.WasRunning   = true;
                        r.AppStartedAt = DateTime.Now;
                        r.AppStoppedAt = DateTime.MaxValue;
                        Logger.Write("app '" + r.App + "' detected as started");
                    }
                    else if (!running && r.WasRunning)
                    {
                        r.WasRunning   = false;
                        r.AppStoppedAt = DateTime.Now;
                        r.AppStartedAt = DateTime.MaxValue;
                        Logger.Write("app '" + r.App + "' detected as stopped");
                    }

                    if (inGrace) continue;

                    if (running)
                    {
                        if ((DateTime.Now - r.AppStartedAt).TotalMilliseconds >= AppStartSettle)
                        {
                            SvcState st = GetServiceState(r.Service);

                            if (st == SvcState.Missing)
                            {
                                Logger.Write("service '" + r.Service + "' disappeared — rule disabled");
                                r.ServiceMissing = true;
                                r.NextRetryAt    = DateTime.Now + MissingServiceRetry;
                                continue;
                            }

                            if (st != SvcState.Running &&
                                st != SvcState.StartPending &&
                                st != SvcState.ContinuePending)
                            {
                                StartService(r.Service);
                            }
                        }
                    }
                    else
                    {
                        if ((DateTime.Now - r.AppStoppedAt).TotalMilliseconds >= StopDelayMs)
                        {
                            SvcState st = GetServiceState(r.Service);

                            if (st == SvcState.Missing)
                            {
                                Logger.Write("service '" + r.Service + "' disappeared — rule disabled");
                                r.ServiceMissing = true;
                                r.NextRetryAt    = DateTime.Now + MissingServiceRetry;
                                continue;
                            }

                            if (st == SvcState.Running)
                                StopService(r.Service, "app closed");
                        }
                    }
                }
            }
            catch (Exception ex)
            {
                Logger.Write("service loop error: " + ex.Message);
            }

            Thread.Sleep(PollIntervalMs);
        }
    }

    private static void StartService(string serviceName)
    {
        try
        {
            using (var sc = new ServiceController(serviceName))
            {
                sc.Start();
                Logger.Write("service '" + serviceName + "' start requested (app running)");
            }
        }
        catch (Exception ex)
        {
            Logger.Write("service start failed for '" + serviceName + "': " + ex.Message);
        }
    }

    public static void StopService(string serviceName, string reason)
    {
        try
        {
            using (var sc = new ServiceController(serviceName))
            {
                sc.Stop();
                try { sc.WaitForStatus(ServiceControllerStatus.Stopped, TimeSpan.FromSeconds(15)); }
                catch { }
                Logger.Write("service '" + serviceName + "' stop requested (" + reason + ")");
            }
        }
        catch (Exception ex)
        {
            Logger.Write("service stop failed for '" + serviceName + "': " + ex.Message);
        }
    }
}
'@

Add-Type -TypeDefinition $csharp -ReferencedAssemblies @(
    'System.Management',
    'System.Windows.Forms',
    'System.ServiceProcess'
)

[Logger]::LogPath   = $LogFile
[Logger]::StatsPath = $StatsFile
if ($ConfigLoadError) { [Logger]::Write($ConfigLoadError) }
[Logger]::Write("AppArbiter v$AppVersion started. config: StartupGraceSec=" + $ConfigGraceSec)

[ProcessGuard]::Start($Group1, $Group2)

$appNames     = @($ServiceRules | ForEach-Object { $_.App })
$serviceNames = @($ServiceRules | ForEach-Object { $_.Service })
[ServiceManager]::Start($appNames, $serviceNames, $ConfigGraceSec, 2, 1)

try {
    while ($true) { Start-Sleep -Seconds 60 }
}
finally {
    [ProcessGuard]::Stop()
    [ServiceManager]::Stop()
    $mutex.ReleaseMutex()
}