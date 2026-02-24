Add-Type @"
using System;
using System.Runtime.InteropServices;

public class W {
  public const int GWL_STYLE = -16;

  public const int WS_CAPTION = 0x00C00000;
  public const int WS_THICKFRAME = 0x00040000;
  public const int WS_MINIMIZE = 0x20000000;
  public const int WS_MAXIMIZEBOX = 0x00010000;
  public const int WS_SYSMENU = 0x00080000;

  public const int WS_POPUP = unchecked((int)0x80000000);

  public const uint SWP_NOMOVE = 0x0002;
  public const uint SWP_NOSIZE = 0x0001;
  public const uint SWP_NOZORDER = 0x0004;
  public const uint SWP_FRAMECHANGED = 0x0020;
  public const uint SWP_SHOWWINDOW = 0x0040;

  public const int MONITOR_DEFAULTTONEAREST = 2;

  [StructLayout(LayoutKind.Sequential)]
  public struct RECT { public int left, top, right, bottom; }

  [StructLayout(LayoutKind.Sequential)]
  public struct MONITORINFO {
    public int cbSize;
    public RECT rcMonitor;
    public RECT rcWork;
    public int dwFlags;
  }

  [DllImport("user32.dll")] public static extern int GetWindowLong(IntPtr hWnd, int nIndex);
  [DllImport("user32.dll")] public static extern int SetWindowLong(IntPtr hWnd, int nIndex, int dwNewLong);

  [DllImport("user32.dll")] public static extern bool SetWindowPos(
    IntPtr hWnd, IntPtr hWndInsertAfter, int X, int Y, int cx, int cy, uint uFlags);

  [DllImport("user32.dll")] public static extern IntPtr MonitorFromWindow(IntPtr hwnd, int dwFlags);
  [DllImport("user32.dll")] public static extern bool GetMonitorInfo(IntPtr hMonitor, ref MONITORINFO lpmi);
}
"@

$exe = "C:\Users\tyler.ziepes\Downloads\The-Henry-Stickmin-Collection-Steamrip.com\The Henry Stickmin Collection v11.08.2020\HenryStickmin.exe"

$p = Start-Process $exe -PassThru

# Wait for a real window handle
$hwnd = [IntPtr]::Zero
for ($i=0; $i -lt 160 -and $hwnd -eq [IntPtr]::Zero; $i++) {
  Start-Sleep -Milliseconds 250
  try { $p.Refresh() } catch {}
  $hwnd = $p.MainWindowHandle
}

if ($hwnd -eq [IntPtr]::Zero) {
  Write-Host "Couldn't detect the window handle. Try running the game first, then run this script again."
  exit
}

# Get the FULL monitor bounds (rcMonitor), not the work area (rcWork)
$mon = [W]::MonitorFromWindow($hwnd, [W]::MONITOR_DEFAULTTONEAREST)
$mi = New-Object W+MONITORINFO
$mi.cbSize = [Runtime.InteropServices.Marshal]::SizeOf($mi)
[void][W]::GetMonitorInfo($mon, [ref]$mi)

$X = $mi.rcMonitor.left
$Y = $mi.rcMonitor.top
$WID = $mi.rcMonitor.right - $mi.rcMonitor.left
$HEI = $mi.rcMonitor.bottom - $mi.rcMonitor.top

# Remove normal window chrome + force popup style
$style = [W]::GetWindowLong($hwnd, [W]::GWL_STYLE)
$style = $style -band (-bnot ([W]::WS_CAPTION -bor [W]::WS_THICKFRAME -bor [W]::WS_MINIMIZE -bor [W]::WS_MAXIMIZEBOX -bor [W]::WS_SYSMENU))
$style = $style -bor [W]::WS_POPUP
[void][W]::SetWindowLong($hwnd, [W]::GWL_STYLE, $style)

# Apply frame change + move/resize to exact monitor bounds
[void][W]::SetWindowPos($hwnd, [IntPtr]::Zero, $X, $Y, $WID, $HEI, [W]::SWP_FRAMECHANGED -bor [W]::SWP_SHOWWINDOW)
