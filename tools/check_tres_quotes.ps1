# check_tres_quotes.ps1 -- guard against a project-killing .tres bug.
#
# WHY THIS EXISTS (round 19, a real bug that cost the owner a lot of time):
#   In a Godot .tres file a string property is written as  key = "text".
#   If the text itself contains an UNESCAPED ASCII double quote:
#       design_note = "... owner said "do not change" ..."
#   the parser ends the string at the first inner quote. Everything written
#   AFTER that line in the same string is silently swallowed, and --
#   this is the nasty part -- properties that follow may be dropped too.
#   Measured damage: `cost = 1` was silently discarded, so the potato mine and
#   the iceberg lettuce loaded with cost = 0, and the game refused to plant them
#   with "invalid plant data". NOTHING was printed anywhere. The headless
#   assertions did not catch it either, because the checks were on the effect
#   dict (which came BEFORE the bad note), not on the properties after it.
#
# THE RULE: inside a .tres / .tscn string, quote with FULL-WIDTH marks
#   (U+201C " and U+201D ") or escape with \". Never a bare ASCII ".
#
# This script exits 1 and lists every offending file/line, so it can be used as
# a pre-commit / CI style gate. ASCII-only output on purpose (Windows PowerShell
# 5.1 decodes BOM-less UTF-8 .ps1 files as ANSI).
param(
  [string]$Root = "",
  [switch]$Quiet
)

if ([string]::IsNullOrWhiteSpace($Root)) {
  $Root = Split-Path -Parent $PSScriptRoot
}
if (-not (Test-Path $Root)) {
  Write-Output ("root not found: " + $Root)
  exit 2
}

$files = Get-ChildItem $Root -Recurse -Include *.tres, *.tscn -File |
  Where-Object { $_.FullName -notmatch "\\\.godot\\" }
$bad = 0
$checked = 0

foreach ($f in $files) {
  $checked++
  $lines = [System.IO.File]::ReadAllLines($f.FullName, (New-Object System.Text.UTF8Encoding($false)))
  for ($i = 0; $i -lt $lines.Count; $i++) {
    $line = $lines[$i]
    $eq = $line.IndexOf(" = ")
    if ($eq -le 0) { continue }
    $val = $line.Substring($eq + 3)
    if (-not $val.StartsWith('"')) { continue }
    if ($val.Length -lt 2) { continue }
    if (-not $val.EndsWith('"')) {
      # A string that does not end with a quote on the same line: either the
      # value legitimately spans lines (rare) or the quote was never closed.
      Write-Output ("[UNTERMINATED] {0}:{1}  key={2}" -f `
        $f.FullName.Substring($Root.Length).TrimStart("\"), ($i + 1), $line.Substring(0, $eq))
      $bad++
      continue
    }
    $inner = $val.Substring(1, $val.Length - 2)
    # Count only UNESCAPED ASCII double quotes: a quote preceded by an odd number of
    # backslashes is escaped (\" ) and does NOT end the string, so it cannot trigger
    # the silent-swallow bug this gate exists for.
    # (Round 33: the old version counted every quote, so a perfectly valid
    #  design_note containing \"normal\", \"hard\" was reported as a failure even
    #  though the file loaded fine -- the gate contradicted its own message.)
    $count = 0
    $escaped = $false
    for ($k = 0; $k -lt $inner.Length; $k++) {
      $code = [int][char]$inner[$k]
      if ($code -eq 0x5C) { $escaped = -not $escaped; continue }
      if ($code -eq 0x22 -and -not $escaped) { $count++ }
      $escaped = $false
    }
    if ($count -gt 0) {
      Write-Output ("[EMBEDDED-QUOTE x{0}] {1}:{2}  key={3}" -f $count, `
        $f.FullName.Substring($Root.Length).TrimStart("\"), ($i + 1), $line.Substring(0, $eq))
      $bad++
    }
  }
}

if ($bad -gt 0) {
  Write-Output ""
  Write-Output ("FAILED: {0} problem(s) in {1} file(s)." -f $bad, $checked)
  Write-Output "Inside .tres/.tscn strings use full-width quotes, or escape as \`" (escaped quotes are accepted)."
  exit 1
}
if (-not $Quiet) {
  Write-Output ("OK: {0} .tres/.tscn file(s) checked, no unescaped ASCII quotes." -f $checked)
}
exit 0
