# HushFlow - Compact breathing animation for Windows
# Uses native PowerShell console API — no ANSI required, works on PS5.1 + Windows 10

$MarkerFile = "$env:TEMP\hushflow-working"
$ConfigDir = "$env:USERPROFILE\.claude\hushflow"
$ConfigFile = "$ConfigDir\config"

# Theme color mapping to PS5.1 ConsoleColor enum
$theme = "teal"
if (Test-Path $ConfigFile) {
    $line = Get-Content $ConfigFile | Where-Object { $_ -match "^theme=" }
    if ($line) { $theme = ($line -split "=")[1] }
}

switch ($theme) {
    "twilight" { $ColorIn = "Cyan";  $ColorOut = "DarkMagenta"; $ColorDim = "DarkGray" }
    "amber"    { $ColorIn = "Yellow"; $ColorOut = "DarkYellow";  $ColorDim = "DarkGray" }
    default    { $ColorIn = "Cyan";  $ColorOut = "DarkCyan";    $ColorDim = "DarkGray" }
}

# Exercises: name, inhale, hold1, exhale, hold2, type
$Exercises = @(
    @{ Name="Coherent"; In=5.5; H1=0;  Ex=5.5; H2=0; Type="standard" },
    @{ Name="Sigh";     In=4;   H1=1;  Ex=10;  H2=0; Type="double_inhale" },
    @{ Name="Box";      In=4;   H1=4;  Ex=4;   H2=4; Type="standard" },
    @{ Name="4-7-8";   In=4;   H1=7;  Ex=8;   H2=0; Type="standard" }
)

$currentExercise = 0
if (Test-Path $ConfigFile) {
    $line = Get-Content $ConfigFile | Where-Object { $_ -match "^exercise=" }
    if ($line) {
        $val = [int](($line -split "=")[1])
        if ($val -ge 0 -and $val -lt $Exercises.Count) { $currentExercise = $val }
    }
}

$ex = $Exercises[$currentExercise]
$TickRate = 10

function SecToTicks($s) { [math]::Round($s * $TickRate) }
function Ease($x) { [math]::Floor($x * (2000 - $x) / 1000) }

$InTicks  = SecToTicks $ex.In
$H1Ticks  = SecToTicks $ex.H1
$ExTicks  = SecToTicks $ex.Ex
$H2Ticks  = SecToTicks $ex.H2
$CycleTicks = $InTicks + $H1Ticks + $ExTicks + $H2Ticks

$BarMax = 20
$Width  = 38  # display width for centering

# Pre-build bar fill strings
$Bar = @("")
for ($i = 1; $i -le $BarMax; $i++) { $Bar += ($Bar[$i-1] + [char]0x2588) }

function MoveTo($x, $y) {
    $Host.UI.RawUI.CursorPosition = New-Object System.Management.Automation.Host.Coordinates $x, $y
}

function ClearLine($y) {
    MoveTo 0 $y
    Write-Host (" " * $Width) -NoNewline
}

function CenterWrite($y, $text, $color) {
    $col = [math]::Max(0, [math]::Floor(($Width - $text.Length) / 2))
    ClearLine $y
    MoveTo $col $y
    Write-Host $text -ForegroundColor $color -NoNewline
}

# Setup: hide cursor, clear screen, set title
$Host.UI.RawUI.WindowTitle = "HushFlow"
try { [Console]::CursorVisible = $false } catch {}
Clear-Host

$tick = 0

try {
    while ($true) {
        if (-not (Test-Path $MarkerFile)) { break }

        $t = $tick % $CycleTicks

        if ($t -lt $InTicks) {
            $phase = "inhale"; $color = $ColorIn
            $remainTicks = $InTicks - $t
            $linear = [math]::Floor($t * 1000 / [math]::Max(1, $InTicks))
            if ($ex.Type -eq "double_inhale") {
                $progress = [math]::Floor((Ease $linear) * 850 / 1000)
            } else {
                $progress = Ease $linear
            }
        } elseif ($t -lt ($InTicks + $H1Ticks)) {
            $remainTicks = $InTicks + $H1Ticks - $t
            if ($ex.Type -eq "double_inhale") {
                $phase = "sip"; $color = $ColorIn
                $pt = $t - $InTicks
                $linear = [math]::Floor($pt * 1000 / [math]::Max(1, $H1Ticks))
                $progress = 850 + [math]::Floor((Ease $linear) * 150 / 1000)
            } else {
                $phase = "hold"; $color = $ColorIn
                $progress = 1000
            }
        } elseif ($t -lt ($InTicks + $H1Ticks + $ExTicks)) {
            $phase = "exhale"; $color = $ColorOut
            $remainTicks = $InTicks + $H1Ticks + $ExTicks - $t
            $pt = $t - $InTicks - $H1Ticks
            $linear = [math]::Floor($pt * 1000 / [math]::Max(1, $ExTicks))
            $progress = 1000 - (Ease $linear)
        } else {
            $phase = "hold"; $color = $ColorOut
            $remainTicks = $CycleTicks - $t
            $progress = 0
        }

        $fill = [math]::Floor($BarMax * $progress / 1000)
        if ($fill -lt 1 -and $progress -gt 0) { $fill = 1 }
        $empty   = $BarMax - $fill
        $remainS = [math]::Ceiling($remainTicks / $TickRate)
        $spaces  = " " * $empty

        CenterWrite 1 "HushFlow"              $color
        CenterWrite 3 $ex.Name               $ColorDim
        CenterWrite 5 "[$($Bar[$fill])$spaces]" $color
        $phaseText = "$phase  ${remainS}s"
        CenterWrite 7 $phaseText              $color
        CenterWrite 9 "Esc to close"         $ColorDim

        Start-Sleep -Milliseconds 100
        $tick++
    }
} finally {
    try { [Console]::CursorVisible = $true } catch {}
    Clear-Host
}
