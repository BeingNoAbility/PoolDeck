#!/usr/bin/env python3
"""Automated serial-console installer for TrueNAS SCALE (25.10.x / 27.0.x) in QEMU/KVM.

Extracts `vmlinuz` and `initrd.img` from the official ISO and boots directly
with `console=tty0 console=ttyS0,115200n8`, then drives the official TrueNAS
installer over the serial Unix socket using dynamic prompt matching (zero blind
sleep guessing).
"""

from __future__ import annotations

import argparse
import os
import re
import select
import socket
import subprocess
import sys
import time
from pathlib import Path

import labctl

ANSI_RE = re.compile(rb"\x1b\[[0-9;?]*[ -/]*[@-~]|\x1b\([0-9A-Za-z]|\x1b[=>]|\r")


def clean_ansi(data: bytes) -> str:
    text = ANSI_RE.sub(b"", data).decode("utf-8", errors="ignore")
    return text


def resolve_iso_path(version: str) -> Path:
    candidates = [
        labctl.ISO_DIR / f"TrueNAS-{version}.iso",
        labctl.ISO_DIR / f"TrueNAS-SCALE-{version}.iso",
    ]
    for c in candidates:
        if c.exists():
            return c
    raise FileNotFoundError(
        f"ISO not found for version {version}; checked {[str(c) for c in candidates]}"
    )


def extract_boot_files(iso_path: Path) -> tuple[Path, Path]:
    vmlinuz = labctl.BOOT_EXTRACT_DIR / "vmlinuz"
    initrd = labctl.BOOT_EXTRACT_DIR / "initrd.img"
    if vmlinuz.exists() and initrd.exists():
        return vmlinuz, initrd
    print(f"Extracting vmlinuz and initrd.img from {iso_path.name}...")
    labctl.run_cmd([
        "7z", "e", "-y",
        f"-o{labctl.BOOT_EXTRACT_DIR}",
        str(iso_path),
        "vmlinuz", "initrd.img",
    ])
    if not vmlinuz.exists() or not initrd.exists():
        raise FileNotFoundError("Failed to extract vmlinuz/initrd.img from ISO")
    return vmlinuz, initrd


class SerialDriver:
    def __init__(self, sock_path: Path, log_path: Path) -> None:
        self.sock = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        self.sock.connect(str(sock_path))
        self.sock.setblocking(False)
        self.log = open(log_path, "wb")
        self.raw_buf = bytearray()
        self.clean_buf = ""

    def close(self) -> None:
        try:
            self.sock.close()
        except OSError:
            pass
        self.log.close()

    def pump(self, duration: float = 0.2) -> str:
        end = time.time() + duration
        while time.time() < end:
            r, _, _ = select.select([self.sock], [], [], max(0.02, end - time.time()))
            if not r:
                continue
            chunk = self.sock.recv(8192)
            if not chunk:
                break
            self.log.write(chunk)
            self.log.flush()
            self.raw_buf.extend(chunk)
            self.clean_buf += clean_ansi(chunk)
            # Keep trailing window manageable
            if len(self.clean_buf) > 40000:
                self.clean_buf = self.clean_buf[-20000:]
        return self.clean_buf

    def wait_for(self, patterns: list[str], timeout: float = 180.0) -> str:
        deadline = time.time() + timeout
        while time.time() < deadline:
            text = self.pump(0.25)
            tail = text[-6000:]
            for pat in patterns:
                if re.search(pat, tail, re.IGNORECASE):
                    return pat
        raise TimeoutError(
            f"Timed out waiting for any of {patterns}.\n--- Last 1500 chars of serial output ---\n{self.clean_buf[-1500:]}"
        )

    def send(self, payload: bytes, settle: float = 0.6) -> None:
        self.sock.sendall(payload)
        self.pump(settle)

    def clear_window(self) -> None:
        self.clean_buf = ""


def install_truenas(version: str = labctl.DEFAULT_VERSION, force: bool = False) -> None:
    labctl.configure_version_slot(version)
    labctl.ensure_dirs()
    iso_path = resolve_iso_path(version)

    boot_disk = labctl.DISKS_DIR / "boot.qcow2"
    if boot_disk.exists() and not force:
        print(f"Boot disk already exists at {boot_disk} (use --force to reinstall).")
        return
    if boot_disk.exists():
        boot_disk.unlink()

    vmlinuz, initrd = extract_boot_files(iso_path)
    labctl.run_cmd(["qemu-img", "create", "-f", "qcow2", str(boot_disk), "16G"])
    print(f"Created fresh 16G boot disk at {boot_disk}")

    labctl.QMP_SOCK.unlink(missing_ok=True)
    labctl.SERIAL_SOCK.unlink(missing_ok=True)
    install_log = labctl.LOGS_DIR / "install_serial.log"
    qemu_err = open(labctl.LOGS_DIR / "install_qemu_stderr.log", "wb")

    cmd = [
        "qemu-system-x86_64",
        "-name", f"pooldeck-truenas-{version}-installer",
        "-enable-kvm",
        "-machine", "q35,accel=kvm",
        "-cpu", "host",
        "-smp", str(labctl.VM_CPUS),
        "-m", str(labctl.VM_RAM_MB),
        "-display", "none",
        "-vga", "std",
        "-qmp", f"unix:{labctl.QMP_SOCK},server,nowait",
        "-chardev", f"socket,id=ser0,path={labctl.SERIAL_SOCK},server,nowait",
        "-serial", "chardev:ser0",
        "-kernel", str(vmlinuz),
        "-initrd", str(initrd),
        "-append", "gfxpayload=text nomodeset boot=live toram=filesystem.squashfs console=tty0 console=ttyS0,115200n8",
        "-cdrom", str(iso_path),
        "-drive", f"file={boot_disk},if=none,id=blk_boot,format=qcow2,cache=writeback",
        "-device", "virtio-blk-pci,drive=blk_boot,id=drv_boot,serial=POOLDECK-BOOT-00",
        "-netdev", "user,id=net0",
        "-device", "virtio-net-pci,netdev=net0",
    ]

    print(f"Booting TrueNAS {version} live installer over serial console (ttyS0)...")
    proc = subprocess.Popen(cmd, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=qemu_err)

    # Wait for serial socket to be created
    for _ in range(50):
        if labctl.SERIAL_SOCK.exists():
            break
        time.sleep(0.1)

    driver = SerialDriver(labctl.SERIAL_SOCK, install_log)
    try:
        # 1. Wait for main Console Setup menu
        driver.wait_for([r"Console Setup", r"Install/Upgrade"], timeout=180)
        print("[1/7] Reached Console Setup menu -> selecting '1 Install/Upgrade'")
        driver.clear_window()
        driver.send(b"\r", settle=1.5)

        # 2. Choose destination media (vda is the only disk attached)
        driver.wait_for([r"Choose destination media", r"vda"], timeout=60)
        print("[2/7] Selecting target boot disk vda (16 GiB)")
        driver.clear_window()
        driver.send(b" ", settle=0.8)   # toggle [X] vda
        driver.send(b"\r", settle=1.5)  # OK

        # 3. Erase warning confirmation
        driver.wait_for([r"WARNING", r"Proceed with the installation", r"erased"], timeout=45)
        print("[3/7] Confirming boot disk erase warning -> Yes")
        driver.clear_window()
        driver.send(b"\r", settle=1.5)

        # 4. Authentication method (select truenas_admin)
        matched = driver.wait_for([
            r"Authentication Method",
            r"Administrative user",
            r"truenas_admin",
            r"Enter your .* password",
        ], timeout=45)
        if "password" not in matched.lower():
            print("[4/7] Selecting 'Administrative user (truenas_admin)'")
            driver.clear_window()
            driver.send(b"\r", settle=1.5)
            driver.wait_for([r"password", r"Password"], timeout=45)

        # 5. Enter & confirm admin password
        print("[5/7] Setting truenas_admin password...")
        driver.clear_window()
        driver.send(labctl.DEFAULT_ADMIN_PASS.encode("ascii"), settle=0.5)
        driver.send(b"\t", settle=0.5)  # Move to Confirm Password field
        driver.send(labctl.DEFAULT_ADMIN_PASS.encode("ascii"), settle=0.5)
        driver.send(b"\r", settle=2.0)

        # 6. Handle optional swap / boot mode dialogs until installation finishes
        print(f"[6/7] Installing TrueNAS {version} to boot.qcow2 (this takes ~1-2 min)...")
        deadline = time.time() + 420
        while time.time() < deadline:
            text = driver.pump(1.0)
            tail = text[-4000:]
            if re.search(r"installation on .* succeeded", tail, re.IGNORECASE):
                print("[7/7] Installation succeeded! Shutting down installer cleanly...")
                driver.clear_window()
                driver.send(b"\r", settle=2.0)
                break
            if re.search(r"Create swap", tail, re.IGNORECASE):
                print("      Prompted for swap -> accepting default (Enter)")
                driver.clear_window()
                driver.send(b"\r", settle=1.5)
            elif re.search(r"Boot via UEFI|legacy BIOS|Legacy Boot", tail, re.IGNORECASE):
                print("      Prompted for boot mode -> confirming default (Enter)")
                driver.clear_window()
                driver.send(b"\r", settle=1.5)
            elif re.search(r"legacy BIOS.*continue|EFI.*not detected", tail, re.IGNORECASE):
                print("      Confirming BIOS boot dialog (Enter)")
                driver.clear_window()
                driver.send(b"\r", settle=1.5)
            elif re.search(r"Passwords do not match", tail, re.IGNORECASE):
                raise RuntimeError("Installer reported password mismatch — check install_serial.log")
            elif proc.poll() is not None:
                raise RuntimeError(f"Installer QEMU exited unexpectedly (rc={proc.returncode})")
        else:
            raise TimeoutError(
                f"Installation timed out.\n--- Tail of serial log ---\n{driver.clean_buf[-1500:]}"
            )

        # Return to Console Setup menu and pick option 4 (Shutdown System)
        try:
            driver.wait_for([r"Shutdown System", r"Console Setup"], timeout=20)
            driver.send(b"\x1b[B\x1b[B\x1b[B", settle=0.5)  # down x3 -> Shutdown
            driver.send(b"\r", settle=1.5)
        except Exception:
            pass

        # Wait for clean halt or force powerdown via QMP
        for _ in range(30):
            if proc.poll() is not None:
                break
            time.sleep(1.0)
        if proc.poll() is None:
            try:
                with labctl.QmpClient(labctl.QMP_SOCK, timeout=5.0) as qmp:
                    qmp.execute("system_powerdown")
            except Exception:
                proc.terminate()
            proc.wait(timeout=30)

        print(f"TrueNAS {version} installed cleanly to {boot_disk}!")
    finally:
        driver.close()
        qemu_err.close()
        if proc.poll() is None:
            proc.kill()
            proc.wait()
        labctl.QMP_SOCK.unlink(missing_ok=True)
        labctl.SERIAL_SOCK.unlink(missing_ok=True)


if __name__ == "__main__":
    p = argparse.ArgumentParser(description="Automated TrueNAS KVM installer")
    p.add_argument("--version", default=labctl.DEFAULT_VERSION)
    p.add_argument("--force", action="store_true")
    args = p.parse_args()
    install_truenas(version=args.version, force=args.force)
