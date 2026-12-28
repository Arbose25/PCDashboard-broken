
$adb = "C:\platform-tools\adb.exe"
$device = "73R4C16C16000421"

Write-Host "Checking ADB executable..."

if (!(Test-Path $adb)) {
    Write-Host "ADB FILE NOT FOUND"
    exit
}

Write-Host "ADB executable found."

Write-Host "Checking Huawei tablet..."

$state = & $adb -s $device get-state 2>&1
$result = $LASTEXITCODE

Write-Host "Returned state: $state"
Write-Host "Exit code: $result"

if ($result -eq 0 -and "$state".Trim() -eq "device") {
    Write-Host "SUCCESS: HUAWEI TABLET CONNECTED!"
}
else {
    Write-Host "FAILED: DEVICE NOT DETECTED."
}
