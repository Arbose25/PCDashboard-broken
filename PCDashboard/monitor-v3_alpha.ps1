
$adb = "C:\platform-tools\adb.exe"

$folder = "C:\PCDashboard"
$htmlFile = "$folder\index.html"

$device = "73R4C16C16000421"

# Keep recent readings for graphs
$cpuHistory = @()
$gpuHistory = @()

function Get-CounterValue($path) {
    try {
        $result = Get-Counter -Counter $path -ErrorAction Stop
        return [math]::Max(0, [math]::Min(100,
            [math]::Round($result.CounterSamples[0].CookedValue, 1)))
    }
    catch {
        return 0
    }
}

function Make-Graph($history) {
    if ($history.Count -lt 2) {
        return "0,60 300,60"
    }

    $points = @()

    for ($i = 0; $i -lt $history.Count; $i++) {
        $x = [math]::Round($i * 300 / ($history.Count - 1), 1)
        $y = [math]::Round(100 - ($history[$i] * 0.9), 1)

        $points += "$x,$y"
    }

    return ($points -join " ")
}

Write-Host "=================================="
Write-Host "       PC DASHBOARD V3"
Write-Host "=================================="

& $adb start-server | Out-Null

Write-Host "Checking Huawei tablet..."

$state = & $adb -s $device get-state 2>&1
$result = $LASTEXITCODE

if ($result -eq 0 -and "$state".Trim() -eq "device") {
    Write-Host "Huawei tablet connected successfully!"
}
else {
    Write-Host "Huawei tablet not connected!"
    Write-Host $state
    exit
}

Write-Host "Huawei tablet connected!"

$adb = "C:\platform-tools\adb.exe"

$folder = "C:\PCDashboard"
$htmlFile = "$folder\index.html"
$tempFile = "$folder\index.tmp.html"

$device = "73R4C16C16000421"

# Check whether ADB exists
if (!(Test-Path $adb)) {
    Write-Host "ADB executable not found!"
    exit
}

Write-Host "=================================="
Write-Host "       PC DASHBOARD V3"
Write-Host "=================================="

# Start ADB server using the same executable
& $adb start-server

# Check the exact tablet
& $adb -s $device get-state

if ($LASTEXITCODE -ne 0) {
    Write-Host "Huawei tablet not connected!"
    Write-Host "Check USB debugging and cable."
    exit
}

Write-Host "Huawei tablet connected successfully!"
Write-Host "Starting monitoring..."
Write-Host "Press CTRL+C to stop."



$previousNetwork = $null
$previousTime = Get-Date

while ($true) {

    # CPU
    $cpu = Get-CounterValue '\Processor(_Total)\% Processor Time'

    # RAM
    $os = Get-CimInstance Win32_OperatingSystem

    $totalRAM = $os.TotalVisibleMemorySize / 1MB
    $freeRAM = $os.FreePhysicalMemory / 1MB

    $usedRAM = [math]::Round($totalRAM - $freeRAM, 1)
    $ramPercent = [math]::Round(($usedRAM / $totalRAM) * 100, 1)

    # GPU
    $gpu = 0

    try {
        $gpuResult = Get-Counter '\GPU Engine(*)\Utilization Percentage' -ErrorAction Stop

        if ($gpuResult.CounterSamples.Count -gt 0) {
            $gpuValue = (
                $gpuResult.CounterSamples |
                Measure-Object -Property CookedValue -Maximum
            ).Maximum

            $gpu = [math]::Round($gpuValue, 1)
        }
    }
    catch {
        $gpu = 0
    }

    # Disk activity
    $disk = Get-CounterValue '\PhysicalDisk(_Total)\% Disk Time'

    # Network speed
    $network = Get-NetAdapterStatistics -ErrorAction SilentlyContinue

    $download = 0
    $upload = 0
    $currentTime = Get-Date

    if ($network) {
        $received = ($network | Measure-Object ReceivedBytes -Sum).Sum
        $sent = ($network | Measure-Object SentBytes -Sum).Sum

        if ($previousNetwork -and $previousTime) {
            $seconds = ($currentTime - $previousTime).TotalSeconds

            if ($seconds -gt 0) {
                $download = [math]::Round(
                    [math]::Max(0, ($received - $previousNetwork.Received) / $seconds / 1048576), 2
                )

                $upload = [math]::Round(
                    [math]::Max(0, ($sent - $previousNetwork.Sent) / $seconds / 1048576), 2
                )
            }
        }

        $previousNetwork = @{
            Received = $received
            Sent = $sent
        }
    }

    $previousTime = $currentTime

    # Uptime
    $bootTime = $os.LastBootUpTime
    $uptime = (Get-Date) - $bootTime
    $uptimeText = "{0}d {1}h {2}m" -f $uptime.Days, $uptime.Hours, $uptime.Minutes

    # Clock
    $time = Get-Date -Format "hh:mm:ss tt"
    $date = Get-Date -Format "ddd, dd MMM yyyy"

    # History
    $cpuHistory += $cpu
    $gpuHistory += $gpu

    if ($cpuHistory.Count -gt 30) {
        $cpuHistory = @($cpuHistory | Select-Object -Last 30)
        $gpuHistory = @($gpuHistory | Select-Object -Last 30)
    }

    $cpuPoints = Make-Graph $cpuHistory
    $gpuPoints = Make-Graph $gpuHistory

    # Dashboard
    $html = @"
<!DOCTYPE html>
<html>
<head>
<meta charset="UTF-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta http-equiv="refresh" content="5">

<title>PC Dashboard V3</title>

<style>
* {
    box-sizing: border-box;
}

body {
    background: #101827;
    color: white;
    font-family: Arial, sans-serif;
    margin: 0;
    padding: 10px;
    text-align: center;
}

.header {
    display: flex;
    justify-content: space-between;
    align-items: center;
    margin: 4px 5px 12px;
}

h2 {
    color: #38bdf8;
    font-size: 21px;
    margin: 0;
}

.clock {
    font-size: 17px;
    font-weight: bold;
}

.date {
    font-size: 11px;
    color: #94a3b8;
}

.card {
    background: #1e293b;
    border-radius: 12px;
    padding: 12px 5px;
    min-height: 100px;
}

.label {
    color: #94a3b8;
    font-size: 12px;
    letter-spacing: 1px;
}

.value {
    color: #38bdf8;
    font-size: 30px;
    font-weight: bold;
    margin: 8px 0;
}

.small {
    color: #94a3b8;
    font-size: 11px;
}



.grid {
    display: block;
    width: 100%;
    overflow: hidden;
}

.card {
    float: left;
    width: 49%;
    margin: 0.5%;
    background: #1e293b;
    border-radius: 12px;
    padding: 10px 4px;
    min-height: 88px;
}

.graphs {
    display: block;
    width: 100%;
    overflow: hidden;
    margin-top: 5px;
}

.graph {
    float: left;
    width: 49%;
    margin: 0.5%;
    background: #1e293b;
    padding: 6px;
    border-radius: 10px;
}


.graph {
    background: #1e293b;
    padding: 8px;
    border-radius: 10px;
}

svg {
    width: 100%;
    height: 45px;
}

.line {
    fill: none;
    stroke: #38bdf8;
    stroke-width: 3;
}

.gpuLine {
    fill: none;
    stroke: #a78bfa;
    stroke-width: 3;
}

.footer {
    margin-top: 10px;
    color: #94a3b8;
    font-size: 11px;
}
</style>
</head>

<body>

<div class="header">
    <div>
        <h2>PC MONITOR</h2>
        <div class="date">$date</div>
    </div>

    <div class="clock">$time</div>
</div>

<div class="grid">

    <div class="card">
        <div class="label">CPU USAGE</div>
        <div class="value">$cpu%</div>
        <div class="small">Temperature: Check LHM</div>
    </div>

    <div class="card">
        <div class="label">GPU USAGE</div>
        <div class="value">$gpu%</div>
        <div class="small">Intel Arc B580</div>
    </div>

    <div class="card">
        <div class="label">RAM USAGE</div>
        <div class="value">$ramPercent%</div>
        <div class="small">$usedRAM GB / $([math]::Round($totalRAM,1)) GB</div>
    </div>

    <div class="card">
        <div class="label">DISK ACTIVITY</div>
        <div class="value">$disk%</div>
        <div class="small">Physical disk</div>
    </div>

</div>

<div class="graphs">

    <div class="graph">
        <div class="label">CPU HISTORY</div>
        <svg viewBox="0 0 300 100" preserveAspectRatio="none">
            <polyline class="line" points="$cpuPoints"/>
        </svg>
    </div>

    <div class="graph">
        <div class="label">GPU HISTORY</div>
        <svg viewBox="0 0 300 100" preserveAspectRatio="none">
            <polyline class="gpuLine" points="$gpuPoints"/>
        </svg>
    </div>

</div>

<div class="grid" style="margin-top:8px">

    <div class="card" style="min-height:65px">
        <div class="label">DOWNLOAD</div>
        <div class="value" style="font-size:21px">$download MB/s</div>
    </div>

    <div class="card" style="min-height:65px">
        <div class="label">UPLOAD</div>
        <div class="value" style="font-size:21px">$upload MB/s</div>
    </div>

</div>

<div class="footer">
    PC UPTIME: $uptimeText<br>
    USB MONITORING | UPDATED: $time
</div>

</body>
</html>
"@

    # Write temporary file, then replace the dashboard
    Set-Content -Path $tempFile -Value $html -Encoding UTF8
    Move-Item -Path $tempFile -Destination $htmlFile -Force

    # Transfer through USB
    & $adb push $htmlFile /sdcard/PCDashboard/index.html | Out-Null

    Write-Host "Updated: $time | CPU: $cpu% | RAM: $ramPercent% | GPU: $gpu% | Download: $download MB/s"

    Start-Sleep -Seconds 5
}
