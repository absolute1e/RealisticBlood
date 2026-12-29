# Reads what Windows says about its memory while the game runs, ten times a second, into a table: counters.ps1 -Out FILE.csv [-Seconds 5]
# Nothing is changed and nothing is stopped. It waits for the game and ends with it; -Seconds: only so long and without the game, for checking this script.
#   clock  milliseconds, the clock of the lines LOAD LONG FRAME      input   pages that came back from a disk, all in all       reads  how many reads that took
#   demand pages given out for the first time                        fread, fbytes, fms   reads of the disk with the page file, their bytes, their time in ms
#   avail  free memory in MB      ws   memory the game holds in RAM, MB      priv  memory it has been given, MB     faults  page faults of the game, soft and hard
param([Parameter(Mandatory = $true)][string]$Out, [int]$Seconds = 0, [string]$Disk = '')
$ErrorActionPreference = 'Stop'
if (-not $Disk) { $Disk = ((Get-CimInstance Win32_PageFileUsage | Select-Object -First 1).Name).Substring(0, 2) }
Add-Type -TypeDefinition @'
using System; using System.IO; using System.Text; using System.Threading; using System.Diagnostics; using System.Globalization; using System.Runtime.InteropServices;
public static class RBCounters {
    [DllImport("ntdll.dll")] static extern int NtQuerySystemInformation(int c, byte[] b, int n, out int got);
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)] static extern IntPtr CreateFile(string n, uint a, uint s, IntPtr p, uint d, uint f, IntPtr t);
    [DllImport("kernel32.dll", SetLastError = true)] static extern bool DeviceIoControl(IntPtr h, uint c, IntPtr i, int n, byte[] o, int m, out int got, IntPtr v);
    [DllImport("psapi.dll")] static extern bool GetProcessMemoryInfo(IntPtr h, byte[] b, int n);
    public static string Run(string file, string disk, int pid, int seconds) {
        IntPtr d = CreateFile("\\\\.\\" + disk, 0, 3, IntPtr.Zero, 3, 0, IntPtr.Zero);
        Process p = pid > 0 ? Process.GetProcessById(pid) : null; byte[] s = new byte[1024], k = new byte[256], m = new byte[80]; int got, n = 0; string note = "";
        DateTime end = seconds > 0 ? DateTime.UtcNow.AddSeconds(seconds) : DateTime.MaxValue; DateTime epoch = new DateTime(1970, 1, 1, 0, 0, 0, DateTimeKind.Utc); long mb = 1048576;
        using (StreamWriter w = new StreamWriter(file, false, new UTF8Encoding(false))) {
            w.WriteLine("clock,input,reads,demand,fread,fbytes,fms,avail,ws,priv,faults");
            while (DateTime.UtcNow < end && (p == null || !p.HasExited)) {
                int r = NtQuerySystemInformation(2, s, s.Length, out got); if (r != 0) note = "system " + r.ToString("X");
                bool ok = DeviceIoControl(d, 0x70020, IntPtr.Zero, 0, k, k.Length, out got, IntPtr.Zero); if (!ok) note = "disk " + Marshal.GetLastWin32Error();
                long ws = 0, priv = 0, faults = 0;
                if (p != null) { try { BitConverter.GetBytes(80).CopyTo(m, 0); if (GetProcessMemoryInfo(p.Handle, m, 80)) { faults = BitConverter.ToUInt32(m, 4); ws = BitConverter.ToInt64(m, 16) / mb; priv = BitConverter.ToInt64(m, 72) / mb; } } catch (Exception e) { note = "process " + e.Message; } }
                w.WriteLine(string.Join(",", new string[] { ((long)(DateTime.UtcNow - epoch).TotalMilliseconds).ToString(), BitConverter.ToUInt32(s, 80).ToString(), BitConverter.ToUInt32(s, 84).ToString(), BitConverter.ToUInt32(s, 76).ToString(),
                    BitConverter.ToUInt32(k, 40).ToString(), BitConverter.ToInt64(k, 0).ToString(), (BitConverter.ToInt64(k, 16) / 10000).ToString(), ((long)BitConverter.ToUInt32(s, 44) * 4096 / mb).ToString(), ws.ToString(), priv.ToString(), faults.ToString() }));
                if (++n % 20 == 0) w.Flush(); Thread.Sleep(100);
            }
        }
        return n + " rows" + (note == "" ? "" : ", trouble: " + note);
    }
}
'@
$id = 0
if (-not $Seconds) {
    $end = (Get-Date).AddMinutes(6)
    while (-not ($g = Get-Process ProjectZomboid64 -ErrorAction SilentlyContinue | Select-Object -First 1)) { if ((Get-Date) -gt $end) { 'no game in six minutes'; exit 1 }; Start-Sleep -Milliseconds 500 }
    $id = $g.Id
}
"disk $Disk, process $id"
[RBCounters]::Run($Out, $Disk, $id, $Seconds)
