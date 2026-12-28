# PC Dashboard — Installation and User Guide

This guide explains how to install, connect, operate, and troubleshoot PC Dashboard on Windows with an Android phone or tablet.

## 1. Choose a download

Open **[PC Dashboard Releases](https://github.com/Arbose25/PCDashboard/releases)**.

- **Installer:** download `PCDashboard-Setup-Windows-x64.exe` and run it.
- **Portable:** download `PCDashboard-Portable-Windows-x64.zip`, extract the entire ZIP to a folder, and run `PCDashboard.exe` from that folder.

Keep the portable folder intact. The EXE relies on the adjacent PowerShell script, ADB folder, LibreHardwareMonitor folder, and Spotify helper.

If Windows displays a SmartScreen warning, verify that you downloaded the file from this official repository before deciding whether to continue. Do not run builds from unknown mirrors.

## 2. Prepare your Android device

Menu names vary slightly by Android manufacturer.

1. Open **Settings → About phone/tablet**.
2. Find **Build number** and tap it seven times (enter your screen lock if asked) to enable Developer options.
3. Return to Settings and open **Developer options**.
4. Enable **USB debugging**.
5. Connect the Android device to the PC using a USB cable that supports data, not charging only.
6. Unlock the Android device. When the **Allow USB debugging?** prompt appears, verify the computer's RSA fingerprint and tap **Allow**. You may select **Always allow from this computer** on a personal trusted PC.

Keep the device unlocked during the first connection and authorization.

## 3. Start PC Dashboard

1. Launch PC Dashboard from the Start menu (installer) or from the extracted folder (portable).
2. Approve the Windows User Account Control prompt if requested. Hardware sensor access may require administrator privileges.
3. Connect and authorize the Android device. Use **Refresh** if it is not listed.
4. Select the correct device if multiple devices appear.
5. Press **START ALL** if automatic startup has not already started it.

The application starts LibreHardwareMonitor, waits for its local sensor endpoint, starts the PowerShell monitoring engine, generates the HTML dashboard, transfers the page and album artwork with ADB, and asks Android to open the dashboard.

## 4. Understand the dashboard

Depending on the hardware and available sensors, the page can show:

- CPU and GPU utilization
- CPU and GPU temperature
- RAM usage
- Disk activity
- Network download and upload rates
- CPU and GPU history graphs
- System uptime, date, and time
- Spotify track, artist, album, playback state, and artwork

The page refreshes periodically. Some metrics may initially show zero or `N/A` while Windows counters and hardware sensors initialize.

Spotify integration is optional. It requires Spotify for Windows to be running with a media session that Windows exposes.

## 5. Stop the application

Use **STOP** in the PC Dashboard window before disconnecting the USB cable. This stops the monitoring process and the LibreHardwareMonitor process started by this launcher. Close the window to exit.

If the tablet is unplugged while monitoring is active, reconnect it and check the device status. If necessary, press **Refresh**, select the device, and restart monitoring.

## 6. Troubleshooting

### No Android device appears

- Confirm USB debugging is enabled.
- Unlock the device and accept the RSA authorization prompt.
- Try another USB cable or USB port; some cables are charge-only.
- In Android USB preferences, select a data-capable connection mode if offered.
- Press **Refresh** in PC Dashboard.
- Disconnect and reconnect the cable, then check for the authorization prompt again.

### Device says unauthorized

Unlock the Android device and accept the **Allow USB debugging?** prompt. If the prompt does not appear, revoke USB debugging authorizations in Developer options, reconnect the cable, and authorize the PC again.

### Tablet opens a PDF viewer or cannot display index.html

The dashboard is an HTML webpage, not a PDF. Use a browser that can open local HTML files. Update to the latest PC Dashboard release, which explicitly labels the Android open request as `text/html`. If Android still selects a PDF app, open the copied file from a browser/file manager and choose an HTML-capable browser.

### Dashboard page is blank or does not update

- Make sure PC Dashboard reports that monitoring is running.
- Check that the Android device remains connected and authorized.
- Check that `monitor.log` in the application folder does not show ADB transfer or PowerShell errors.
- Restart monitoring with **STOP**, then **START ALL**.

### CPU/GPU temperature shows N/A

Not every PC exposes the same temperature sensor identifiers. Confirm LibreHardwareMonitor can see the relevant CPU/GPU sensor on your machine. Unsupported or unavailable readings may show `N/A`.

### Spotify information is missing

- Start Spotify for Windows and play a track.
- Confirm Windows shows Spotify in its media controls.
- Restart PC Dashboard if the session was opened after the dashboard started.
- Spotify information is optional; the rest of the dashboard should still work.

### Windows says elevation is required

Right-click PC Dashboard and choose **Run as administrator**, then approve the UAC prompt. Do not disable Windows UAC to work around this message.

### Port 8085 is unavailable

PC Dashboard uses LibreHardwareMonitor's local HTTP sensor endpoint on port 8085. Close another application using that port, then restart PC Dashboard. The endpoint is configured for loopback access on the PC.

## 7. Logs and bug reports

The monitoring log is named `monitor.log` in the application folder. Use the **Open log** button in the launcher.

When reporting an issue on GitHub, include:

- Windows edition and version
- Android device model and Android version
- CPU and GPU models
- Whether the device appears in the ADB device list
- The exact error text and relevant log excerpt

Remove usernames, device serial numbers, network addresses, and other personal information before sharing logs publicly.

## 8. Compatibility and known limitations

- The current release targets Windows 10/11 x64 and Android 4.4+ browsers.
- The current connection method is USB through ADB.
- iOS, Wi-Fi/LAN access, and multi-device browser serving are future work, not features of this release.
- Hardware temperature availability depends on the sensors exposed by the machine and LibreHardwareMonitor.
- The project has been tested by its maintainer on a Huawei MediaPad T1-701us running Android 4.4.2. Other devices and browsers may behave differently.

## 9. Privacy and network behavior

The hardware sensor endpoint is configured to listen on the PC's loopback interface (`127.0.0.1:8085)); it is not intended as a public network service. The dashboard is copied to the Android device's local storage through ADB. Spotify metadata and artwork are read from the local Windows media session and transferred as part of the dashboard update.

## 10. Third-party software

The packaged application includes Android SDK Platform-Tools (ADB), LibreHardwareMonitor, Python-built components, and PyInstaller packaging. These projects have their own license terms. Refer to the license and notice files included with the distribution and the respective upstream projects before redistributing modified bundles.
