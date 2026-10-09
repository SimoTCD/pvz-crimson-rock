# tools/capture_gui.ps1 - screenshot + pixel self-check helper for GUI verification.
# ASCII-only on purpose (PowerShell 5.1 decodes BOM-less UTF-8 .ps1 as ANSI and
# corrupts non-ASCII text, silently swallowing following statements).
# Usage: see docs/GAME_DESIGN_DETAILED.md 16.15 - it copies the project to %TEMP%,
# launches exactly one Godot GUI process, records its PID, captures, self-checks,
# and (with -KillAfter) kills only that PID.

param(
  [string]$Project = "",
  [string]$OutPng = "",
  [int]$WaitMs = 9000,
  [string]$UserArgs = "",
  [switch]$KillAfter
)

# Capture the whole desktop and self-check a few known pixels.
# Only ever kills the single PID this script started.
#
# NOTE: this file is ASCII-only on purpose. Windows PowerShell 5.1 decodes a
# BOM-less UTF-8 .ps1 as ANSI, and non-ASCII text silently corrupts the parser.

Add-Type -Namespace Win -Name Cap -MemberDefinition @'
[DllImport("user32.dll")] public static extern IntPtr SetThreadDpiAwarenessContext(IntPtr ctx);
[DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr hWnd);
[DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr hWnd, int nCmdShow);
[DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr hWnd, out RECT lpRect);
[StructLayout(LayoutKind.Sequential)] public struct RECT { public int Left; public int Top; public int Right; public int Bottom; }
'@
Add-Type -AssemblyName System.Drawing
Add-Type -AssemblyName System.Windows.Forms

[Win.Cap]::SetThreadDpiAwarenessContext([IntPtr](-4)) | Out-Null

if ($Project -eq "") { throw "Project path required" }
if ($OutPng -eq "") { throw "OutPng path required" }

$godot = "E:\Godot\Godot_v4.7-stable_win64.exe"
if (-not (Test-Path $godot)) { throw "Godot GUI exe not found: $godot" }

$argline = '--path "' + $Project + '"'
if ($UserArgs -ne "") { $argline = $argline + ' -- ' + $UserArgs }

Write-Output ("launching pid target: " + $godot)
$proc = Start-Process -FilePath $godot -ArgumentList $argline -PassThru
$pid_ = $proc.Id
Write-Output ("pid=" + $pid_)

Start-Sleep -Milliseconds $WaitMs
if ($proc.HasExited) {
  Write-Output ("PROCESS EXITED EARLY code=" + $proc.ExitCode)
  exit 1
}

$handle = $proc.MainWindowHandle
Write-Output ("hwnd=" + $handle)
if ($handle -ne [IntPtr]::Zero) {
  [Win.Cap]::ShowWindow($handle, 9) | Out-Null
  [Win.Cap]::SetForegroundWindow($handle) | Out-Null
  Start-Sleep -Milliseconds 800
  $r = New-Object Win.Cap+RECT
  [Win.Cap]::GetWindowRect($handle, [ref]$r) | Out-Null
  Write-Output ("window rect = {0},{1} - {2},{3} ({4}x{5})" -f $r.Left, $r.Top, $r.Right, $r.Bottom, ($r.Right - $r.Left), ($r.Bottom - $r.Top))
}

$bounds = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
Write-Output ("desktop = {0}x{1}" -f $bounds.Width, $bounds.Height)
$bmp = New-Object System.Drawing.Bitmap($bounds.Width, $bounds.Height)
$gfx = [System.Drawing.Graphics]::FromImage($bmp)
$gfx.CopyFromScreen($bounds.X, $bounds.Y, 0, 0, $bmp.Size)
$bmp.Save($OutPng, [System.Drawing.Imaging.ImageFormat]::Png)
$gfx.Dispose()
$bmp.Dispose()
Write-Output ("saved " + $OutPng)

# --- pixel self-check ------------------------------------------------
# Lawn green is RGB 87,140,61. Count how many pixels match it so we can
# prove the capture is the game and not some other window.
$img = [System.Drawing.Image]::FromFile($OutPng)
$bmp2 = New-Object System.Drawing.Bitmap($img)
$lawn = 0
$step = 2
for ($y = 0; $y -lt $bmp2.Height; $y += $step) {
  for ($x = 0; $x -lt $bmp2.Width; $x += $step) {
    $c = $bmp2.GetPixel($x, $y)
    if ($c.R -eq 87 -and $c.G -eq 140 -and $c.B -eq 61) { $lawn++ }
  }
}
Write-Output ("lawn-green sampled pixels = " + $lawn)
foreach ($pt in @(@(960,540), @(100,100), @(1800,1020))) {
  $c = $bmp2.GetPixel($pt[0], $pt[1])
  Write-Output ("pixel {0},{1} = {2},{3},{4}" -f $pt[0], $pt[1], $c.R, $c.G, $c.B)
}
# non-black coverage: proves something was actually rendered
$nonBlack = 0
for ($y = 0; $y -lt $bmp2.Height; $y += 8) {
  for ($x = 0; $x -lt $bmp2.Width; $x += 8) {
    $c = $bmp2.GetPixel($x, $y)
    if (($c.R + $c.G + $c.B) -gt 30) { $nonBlack++ }
  }
}
Write-Output ("non-black sampled pixels = " + $nonBlack)
$bmp2.Dispose()
$img.Dispose()

if ($KillAfter) {
  if (-not $proc.HasExited) {
    Write-Output ("killing only pid " + $pid_)
    Stop-Process -Id $pid_ -Force
    Start-Sleep -Milliseconds 400
  }
  Write-Output ("exited=" + $proc.HasExited)
} else {
  Write-Output ("leaving pid " + $pid_ + " running")
}
