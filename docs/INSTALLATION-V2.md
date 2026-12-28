# PC Dashboard V2 — USB-only installation guide

PC Dashboard V2 is designed to show Windows PC statistics on an Android phone or tablet using **USB only**. It does not require Wi-Fi, internet, Bluetooth, or a local network.

## Download

Download the complete test package from the GitHub Actions artifact named `PCDashboard-V2-USB-Test`. Extract the ZIP and keep the entire `PCDashboard` folder together.

The package contains:
- `PCDashboard.exe` — Windows launcher
- `PCDashboardViewer.apk` — Android 4.4-compatible WebView viewer
- `monitor-v6.ps1` — Windows metrics collection and dashboard generation
- `spotify_nowplaying.exe` — optional Spotify integration
- `platform-tools/` — Android Debug Bridge
- `LibreHardwareMonitor/` — hardware sensor provider

## Android setup

1. Open Settings → About phone/tablet.
2. Tap Build number seven times to enable Developer options.
3. Open Developer options and enable USB debugging.
4. Connect the Android device to the Windows PC using a USB data cable.
5. Unlock Android and accept the USB debugging authorization prompt. On a trusted personal PC, you may select Always allow from this computer.

No Wi-Fi or internet connection is required.

## Windows setup

1. Extract the entire portable ZIP to a normal folder, for example `C:\PCDashboardV2`.
2. Keep all files and subfolders in place.
3. Run `PCDashboard.exe`. Approve the Windows administrator prompt if requested.
4. Select the Android device if more than one is connected.
5. Press START ALL if it has not started automatically.

The launcher starts LibreHardwareMonitor, starts the PowerShell monitor, waits for the first HTML dashboard, transfers the page and artwork over USB, installs or updates `PCDashboardViewer.apk` using ADB, and opens the viewer app.

## How the Android viewer works

The companion app uses Android WebView to display `/sdcard/PCDashboard/index.html`. It checks the file and refreshes the page periodically. The Windows monitor transfers an updated HTML file and artwork over ADB. This avoids Android's file-opening intent chooser and WPS Office.

The viewer targets Android API 19 (Android 4.4) and later. On Android 4.4, the viewer can read the shared-storage dashboard path without modern runtime storage permission prompts.

## Stop

Press STOP in the Windows launcher before disconnecting the cable. This stops the monitoring process and the hardware-monitor process started by the launcher. The viewer can be closed on Android.

## Troubleshooting

### ADB does not show the device
- Confirm USB debugging is enabled.
- Unlock the device and accept the RSA authorization prompt.
- Use a USB data cable, not a charge-only cable.
- Try another USB port and press Refresh.

### Viewer installs but shows “Waiting for PC Dashboard”
- Keep the USB cable connected.
- Confirm START ALL is running on Windows.
- Check `monitor.log` beside the launcher for ADB push errors.
- Press Open tablet dashboard after monitoring starts.

### Android says app not installed
- Check available storage.
- Remove an older manually installed viewer if package signatures differ, then run START ALL to install the bundled APK.
- Confirm the device is Android 4.4 or later and supports the APK's ABI-independent Java code.

### CPU/GPU names or temperatures are missing
Names are read from Windows hardware information. Temperature readings depend on the sensors exposed by LibreHardwareMonitor and may show N/A on unsupported hardware.

### Spotify information is missing
Spotify integration is optional and requires Spotify for Windows with an active Windows media session.

## Privacy and connection

PC Dashboard V2 uses ADB over USB for device detection, APK installation, dashboard transfer, and updates. The Android viewer reads the transferred local HTML and artwork. It does not need network access.

## Test status

This is the V2 USB-only test package. It must be tested on the intended Android models, especially Android 4.4.2, before being promoted to a public stable release.
