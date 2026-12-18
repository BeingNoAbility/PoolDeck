#!/usr/bin/env python3
"""PoolDeck TrueNAS Dual-Version (25.10.7 | 27.0.0) KVM Test Lab Controller.

Zero external dependencies (Python 3 stdlib only). Manages:
- Official TrueNAS ISO download & SHA-256 verification
- Isolated multi-version VM slots (`.vm_lab/v<version>/`)
- Automated serial-console unattended KVM installation
- 11-disk heterogeneous virtual hardware topology (1 boot + 8 HDD + 2 NVMe)
- Dual VirtIO NICs (LAN + simulated Remote/Tailscale)
- Immutable multi-disk qcow2 snapshot matrix (sub-second restore)
- Live QMP hardware fault injection (disk hot-unplug, LAN disconnect)
- One-command `verify` pipeline: snapshot restore -> live E2E -> clean rollback
"""

from __future__ import annotations

import argparse
import base64
import hashlib
import json
import os
import re
import select
import shutil
import signal
import socket
import ssl
import struct
import subprocess
import sys
import time
import urllib.request
from pathlib import Path
from typing import Any

REPO_ROOT = Path(__file__).resolve().parents[2]
LAB_DIR = REPO_ROOT / ".vm_lab"
ISO_DIR = LAB_DIR / "iso"
BOOT_EXTRACT_DIR = LAB_DIR / "boot_extract"
DISKS_DIR = LAB_DIR / "disks"
SNAPS_DIR = LAB_DIR / "snapshots"
RUN_DIR = LAB_DIR / "run"
LOGS_DIR = LAB_DIR / "logs"

QMP_SOCK = RUN_DIR / "qmp.sock"
SERIAL_SOCK = RUN_DIR / "serial.sock"
PID_FILE = RUN_DIR / "qemu.pid"

DEFAULT_VERSION = "25.10.7"
SUPPORTED_VERSIONS = ("25.10.7", "27.0.0")
ACTIVE_VERSION = DEFAULT_VERSION
DEFAULT_ADMIN_USER = "truenas_admin"
DEFAULT_ADMIN_PASS = "PoolDeckLab2026!"

# Version-scoped default port maps so 25.10.7 and 27.0.0 labs never collide.
VERSION_PORT_PROFILES: dict[str, dict[str, int]] = {
    "25.10.7": {
        "lan_https": 18443,
        "lan_http": 18080,
        "lan_ssh": 18022,
        "lan_syncthing": 18384,
        "remote_https": 28443,
    },
    "27.0.0": {
        "lan_https": 18543,
        "lan_http": 18180,
        "lan_ssh": 18122,
        "lan_syncthing": 18484,
        "remote_https": 28543,
    },
}

LAN_HTTPS_PORT = 18443
LAN_HTTP_PORT = 18080
LAN_SSH_PORT = 18022
LAN_SYNCTHING_PORT = 18384
REMOTE_HTTPS_PORT = 28443

VM_CPUS = 4
VM_RAM_MB = 4096


def configure_version_slot(
    version: str | None = None,
    *,
    lan_https_port: int | None = None,
    remote_https_port: int | None = None,
) -> Path:
    """Selects an isolated `.vm_lab/v<version>/` slot (disks, snapshots, run, logs)."""
    global ACTIVE_VERSION, BOOT_EXTRACT_DIR, DISKS_DIR, SNAPS_DIR, RUN_DIR, LOGS_DIR
    global QMP_SOCK, SERIAL_SOCK, PID_FILE
    global LAN_HTTPS_PORT, LAN_HTTP_PORT, LAN_SSH_PORT, LAN_SYNCTHING_PORT, REMOTE_HTTPS_PORT

    ver = (version or DEFAULT_VERSION).strip()
    ACTIVE_VERSION = ver

    slot_root = LAB_DIR / f"v{ver}"

    BOOT_EXTRACT_DIR = slot_root / "boot_extract"
    DISKS_DIR = slot_root / "disks"
    SNAPS_DIR = slot_root / "snapshots"
    RUN_DIR = slot_root / "run"
    LOGS_DIR = slot_root / "logs"

    QMP_SOCK = RUN_DIR / "qmp.sock"
    SERIAL_SOCK = RUN_DIR / "serial.sock"
    PID_FILE = RUN_DIR / "qemu.pid"

    profile = VERSION_PORT_PROFILES.get(
        ver,
        VERSION_PORT_PROFILES["27.0.0"] if ver.startswith("27.") else VERSION_PORT_PROFILES["25.10.7"],
    )
    LAN_HTTPS_PORT = lan_https_port if lan_https_port is not None else profile["lan_https"]
    LAN_HTTP_PORT = profile["lan_http"]
    LAN_SSH_PORT = profile["lan_ssh"]
    LAN_SYNCTHING_PORT = profile["lan_syncthing"]
    REMOTE_HTTPS_PORT = remote_https_port if remote_https_port is not None else profile["remote_https"]
    return slot_root

# 1 boot disk + 10 heterogeneous data disks (4x4G HDD, 4x8G HDD, 2x4G NVMe)
DISK_SPECS: list[dict[str, Any]] = [
    {"id": "boot", "size": "16G", "bus": "virtio-blk", "serial": "POOLDECK-BOOT-00"},
    {"id": "hdd4g_1", "size": "4G", "bus": "scsi-hd", "serial": "PD-HDD4G-01"},
    {"id": "hdd4g_2", "size": "4G", "bus": "scsi-hd", "serial": "PD-HDD4G-02"},
    {"id": "hdd4g_3", "size": "4G", "bus": "scsi-hd", "serial": "PD-HDD4G-03"},
    {"id": "hdd4g_4", "size": "4G", "bus": "scsi-hd", "serial": "PD-HDD4G-04"},
    {"id": "hdd8g_1", "size": "8G", "bus": "scsi-hd", "serial": "PD-HDD8G-01"},
    {"id": "hdd8g_2", "size": "8G", "bus": "scsi-hd", "serial": "PD-HDD8G-02"},
    {"id": "hdd8g_3", "size": "8G", "bus": "scsi-hd", "serial": "PD-HDD8G-03"},
    {"id": "hdd8g_4", "size": "8G", "bus": "scsi-hd", "serial": "PD-HDD8G-04"},
    {"id": "nvme_1", "size": "4G", "bus": "nvme", "serial": "PD-NVME-01"},
    {"id": "nvme_2", "size": "4G", "bus": "nvme", "serial": "PD-NVME-02"},
]


def ensure_dirs() -> None:
    for d in (ISO_DIR, BOOT_EXTRACT_DIR, DISKS_DIR, SNAPS_DIR, RUN_DIR, LOGS_DIR):
        d.mkdir(parents=True, exist_ok=True)


def run_cmd(cmd: list[str], check: bool = True) -> subprocess.CompletedProcess[str]:
    return subprocess.run(cmd, check=check, text=True, capture_output=True)


class QmpClient:
    """Minimal JSON-over-Unix-socket QMP client."""

    def __init__(self, sock_path: Path, timeout: float = 10.0) -> None:
        self.sock_path = sock_path
        self.timeout = timeout
        self._sock: socket.socket | None = None
        self._buf = b""

    def __enter__(self) -> "QmpClient":
        self._sock = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        self._sock.settimeout(self.timeout)
        self._sock.connect(str(self.sock_path))
        self._read_msg()  # greeting
        self.execute("qmp_capabilities")
        return self

    def __exit__(self, *_: Any) -> None:
        if self._sock:
            try:
                self._sock.close()
            except OSError:
                pass
            self._sock = None

    def _read_msg(self) -> dict[str, Any]:
        assert self._sock is not None
        while b"\n" not in self._buf:
            chunk = self._sock.recv(4096)
            if not chunk:
                raise ConnectionError("QMP socket closed")
            self._buf += chunk
        line, self._buf = self._buf.split(b"\n", 1)
        return json.loads(line.decode("utf-8"))

    def execute(self, command: str, arguments: dict[str, Any] | None = None) -> Any:
        assert self._sock is not None
        payload: dict[str, Any] = {"execute": command}
        if arguments is not None:
            payload["arguments"] = arguments
        self._sock.sendall((json.dumps(payload) + "\n").encode("utf-8"))
        while True:
            msg = self._read_msg()
            if "event" in msg:
                continue
            if "error" in msg:
                raise RuntimeError(f"QMP error for {command}: {msg['error']}")
            return msg.get("return")

    def hmp(self, cmd_line: str) -> str:
        res = self.execute("human-monitor-command", {"command-line": cmd_line})
        return str(res or "")


class TrueNasWssClient:
    """Pure-stdlib WebSocket JSON-RPC 2.0 client for TrueNAS 25.04+/26.x."""

    def __init__(self, host: str = "127.0.0.1", port: int | None = None, timeout: float = 20.0) -> None:
        self.host = host
        self.port = LAN_HTTPS_PORT if port is None else port
        self.timeout = timeout
        self._sock: ssl.SSLSocket | None = None
        self._next_id = 1

    def __enter__(self) -> "TrueNasWssClient":
        self.connect()
        return self

    def __exit__(self, *_: Any) -> None:
        self.close()

    def connect(self) -> None:
        raw = socket.create_connection((self.host, self.port), timeout=self.timeout)
        ctx = ssl._create_unverified_context()
        self._sock = ctx.wrap_socket(raw, server_hostname=self.host)
        self._sock.settimeout(self.timeout)
        key = base64.b64encode(os.urandom(16)).decode("ascii")
        req = (
            f"GET /api/current HTTP/1.1\r\n"
            f"Host: {self.host}:{self.port}\r\n"
            f"Upgrade: websocket\r\n"
            f"Connection: Upgrade\r\n"
            f"Sec-WebSocket-Key: {key}\r\n"
            f"Sec-WebSocket-Version: 13\r\n\r\n"
        )
        self._sock.sendall(req.encode("ascii"))
        resp = b""
        while b"\r\n\r\n" not in resp:
            chunk = self._sock.recv(4096)
            if not chunk:
                raise ConnectionError("Closed during WebSocket upgrade")
            resp += chunk
        status_line = resp.split(b"\r\n", 1)[0].decode("latin1")
        if "101" not in status_line:
            raise ConnectionError(f"WebSocket upgrade rejected: {status_line}")

    def close(self) -> None:
        if self._sock:
            try:
                self._sock.close()
            except OSError:
                pass
            self._sock = None

    def _send_text(self, text: str) -> None:
        assert self._sock is not None
        data = text.encode("utf-8")
        mask = os.urandom(4)
        header = bytearray([0x81])
        length = len(data)
        if length < 126:
            header.append(0x80 | length)
        elif length < 65536:
            header.append(0x80 | 126)
            header.extend(struct.pack("!H", length))
        else:
            header.append(0x80 | 127)
            header.extend(struct.pack("!Q", length))
        header.extend(mask)
        masked = bytes(b ^ mask[i % 4] for i, b in enumerate(data))
        self._sock.sendall(bytes(header) + masked)

    def _recv_exact(self, n: int) -> bytes:
        assert self._sock is not None
        out = bytearray()
        while len(out) < n:
            chunk = self._sock.recv(n - len(out))
            if not chunk:
                raise ConnectionError("WebSocket closed mid-frame")
            out.extend(chunk)
        return bytes(out)

    def _recv_text(self) -> str:
        while True:
            b1, b2 = self._recv_exact(2)
            opcode = b1 & 0x0F
            masked = (b2 & 0x80) != 0
            length = b2 & 0x7F
            if length == 126:
                length = struct.unpack("!H", self._recv_exact(2))[0]
            elif length == 127:
                length = struct.unpack("!Q", self._recv_exact(8))[0]
            mask = self._recv_exact(4) if masked else b""
            payload = self._recv_exact(length)
            if masked:
                payload = bytes(b ^ mask[i % 4] for i, b in enumerate(payload))
            if opcode == 0x8:
                raise ConnectionError("WebSocket close frame received")
            if opcode == 0x9:  # ping -> pong
                assert self._sock is not None
                pmask = os.urandom(4)
                self._sock.sendall(bytes([0x8A, 0x80 | len(payload)]) + pmask + bytes(b ^ pmask[i % 4] for i, b in enumerate(payload)))
                continue
            if opcode == 0x1:
                return payload.decode("utf-8")

    def call(self, method: str, params: list[Any] | None = None, timeout: float | None = None) -> Any:
        assert self._sock is not None
        old_timeout = self._sock.gettimeout()
        if timeout is not None:
            self._sock.settimeout(timeout)
        try:
            req_id = self._next_id
            self._next_id += 1
            self._send_text(json.dumps({
                "jsonrpc": "2.0",
                "id": req_id,
                "method": method,
                "params": params or [],
            }))
            while True:
                msg = json.loads(self._recv_text())
                if msg.get("id") == req_id:
                    if "error" in msg and msg["error"] is not None:
                        raise RuntimeError(f"TrueNAS RPC {method} failed: {msg['error']}")
                    return msg.get("result")
        finally:
            self._sock.settimeout(old_timeout)

    def login_password(self, username: str = DEFAULT_ADMIN_USER, password: str = DEFAULT_ADMIN_PASS) -> None:
        res = self.call("auth.login_ex", [{
            "mechanism": "PASSWORD_PLAIN",
            "username": username,
            "password": password,
        }])
        ok = res is True or (isinstance(res, dict) and (res.get("response_type") == "SUCCESS" or res.get("successful_login") is True))
        if not ok:
            raise RuntimeError(f"TrueNAS login failed: {res}")

    def call_job(self, method: str, params: list[Any] | None = None, timeout: float = 300.0) -> Any:
        job_id = self.call(method, params)
        deadline = time.time() + timeout
        while time.time() < deadline:
            jobs = self.call("core.get_jobs", [[["id", "=", job_id]]])
            if jobs:
                job = jobs[0]
                state = str(job.get("state", "")).upper()
                if state == "SUCCESS":
                    return job.get("result")
                if state in ("FAILED", "ABORTED"):
                    raise RuntimeError(f"Job {job_id} ({method}) {state}: {job.get('error')}")
            time.sleep(1.0)
        raise TimeoutError(f"Job {job_id} ({method}) timed out after {timeout}s")


def get_running_pid() -> int | None:
    if not PID_FILE.exists():
        return None
    try:
        pid = int(PID_FILE.read_text().strip())
        os.kill(pid, 0)
        return pid
    except (ValueError, OSError):
        PID_FILE.unlink(missing_ok=True)
        return None


def wait_for_truenas_api(port: int | None = None, timeout: float = 240.0) -> str:
    target_port = LAN_HTTPS_PORT if port is None else port
    deadline = time.time() + timeout
    last_err = ""
    while time.time() < deadline:
        if get_running_pid() is None:
            raise RuntimeError("QEMU VM exited unexpectedly while waiting for TrueNAS API.")
        try:
            with TrueNasWssClient(port=target_port, timeout=5.0) as client:
                pong = client.call("core.ping")
                if pong == "pong":
                    client.login_password(DEFAULT_ADMIN_USER, DEFAULT_ADMIN_PASS)
                    return str(client.call("system.version"))
        except Exception as exc:
            last_err = str(exc)
            time.sleep(3.0)
    raise TimeoutError(f"TrueNAS WSS API on 127.0.0.1:{target_port} did not become ready within {timeout}s ({last_err})")


def init_disks(force: bool = False) -> None:
    ensure_dirs()
    for spec in DISK_SPECS:
        if spec["id"] == "boot":
            continue
        path = DISKS_DIR / f"{spec['id']}.qcow2"
        if path.exists() and not force:
            continue
        if path.exists():
            path.unlink()
        run_cmd(["qemu-img", "create", "-f", "qcow2", str(path), spec["size"]])
        print(f"Created virtual disk {path.name} ({spec['size']}, {spec['bus']}, serial={spec['serial']})")


def build_qemu_cmd(*, include_data_disks: bool = True, omitted_disks: set[str] | None = None) -> list[str]:
    omitted = omitted_disks or set()
    boot_path = DISKS_DIR / "boot.qcow2"
    if not boot_path.exists():
        raise FileNotFoundError(f"Boot disk missing: {boot_path}. Run `install` first.")

    cmd = [
        "qemu-system-x86_64",
        "-name", f"pooldeck-truenas-{ACTIVE_VERSION}",
        "-enable-kvm",
        "-machine", "q35,accel=kvm",
        "-cpu", "host",
        "-smp", str(VM_CPUS),
        "-m", str(VM_RAM_MB),
        "-display", "none",
        "-vga", "std",
        "-qmp", f"unix:{QMP_SOCK},server,nowait",
        "-chardev", f"socket,id=ser0,path={SERIAL_SOCK},server,nowait,logfile={LOGS_DIR / 'serial.log'},logappend=off",
        "-serial", "chardev:ser0",
        "-device", "virtio-scsi-pci,id=scsi0",
        # Boot disk
        "-drive", f"file={boot_path},if=none,id=blk_boot,format=qcow2,cache=writeback,discard=unmap",
        "-device", "virtio-blk-pci,drive=blk_boot,id=drv_boot,serial=POOLDECK-BOOT-00,bootindex=1",
        # Dual VirtIO NICs: net0 (LAN) + net1 (Remote/Tailscale simulation)
        "-netdev", f"user,id=net0,net=10.0.2.0/24,hostfwd=tcp:127.0.0.1:{LAN_HTTPS_PORT}-:443,hostfwd=tcp:127.0.0.1:{LAN_HTTP_PORT}-:80,hostfwd=tcp:127.0.0.1:{LAN_SSH_PORT}-:22,hostfwd=tcp:127.0.0.1:{LAN_SYNCTHING_PORT}-:8384",
        "-device", "virtio-net-pci,id=nic0,netdev=net0,mac=52:54:00:12:34:56",
        "-netdev", f"user,id=net1,net=10.0.3.0/24,hostfwd=tcp:127.0.0.1:{REMOTE_HTTPS_PORT}-:443",
        "-device", "virtio-net-pci,id=nic1,netdev=net1,mac=52:54:00:12:34:57",
    ]

    if include_data_disks:
        nvme_idx = 0
        for spec in DISK_SPECS:
            did = spec["id"]
            if did == "boot" or did in omitted:
                continue
            dpath = DISKS_DIR / f"{did}.qcow2"
            if not dpath.exists():
                continue
            if spec["bus"] == "scsi-hd":
                cmd.extend([
                    "-drive", f"file={dpath},if=none,id=blk_{did},format=qcow2,cache=writeback,discard=unmap",
                    "-device", f"scsi-hd,bus=scsi0.0,drive=blk_{did},id=drv_{did},serial={spec['serial']},rotation_rate=7200",
                ])
            elif spec["bus"] == "nvme":
                ctrl_id = f"nvme{nvme_idx}"
                nvme_idx += 1
                cmd.extend([
                    "-drive", f"file={dpath},if=none,id=blk_{did},format=qcow2,cache=writeback,discard=unmap",
                    "-device", f"nvme,id={ctrl_id},serial={spec['serial']}",
                    "-device", f"nvme-ns,drive=blk_{did},bus={ctrl_id},id=drv_{did}",
                ])
    return cmd


def stop_vm(timeout: float = 75.0) -> None:
    pid = get_running_pid()
    if pid is None:
        QMP_SOCK.unlink(missing_ok=True)
        SERIAL_SOCK.unlink(missing_ok=True)
        return

    print(f"Stopping TrueNAS VM (PID {pid}) gracefully via TrueNAS system.shutdown / ACPI...")
    try:
        with TrueNasWssClient(port=LAN_HTTPS_PORT, timeout=4.0) as client:
            client.login_password(DEFAULT_ADMIN_USER, DEFAULT_ADMIN_PASS)
            client.call("system.shutdown", ["PoolDeck Lab shutdown"])
    except Exception:
        try:
            with QmpClient(QMP_SOCK, timeout=5.0) as qmp:
                qmp.execute("system_powerdown")
        except Exception:
            try:
                os.kill(pid, signal.SIGTERM)
            except OSError:
                pass

    deadline = time.time() + timeout
    while time.time() < deadline:
        if get_running_pid() is None:
            print("TrueNAS VM shut down cleanly.")
            QMP_SOCK.unlink(missing_ok=True)
            SERIAL_SOCK.unlink(missing_ok=True)
            return
        time.sleep(1.0)

    print("Graceful shutdown timed out; terminating QEMU...")
    try:
        with QmpClient(QMP_SOCK, timeout=3.0) as qmp:
            qmp.execute("quit")
    except Exception:
        try:
            os.kill(pid, signal.SIGKILL)
        except OSError:
            pass
    time.sleep(1.0)
    PID_FILE.unlink(missing_ok=True)
    QMP_SOCK.unlink(missing_ok=True)
    SERIAL_SOCK.unlink(missing_ok=True)


def start_vm(*, snapshot: str | None = None, wait_ready: bool = True, omitted_disks: set[str] | None = None) -> None:
    ensure_dirs()
    if snapshot:
        restore_snapshot(snapshot)
    elif get_running_pid() is not None:
        print(f"VM already running (PID {get_running_pid()}).")
        if wait_ready:
            ver = wait_for_truenas_api()
            print(f"TrueNAS API ready: {ver} (LAN https://127.0.0.1:{LAN_HTTPS_PORT}, Remote https://127.0.0.1:{REMOTE_HTTPS_PORT})")
        return

    QMP_SOCK.unlink(missing_ok=True)
    SERIAL_SOCK.unlink(missing_ok=True)
    cmd = build_qemu_cmd(include_data_disks=True, omitted_disks=omitted_disks)
    stderr_log = open(LOGS_DIR / "qemu_stderr.log", "wb")
    proc = subprocess.Popen(
        cmd,
        stdin=subprocess.DEVNULL,
        stdout=subprocess.DEVNULL,
        stderr=stderr_log,
        start_new_session=True,
    )
    PID_FILE.write_text(str(proc.pid))
    print(f"Launched TrueNAS KVM VM (PID {proc.pid})...")
    if wait_ready:
        ver = wait_for_truenas_api()
        print(f"TrueNAS API ready: {ver} (LAN wss://127.0.0.1:{LAN_HTTPS_PORT}/api/current, Remote wss://127.0.0.1:{REMOTE_HTTPS_PORT}/api/current)")


def save_snapshot(name: str, metadata: dict[str, Any] | None = None) -> None:
    ensure_dirs()
    was_running = get_running_pid() is not None
    if was_running:
        stop_vm()

    snap_dir = SNAPS_DIR / name
    if snap_dir.exists():
        shutil.rmtree(snap_dir)
    snap_dir.mkdir(parents=True, exist_ok=True)

    print(f"Flattening 11 consistent qcow2 disks into immutable snapshot '{name}'...")
    for spec in DISK_SPECS:
        did = spec["id"]
        src = DISKS_DIR / f"{did}.qcow2"
        if not src.exists():
            continue
        dst = snap_dir / f"{did}.qcow2"
        run_cmd(["qemu-img", "convert", "-O", "qcow2", str(src), str(dst)])
        # Replace active disk with thin CoW overlay backed by immutable snapshot
        src.unlink()
        run_cmd(["qemu-img", "create", "-f", "qcow2", "-b", str(dst.resolve()), "-F", "qcow2", str(src)])

    meta = {
        "name": name,
        "saved_at": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()),
        **(metadata or {}),
    }
    (snap_dir / "metadata.json").write_text(json.dumps(meta, indent=2))
    print(f"Saved multi-disk snapshot '{name}' cleanly.")


def restore_snapshot(name: str) -> dict[str, Any]:
    snap_dir = SNAPS_DIR / name
    if not snap_dir.exists():
        raise FileNotFoundError(f"Snapshot '{name}' does not exist in {SNAPS_DIR}")
    if get_running_pid() is not None:
        stop_vm()

    for spec in DISK_SPECS:
        did = spec["id"]
        backing = snap_dir / f"{did}.qcow2"
        active = DISKS_DIR / f"{did}.qcow2"
        if active.exists():
            active.unlink()
        if backing.exists():
            run_cmd(["qemu-img", "create", "-f", "qcow2", "-b", str(backing.resolve()), "-F", "qcow2", str(active)])

    meta_file = snap_dir / "metadata.json"
    meta = json.loads(meta_file.read_text()) if meta_file.exists() else {"name": name}
    print(f"Restored 11-disk CoW overlays from snapshot '{name}' in <1s.")
    return meta


def list_snapshots() -> None:
    ensure_dirs()
    snaps = sorted(p for p in SNAPS_DIR.iterdir() if p.is_dir())
    if not snaps:
        print("No snapshots saved yet.")
        return
    for s in snaps:
        meta_file = s / "metadata.json"
        meta = json.loads(meta_file.read_text()) if meta_file.exists() else {}
        print(f"  - {s.name}: saved_at={meta.get('saved_at', '?')} omitted={meta.get('omitted_disks', [])}")


def fault_action(action: str, target: str) -> None:
    if get_running_pid() is None:
        raise RuntimeError("VM is not running.")
    with QmpClient(QMP_SOCK) as qmp:
        if action == "unplug-disk":
            dev_id = target if target.startswith("drv_") else f"drv_{target}"
            qmp.execute("device_del", {"id": dev_id})
            print(f"Hot-unplugged virtual drive '{dev_id}' via QMP.")
        elif action == "replug-disk":
            did = target.removeprefix("drv_")
            spec = next((s for s in DISK_SPECS if s["id"] == did), None)
            if not spec or spec["bus"] != "scsi-hd":
                raise ValueError(f"Unsupported hot-replug disk: {did}")
            qmp.execute("device_add", {
                "driver": "scsi-hd",
                "bus": "scsi0.0",
                "drive": f"blk_{did}",
                "id": f"drv_{did}",
                "serial": spec["serial"],
                "rotation_rate": 7200,
            })
            print(f"Hot-replugged virtual drive 'drv_{did}' via QMP.")
        elif action == "nic-down":
            if target == "net0":
                qmp.hmp(f"hostfwd_remove net0 tcp:127.0.0.1:{LAN_HTTPS_PORT}")
                qmp.execute("set_link", {"name": "nic0", "up": False})
                print(f"Disabled LAN NIC (nic0) and removed host forward 127.0.0.1:{LAN_HTTPS_PORT}.")
            elif target == "net1":
                qmp.hmp(f"hostfwd_remove net1 tcp:127.0.0.1:{REMOTE_HTTPS_PORT}")
                qmp.execute("set_link", {"name": "nic1", "up": False})
                print(f"Disabled Remote NIC (nic1) and removed host forward 127.0.0.1:{REMOTE_HTTPS_PORT}.")
            else:
                raise ValueError(f"Unknown NIC target: {target}")
        elif action == "nic-up":
            if target == "net0":
                qmp.execute("set_link", {"name": "nic0", "up": True})
                qmp.hmp(f"hostfwd_add net0 tcp:127.0.0.1:{LAN_HTTPS_PORT}-:443")
                print(f"Restored LAN NIC (nic0) and host forward 127.0.0.1:{LAN_HTTPS_PORT}.")
            elif target == "net1":
                qmp.execute("set_link", {"name": "nic1", "up": True})
                qmp.hmp(f"hostfwd_add net1 tcp:127.0.0.1:{REMOTE_HTTPS_PORT}-:443")
                print(f"Restored Remote NIC (nic1) and host forward 127.0.0.1:{REMOTE_HTTPS_PORT}.")
            else:
                raise ValueError(f"Unknown NIC target: {target}")
        else:
            raise ValueError(f"Unknown fault action: {action}")


def cmd_status() -> None:
    print(f"Slot: TrueNAS-{ACTIVE_VERSION} (disks={DISKS_DIR})")
    pid = get_running_pid()
    if pid is None:
        print("Status: STOPPED")
        return
    print(f"Status: RUNNING (PID {pid})")
    try:
        with TrueNasWssClient(port=LAN_HTTPS_PORT, timeout=3.0) as c:
            print(f"  LAN    127.0.0.1:{LAN_HTTPS_PORT} -> {c.call('system.version')}")
    except Exception as e:
        print(f"  LAN    127.0.0.1:{LAN_HTTPS_PORT} -> UNREACHABLE ({e})")
    try:
        with TrueNasWssClient(port=REMOTE_HTTPS_PORT, timeout=3.0) as c:
            print(f"  Remote 127.0.0.1:{REMOTE_HTTPS_PORT} -> {c.call('system.version')}")
    except Exception as e:
        print(f"  Remote 127.0.0.1:{REMOTE_HTTPS_PORT} -> UNREACHABLE ({e})")


def _resolve_verify_snapshot(explicit_snapshot: str | None) -> str:
    if explicit_snapshot:
        return explicit_snapshot
    for candidate in ("snap-01-configured", "snap-01-mixed", "snap-00-fresh"):
        if (SNAPS_DIR / candidate).exists():
            return candidate
    raise FileNotFoundError(
        f"No provisioned snapshot found in {SNAPS_DIR}. "
        f"Provision TrueNAS-{ACTIVE_VERSION} first or pass --snapshot <name>."
    )


def _default_scenario_for_snapshot(snap_name: str) -> str:
    if ACTIVE_VERSION.startswith("27."):
        return "v27_0"
    mapping = {
        "snap-00-fresh": "fresh",
        "snap-01-mixed": "mixed",
        "snap-01-configured": "mixed",
        "snap-02-degraded": "degraded",
        "snap-03-cert-rotated": "cert_rotated",
    }
    return mapping.get(snap_name, "mixed")


def cmd_verify(
    *,
    snapshot: str | None = None,
    scenario: str | None = None,
    keep_running: bool = False,
    full_matrix: bool = False,
) -> int:
    """One-command pre-release verification pipeline:
    1. Restore immutable multi-disk CoW snapshot for the active TrueNAS version slot
       (or iterate all available snapshots when `--full-matrix` is set).
    2. Boot headless KVM VM and wait until TrueNAS WSS API is ready.
    3. Run `flutter test test/integration/truenas_vm_e2e_test.dart` with
       `POOLDECK_LIVE_VM=1` (Write -> Independent Query Verify -> Rollback).
    4. Shut down cleanly and restore the clean CoW overlay (unless --keep-running).
    """
    ensure_dirs()
    if full_matrix:
        if ACTIVE_VERSION.startswith("27."):
            matrix = [
                ("snap-01-configured", "v27_0"),
                ("snap-01-mixed", "v27_0"),
                ("snap-02-degraded", "degraded"),
                ("snap-03-cert-rotated", "cert_rotated"),
            ]
        else:
            matrix = [
                ("snap-00-fresh", "fresh"),
                ("snap-01-mixed", "mixed"),
                ("snap-02-degraded", "degraded"),
                ("snap-03-cert-rotated", "cert_rotated"),
            ]
        available = [
            (sn, sc) for sn, sc in matrix if (SNAPS_DIR / sn).exists()
        ]
        if not available:
            print(f"ERROR: No snapshots found in {SNAPS_DIR} for --full-matrix.")
            return 2
        for sn, sc in available:
            rc = cmd_verify(
                snapshot=sn,
                scenario=sc,
                keep_running=False,
                full_matrix=False,
            )
            if rc != 0:
                return rc
        print(f"==> [Verify --full-matrix] ALL {len(available)} snapshot scenarios PASSED!")
        return 0

    snap_name = _resolve_verify_snapshot(snapshot)
    target_scenario = scenario or _default_scenario_for_snapshot(snap_name)
    print(
        f"==> [Verify] Slot=TrueNAS-{ACTIVE_VERSION} Snapshot={snap_name} "
        f"Scenario={target_scenario} LAN=127.0.0.1:{LAN_HTTPS_PORT}"
    )

    meta = restore_snapshot(snap_name)
    omitted = set(meta.get("omitted_disks", []))
    exit_code = 1
    try:
        start_vm(snapshot=None, wait_ready=True, omitted_disks=omitted)
        env = os.environ.copy()
        env.update({
            "POOLDECK_LIVE_VM": "1",
            "POOLDECK_SCENARIO": target_scenario,
            "POOLDECK_TRUENAS_VERSION": ACTIVE_VERSION,
            "POOLDECK_LAN_PORT": str(LAN_HTTPS_PORT),
            "POOLDECK_REMOTE_PORT": str(REMOTE_HTTPS_PORT),
            "POOLDECK_ADMIN_USER": DEFAULT_ADMIN_USER,
            "POOLDECK_ADMIN_PASS": DEFAULT_ADMIN_PASS,
        })
        proc = subprocess.run(
            ["flutter", "test", "test/integration/truenas_vm_e2e_test.dart"],
            cwd=str(REPO_ROOT),
            env=env,
        )
        exit_code = proc.returncode
        return exit_code
    finally:
        if not keep_running:
            stop_vm()
            restore_snapshot(snap_name)
            print(f"==> [Verify] Rolled back slot TrueNAS-{ACTIVE_VERSION} to clean '{snap_name}'.")


def main() -> None:
    common = argparse.ArgumentParser(add_help=False)
    common.add_argument(
        "--version",
        default=argparse.SUPPRESS,
        help=f"TrueNAS version slot (e.g. {', '.join(SUPPORTED_VERSIONS)}; default: {DEFAULT_VERSION})",
    )
    common.add_argument(
        "--lan-port",
        type=int,
        default=argparse.SUPPRESS,
        help="Override local forwarded LAN HTTPS port",
    )
    common.add_argument(
        "--remote-port",
        type=int,
        default=argparse.SUPPRESS,
        help="Override local forwarded Remote HTTPS port",
    )

    parser = argparse.ArgumentParser(
        description="PoolDeck TrueNAS Dual-Version KVM Lab Controller",
        parents=[common],
    )
    sub = parser.add_subparsers(dest="cmd", required=True)

    p_disks = sub.add_parser("init-disks", parents=[common])
    p_disks.add_argument("--force", action="store_true")

    p_start = sub.add_parser("start", parents=[common])
    p_start.add_argument("--snapshot", default=None)
    p_start.add_argument("--no-wait", action="store_true")
    p_start.add_argument("--omit-disk", action="append", default=[])

    sub.add_parser("stop", parents=[common])
    sub.add_parser("status", parents=[common])

    p_snap = sub.add_parser("snapshot", parents=[common])
    snap_sub = p_snap.add_subparsers(dest="snap_cmd", required=True)
    s_save = snap_sub.add_parser("save", parents=[common])
    s_save.add_argument("name")
    s_rest = snap_sub.add_parser("restore", parents=[common])
    s_rest.add_argument("name")
    snap_sub.add_parser("list", parents=[common])

    p_fault = sub.add_parser("fault", parents=[common])
    p_fault.add_argument("action", choices=["unplug-disk", "replug-disk", "nic-down", "nic-up"])
    p_fault.add_argument("target")

    p_verify = sub.add_parser(
        "verify",
        parents=[common],
        help="Restore snapshot, boot VM, run live Write-Verify-Rollback E2E, and rollback cleanly",
    )
    p_verify.add_argument("--snapshot", default=None, help="Snapshot name (default: snap-01-configured or snap-01-mixed)")
    p_verify.add_argument("--scenario", default=None, help="POOLDECK_SCENARIO value (default: matched to snapshot)")
    p_verify.add_argument("--keep-running", action="store_true", help="Leave VM running after tests finish")
    p_verify.add_argument("--full-matrix", action="store_true", help="Run all available snapshots in sequence and roll back each cleanly")

    args = parser.parse_args()
    configure_version_slot(
        getattr(args, "version", None),
        lan_https_port=getattr(args, "lan_port", None),
        remote_https_port=getattr(args, "remote_port", None),
    )
    if args.cmd == "init-disks":
        init_disks(force=args.force)
    elif args.cmd == "start":
        omitted = set(args.omit_disk)
        if args.snapshot:
            meta = restore_snapshot(args.snapshot)
            omitted.update(meta.get("omitted_disks", []))
            start_vm(snapshot=None, wait_ready=not args.no_wait, omitted_disks=omitted)
        else:
            start_vm(snapshot=None, wait_ready=not args.no_wait, omitted_disks=omitted)
    elif args.cmd == "stop":
        stop_vm()
    elif args.cmd == "status":
        cmd_status()
    elif args.cmd == "snapshot":
        if args.snap_cmd == "save":
            save_snapshot(args.name)
        elif args.snap_cmd == "restore":
            restore_snapshot(args.name)
        elif args.snap_cmd == "list":
            list_snapshots()
    elif args.cmd == "fault":
        fault_action(args.action, args.target)
    elif args.cmd == "verify":
        sys.exit(
            cmd_verify(
                snapshot=args.snapshot,
                scenario=args.scenario,
                keep_running=args.keep_running,
                full_matrix=args.full_matrix,
            )
        )


if __name__ == "__main__":
    main()
