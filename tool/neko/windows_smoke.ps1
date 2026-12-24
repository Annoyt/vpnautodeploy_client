# Installs the Windows build on a clean machine and walks a person's way
# through it (neko-release.yaml, job windows): the terms with their tick, the
# subscription by the link the bot's page opens, the connect button, a page
# through the VPN, every program through the VPN, removal. The exit speaks
# first, as the servers our users live on do, and another program holds
# FlClash's port all along. Exits non-zero with the reason. smoke/ holds a
# screenshot of every step, the names the app put on the screen, what the
# exit was asked for and the installer's log.
$ErrorActionPreference = 'Stop'
New-Item -ItemType Directory -Force smoke | Out-Null
$smoke = (Resolve-Path smoke).Path
$port = 18080
$taken = 7890
$page = 'http://smoke.neko.example/hello'

Add-Type -AssemblyName System.Windows.Forms, System.Drawing
# Flutter on Windows names its buttons to screen readers through the old
# interface only (MSAA, IAccessible); to UI Automation its window is one
# nameless pane.
Add-Type -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;
using System.Text;

[ComImport, Guid("618736E0-3C3D-11CF-810C-00AA00389B71"), InterfaceType(ComInterfaceType.InterfaceIsDual)]
public interface IAccessible {
  object Parent { [DispId(-5000)] [return: MarshalAs(UnmanagedType.IDispatch)] get; }
  int ChildCount { [DispId(-5001)] get; }
  [DispId(-5002)] [return: MarshalAs(UnmanagedType.IDispatch)] object Child(object child);
  [DispId(-5003)] [return: MarshalAs(UnmanagedType.BStr)] string Name(object child);
  [DispId(-5004)] [return: MarshalAs(UnmanagedType.BStr)] string Value(object child);
  [DispId(-5005)] [return: MarshalAs(UnmanagedType.BStr)] string Description(object child);
  [DispId(-5006)] object Role(object child);
  [DispId(-5007)] object State(object child);
  [DispId(-5008)] [return: MarshalAs(UnmanagedType.BStr)] string Help(object child);
  [DispId(-5009)] int HelpTopic([MarshalAs(UnmanagedType.BStr)] out string file, object child);
  [DispId(-5010)] [return: MarshalAs(UnmanagedType.BStr)] string Shortcut(object child);
  [DispId(-5011)] object Focus();
  [DispId(-5012)] object Selection();
  [DispId(-5013)] [return: MarshalAs(UnmanagedType.BStr)] string DefaultAction(object child);
  [DispId(-5014)] void Select(int flags, object child);
  [DispId(-5015)] void Location(out int x, out int y, out int width, out int height, object child);
}

public class Shown {
  public string Name; public int Role, X, Y, W, H;
}

public static class Screen {
  delegate bool EachWindow(IntPtr window, IntPtr data);
  [DllImport("user32.dll")] static extern bool EnumChildWindows(IntPtr parent, EachWindow each, IntPtr data);
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetClassNameW(IntPtr window, StringBuilder name, int size);
  [DllImport("user32.dll")] static extern bool SetCursorPos(int x, int y);
  [DllImport("user32.dll")] static extern void mouse_event(uint flags, uint dx, uint dy, uint data, UIntPtr extra);
  [DllImport("oleacc.dll")] static extern int AccessibleObjectFromWindow(IntPtr window, uint id, ref Guid iid,
    [MarshalAs(UnmanagedType.Interface)] out IAccessible found);
  [DllImport("oleacc.dll")] static extern int AccessibleChildren(IAccessible parent, int start, int count,
    [Out, MarshalAs(UnmanagedType.LPArray, SizeParamIndex = 2)] object[] children, out int obtained);

  public static List<Shown> Read(IntPtr window) {
    IntPtr view = IntPtr.Zero;
    EnumChildWindows(window, (child, _) => {
      var name = new StringBuilder(64);
      GetClassNameW(child, name, 64);
      if (name.ToString() == "FLUTTERVIEW") view = child;
      return view == IntPtr.Zero;
    }, IntPtr.Zero);
    if (view == IntPtr.Zero) throw new Exception("the window holds no Flutter view");
    const uint client = 0xFFFFFFFC;
    var iid = typeof(IAccessible).GUID;
    IAccessible root;
    Marshal.ThrowExceptionForHR(AccessibleObjectFromWindow(view, client, ref iid, out root));
    var found = new List<Shown>();
    Walk(root, found, 0);
    return found;
  }

  static void Walk(IAccessible node, List<Shown> found, int depth) {
    if (depth > 80 || found.Count > 2000) return;
    Add(node, 0, found);
    object[] children;
    int obtained;
    // The screen changes while it is read: what has gone is not there.
    try {
      children = new object[node.ChildCount];
      if (children.Length == 0 || AccessibleChildren(node, 0, children.Length, children, out obtained) < 0) return;
    } catch (Exception) { return; }
    for (var i = 0; i < obtained; i++) {
      if (children[i] is int) Add(node, (int)children[i], found);
      else if (children[i] is IAccessible) Walk((IAccessible)children[i], found, depth + 1);
    }
  }

  static void Add(IAccessible node, int child, List<Shown> found) {
    try {
      var name = node.Name(child);
      if (string.IsNullOrWhiteSpace(name)) return;
      var item = new Shown { Name = name };
      node.Location(out item.X, out item.Y, out item.W, out item.H, child);
      var role = node.Role(child);
      if (role is int) item.Role = (int)role;
      if (item.W > 0 && item.H > 0) found.Add(item);
    } catch (Exception) { }
  }

  public static void Click(int x, int y) {
    SetCursorPos(x, y);
    System.Threading.Thread.Sleep(150);
    mouse_event(2, 0, 0, 0, UIntPtr.Zero);
    System.Threading.Thread.Sleep(80);
    mouse_event(4, 0, 0, 0, UIntPtr.Zero);
  }
}
'@

function Wait-Until($seconds, [scriptblock]$check) {
  for ($i = 0; $i -lt $seconds; $i++) { if (& $check) { return $true }; Start-Sleep 1 }
  return $false
}
function Screenshot($name) {
  try {
    $area = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
    $shot = New-Object System.Drawing.Bitmap $area.Width, $area.Height
    [System.Drawing.Graphics]::FromImage($shot).CopyFromScreen($area.Location, [System.Drawing.Point]::Empty, $area.Size)
    $shot.Save("$smoke\$name.png")
  } catch { Write-Host "no screenshot: $_" }
}
# $blind says why nothing was read: a dead app and a reader that cannot see
# are two different failures.
function Get-Shown {
  $script:blind = 'NekoVPN has no window'
  $app = Get-Process NekoVPN -ErrorAction SilentlyContinue | Where-Object { $_.MainWindowHandle -ne 0 } | Select-Object -First 1
  if (-not $app) { return }
  try {
    $items = [Screen]::Read($app.MainWindowHandle)
    $script:blind = if ($items.Count) { '' } else { 'the window names nothing' }
    $items
  } catch { $script:blind = "the window cannot be read: $_" }
}
function Save-Names($name) {
  Get-Shown | ForEach-Object { "$($_.Role) | $($_.Name -replace '\s+', ' ') | $($_.X),$($_.Y) $($_.W)x$($_.H)" } |
    Set-Content -Encoding utf8 "$smoke\$name.txt"
}
function Step($name) { Screenshot $name; Save-Names $name; Write-Host "-- $name" }
function Fail($why) {
  Step 'failed'
  if ($script:blind) { $why = "$why ($script:blind)" }
  Write-Error $why
  exit 1
}
# The closest name wins: «Start» over «Add a profile to get started».
function Find-Shown($text) {
  Get-Shown | Where-Object { $_.Name -clike "*$text*" } | Sort-Object { $_.Name.Length } | Select-Object -First 1
}
function Press($text, $seconds = 30) {
  $script:found = $null
  if (-not (Wait-Until $seconds { $script:found = Find-Shown $text; $null -ne $script:found })) { Fail "no «$text» on the screen" }
  Start-Sleep -Milliseconds 700
  $at = Find-Shown $text
  if (-not $at) { $at = $script:found }
  [Screen]::Click([int]($at.X + $at.W / 2), [int]($at.Y + $at.H / 2))
  Start-Sleep 1
}
function Through-Vpn($what, $seconds, [scriptblock]$fetch) {
  $script:got = ''
  if (-not (Wait-Until $seconds { $script:got = "$(& $fetch)"; $script:got -eq 'through the exit' })) { Fail "$what answered «$script:got»" }
  Write-Host "$what goes through the VPN"
}
function Get-Proxy { Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings' }

$setup = Get-ChildItem release -Filter '*-windows-x64-setup.exe' | Select-Object -First 1
if (-not $setup) { Fail 'no setup in release/' }
$run = Start-Process $setup.FullName -Wait -PassThru -ArgumentList '/VERYSILENT', '/SUPPRESSMSGBOXES', '/NORESTART', "/LOG=$smoke\install.log"
if ($run.ExitCode -ne 0) { Fail "the installer exited with $($run.ExitCode)" }
$dir = "$env:ProgramFiles\NekoVPN"
foreach ($file in 'NekoVPN.exe', 'FlClashCore.exe', 'FlClashHelperService.exe', 'unins000.exe') {
  if (-not (Test-Path "$dir\$file")) { Fail "$file is not in $dir" }
}
$info = (Get-Item "$dir\NekoVPN.exe").VersionInfo
Write-Host "NekoVPN.exe: $($info.CompanyName) / $($info.ProductName) / $($info.FileDescription) $($info.FileVersion)"
if ($info.CompanyName -ne 'com.nekovpn' -or $info.FileDescription -ne 'NekoVPN') { Fail 'the exe carries another identity' }

$python = (Get-Command python).Source
$exit = Start-Process $python -PassThru -WindowStyle Hidden -ArgumentList '-I', 'tool/neko/windows_smoke_exit.py', $port, $taken `
  -RedirectStandardOutput "$smoke\exit.log" -RedirectStandardError "$smoke\exit.err.log"
if (-not (Wait-Until 20 { "$(curl.exe -s -m 2 http://127.0.0.1:$taken/)" -eq 'another program' })) { Fail "nobody holds port $taken" }

# The terms: one tick, no text to type; the core waits for them.
Start-Process "$dir\NekoVPN.exe"
$core = { @(Get-Process FlClashCore -ErrorAction SilentlyContinue | Where-Object { $_.Path -like "$dir\*" }).Count -gt 0 }
if (-not (Wait-Until 60 { $null -ne (Find-Shown 'I have read and understand') })) { Fail 'no terms with a tick' }
Step '1-terms'
if (& $core) { Fail 'the core started before the terms were accepted' }
Press 'I have read and understand'
Press 'Agree'
if (-not (Wait-Until 60 $core)) { Fail 'the app did not start its core in a minute' }
if (-not (Wait-Until 30 { $null -ne (Find-Shown 'Paste the link') })) { Fail 'the home screen does not offer to add a subscription' }
Step '2-home'

# The page's «Добавить подписку» opens our link; clash:// stays FlClash's.
$classes = 'HKCU:\Software\Classes'
if (-not (Wait-Until 10 { Test-Path "$classes\nekovpn\shell\open\command" })) { Fail 'nekovpn:// opens nothing' }
foreach ($scheme in 'clash', 'clashmeta') {
  if (Test-Path "$classes\$scheme") { Fail "it took ${scheme}:// from FlClash" }
}
$link = 'nekovpn://install-config?url=' + [uri]::EscapeDataString("http://127.0.0.1:$port/profile.yaml")
Start-Process $link
if (-not (Wait-Until 30 { $null -ne (Find-Shown 'Confirm') })) { Fail 'the subscription link did not ask to add it' }
Step '3-add'
Press 'Confirm'
if (-not (Wait-Until 30 { $null -eq (Find-Shown 'Paste the link') -and $null -ne (Find-Shown 'Refresh subscription') })) { Fail 'the subscription was not added' }
Step '4-added'
if (-not (Select-String -Quiet 'GET /profile.yaml' "$smoke\exit.log")) { Fail 'nobody asked for the subscription' }

# Connected: what Windows was told to use, then what a browser reads.
Press 'Start'
if (-not (Wait-Until 30 { (Get-Proxy).ProxyEnable -eq 1 })) { Fail 'the system proxy is off while connected' }
$proxy = [regex]::Match("$((Get-Proxy).ProxyServer)", '(127\.0\.0\.1|localhost):(\d+)')
Write-Host "the system proxy: $((Get-Proxy).ProxyServer)"
if (-not $proxy.Success) { Fail "the system proxy is «$((Get-Proxy).ProxyServer)»" }
if ([int]$proxy.Groups[2].Value -eq $taken) { Fail "it uses port $taken, which FlClash holds" }
Through-Vpn 'the port' 30 { curl.exe -s -m 5 -x "http://$($proxy.Value)" $page }
Through-Vpn 'a browser' 20 { powershell.exe -NoProfile -Command "(Invoke-WebRequest -UseBasicParsing -TimeoutSec 5 $page).Content" }
Start-Sleep 5
Step '5-connected'
Get-Process NekoVPN, FlClashCore | Format-Table Name, Id, @{ n = 'MB'; e = { [int]($_.WorkingSet64 / 1MB) } }, Path -AutoSize | Out-String | Write-Host

# Every program: the helper service and the adapter, no proxy asked for.
Press 'Settings'
Step '6-settings'
Press 'Every program through the VPN'
Through-Vpn 'a program that knows no proxy' 60 { curl.exe -s -m 5 --noproxy '*' $page }
if (-not (Get-Service NekoVPNHelperService -ErrorAction SilentlyContinue)) { Fail 'no helper service under our name' }
Step '7-every-program'

# Its own data folder, and nothing in FlClash's.
if (-not (Test-Path "$env:APPDATA\com.nekovpn\client")) { Fail 'no data folder com.nekovpn\client' }
if (Test-Path "$env:APPDATA\com.follow") { Fail "it wrote into FlClash's folder, com.follow" }
if (Get-Service FlClashHelperService -ErrorAction SilentlyContinue) { Fail "it registered the helper under FlClash's name" }
if (Select-String -Quiet 'the client spoke first' "$smoke\exit.log") { Fail 'it spoke before the server did' }

# Removed while connected: no process, no service, no dead proxy left behind.
$gone = Start-Process "$dir\unins000.exe" -Wait -PassThru -ArgumentList '/VERYSILENT', '/SUPPRESSMSGBOXES', '/NORESTART'
$script:blind = ''
if ($gone.ExitCode -ne 0) { Fail "the uninstaller exited with $($gone.ExitCode)" }
if (-not (Wait-Until 30 { -not (Test-Path "$dir\NekoVPN.exe") })) { Fail 'the uninstaller left the app' }
if (Get-Process NekoVPN, FlClashCore -ErrorAction SilentlyContinue) { Fail 'the uninstaller left processes' }
if (Get-Service NekoVPNHelperService -ErrorAction SilentlyContinue) { Fail 'the uninstaller left the helper service' }
if ((Get-Proxy).ProxyEnable -eq 1) { Fail 'the uninstaller left the system proxy on: no browser would open a page' }
if (Test-Path "$classes\nekovpn") { Fail 'the uninstaller left nekovpn:// behind' }
Stop-Process $exit -ErrorAction SilentlyContinue
Write-Host 'installed, agreed, subscribed, connected, removed'
