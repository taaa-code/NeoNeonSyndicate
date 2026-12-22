# Verify mission/NPC coordinates are not buried inside building AABBs.
# Reads MapModule (buildings) and GameData (targets) straight from source,
# so it stays truthful without needing Roblox Studio at all.
# NOTE: ASCII-only on purpose. PowerShell 5.1 reads .ps1 as ANSI, so any
#       Japanese text in this file would be mojibake and break parsing.

$ErrorActionPreference = "Stop"

$src = Join-Path (Split-Path -Parent $PSScriptRoot) "src"
$mapSrc = [System.IO.File]::ReadAllText("$src/server/MapModule.luau", [System.Text.Encoding]::UTF8)
$gdSrc  = [System.IO.File]::ReadAllText("$src/shared/GameData.luau",  [System.Text.Encoding]::UTF8)

$V3 = 'Vector3\.new\(\s*(-?[\d.]+)\s*,\s*(-?[\d.]+)\s*,\s*(-?[\d.]+)\s*\)'
$LINE = "------------------------------------------------------------------------------"

# ---------- 1. building AABBs ----------
$boxes = New-Object System.Collections.ArrayList

function Add-Box($name, $sx, $sz, $px, $pz) {
    $o = New-Object PSObject -Property @{
        Name = $name
        X0 = $px - $sx/2
        X1 = $px + $sx/2
        Z0 = $pz - $sz/2
        Z1 = $pz + $sz/2
    }
    [void]$boxes.Add($o)
}

foreach ($label in @('bldgs','outerBldgs')) {
    $m = [regex]::Match($mapSrc, "local\s+$label\s*=\s*\{(.*?)\r?\n\t\}", 'Singleline')
    if (-not $m.Success) { continue }
    foreach ($row in [regex]::Matches($m.Groups[1].Value, "\{\s*$V3\s*,\s*$V3")) {
        $g = $row.Groups
        Add-Box $label ([double]$g[1].Value) ([double]$g[3].Value) ([double]$g[4].Value) ([double]$g[6].Value)
    }
}

# bases placed directly with p()
Add-Box "PoliceHQ"  70 50    0 -215
Add-Box "MafiaBase" 55 45  170  185
Add-Box "Nightclub" 60 55 -170 -185

# ---------- 2. collect target points ----------
function Get-Targets($block, $isNPC) {
    $rows = New-Object System.Collections.ArrayList
    foreach ($entry in [regex]::Matches($block, "\{(.*?)\r?\n\t\}", 'Singleline')) {
        $e = $entry.Groups[1].Value

        $who = $null
        if ($isNPC) {
            $nm = [regex]::Match($e, 'name\s*=\s*"([^"]+)"')
            if ($nm.Success) { $who = $nm.Groups[1].Value }
        } else {
            $idm = [regex]::Match($e, 'id\s*=\s*"([^"]+)"')
            if ($idm.Success) { $who = $idm.Groups[1].Value }
        }
        if (-not $who) { continue }

        foreach ($key in @('location','startPos','endPos','guardPos')) {
            $km = [regex]::Match($e, "$key\s*=\s*$V3")
            if ($km.Success) {
                $o = New-Object PSObject -Property @{
                    Who = $who; Key = $key
                    X = [double]$km.Groups[1].Value
                    Z = [double]$km.Groups[3].Value
                }
                [void]$rows.Add($o)
            }
        }

        foreach ($listKey in @('checkpoints','patrolPath')) {
            $cp = [regex]::Match($e, "$listKey\s*=\s*\{(.*?)\}", 'Singleline')
            if ($cp.Success) {
                $i = 0
                foreach ($pt in [regex]::Matches($cp.Groups[1].Value, $V3)) {
                    $i = $i + 1
                    $o = New-Object PSObject -Property @{
                        Who = $who; Key = "$listKey$i"
                        X = [double]$pt.Groups[1].Value
                        Z = [double]$pt.Groups[3].Value
                    }
                    [void]$rows.Add($o)
                }
            }
        }
    }
    return $rows
}

$mBlock = [regex]::Match($gdSrc, 'GameData\.Missions\s*=\s*\{(.*?)\r?\n\}', 'Singleline').Groups[1].Value
$nBlock = [regex]::Match($gdSrc, 'GameData\.NPCs\s*=\s*\{(.*?)\r?\n\}', 'Singleline').Groups[1].Value

$missions = Get-Targets $mBlock $false
$npcs     = Get-Targets $nBlock $true

# star pickups: a flat list of Vector3 in GameData.StarSpots
$stars = New-Object System.Collections.ArrayList
$sBlock = [regex]::Match($gdSrc, 'GameData\.StarSpots\s*=\s*\{(.*?)\r?\n\}', 'Singleline')
if ($sBlock.Success) {
    $i = 0
    foreach ($pt in [regex]::Matches($sBlock.Groups[1].Value, $V3)) {
        $i = $i + 1
        $o = New-Object PSObject -Property @{
            Who = "star"; Key = "#$i"
            X = [double]$pt.Groups[1].Value
            Z = [double]$pt.Groups[3].Value
        }
        [void]$stars.Add($o)
    }
}

# ---------- 3. test ----------
$MARGIN = 1.0

function Test-Row($r) {
    foreach ($b in $boxes) {
        if (($r.X -ge ($b.X0 - $MARGIN)) -and ($r.X -le ($b.X1 + $MARGIN)) -and
            ($r.Z -ge ($b.Z0 - $MARGIN)) -and ($r.Z -le ($b.Z1 + $MARGIN))) {
            return $b
        }
    }
    return $null
}

function Show-Report($title, $rows) {
    Write-Host $LINE
    Write-Host $title
    Write-Host $LINE
    $bad = 0
    foreach ($r in $rows) {
        $hit = Test-Row $r
        if ($hit -ne $null) {
            $bad = $bad + 1
            $msg = "  BLOCKED {0,-16} {1,-14} ({2,7:N0},{3,7:N0}) inside {4} X[{5:N0}..{6:N0}] Z[{7:N0}..{8:N0}]"
            Write-Host ($msg -f $r.Who, $r.Key, $r.X, $r.Z, $hit.Name, $hit.X0, $hit.X1, $hit.Z0, $hit.Z1) -ForegroundColor Red
        } else {
            Write-Host ("  ok      {0,-16} {1,-14} ({2,7:N0},{3,7:N0})" -f $r.Who, $r.Key, $r.X, $r.Z)
        }
    }
    Write-Host ("  --> " + $bad + " of " + $rows.Count + " blocked")
    Write-Host ""
    return $bad
}

Write-Host ("building AABBs detected: " + $boxes.Count)
Write-Host ""
$b1 = Show-Report "MISSION TARGETS" $missions
$b2 = Show-Report "NPC PLACEMENT" $npcs
$b3 = Show-Report "STAR PICKUPS" $stars

Write-Host $LINE
if (($b1 -eq 0) -and ($b2 -eq 0) -and ($b3 -eq 0)) {
    Write-Host "RESULT: all reachable" -ForegroundColor Green
} else {
    Write-Host ("RESULT: needs fixing - missions " + $b1 + " / npc " + $b2 + " / stars " + $b3) -ForegroundColor Red
}
Write-Host $LINE
