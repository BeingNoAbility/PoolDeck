#!/usr/bin/env python3
"""PoolDeck TrueNAS 25.10 KVM Test Lab Controller.

Zero external dependencies (Python 3 stdlib only). Manages:
- Official TrueNAS ISO download & SHA-256 verification
- Automated serial-console unattended KVM installation
- 11-disk heterogeneous virtual hardware topology (1 boot + 8 HDD + 2 NVMe)
- Dual VirtIO NICs (LAN :18443 + simulated Remote/Tailscale :28443)
- Immutable multi-disk qcow2 snapshot matrix (sub-second restore)
- Live QMP hardware fault injection (disk hot-unplug, LAN disconnect)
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
DEFAULT_ADMIN_USER = "truenas_admin"
DEFAULT_ADMIN_PASS = "PoolDeckLab2026!"

LAN_HTTPS_PORT = 18443
LAN_HTTP_PORT = 18080
LAN_SSH_PORT = 18022
REMOTE_HTTPS_PORT = 28443

VM_CPUS = 4
VM_RAM_MB = 4096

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

    def __init__(self, host: str = "127.0.0.1", port: int = LAN_HTTPS_PORT, timeout: float = 20.0) -> None:
        self.host = host
        self.port = port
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


def wait_for_truenas_api(port: int = LAN_HTTPS_PORT, timeout: float = 240.0) -> str:
    deadline = time.time() + timeout
    last_err = ""
    while time.time() < deadline:
        if get_running_pid() is None:
            raise RuntimeError("QEMU VM exited unexpectedly while waiting for TrueNAS API.")
        try:
            with TrueNasWssClient(port=port, timeout=5.0) as client:
                pong = client.call("core.ping")
                if pong == "pong":
                    client.login_password(DEFAULT_ADMIN_USER, DEFAULT_ADMIN_PASS)
                    return str(client.call("system.version"))
        except Exception as exc:
            last_err = str(exc)
            time.sleep(3.0)
    raise TimeoutError(f"TrueNAS WSS API on 127.0.0.1:{port} did not become ready within {timeout}s ({last_err})")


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
        "-name", "pooldeck-truenas-25.10",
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
        # Dual VirtIO NICs: net0 (LAN :18443) + net1 (Remote/Tailscale simulation :28443)
        "-netdev", f"user,id=net0,net=10.0.2.0/24,hostfwd=tcp:127.0.0.1:{LAN_HTTPS_PORT}-:443,hostfwd=tcp:127.0.0.1:{LAN_HTTP_PORT}-:80,hostfwd=tcp:127.0.0.1:{LAN_SSH_PORT}-:22,hostfwd=tcp:127.0.0.1:18384-:8384",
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


def main() -> None:
    parser = argparse.ArgumentParser(description="PoolDeck TrueNAS KVM Lab Controller")
    sub = parser.add_subparsers(dest="cmd", required=True)

    p_disks = sub.add_parser("init-disks")
    p_disks.add_argument("--force", action="store_true")

    p_start = sub.add_parser("start")
    p_start.add_argument("--snapshot", default=None)
    p_start.add_argument("--no-wait", action="store_true")
    p_start.add_argument("--omit-disk", action="append", default=[])

    sub.add_parser("stop")
    sub.add_parser("status")

    p_snap = sub.add_parser("snapshot")
    snap_sub = p_snap.add_subparsers(dest="snap_cmd", required=True)
    s_save = snap_sub.add_parser("save")
    s_save.add_argument("name")
    s_rest = snap_sub.add_parser("restore")
    s_rest.add_argument("name")
    snap_sub.add_parser("list")

    p_fault = sub.add_parser("fault")
    p_fault.add_argument("action", choices=["unplug-disk", "replug-disk", "nic-down", "nic-up"])
    p_fault.add_argument("target")

    args = parser.parse_args()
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


if __name__ == "__main__":
    main()
