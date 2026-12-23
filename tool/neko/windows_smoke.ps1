# Installs the Windows build on a clean machine and walks a person's way
# through it (neko-release.yaml, job windows): the terms with their tick, the
# subscription by the link the bot's page opens, the connect button, a page
# through the VPN, every program through the VPN, removal. Exits non-zero with
# the reason. smoke/ holds a screenshot of every step, the names the app put
# on the screen, what the exit was asked for and the installer's log.
$ErrorActionPreference = 'Stop'
New-Item -ItemType Directory -Force smoke | Out-Null
$smoke = (Resolve-Path smoke).Path
$port = 18080
$page = 'http://smoke.neko.example/hello'

Add-Type -AssemblyName System.Windows.Forms, System.Drawing, UIAutomationClient, UIAutomationTypes
Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public static class Pointer {
  [DllImport("user32.dll")] static extern bool SetCursorPos(int x, int y);
  [DllImport("user32.dll")] static extern void mouse_event(uint flags, uint dx, uint dy, uint data, UIntPtr extra);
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
# Flutter answers accessibility once somebody asks its window.
function Get-Shown {
  $app = Get-Process NekoVPN -ErrorAction SilentlyContinue | Where-Object { $_.MainWindowHandle -ne 0 } | Select-Object -First 1
  if (-not $app) { return @() }
  try {
    $window = [System.Windows.Automation.AutomationElement]::FromHandle($app.MainWindowHandle)
    $all = $window.FindAll([System.Windows.Automation.TreeScope]::Descendants, [System.Windows.Automation.Condition]::TrueCondition)
    foreach ($element in $all) {
      $at = $element.Current.BoundingRectangle
      if ($element.Current.Name -and -not $at.IsEmpty -and $at.Width -gt 0) {
        [pscustomobject]@{ Name = $element.Current.Name; Type = $element.Current.ControlType.ProgrammaticName -replace 'ControlType.', ''; At = $at }
      }
    }
  } catch { @() }
}
function Save-Names($name) {
  Get-Shown | ForEach-Object { "$($_.Type) | $($_.Name -replace '\s+', ' ') | $([int]$_.At.X),$([int]$_.At.Y) $([int]$_.At.Width)x$([int]$_.At.Height)" } |
    Set-Content -Encoding utf8 "$smoke\$name.txt"
}
function Step($name) { Screenshot $name; Save-Names $name; Write-Host "-- $name" }
function Fail($why) { Step 'failed'; Write-Error $why; exit 1 }
# The closest name wins: «Start» over «Add a profile to get started».
function Find-Shown($text) {
  Get-Shown | Where-Object { $_.Name -clike "*$text*" } | Sort-Object { $_.Name.Length } | Select-Object -First 1
}
function Press($text, $seconds = 30) {
  $script:found = $null
  if (-not (Wait-Until $seconds { $script:found = Find-Shown $text; $null -ne $script:found })) { Fail "no «$text» on the screen" }
  Start-Sleep -Milliseconds 700
  $at = (Find-Shown $text).At
  [Pointer]::Click([int]($at.X + $at.Width / 2), [int]($at.Y + $at.Height / 2))
  Start-Sleep 1
}
function Through-Vpn($what, $seconds, [scriptblock]$fetch) {
  $script:got = ''
  if (-not (Wait-Until $seconds { $script:got = "$(& $fetch)"; $script:got -eq 'through the exit' })) { Fail "$what answered «$script:got»" }
  Write-Host "$what goes through the VPN"
}
function Get-ProxySwitch {
  (Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings').ProxyEnable
}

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
$exit = Start-Process $python -PassThru -WindowStyle Hidden -ArgumentList '-I', 'tool/neko/windows_smoke_exit.py', $port `
  -RedirectStandardOutput "$smoke\exit.log" -RedirectStandardError "$smoke\exit.err.log"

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

# The page's «Добавить подписку» opens this link; the app registers it.
$link = 'nekovpn://install-config?url=' + [uri]::EscapeDataString("http://127.0.0.1:$port/profile.yaml")
Start-Process $link
if (-not (Wait-Until 30 { $null -ne (Find-Shown 'Confirm') })) { Fail 'the subscription link did not ask to add it' }
Step '3-add'
Press 'Confirm'
if (-not (Wait-Until 30 { $null -eq (Find-Shown 'Paste the link') -and $null -ne (Find-Shown 'Refresh subscription') })) { Fail 'the subscription was not added' }
Step '4-added'
if (-not (Select-String -Quiet 'GET /profile.yaml' "$smoke\exit.log")) { Fail 'nobody asked for the subscription' }

# Connected: the port, then what a browser reads, the system's proxy.
Press 'Start'
Through-Vpn 'the port' 30 { curl.exe -s -m 5 -x http://127.0.0.1:7890 $page }
if ((Get-ProxySwitch) -ne 1) { Fail 'the system proxy is off while connected' }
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

# Removed while connected: no process, no service, no dead proxy left behind.
$gone = Start-Process "$dir\unins000.exe" -Wait -PassThru -ArgumentList '/VERYSILENT', '/SUPPRESSMSGBOXES', '/NORESTART'
if ($gone.ExitCode -ne 0) { Fail "the uninstaller exited with $($gone.ExitCode)" }
if (-not (Wait-Until 30 { -not (Test-Path "$dir\NekoVPN.exe") })) { Fail 'the uninstaller left the app' }
if (Get-Process NekoVPN, FlClashCore -ErrorAction SilentlyContinue) { Fail 'the uninstaller left processes' }
if (Get-Service NekoVPNHelperService -ErrorAction SilentlyContinue) { Fail 'the uninstaller left the helper service' }
if ((Get-ProxySwitch) -eq 1) { Fail 'the uninstaller left the system proxy on: no browser would open a page' }
Stop-Process $exit -ErrorAction SilentlyContinue
Write-Host 'installed, agreed, subscribed, connected, removed'
