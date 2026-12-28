# PC Dashboard

Monitor your Windows PC on an Android phone or tablet over USB. PC Dashboard generates a lightweight HTML dashboard and transfers it to an Android device using Android Debug Bridge (ADB).

**Windows x64 · Android 4.4+ · USB debugging**

## Download

Open the repository's **[Releases](https://github.com/Arbose25/PCDashboard/releases)** page.

- **PCDashboard-Setup-Windows-x64.exe** — recommended installer.
- **PCDashboard-Portable-Windows-x64.zip** — portable folder; extract the complete ZIP and run `PCDashboard.exe`.

## Installation guide

Read the full **[Installation and User Guide](docs/INSTALLATION.md)** for Android USB debugging setup, first launch, usage, troubleshooting, and compatibility notes.

Do not download the temporary GitHub Actions artifact for normal use when a Release is available. Release downloads are intended to remain available.

## What it does

- CPU and GPU utilization
- CPU and GPU temperatures when supported by LibreHardwareMonitor
- RAM usage, disk activity, network throughput and system uptime
- CPU/GPU history graphs
- Spotify Now Playing metadata and album artwork (requires Spotify for Windows)
- USB transfer to an Android browser
- Automatic ADB device detection, status display and Start/Stop controls

## Quick start

1. Install PC Dashboard, or extract the portable ZIP to a folder.
2. On Android, enable Developer options and **USB debugging**.
3. Connect the device with a data-capable USB cable, unlock it and accept the USB debugging authorization prompt.
4. Launch PC Dashboard. If Windows asks for administrator permission, approve it.
5. Select the Android device if more than one is connected. Press **START ALL** if it has not started automatically.
6. The dashboard should open on the Android device.

For full instructions, troubleshooting, and compatibility notes, read **[docs/INSTALLATION.md](docs/INSTALLATION.md)**.

## Requirements

- Windows 10/11, 64-bit
- Android device with USB debugging; Android 4.4+ is the target baseline
- A USB data cable and an authorized ADB connection
- LibreHardwareMonitor (included in the packaged build)
- Spotify for Windows is optional

## Project layout

- `PCDashboard/launcher.py` — Windows GUI launcher
- `PCDashboard/monitor-v6.ps1` — PowerShell monitoring and HTML generation
- `PCDashboard/spotify_nowplaying.py` — Spotify media-session helper
- `PCDashboard/LibreHardwareMonitor.zip` — bundled sensor-monitor distribution
- `.github/workflows/build-windows.yml` — Windows build and release workflow

## Notes

- This project is designed around local USB-connected Android displays. iOS and Wi-Fi/LAN browser access are not included in this release.
- Temperature sensors differ by CPU/GPU model. Unsupported sensors may show `N/A`; the displayed values are not guaranteed on every PC.
- The local LibreHardwareMonitor HTTP endpoint is configured for loopback access on port 8085.
- The installer and portable build are 64-bit Windows applications.
- Read the included third-party notices and license files before redistributing bundled dependencies.

## Contributing

Issues and pull requests are welcome. Please include your Windows version, Android version, hardware model, and the relevant `monitor.log` excerpt when reporting a bug. Remove personal information before posting logs.

## License

The PC Dashboard source and bundled third-party components may have different license terms. See the relevant license and notice files before reuse or redistribution.
