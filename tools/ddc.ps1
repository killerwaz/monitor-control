# Monitor settings over DDC/CI.
# Run from the repository root in PowerShell.
#   .\tools\ddc.ps1 get 0x12    # Read contrast
#   .\tools\ddc.ps1 set 0x12 50 # Set contrast to 50
#   New-Item -ItemType Directory -Force .\calibration-backups | Out-Null
#   .\tools\ddc.ps1 backup .\calibration-backups\display.json
#   .\tools\ddc.ps1 restore .\calibration-backups\display.json
param([string]$Action = "get", [string]$Code, [string]$Value)

# Settings that matter for calibration (VCP codes)
$Names = [ordered]@{
  0x10 = "Brightness"; 0x12 = "Contrast"; 0x14 = "Colour preset"
  0x16 = "Red gain"; 0x18 = "Green gain"; 0x1A = "Blue gain"
  0x6C = "Red black level"; 0x6E = "Green black level"; 0x70 = "Blue black level"
  0xDC = "Picture mode"
}

if (-not ("Ddc" -as [type])) {
Add-Type -TypeDefinition @"
using System; using System.Runtime.InteropServices;
public static class Ddc {
  [StructLayout(LayoutKind.Sequential, CharSet=CharSet.Unicode)]
  public struct PM { public IntPtr h; [MarshalAs(UnmanagedType.ByValTStr, SizeConst=128)] public string d; }
  public delegate bool E(IntPtr m, IntPtr dc, IntPtr r, IntPtr p);
  [DllImport("user32.dll")] static extern bool EnumDisplayMonitors(IntPtr a, IntPtr b, E c, IntPtr d);
  [DllImport("dxva2.dll")] static extern bool GetNumberOfPhysicalMonitorsFromHMONITOR(IntPtr m, out uint n);
  [DllImport("dxva2.dll")] static extern bool GetPhysicalMonitorsFromHMONITOR(IntPtr m, uint n, [Out] PM[] a);
  [DllImport("dxva2.dll")] static extern bool GetVCPFeatureAndVCPFeatureReply(IntPtr h, byte c, IntPtr t, out uint cur, out uint max);
  [DllImport("dxva2.dll")] static extern bool SetVCPFeature(IntPtr h, byte c, uint v);
  [DllImport("dxva2.dll")] static extern bool DestroyPhysicalMonitor(IntPtr h);
  static IntPtr Open() {
    IntPtr first = IntPtr.Zero;
    EnumDisplayMonitors(IntPtr.Zero, IntPtr.Zero, (m, dc, r, p) => { if (first == IntPtr.Zero) first = m; return true; }, IntPtr.Zero);
    uint n; GetNumberOfPhysicalMonitorsFromHMONITOR(first, out n);
    var a = new PM[n]; GetPhysicalMonitorsFromHMONITOR(first, n, a); return a[0].h;
  }
  public static long[] Get(byte code) {
    var h = Open(); uint cur, max;
    bool ok = GetVCPFeatureAndVCPFeatureReply(h, code, IntPtr.Zero, out cur, out max);
    DestroyPhysicalMonitor(h);
    return ok ? new long[] { cur, max } : null;
  }
  public static bool Set(byte code, uint v) {
    var h = Open(); bool ok = SetVCPFeature(h, code, v);
    System.Threading.Thread.Sleep(100); DestroyPhysicalMonitor(h); return ok;
  }
}
"@
}

function Read-Setting($c) { $r = [Ddc]::Get([byte]$c); if ($r) { [pscustomobject]@{ Code = ('0x{0:X2}' -f $c); Name = ($Names.GetEnumerator() | Where-Object Key -eq ([int]$c)).Value; Value = $r[0]; Max = $r[1] } } }

switch ($Action) {
  "get"     { if ($Code) { Read-Setting ([int]$Code) } else { foreach ($c in $Names.Keys) { Read-Setting $c } } }
  "set"     { $ok = [Ddc]::Set([byte][int]$Code, [uint32]$Value); Start-Sleep -Milliseconds 300; "set ok=$ok"; Read-Setting ([int]$Code) }
  "backup"  { $all = foreach ($c in $Names.Keys) { Read-Setting $c }; $all | ConvertTo-Json | Set-Content $Code -Encoding utf8; $all }
  "restore" {
    # Colour preset first, so the gains it unlocks are applied after it.
    $saved = Get-Content $Code -Raw | ConvertFrom-Json
    $saved = @($saved | Where-Object Code -eq '0x14') + @($saved | Where-Object Code -ne '0x14')
    foreach ($s in $saved) { [void][Ddc]::Set([byte][int]$s.Code, [uint32]$s.Value); Start-Sleep -Milliseconds 200 }
    foreach ($c in $Names.Keys) { Read-Setting $c }
  }
}
