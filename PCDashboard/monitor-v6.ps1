
# ==========================================
# PC DASHBOARD V4 - MONOCHROME
# Huawei T1-701us | Android 4.4.2
# Windows 11 | USB ADB
# ==========================================

$adb = if ($env:PCDASHBOARD_ADB) { $env:PCDASHBOARD_ADB } else { Join-Path $PSScriptRoot "platform-tools\adb.exe" }
$folder = if ($env:PCDASHBOARD_ROOT) { $env:PCDASHBOARD_ROOT } else { $PSScriptRoot }
$htmlFile = Join-Path $folder "index.html"
$tempFile = Join-Path $folder ("index." + $PID + ".tmp.html")

$device = $env:PCDASHBOARD_DEVICE

#Spotify Integration
$spotifyScript = Join-Path $folder "spotify_nowplaying.py"

$spotifyTitle = "Nothing playing"
$spotifyArtist = "Open Spotify to start"
$spotifyAlbum = ""
$spotifyStatus = "NO MUSIC"

# 60 samples of historical data
$cpuHistory = @()
$gpuHistory = @()

# ------------------------------------------
# CHECK ADB
# ------------------------------------------

Write-Host "=================================="
Write-Host "     PC DASHBOARD V4"
Write-Host "        MONOCHROME"
Write-Host "=================================="

if (!(Test-Path $adb)) {
    Write-Host "ADB executable not found: $adb"
    exit 1
}

& $adb start-server | Out-Null

if ([string]::IsNullOrWhiteSpace($device)) {
    $deviceLine = & $adb devices | Select-Object -Skip 1 | Where-Object { $_ -match '^\S+\s+device$' } | Select-Object -First 1
    if ($deviceLine) { $device = ($deviceLine -split '\s+')[0] }
}

if ([string]::IsNullOrWhiteSpace($device)) {
    Write-Host "No authorized Android device found. Connect the device and enable USB debugging."
    exit 1
}

$state = & $adb -s $device get-state 2>&1
$result = $LASTEXITCODE

if ($result -ne 0 -or "$state".Trim() -ne "device") {
    Write-Host "Android device not ready or authorization is pending."
    Write-Host $state
    exit 1
}

& $adb -s $device shell mkdir -p /sdcard/PCDashboard | Out-Null

Write-Host "Huawei tablet connected!"
Write-Host "Starting V4 monitoring..."
Write-Host "Press CTRL+C to stop."

# ------------------------------------------
# COUNTER FUNCTION
# ------------------------------------------

function Get-CounterValue($path) {

    try {
        $result = Get-Counter -Counter $path -ErrorAction Stop

        $value = $result.CounterSamples[0].CookedValue

        return [math]::Round(
            [math]::Max(0, [math]::Min(100, $value)), 1
        )
    }
    catch {
        return 0
    }
}

# ------------------------------------------
# GRAPH GENERATOR
# ------------------------------------------

function Make-Graph($history, $color) {

    if ($history.Count -eq 0) {
        $history = @(0)
    }

    $points = @()

    for ($i = 0; $i -lt $history.Count; $i++) {

        if ($history.Count -eq 1) {
            $x = 300
        }
        else {
            $x = [math]::Round(
                $i * 300 / ($history.Count - 1), 1
            )
        }

        # Correct 0-100% graph scaling
        $value = [math]::Max(0, [math]::Min(100, $history[$i]))

        $y = [math]::Round(90 - ($value * 0.8), 1)

        $points += "$x,$y"
    }

    $linePoints = $points -join " "
    $areaPoints = "0,90 $linePoints 300,90"

    $svg = @"
<svg viewBox="0 0 300 100"
     width="100%" height="65"
     preserveAspectRatio="none"
     xmlns="http://www.w3.org/2000/svg">

<line x1="0" y1="10" x2="300" y2="10" stroke="#333333" stroke-width="1"/>
<line x1="0" y1="30" x2="300" y2="30" stroke="#333333" stroke-width="1"/>
<line x1="0" y1="50" x2="300" y2="50" stroke="#333333" stroke-width="1"/>
<line x1="0" y1="70" x2="300" y2="70" stroke="#333333" stroke-width="1"/>
<line x1="0" y1="90" x2="300" y2="90" stroke="#333333" stroke-width="1"/>

<polygon points="$areaPoints"
         fill="$color"
         fill-opacity="0.13"/>

<polyline points="$linePoints"
          fill="none"
          stroke="$color"
          stroke-width="2.5"
          stroke-linejoin="round"
          stroke-linecap="round"/>

</svg>
"@

    return $svg
}


# ------------------------------------------
# LIBREHARDWAREMONITOR TEMPERATURES
# ------------------------------------------

function Find-LHMSensor($nodes, $sensorId) {
    foreach ($node in $nodes) {
        if ($sensorId -and $node.SensorId -eq $sensorId) { return $node }
        if ($node.Children) {
            $found = Find-LHMSensor $node.Children $sensorId
            if ($null -ne $found) { return $found }
        }
    }
    return $null
}

function Find-LHMHardwareTemperature($nodes, $hardwarePattern, $sensorPattern, $insideHardware = $false) {
    foreach ($node in $nodes) {
        $hardwareFound = $insideHardware
        if ([string]$node.Text -match $hardwarePattern) {
            $hardwareFound = $true
        }

        if ($hardwareFound -and $node.Type -eq "Temperature" -and
            [string]$node.Value -and [string]$node.Text -match $sensorPattern) {
            return $node
        }

        if ($node.Children) {
            $found = Find-LHMHardwareTemperature $node.Children $hardwarePattern $sensorPattern $hardwareFound
            if ($null -ne $found) { return $found }
        }
    }
    return $null
}

function Get-Temperature($kind) {
    try {
        $data = Invoke-RestMethod -Uri "http://127.0.0.1:8085/data.json" -TimeoutSec 2 -ErrorAction Stop
        $sensor = $null

        if ($kind -eq "GPU") {
            # Search only inside a graphics-adapter hardware node.
            $sensor = Find-LHMHardwareTemperature $data "NVIDIA|GeForce|RTX|GTX|Radeon|Intel Arc|GPU" "GPU Core|GPU Temperature|Core"
        }
        elseif ($kind -eq "CPU") {
            # Search only inside a CPU hardware node, preferring package temperatures.
            $sensor = Find-LHMHardwareTemperature $data "AMD Ryzen|AMD CPU|Intel Core|Intel CPU|CPU" "Package|Tctl/Tdie|Die|Core"
        }

        if ($null -ne $sensor) {
            $number = [regex]::Match([string]$sensor.Value, '-?\d+(\.\d+)?')
            if ($number.Success) {
                return [math]::Round([double]::Parse($number.Value, [Globalization.CultureInfo]::InvariantCulture), 0)
            }
        }
    }
    catch {
        return "N/A"
    }
    return "N/A"
}

# ------------------------------------------
# MAIN MONITORING LOOP
# ------------------------------------------

# DETECT HARDWARE NAMES FOR THIS PC
$processorName = "Processor information unavailable"
$gpuName = "Graphics adapter unavailable"

try {
    $processor = Get-CimInstance Win32_Processor -ErrorAction Stop |
        Select-Object -First 1
    if ($processor.Name) {
        $processorName = ([string]$processor.Name).Trim()
    }
}
catch {}

try {
    $videoAdapters = @(Get-CimInstance Win32_VideoController -ErrorAction Stop |
        Where-Object {
            $_.Name -and
            $_.Name -notmatch 'Microsoft Basic|Remote Display|Virtual Display|Parsec|Indirect Display'
        })

    # Prefer a named discrete NVIDIA/AMD/Intel Arc adapter over an integrated GPU.
    $preferredGpu = $videoAdapters |
        Where-Object { $_.Name -match 'NVIDIA|GeForce|RTX|GTX|Radeon RX|Intel Arc' } |
        Select-Object -First 1

    if ($preferredGpu) {
        $gpuName = ([string]$preferredGpu.Name).Trim()
    }
    elseif ($videoAdapters.Count -gt 0) {
        $gpuName = ([string]$videoAdapters[0].Name).Trim()
    }
}
catch {}

$processorNameHTML = [System.Net.WebUtility]::HtmlEncode($processorName)
$gpuNameHTML = [System.Net.WebUtility]::HtmlEncode($gpuName)

$previousNetwork = $null
$previousTime = Get-Date

while ($true) {

    # CPU USAGE
    $cpu = Get-CounterValue '\Processor(_Total)\% Processor Time'

    # RAM USAGE
    $os = Get-CimInstance Win32_OperatingSystem

    $totalRAM = $os.TotalVisibleMemorySize / 1MB
    $freeRAM = $os.FreePhysicalMemory / 1MB

    $usedRAM = [math]::Round(
        $totalRAM - $freeRAM, 1
    )

    $ramPercent = [math]::Round(
        ($usedRAM / $totalRAM) * 100, 1
    )

    # GPU USAGE
    $gpu = 0

    try {

        $gpuResult = Get-Counter `
            '\GPU Engine(*)\Utilization Percentage' `
            -ErrorAction Stop

        if ($gpuResult.CounterSamples.Count -gt 0) {

            $gpuValue = (
                $gpuResult.CounterSamples |
                Measure-Object -Property CookedValue -Maximum
            ).Maximum

            $gpu = [math]::Round(
                [math]::Max(0, [math]::Min(100, $gpuValue)), 1
            )
        }
    }
    catch {
        $gpu = 0
    }

    # DISK ACTIVITY
    $disk = Get-CounterValue '\PhysicalDisk(_Total)\% Disk Time'

    # CPU AND GPU TEMPERATURE
    $cpuTemp = Get-Temperature "CPU"
    $gpuTemp = Get-Temperature "GPU"
    Write-Host "CPU Temperature: $cpuTemp"
    Write-Host "GPU Temperature: $gpuTemp"

    # NETWORK SPEED
    $download = 0
    $upload = 0

    try {

        $network = Get-NetAdapterStatistics `
            -ErrorAction Stop |
            Where-Object {
                $_.Name -and $_.ReceivedBytes -ge 0
            }

        $received = ($network |
            Measure-Object ReceivedBytes -Sum).Sum

        $sent = ($network |
            Measure-Object SentBytes -Sum).Sum

        $currentTime = Get-Date

        if ($null -ne $previousNetwork) {

            $seconds = (
                $currentTime - $previousTime
            ).TotalSeconds

            if ($seconds -gt 0) {

                $download = [math]::Round(
                    [math]::Max(
                        0,
                        ($received - $previousNetwork.Received) /
                        $seconds / 1048576
                    ), 2
                )

                $upload = [math]::Round(
                    [math]::Max(
                        0,
                        ($sent - $previousNetwork.Sent) /
                        $seconds / 1048576
                    ), 2
                )
            }
        }

        $previousNetwork = @{
            Received = $received
            Sent = $sent
        }

        $previousTime = $currentTime
    }
    catch {
        $download = 0
        $upload = 0
    }

    # SYSTEM UPTIME
    $bootTime = $os.LastBootUpTime
    $uptime = (Get-Date) - $bootTime

    $uptimeText = "{0}D {1}H {2}M" -f `
        $uptime.Days, $uptime.Hours, $uptime.Minutes

    # DATE AND TIME
    $time = Get-Date -Format "hh:mm:ss tt"
    $date = Get-Date -Format "ddd, dd MMM yyyy"


    # SPOTIFY NOW PLAYING

try {

    if ($env:PCDASHBOARD_SPOTIFY_EXE -and (Test-Path $env:PCDASHBOARD_SPOTIFY_EXE)) {
        $spotifyRaw = & $env:PCDASHBOARD_SPOTIFY_EXE 2>$null
    }
    elseif (Get-Command py -ErrorAction SilentlyContinue) {
        $spotifyRaw = & py -3 $spotifyScript 2>$null
    }
    else {
        throw "Spotify helper is unavailable"
    }

    $spotifyData = ($spotifyRaw -join "`n") |
        ConvertFrom-Json -ErrorAction Stop

    if ($spotifyData.available) {

        $spotifyTitle = [string]$spotifyData.title
        $spotifyArtist = [string]$spotifyData.artist
        $spotifyAlbum = [string]$spotifyData.album
        $spotifyStatus = [string]$spotifyData.status

    }
    else {

        $spotifyTitle = "Nothing playing"
        $spotifyArtist = "Spotify not active"
        $spotifyAlbum = ""
        $spotifyStatus = "NO MUSIC"

    }

}
catch {

    $spotifyTitle = "Spotify unavailable"
    $spotifyArtist = "Check Python setup"
    $spotifyAlbum = ""
    $spotifyStatus = "OFFLINE"

}

# Protect HTML from special characters
$spotifyTitleHTML = [System.Net.WebUtility]::HtmlEncode($spotifyTitle)
$spotifyArtistHTML = [System.Net.WebUtility]::HtmlEncode($spotifyArtist)
$spotifyAlbumHTML = [System.Net.WebUtility]::HtmlEncode($spotifyAlbum)
$spotifyStatusHTML = [System.Net.WebUtility]::HtmlEncode($spotifyStatus)

    # --------------------------------------
    # UPDATE GRAPH HISTORY
    # --------------------------------------

    $cpuHistory += $cpu
    $gpuHistory += $gpu

    if ($cpuHistory.Count -gt 60) {
        $cpuHistory = @(
            $cpuHistory | Select-Object -Last 60
        )
    }

    if ($gpuHistory.Count -gt 60) {
        $gpuHistory = @(
            $gpuHistory | Select-Object -Last 60
        )
    }

    $cpuGraph = Make-Graph $cpuHistory "#38bdf8"
    $gpuGraph = Make-Graph $gpuHistory "#a78bfa"

    # --------------------------------------
    # CREATE MONOCHROME DASHBOARD
    # --------------------------------------

    $html = @"
<!DOCTYPE html>
<html>

<head>

<meta charset="UTF-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta http-equiv="refresh" content="10">

<title>PC Dashboard V4</title>

<style>

* {
    box-sizing: border-box;
}

body {
    background: #050505;
    color: #ffffff;
    font-family: Arial, sans-serif;
    margin: 0;
    padding: 9px;
    text-align: center;
}

.header {
    overflow: hidden;
    margin: 3px 5px 10px;
}

.header-left {
    float: left;
    text-align: left;
}

.header-right {
    float: right;
    text-align: right;
}

h2 {
    font-size: 20px;
    margin: 0;
    color: #ffffff;
    letter-spacing: 1px;
}

.date {
    font-size: 10px;
    color: #888888;
    margin-top: 3px;
}

.clock {
    font-size: 17px;
    font-weight: bold;
    margin-top: 2px;
}

.grid {
    width: 100%;
    overflow: hidden;
}

.card {
    float: left;
    width: 49%;
    margin: 0.5%;
    min-height: 78px;
    padding: 8px 4px;
    background: #111111;
    border: 1px solid #303030;
    border-radius: 9px;
}


.label {
    color: #D0D0D0;
    font-size: 15px;
    font-weight: bold;
    letter-spacing: 2px;
}

.small {
    color: #E0E0E0;
    font-size: 14px;
    font-weight: normal;
}

.graph-footer {
    color: #BBBBBB;
    font-size: 11px;
    margin-top: 2px;
}

.date {
    font-size: 12px;
    color: #BBBBBB;
    margin-top: 3px;
}


.value {
    color: #ffffff;
    font-size: 28px;
    font-weight: bold;
    margin: 7px 0;
}


.graphs {
    width: 100%;
    overflow: hidden;
    margin-top: 5px;
}

.graph {
    float: left;
    width: 49%;
    height: 78px;
    margin: 0.5%;
    padding: 6px 4px;
    background: #111111;
    border: 1px solid #303030;
    border-radius: 9px;
    overflow: hidden;
}

.graph svg {
    display: block;
    width: 100%;
    height: 32px;
    margin-top: 3px;
}

.graph-footer {
    color: #777777;
    font-size: 8px;
    margin-top: 1px;
}


.footer {
    clear: both;
    padding-top: 10px;
    color: #777777;
    font-size: 10px;
}

.network .card {
    min-height: 55px;
}

.network .value {
    font-size: 19px;
    margin: 5px 0;
}



.music-panel {
    clear: both;
    width: 99%;
    margin: 5px 0.5%;
    padding: 9px 12px;
    background: #111111;
    border: 1px solid #303030;
    border-radius: 9px;
    text-align: left;
    min-height: 65px;
    overflow: hidden;
}

.music-heading {
    color: #BBBBBB;
    font-size: 12px;
    font-weight: bold;
    letter-spacing: 1px;
}

.music-status {
    float: right;
    color: #FFFFFF;
    font-size: 11px;
}

.music-title {
    color: #FFFFFF;
    font-size: 17px;
    font-weight: bold;
    margin-top: 5px;
    white-space: nowrap;
    overflow: hidden;
    text-overflow: ellipsis;
}

.music-artist {
    color: #CCCCCC;
    font-size: 13px;
    margin-top: 3px;
}

.music-album {
    color: #999999;
    font-size: 11px;
    margin-top: 2px;
}

/* ALBUM ARTWORK */

.music-content {
    display: table;
    width: 100%;
    margin-top: 7px;
}

.album-art-wrap {
    display: table-cell;
    width: 76px;
    vertical-align: middle;
}

.album-art {
    width: 76px;
    height: 76px;
    border-radius: 5px;
}

.music-info {
    display: table-cell;
    vertical-align: middle;
    padding-left: 12px;
    overflow: hidden;
}

.temp {
    font-size: 18px;
    font-weight: normal;
    color: #CCCCCC;
    margin-left: 7px;
}

</style>

</head>

<body>

<div class="header">

    <div class="header-left">
        <h2>SYSTEM MONITOR</h2>
        <div class="date">$date</div>
    </div>

    <div class="header-right">
        <div class="clock">$time</div>
        <div class="date">WINDOWS 11</div>
    </div>

</div>

<div class="grid">

    <div class="card">
        <div class="label">CPU</div>
            <div class="value">
            $cpu%
        <span class="temp">$cpuTemp&deg;C</span>
        </div>
    <div class="small">$processorNameHTML</div>
    </div>

    <div class="card">
        <div class="label">GPU</div>
        <div class="value">
        $gpu%
        <span class="temp">$gpuTemp&deg;C</span>
        </div>
        <div class="small">$gpuNameHTML</div>
    </div>

    <div class="card">
        <div class="label">MEMORY</div>
        <div class="value">$ramPercent%</div>
        <div class="small">$usedRAM / $([math]::Round($totalRAM,1)) GB</div>
    </div>

    <div class="card">
        <div class="label">DISK ACTIVITY</div>
        <div class="value">$disk%</div>
        <div class="small">PHYSICAL DISK</div>
    </div>

</div>

<div class="graphs">

    <div class="graph">

        <div class="label">CPU HISTORY</div>

        $cpuGraph

        <div class="graph-footer">
            60 SAMPLES | 0–100%
        </div>

    </div>

    <div class="graph">

        <div class="label">GPU HISTORY</div>

        $gpuGraph

        <div class="graph-footer">
            60 SAMPLES | 0–100%
        </div>

    </div>

</div>



<div class="music-panel">
    <div class="music-heading">
        NOW PLAYING
        <span class="music-status">$spotifyStatusHTML</span>
    </div>

    <div class="music-content">
        <div class="album-art-wrap">
            <img class="album-art" src="album_art.jpg" alt="Album artwork">
        </div>

        <div class="music-info">
            <div class="music-title">$spotifyTitleHTML</div>
            <div class="music-artist">$spotifyArtistHTML</div>
            <div class="music-album">$spotifyAlbumHTML</div>
        </div>
    </div>
</div>



<div class="grid network">

    <div class="card">
        <div class="label">DOWNLOAD</div>
        <div class="value">$download MB/s</div>
    </div>

    <div class="card">
        <div class="label">UPLOAD</div>
        <div class="value">$upload MB/s</div>
    </div>

</div>

<div class="footer">

    SYSTEM UPTIME: $uptimeText<br>
    MONOCHROME EDITION | USB MONITORING<br>
    UPDATED: $time

</div>

</body>
</html>
"@

    # --------------------------------------
    # SAVE AND TRANSFER THROUGH USB
    # --------------------------------------

    Set-Content -Path $tempFile -Value $html -Encoding UTF8

    Move-Item -Path $tempFile -Destination $htmlFile -Force

    & $adb -s $device push $htmlFile `
        /sdcard/PCDashboard/index.html | Out-Null

      $artFile = "$folder\album_art.jpg"

if (Test-Path $artFile) {
    & $adb -s $device push $artFile /sdcard/PCDashboard/album_art.jpg | Out-Null
}

    Write-Host "Updated: $time | CPU: $cpu% | GPU: $gpu% | RAM: $ramPercent% | Disk: $disk%"

    Start-Sleep -Seconds 5

}
