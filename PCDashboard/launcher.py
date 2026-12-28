from __future__ import annotations

import os
import queue
import socket
import http.server
import re
import shutil
import subprocess
import sys
import threading
import time
import urllib.request
import xml.etree.ElementTree as ET
from pathlib import Path
import tkinter as tk
from tkinter import messagebox, ttk


APP_NAME = "PC Dashboard"
LHM_PORT = 8085
TABLET_FOLDER = "/sdcard/PCDashboard"
TABLET_INDEX = TABLET_FOLDER + "/index.html"


def app_dir() -> Path:
    if getattr(sys, "frozen", False):
        return Path(sys.executable).resolve().parent
    return Path(__file__).resolve().parent


ROOT = app_dir()


def run_capture(args: list[str], timeout: int = 8) -> subprocess.CompletedProcess:
    return subprocess.run(
        args,
        capture_output=True,
        text=True,
        encoding="utf-8",
        errors="replace",
        timeout=timeout,
        creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0),
    )


def find_lhm_exe() -> Path | None:
    preferred = ROOT / "LibreHardwareMonitor" / "LibreHardwareMonitor.exe"
    if preferred.is_file():
        return preferred
    matches = list(ROOT.rglob("LibreHardwareMonitor.exe"))
    return matches[0] if matches else None


def configure_lhm(exe: Path) -> None:
    """Enable LHM's built-in HTTP sensor server in its adjacent .config file."""
    config = exe.with_suffix(".config")
    if config.exists():
        tree = ET.parse(config)
        root = tree.getroot()
    else:
        root = ET.Element("configuration")
        tree = ET.ElementTree(root)

    app_settings = root.find("appSettings")
    if app_settings is None:
        app_settings = ET.SubElement(root, "appSettings")

    def set_setting(key: str, value: str) -> None:
        entry = next((x for x in app_settings.findall("add") if x.get("key") == key), None)
        if entry is None:
            entry = ET.SubElement(app_settings, "add")
            entry.set("key", key)
        entry.set("value", value)

    set_setting("runWebServerMenuItem", "true")
    set_setting("listenerIp", "127.0.0.1")
    set_setting("listenerPort", str(LHM_PORT))
    set_setting("startMinMenuItem", "true")
    set_setting("minTrayMenuItem", "true")
    tree.write(config, encoding="utf-8", xml_declaration=True)


HTTP_PORT = 8765


class DashboardRequestHandler(http.server.SimpleHTTPRequestHandler):
    def __init__(self, *args, **kwargs):
        super().__init__(*args, directory=str(ROOT), **kwargs)

    def do_GET(self):
        if self.path in ("/", "/index.html"):
            self.path = "/index.html"
        elif self.path.split("?", 1)[0] == "/album_art.jpg":
            self.path = "/album_art.jpg"
        else:
            self.send_error(404)
            return
        super().do_GET()

    def log_message(self, format, *args):
        pass


def get_lan_ip() -> str:
    """Find the IPv4 address the Android device can use to reach this PC."""
    sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    try:
        sock.connect(("192.0.2.1", 9))
        return sock.getsockname()[0]
    finally:
        sock.close()


def open_dashboard_in_browser(adb: Path, device: str, dashboard_url: str) -> subprocess.CompletedProcess:
    """Open the HTTP dashboard in an installed Android browser."""
    package_result = run_capture(
        [str(adb), "-s", device, "shell", "pm", "list", "packages"], timeout=15
    )
    installed = set()
    for line in package_result.stdout.splitlines():
        match = re.search(r"package:([A-Za-z0-9_.]+)", line.strip(), re.IGNORECASE)
        if match:
            installed.add(match.group(1).lower())

    browser_packages = [
        "com.android.chrome",
        "com.google.android.apps.chrome",
        "com.chrome.beta",
        "com.chrome.dev",
        "org.mozilla.firefox",
        "org.mozilla.firefox_beta",
        "org.mozilla.firefox_nightly",
        "org.mozilla.fenix",
        "com.android.browser",
        "com.microsoft.emmx",
        "com.brave.browser",
    ]
    candidates = [pkg for pkg in browser_packages if pkg in installed]
    if not candidates:
        raise RuntimeError(
            "No supported Android browser package was detected. "
            "Chrome or Firefox should appear in the Android package list."
        )

    attempts = []
    for package in candidates:
        result = run_capture([
            str(adb), "-s", device, "shell", "am", "start",
            "-a", "android.intent.action.VIEW",
            "-d", dashboard_url,
            "-p", package,
        ], timeout=20)
        output = (result.stdout + "\n" + result.stderr).strip()
        lower = output.lower()
        failed = (
            result.returncode != 0
            or "error:" in lower
            or "exception" in lower
            or "unable to resolve" in lower
            or "no activity found" in lower
            or "permission denial" in lower
        )
        attempts.append(f"{package}: {output or 'no response'}")
        if not failed:
            return result

    raise RuntimeError(
        "Android detected browsers but could not launch the dashboard URL.\n\n"
        f"Dashboard URL: {dashboard_url}\n"
        + "\n".join(attempts)
    )


class DashboardApp:
    def __init__(self, root: tk.Tk):
        self.root = root
        self.root.title("PC Dashboard")
        self.root.geometry("590x440")
        self.root.minsize(540, 410)
        self.root.configure(bg="#080808")
        self.events: queue.Queue[tuple[str, str]] = queue.Queue()
        self.adb = ROOT / "platform-tools" / "adb.exe"
        self.monitor_script = ROOT / "monitor-v6.ps1"
        self.spotify_exe = ROOT / "spotify_nowplaying.exe"
        self.html_file = ROOT / "index.html"
        self.art_file = ROOT / "album_art.jpg"
        self.monitor_proc: subprocess.Popen | None = None
        self.lhm_proc: subprocess.Popen | None = None
        self.owns_lhm = False
        self.http_server = None
        self.http_thread = None
        self.dashboard_url = None
        self.log_handle = None
        self.running = False
        self.starting = False
        self._auto_start_pending = True
        self._build_ui()
        self.refresh_devices()
        self.root.after(150, self._process_events)
        self.root.after(5000, self._scheduled_device_refresh)
        self.root.protocol("WM_DELETE_WINDOW", self.close)
        # One-click behavior: if an authorized Android device is already connected,
        # start the complete PC + tablet pipeline automatically after the window appears.
        if self.device_combo.get().strip():
            self.root.after(1200, self.start_all)

    def _build_ui(self) -> None:
        style = ttk.Style()
        style.theme_use("clam")
        style.configure(
            "PC.TCombobox",
            fieldbackground="#1c1c1c",
            background="#2a2a2a",
            foreground="#ffffff",
            arrowcolor="#ffffff",
        )

        tk.Label(
            self.root, text="PC DASHBOARD", bg="#080808", fg="#ffffff",
            font=("Segoe UI", 21, "bold")
        ).pack(pady=(22, 2))
        tk.Label(
            self.root, text="ONE-CLICK PC + ANDROID MONITORING",
            bg="#080808", fg="#888888", font=("Segoe UI", 9)
        ).pack(pady=(0, 18))

        panel = tk.Frame(self.root, bg="#131313", highlightbackground="#303030", highlightthickness=1)
        panel.pack(fill="x", padx=24, pady=4)

        self.status_vars = {
            "lhm": tk.StringVar(value="Not started"),
            "adb": tk.StringVar(value="Checking"),
            "monitor": tk.StringVar(value="Stopped"),
            "tablet": tk.StringVar(value="Not opened"),
        }

        rows = [
            ("HARDWARE MONITOR", "lhm"),
            ("ANDROID / ADB", "adb"),
            ("PC MONITORING", "monitor"),
            ("TABLET DASHBOARD", "tablet"),
        ]
        for index, (label, key) in enumerate(rows):
            row = tk.Frame(panel, bg="#131313")
            row.pack(fill="x", padx=14, pady=(12 if index == 0 else 7, 7))
            tk.Label(row, text=label, bg="#131313", fg="#aaaaaa",
                     font=("Segoe UI", 9, "bold"), width=22, anchor="w").pack(side="left")
            tk.Label(row, textvariable=self.status_vars[key], bg="#131313", fg="#ffffff",
                     font=("Segoe UI", 10), anchor="w").pack(side="left")

        device_row = tk.Frame(self.root, bg="#080808")
        device_row.pack(fill="x", padx=24, pady=(16, 8))
        tk.Label(device_row, text="ANDROID DEVICE", bg="#080808", fg="#aaaaaa",
                 font=("Segoe UI", 9, "bold")).pack(side="left")
        self.device_combo = ttk.Combobox(device_row, state="readonly", style="PC.TCombobox", width=28)
        self.device_combo.pack(side="left", padx=12)
        tk.Button(device_row, text="Refresh", command=self.refresh_devices,
                  bg="#252525", fg="#ffffff", activebackground="#383838",
                  activeforeground="#ffffff", relief="flat", padx=12).pack(side="left")

        buttons = tk.Frame(self.root, bg="#080808")
        buttons.pack(fill="x", padx=24, pady=(12, 8))
        self.start_button = tk.Button(
            buttons, text="START ALL", command=self.start_all,
            bg="#eeeeee", fg="#080808", activebackground="#cccccc",
            relief="flat", font=("Segoe UI", 10, "bold"), padx=24, pady=10
        )
        self.start_button.pack(side="left", expand=True, fill="x", padx=(0, 6))
        self.stop_button = tk.Button(
            buttons, text="STOP", command=self.stop_all, state="disabled",
            bg="#292929", fg="#ffffff", activebackground="#444444",
            relief="flat", font=("Segoe UI", 10, "bold"), padx=24, pady=10
        )
        self.stop_button.pack(side="left", expand=True, fill="x", padx=(6, 0))

        bottom = tk.Frame(self.root, bg="#080808")
        bottom.pack(fill="x", padx=24, pady=(12, 0))
        tk.Button(bottom, text="Open tablet dashboard", command=self.open_tablet_dashboard,
                  bg="#151515", fg="#dddddd", activebackground="#333333",
                  relief="flat", padx=12, pady=7).pack(side="left")
        tk.Button(bottom, text="Open log", command=self.open_log,
                  bg="#151515", fg="#dddddd", activebackground="#333333",
                  relief="flat", padx=12, pady=7).pack(side="right")

        self.message_var = tk.StringVar(value="Connect your Android device with USB debugging enabled.")
        tk.Label(self.root, textvariable=self.message_var, bg="#080808", fg="#777777",
                 font=("Segoe UI", 9), wraplength=520).pack(padx=24, pady=(14, 0))

    def post(self, kind: str, message: str) -> None:
        self.events.put((kind, message))

    def _process_events(self) -> None:
        try:
            while True:
                kind, message = self.events.get_nowait()
                if kind == "status":
                    key, value = message.split("|", 1)
                    self.status_vars[key].set(value)
                elif kind == "message":
                    self.message_var.set(message)
                elif kind == "error":
                    self.starting = False
                    self.start_button.configure(state="normal")
                    messagebox.showerror("PC Dashboard", message)
                elif kind == "started":
                    self.starting = False
                    self.running = True
                    self.start_button.configure(state="disabled")
                    self.stop_button.configure(state="normal")
                    self.status_vars["monitor"].set("Running")
                    self.status_vars["tablet"].set("Dashboard opened")
                    self.message_var.set("PC monitoring and tablet dashboard are running.")
        except queue.Empty:
            pass

        if self.running and self.monitor_proc and self.monitor_proc.poll() is not None:
            self.running = False
            self.status_vars["monitor"].set("Stopped")
            self.stop_button.configure(state="disabled")
            self.start_button.configure(state="normal")
            self.post("message", "The monitoring script stopped. Check monitor.log for details.")
        self.root.after(250, self._process_events)

    def refresh_devices(self) -> None:
        if not self.adb.is_file():
            self.status_vars["adb"].set("ADB files missing")
            self.device_combo["values"] = []
            self.message_var.set("ADB platform-tools were not found in the application folder.")
            return
        try:
            run_capture([str(self.adb), "start-server"])
            result = run_capture([str(self.adb), "devices"])
            devices = []
            unauthorized = False
            for line in result.stdout.splitlines()[1:]:
                parts = line.strip().split()
                if len(parts) >= 2 and parts[1] == "device":
                    devices.append(parts[0])
                elif len(parts) >= 2 and parts[1] == "unauthorized":
                    unauthorized = True
            self.device_combo["values"] = devices
            if devices:
                current = self.device_combo.get()
                self.device_combo.set(current if current in devices else devices[0])
                self.status_vars["adb"].set(f"{len(devices)} device(s) ready")
                self.message_var.set("Select the Android device, then choose START ALL.")
                if self._auto_start_pending:
                    self._auto_start_pending = False
                    self.root.after(800, self.start_all)
            elif unauthorized:
                self.status_vars["adb"].set("USB authorization required")
                self.message_var.set("Unlock the tablet and accept the USB debugging authorization prompt.")
            else:
                self.status_vars["adb"].set("No device connected")
        except Exception as exc:
            self.status_vars["adb"].set("ADB error")
            self.message_var.set(str(exc))

    def _scheduled_device_refresh(self) -> None:
        if not self.running and not self.starting:
            self.refresh_devices()
        self.root.after(5000, self._scheduled_device_refresh)

    def _start_dashboard_server(self) -> str:
        if self.http_server is None:
            try:
                self.http_server = http.server.ThreadingHTTPServer(
                    ("0.0.0.0", HTTP_PORT), DashboardRequestHandler
                )
            except OSError as exc:
                raise RuntimeError(
                    f"Could not start the dashboard HTTP server on port {HTTP_PORT}: {exc}"
                )
            self.http_thread = threading.Thread(
                target=self.http_server.serve_forever, daemon=True
            )
            self.http_thread.start()

        try:
            lan_ip = get_lan_ip()
        except OSError as exc:
            raise RuntimeError(
                "Could not determine this PC's local network address. "
                "Connect the PC to the same Wi-Fi/LAN as the Android device."
            ) from exc

        if not lan_ip or lan_ip.startswith("127."):
            raise RuntimeError(
                "No usable LAN IPv4 address was found. Connect the PC and Android device "
                "to the same Wi-Fi/LAN network."
            )

        self.dashboard_url = f"http://{lan_ip}:{HTTP_PORT}/"
        return self.dashboard_url

    def _stop_dashboard_server(self) -> None:
        if self.http_server is not None:
            try:
                self.http_server.shutdown()
                self.http_server.server_close()
            except Exception:
                pass
            self.http_server = None
            self.http_thread = None
            self.dashboard_url = None

    def _server_ready(self) -> bool:
        try:
            with urllib.request.urlopen(f"http://127.0.0.1:{LHM_PORT}/data.json", timeout=2) as response:
                return response.status == 200
        except Exception:
            return False

    def _start_hardware_monitor(self) -> None:
        if self._server_ready():
            self.post("status", "lhm|Already running (server ready)")
            return

        # Avoid launching a second LHM instance when the user already opened it
        # manually without its HTTP server enabled.
        try:
            existing = run_capture(
                ["tasklist", "/FI", "IMAGENAME eq LibreHardwareMonitor.exe", "/FO", "CSV", "/NH"]
            )
            if "LibreHardwareMonitor.exe" in existing.stdout:
                raise RuntimeError(
                    "LibreHardwareMonitor is already open, but its local sensor server is not responding. "
                    "Close the existing LibreHardwareMonitor window/tray process, then press START ALL again."
                )
        except FileNotFoundError:
            pass

        exe = find_lhm_exe()
        if not exe:
            raise RuntimeError("LibreHardwareMonitor.exe was not found. Keep the LibreHardwareMonitor folder beside PCDashboard.exe.")
        configure_lhm(exe)

        self.lhm_proc = subprocess.Popen(
            [str(exe)], cwd=str(exe.parent),
            stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL
        )
        self.owns_lhm = True
        self.post("status", "lhm|Starting LibreHardwareMonitor…")

        deadline = time.time() + 40
        while time.time() < deadline:
            if self.lhm_proc.poll() is not None:
                raise RuntimeError("LibreHardwareMonitor closed before its HTTP sensor server became ready.")
            if self._server_ready():
                self.post("status", "lhm|Running (port 8085)")
                return
            time.sleep(1)
        raise RuntimeError(
            "LibreHardwareMonitor started, but its web server did not respond on port 8085. "
            "Check whether another program is using that port or whether Windows blocked the app."
        )

    def start_all(self) -> None:
        if self.running or self.starting:
            return
        device = self.device_combo.get().strip()
        if not device:
            messagebox.showwarning("PC Dashboard", "Connect and authorize an Android device first, then press Refresh.")
            return
        missing = [str(p) for p in (self.monitor_script, self.adb) if not p.is_file()]
        if missing:
            messagebox.showerror("PC Dashboard", "Required files are missing:\n" + "\n".join(missing))
            return
        self.starting = True
        self.start_button.configure(state="disabled")
        self.message_var.set("Starting hardware monitor and Android dashboard…")
        threading.Thread(target=self._start_worker, args=(device,), daemon=True).start()

    def _start_worker(self, device: str) -> None:
        try:
            self._start_hardware_monitor()
            self.post("status", "adb|Starting ADB and checking device…")
            state = run_capture([str(self.adb), "-s", device, "get-state"])
            if state.returncode != 0 or state.stdout.strip() != "device":
                raise RuntimeError("The selected Android device is not authorized or is disconnected.")

            env = os.environ.copy()
            env["PCDASHBOARD_ROOT"] = str(ROOT)
            env["PCDASHBOARD_ADB"] = str(self.adb)
            env["PCDASHBOARD_DEVICE"] = device
            if self.spotify_exe.is_file():
                env["PCDASHBOARD_SPOTIFY_EXE"] = str(self.spotify_exe)

            powershell = shutil.which("powershell.exe")
            if not powershell:
                powershell = str(Path(os.environ.get("SystemRoot", r"C:\Windows")) /
                                 "System32" / "WindowsPowerShell" / "v1.0" / "powershell.exe")
            if not Path(powershell).is_file():
                raise RuntimeError("Windows PowerShell 5.1 could not be found.")

            log_path = ROOT / "monitor.log"
            self.log_handle = open(log_path, "a", encoding="utf-8", errors="replace")
            before = self.html_file.stat().st_mtime if self.html_file.exists() else 0
            self.monitor_proc = subprocess.Popen(
                [powershell, "-NoLogo", "-NoProfile", "-ExecutionPolicy", "Bypass",
                 "-File", str(self.monitor_script)],
                cwd=str(ROOT), env=env, stdout=self.log_handle,
                stderr=subprocess.STDOUT, creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0)
            )
            self.post("status", "monitor|Starting monitoring loop…")

            deadline = time.time() + 25
            while time.time() < deadline:
                if self.monitor_proc.poll() is not None:
                    raise RuntimeError("The monitoring script exited. Open monitor.log for details.")
                if self.html_file.exists() and self.html_file.stat().st_mtime > before:
                    break
                time.sleep(0.5)
            else:
                raise RuntimeError("The dashboard HTML was not generated within 25 seconds. Check monitor.log.")

            push = run_capture([str(self.adb), "-s", device, "push",
                                str(self.html_file), TABLET_INDEX], timeout=20)
            if push.returncode != 0:
                raise RuntimeError("Could not transfer index.html to the tablet:\n" + push.stderr)
            if self.art_file.exists():
                art = run_capture([str(self.adb), "-s", device, "push",
                                   str(self.art_file), TABLET_FOLDER + "/album_art.jpg"], timeout=20)
                if art.returncode != 0:
                    self.post("message", "Dashboard transferred; album artwork transfer failed.")
            self.post("status", "adb|Connected: " + device)
            dashboard_url = self._start_dashboard_server()
            opened = open_dashboard_in_browser(self.adb, device, dashboard_url)
            if opened.returncode != 0:
                raise RuntimeError("Dashboard transferred, but Android could not open it:\n" + opened.stderr)
            self.post("status", "tablet|Opening dashboard in Android browser…")
            self.post("started", "ok")
        except Exception as exc:
            self.post("error", str(exc))
            self.stop_processes()

    def open_tablet_dashboard(self) -> None:
        device = self.device_combo.get().strip()
        if not device:
            messagebox.showinfo("PC Dashboard", "No Android device selected.")
            return
        try:
            dashboard_url = self._start_dashboard_server()
            result = open_dashboard_in_browser(self.adb, device, dashboard_url)
            if result.returncode != 0:
                messagebox.showerror("PC Dashboard", result.stderr or result.stdout)
        except Exception as exc:
            messagebox.showerror("PC Dashboard", str(exc))

    def open_log(self) -> None:
        path = ROOT / "monitor.log"
        if not path.exists():
            path.write_text("PC Dashboard log will appear here.\n", encoding="utf-8")
        os.startfile(path)

    def stop_processes(self) -> None:
        self._stop_dashboard_server()
        if self.monitor_proc and self.monitor_proc.poll() is None:
            self.monitor_proc.terminate()
            try:
                self.monitor_proc.wait(timeout=5)
            except subprocess.TimeoutExpired:
                self.monitor_proc.kill()
        self.monitor_proc = None

        if self.log_handle:
            try:
                self.log_handle.close()
            except Exception:
                pass
            self.log_handle = None

        if self.owns_lhm and self.lhm_proc and self.lhm_proc.poll() is None:
            self.lhm_proc.terminate()
            try:
                self.lhm_proc.wait(timeout=5)
            except subprocess.TimeoutExpired:
                self.lhm_proc.kill()
        self.lhm_proc = None
        self.owns_lhm = False

    def stop_all(self) -> None:
        self.stop_processes()
        self.running = False
        self.starting = False
        self.start_button.configure(state="normal")
        self.stop_button.configure(state="disabled")
        self.status_vars["monitor"].set("Stopped")
        self.status_vars["tablet"].set("Stopped")
        self.status_vars["lhm"].set("Stopped")
        self.message_var.set("PC Dashboard stopped.")

    def close(self) -> None:
        if self.running or self.starting:
            if not messagebox.askyesno("PC Dashboard", "Stop monitoring and exit?"):
                return
        self.stop_processes()
        self.root.destroy()


def acquire_single_instance() -> bool:
    if os.name != "nt":
        return True
    import ctypes
    kernel32 = ctypes.WinDLL("kernel32", use_last_error=True)
    create_mutex = kernel32.CreateMutexW
    create_mutex.argtypes = [ctypes.c_void_p, ctypes.c_bool, ctypes.c_wchar_p]
    create_mutex.restype = ctypes.c_void_p
    handle = create_mutex(None, True, "Local\\PCDashboardLauncher")
    if not handle:
        raise ctypes.WinError(ctypes.get_last_error())
    if ctypes.get_last_error() == 183:
        return False
    # Keep the handle alive for the lifetime of the process.
    global _INSTANCE_MUTEX
    _INSTANCE_MUTEX = handle
    return True


def main() -> None:
    if not acquire_single_instance():
        temp = tk.Tk()
        temp.withdraw()
        messagebox.showinfo("PC Dashboard", "PC Dashboard is already running.")
        temp.destroy()
        return
    root = tk.Tk()
    app = DashboardApp(root)
    root.mainloop()


if __name__ == "__main__":
    main()
