# fullscreen_menu.ps1
# Menu -> pick a taskbar window -> force borderless fullscreen on its current monitor

Add-Type @"
using System;
using System.Text;
using System.Runtime.InteropServices;
using System.Collections.Generic;

public class WinApi {
  public delegate bool EnumWindowsProc(IntPtr hWnd, IntPtr lParam);

  [DllImport("user32.dll")] public static extern bool EnumWindows(EnumWindowsProc lpEnumFunc, IntPtr lParam);
  [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr hWnd);
  [DllImport("user32.dll")] public static extern IntPtr GetShellWindow();
  [DllImport("user32.dll")] public static extern IntPtr GetWindow(IntPtr hWnd, uint uCmd);
  [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern int GetWindowText(IntPtr hWnd, StringBuilder lpString, int nMaxCount);
  [DllImport("user32.dll")] public static extern int GetWindowTextLength(IntPtr hWnd);
  [DllImport("user32.dll")] public static extern int GetWindowLong(IntPtr hWnd, int nIndex);
  [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr hWnd, out uint lpdwProcessId);

  [DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr hWnd, IntPtr hWndInsertAfter, int X, int Y, int cx, int cy, uint uFlags);
  [DllImport("user32.dll")] public static extern int SetWindowLong(IntPtr hWnd, int nIndex, int dwNewLong);

  [DllImport("user32.dll")] public static extern IntPtr MonitorFromWindow(IntPtr hwnd, int dwFlags);
  [DllImport("user32.dll")] public static extern bool GetMonitorInfo(IntPtr hMonitor, ref MONITORINFO lpmi);

  public const int GWL_STYLE = -16;
  public const int GWL_EXSTYLE = -20;

  public const int WS_CAPTION = 0x00C00000;
  public const int WS_THICKFRAME = 0x00040000;
  public const int WS_MINIMIZEBOX = 0x00020000;
  public const int WS_MAXIMIZEBOX = 0x00010000;
  public const int WS_SYSMENU = 0x00080000;
  public const int WS_POPUP = unchecked((int)0x80000000);

  public const int WS_EX_TOOLWINDOW = 0x00000080;
  public const int WS_EX_APPWINDOW  = 0x00040000;

  public const uint SWP_FRAMECHANGED = 0x0020;
  public const uint SWP_SHOWWINDOW   = 0x0040;
  public const uint SWP_NOZORDER     = 0x0004;

  public const int MONITOR_DEFAULTTONEAREST = 2;

  public const uint GW_OWNER = 4;

  [StructLayout(LayoutKind.Sequential)]
  public struct RECT { public int left, top, right, bottom; }

  [StructLayout(LayoutKind.Sequential)]
  public struct MONITORINFO {
    public int cbSize;
    public RECT rcMonitor;
    public RECT rcWork;
    public int dwFlags;
  }

  public class TaskbarWindow {
    public IntPtr Hwnd;
    public uint Pid;
    public string Title;
  }

  // Rough filter for "taskbar windows":
  // - visible, has title
  // - not the shell window
  // - no owner
  // - not toolwindow (tool windows usually don't show in taskbar)
  public static List<TaskbarWindow> GetTaskbarWindows() {
    var list = new List<TaskbarWindow>();
    IntPtr shell = GetShellWindow();

    EnumWindows((hWnd, lParam) => {
      if (hWnd == shell) return true;
      if (!IsWindowVisible(hWnd)) return true;

      int len = GetWindowTextLength(hWnd);
      if (len <= 0) return true;

      // Owned windows typically don't appear on taskbar
      IntPtr owner = GetWindow(hWnd, GW_OWNER);
      if (owner != IntPtr.Zero) return true;

      int exStyle = GetWindowLong(hWnd, GWL_EXSTYLE);
      bool isTool = (exStyle & WS_EX_TOOLWINDOW) != 0;
      if (isTool) return true;

      var sb = new StringBuilder(len + 1);
      GetWindowText(hWnd, sb, sb.Capacity);

      uint pid;
      GetWindowThreadProcessId(hWnd, out pid);

      list.Add(new TaskbarWindow { Hwnd = hWnd, Pid = pid, Title = sb.ToString() });
      return true;
    }, IntPtr.Zero);

    return list;
  }

  public static void ForceBorderlessFullscreen(IntPtr hWnd) {
    // Get current monitor bounds (full monitor, not work area)
    IntPtr mon = MonitorFromWindow(hWnd, MONITOR_DEFAULTTONEAREST);
    MONITORINFO mi = new MONITORINFO();
    mi.cbSize = Marshal.SizeOf(typeof(MONITORINFO));
    GetMonitorInfo(mon, ref mi);

    int X = mi.rcMonitor.left;
    int Y = mi.rcMonitor.top;
    int W = mi.rcMonitor.right - mi.rcMonitor.left;
    int H = mi.rcMonitor.bottom - mi.rcMonitor.top;

    // Remove borders/titlebar etc.
    int style = GetWindowLong(hWnd, GWL_STYLE);
    style &= ~(WS_CAPTION | WS_THICKFRAME | WS_MINIMIZEBOX | WS_MAXIMIZEBOX | WS_SYSMENU);
    style |= WS_POPUP;

    SetWindowLong(hWnd, GWL_STYLE, style);

    // Apply change and resize
    SetWindowPos(hWnd, IntPtr.Zero, X, Y, W, H, SWP_FRAMECHANGED | SWP_SHOWWINDOW | SWP_NOZORDER);
  }
}
"@

function Get-ProcNameAndPath([uint32]$pid) {
  try {
    $p = Get-Process -Id $pid -ErrorAction Stop
    $path = $null
    try { $path = $p.Path } catch { $path = $null }
    return @{ Name = $p.ProcessName; Path = $path }
  } catch {
    return @{ Name = "Unknown"; Path = $null }
  }
}

# Build menu
$wins = [WinApi]::GetTaskbarWindows()

if (-not $wins -or $wins.Count -eq 0) {
  Write-Host "No taskbar windows found."
  exit 1
}

# Sort nicer: by process then title
$menu = $wins | ForEach-Object {
  $info = Get-ProcNameAndPath $_.Pid
  [pscustomobject]@{
    Hwnd  = $_.Hwnd
    Pid   = $_.Pid
    Proc  = $info.Name
    Title = $_.Title
    Path  = $info.Path
  }
} | Sort-Object Proc, Title

Write-Host ""
Write-Host "Select an app window to force borderless fullscreen:"
Write-Host "---------------------------------------------------"
for ($i = 0; $i -lt $menu.Count; $i++) {
  $idx = $i + 1
  $t = $menu[$i].Title
  $p = $menu[$i].Proc
  Write-Host ("[{0}] {1} — {2}" -f $idx, $p, $t)
}
Write-Host ""

$choice = Read-Host "Enter number (or Q to quit)"
if ($choice -match '^[Qq]$') { exit 0 }
if ($choice -notmatch '^\d+$') { Write-Host "Invalid choice."; exit 1 }

$n = [int]$choice
if ($n -lt 1 -or $n -gt $menu.Count) { Write-Host "Out of range."; exit 1 }

$target = $menu[$n - 1]
Write-Host ""
Write-Host ("Fullscreening: {0} — {1}" -f $target.Proc, $target.Title)

[WinApi]::ForceBorderlessFullscreen($target.Hwnd)

Write-Host "Done."
