
$adb = "C:\Users\Auritra Bose\AppData\Local\Microsoft\WinGet\Packages\Google.PlatformTools_Microsoft.Winget.Source_8wekyb3d8bbwe\platform-tools\adb.exe"
$folder = "C:\PCDashboard"
$htmlFile = "$folder\index.html"

# Check ADB connection
# Check ADB connection
Write-Host "Checking tablet connection..."

& $adb start-server

$devices = & $adb devices

if ($devices -match "73R4C16C16000421\s+device") {
    Write-Host "Huawei tablet connected successfully!"
}
else {
    Write-Host "Tablet not detected!"
    Write-Host $devices
    exit
}

Write-Host "Huawei tablet connected!"
Write-Host "Starting PC monitoring..."
Write-Host "Press CTRL+C to stop."

function Get-CounterValue($path) {
    try {
        $result = Get-Counter -Counter $path -ErrorAction Stop
        return [math]::Round($result.CounterSamples[0].CookedValue, 1)
    }
    catch {
        return $null
    }
}

while ($true) {

    # CPU usage
    $cpu = Get-CounterValue '\Processor(_Total)\% Processor Time'

    # RAM usage
    $os = Get-CimInstance Win32_OperatingSystem
    $totalRAM = $os.TotalVisibleMemorySize
    $freeRAM = $os.FreePhysicalMemory

    $ram = [math]::Round(
        (($totalRAM - $freeRAM) / $totalRAM) * 100, 1
    )

    # Disk usage
    $disk = Get-CounterValue '\PhysicalDisk(_Total)\% Disk Time'

    # GPU usage (maximum individual engine utilization)
    $gpu = "N/A"

    try {
        $gpuResult = Get-Counter `
            '\GPU Engine(*)\Utilization Percentage' `
            -ErrorAction Stop

        if ($gpuResult.CounterSamples.Count -gt 0) {
            $gpuValue = (
                $gpuResult.CounterSamples |
                Measure-Object -Property CookedValue -Maximum
            ).Maximum

            $gpu = [math]::Round($gpuValue, 1)
        }
    }
    catch {
        $gpu = "N/A"
    }

    if ($null -eq $cpu) { $cpu = "N/A" }
    if ($null -eq $disk) { $disk = "N/A" }

    $time = Get-Date -Format "hh:mm:ss tt"

    # Dashboard HTML
    $html = @"
<!DOCTYPE html>
<html>
<head>
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta http-equiv="refresh" content="5">

<style>
body {
    background: #101827;
    color: white;
    font-family: Arial, sans-serif;
    text-align: center;
    margin: 8px;
}

h2 {
    color: #38bdf8;
    margin: 12px;
}

table {
    width: 100%;
    border-spacing: 6px;
    table-layout: fixed;
}

td {
    background: #1e293b;
    border-radius: 12px;
    padding: 15px 3px;
    width: 50%;
}

.label {
    font-size: 15px;
    color: #cbd5e1;
}

.value {
    font-size: 27px;
    font-weight: bold;
    color: #38bdf8;
    margin-top: 8px;
}

.footer {
    color: #94a3b8;
    font-size: 12px;
    margin-top: 12px;
}
</style>
</head>

<body>

<h2>MY PC DASHBOARD</h2>

<table>
<tr>
<td>
<div class="label">CPU USAGE</div>
<div class="value">$cpu%</div>
</td>

<td>
<div class="label">RAM USAGE</div>
<div class="value">$ram%</div>
</td>
</tr>

<tr>
<td>
<div class="label">GPU USAGE</div>
<div class="value">$gpu%</div>
</td>

<td>
<div class="label">DISK ACTIVITY</div>
<div class="value">$disk%</div>
</td>
</tr>
</table>

<div class="footer">
USB PC MONITORING<br>
Last update: $time<br>
Auto refresh: 5 seconds
</div>

</body>
</html>
"@

    # Save updated dashboard
    Set-Content -Path $htmlFile -Value $html -Encoding UTF8

    # Transfer updated dashboard through USB
    & $adb push $htmlFile /sdcard/PCDashboard/index.html

    Write-Host "Updated: $time | CPU: $cpu% | RAM: $ram% | GPU: $gpu"

    Start-Sleep -Seconds 4
}
