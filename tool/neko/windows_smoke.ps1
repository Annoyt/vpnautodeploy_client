# Installs the Windows build on a clean machine, starts it, looks at what it
# started and wrote, and removes it (neko-release.yaml, job windows). Exits
# non-zero with the reason; smoke/ holds the installer's log and a screenshot.
$ErrorActionPreference = 'Stop'
New-Item -ItemType Directory -Force smoke | Out-Null
$smoke = (Resolve-Path smoke).Path
function Fail($why) { Write-Error $why; exit 1 }
function Wait-Until($seconds, [scriptblock]$check) {
  for ($i = 0; $i -lt $seconds; $i++) { if (& $check) { return $true }; Start-Sleep 1 }
  return $false
}
function Screenshot($name) {
  try {
    Add-Type -AssemblyName System.Windows.Forms, System.Drawing
    $area = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
    $shot = New-Object System.Drawing.Bitmap $area.Width, $area.Height
    [System.Drawing.Graphics]::FromImage($shot).CopyFromScreen($area.Location, [System.Drawing.Point]::Empty, $area.Size)
    $shot.Save("$smoke\$name.png")
  } catch { Write-Host "no screenshot: $_" }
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

Start-Process "$dir\NekoVPN.exe"
$core = { @(Get-Process FlClashCore -ErrorAction SilentlyContinue | Where-Object { $_.Path -like "$dir\*" }).Count -gt 0 }
if (-not (Wait-Until 60 $core)) { Screenshot 'no-core'; Fail 'the app did not start its core in a minute' }
Start-Sleep 10
Screenshot 'started'
if (-not (Get-Process NekoVPN -ErrorAction SilentlyContinue)) { Fail 'the app is gone ten seconds after its core started' }
if (-not (& $core)) { Fail 'the core is gone ten seconds after it started' }
Get-Process NekoVPN, FlClashCore | Format-Table Name, Id, @{ n = 'MB'; e = { [int]($_.WorkingSet64 / 1MB) } }, Path -AutoSize | Out-String | Write-Host

# Its own data folder, and nothing in FlClash's.
if (-not (Test-Path "$env:APPDATA\com.nekovpn\client")) { Fail 'no data folder com.nekovpn\client' }
if (Test-Path "$env:APPDATA\com.follow") { Fail "it wrote into FlClash's folder, com.follow" }
if (Get-Service FlClashHelperService -ErrorAction SilentlyContinue) { Fail "it registered the helper under FlClash's name" }

$gone = Start-Process "$dir\unins000.exe" -Wait -PassThru -ArgumentList '/VERYSILENT', '/SUPPRESSMSGBOXES', '/NORESTART'
if ($gone.ExitCode -ne 0) { Fail "the uninstaller exited with $($gone.ExitCode)" }
if (-not (Wait-Until 30 { -not (Test-Path "$dir\NekoVPN.exe") })) { Fail 'the uninstaller left the app' }
if (Get-Process NekoVPN, FlClashCore -ErrorAction SilentlyContinue) { Fail 'the uninstaller left processes' }
Write-Host 'installed, started, removed'
