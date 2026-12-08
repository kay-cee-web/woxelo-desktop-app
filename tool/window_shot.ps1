param(
  [string]$Action = 'shot',
  [string]$Out = ''
)
# Saves a PNG of the running woxelo_desktop window's Flutter view, using
# PrintWindow, so the window does not need to be in front and the rest of the
# screen is never captured. Used by integration_test/click_through_test.dart.
Add-Type -AssemblyName System.Drawing
Add-Type @"
using System;
using System.Text;
using System.Runtime.InteropServices;
public class WoxShot {
  public delegate bool EnumProc(IntPtr h, IntPtr l);
  [DllImport("user32.dll")] public static extern bool EnumChildWindows(IntPtr p, EnumProc f, IntPtr l);
  [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern int GetClassName(IntPtr h, StringBuilder s, int n);
  [DllImport("user32.dll")] public static extern bool GetClientRect(IntPtr h, out RECT r);
  [DllImport("user32.dll")] public static extern bool PrintWindow(IntPtr h, IntPtr dc, uint f);
  [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
  public struct RECT { public int L, T, R, B; }
  public static IntPtr view;
  public static IntPtr FindView(IntPtr top) {
    view = IntPtr.Zero;
    EnumChildWindows(top, (h, l) => {
      var sb = new StringBuilder(256); GetClassName(h, sb, 256);
      if (sb.ToString().StartsWith("FLUTTERVIEW")) { view = h; return false; }
      return true;
    }, IntPtr.Zero);
    return view;
  }
}
"@
[WoxShot]::SetProcessDPIAware() | Out-Null
$p = Get-Process | Where-Object { $_.ProcessName -like 'woxelo*' -and $_.MainWindowHandle -ne 0 } | Select-Object -First 1
if (-not $p -or $Out -eq '') { exit 1 }
$view = [WoxShot]::FindView($p.MainWindowHandle)
if ($view -eq [IntPtr]::Zero) { $view = $p.MainWindowHandle }
$r = New-Object WoxShot+RECT; [WoxShot]::GetClientRect($view, [ref]$r) | Out-Null
$bmp = New-Object System.Drawing.Bitmap ($r.R - $r.L), ($r.B - $r.T)
$g = [System.Drawing.Graphics]::FromImage($bmp)
$dc = $g.GetHdc()
[WoxShot]::PrintWindow($view, $dc, 2) | Out-Null   # PW_RENDERFULLCONTENT
$g.ReleaseHdc($dc); $g.Dispose()
$bmp.Save($Out, [System.Drawing.Imaging.ImageFormat]::Png); $bmp.Dispose()
