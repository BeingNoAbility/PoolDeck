#!/usr/bin/env python3
"""Provisions all 4 reproducible TrueNAS 25.10.7 VM snapshots and exports the
live TrueNAS JSON-RPC 2.0 method schema for PoolDeck's CI contract checker.

Snapshots produced:
  1. snap-00-fresh        - Clean TrueNAS 25.10.7, 0 pools, 10 unused drives
  2. snap-01-mixed        - tank (3x4G RAIDZ1) + pro-vault (2x8G Mirror + 2x4G NVMe SPECIAL)
                            + 3 unused spare drives + [PoolDeck] managed FamilyPhotos SMB
                            + CorpLegacy SMB with explicit NFSv4 DENY ACL
  3. snap-02-degraded     - tank with 1 RAIDZ1 drive physically omitted/unplugged (DEGRADED)
  4. snap-03-cert-rotated - Freshly generated & activated self-signed TLS certificate (TOFU mismatch)
"""

from __future__ import annotations

import argparse
import hashlib
import json
import ssl
import socket
import time
from pathlib import Path
from typing import Any

import labctl


def get_tls_sha256(port: int | None = None) -> str:
    target_port = port if port is not None else labctl.LAN_HTTPS_PORT
    ctx = ssl._create_unverified_context()
    with socket.create_connection(("127.0.0.1", target_port), timeout=10) as raw:
        with ctx.wrap_socket(raw, server_hostname="127.0.0.1") as ssock:
            der = ssock.getpeercert(binary_form=True)
            assert der is not None
            digest = hashlib.sha256(der).hexdigest().upper()
            return ":".join(digest[i:i + 2] for i in range(0, len(digest), 2))


def fetch_unused_disks(client: labctl.TrueNasWssClient) -> list[dict[str, Any]]:
    try:
        details = client.call("disk.details")
        if isinstance(details, dict) and isinstance(details.get("unused"), list):
            return list(details["unused"])
    except Exception:
        pass
    return list(client.call("disk.get_unused"))


def export_live_schema(client: labctl.TrueNasWssClient, version: str) -> None:
    if not version.startswith("TrueNAS-25.10"):
        return
    live_schema_path = labctl.REPO_ROOT / "test" / "fixtures" / "truenas_25_10_live_schema.json"
    print("Exporting live TrueNAS JSON-RPC method schema for CI contract checks...")
    try:
        methods_raw = client.call("core.get_methods", timeout=30.0)
        if isinstance(methods_raw, dict):
            methods = sorted(methods_raw.keys())
        elif isinstance(methods_raw, list):
            methods = sorted(str(m) for m in methods_raw)
        else:
            methods = []
    except Exception as exc:
        print(f"WARN: core.get_methods returned error ({exc}); skipping schema dump.")
        return

    payload = {
        "truenas_version": version,
        "protocol": "jsonrpc-2.0-websocket",
        "endpoint": "/api/current",
        "exported_from_live_vm": True,
        "method_count": len(methods),
        "methods": methods,
    }
    live_schema_path.write_text(json.dumps(payload, indent=2) + "\n")
    print(f"Wrote {len(methods)} live TrueNAS methods to {live_schema_path}")


def provision_all(
    slot_version: str = labctl.DEFAULT_VERSION,
    *,
    skip_degraded: bool = False,
    skip_cert: bool = False,
) -> None:
    labctl.configure_version_slot(slot_version)
    labctl.init_disks(force=False)

    # ------------------------------------------------------------------
    # 1. snap-00-fresh: Clean first-boot state (0 pools, 10 unused drives)
    # ------------------------------------------------------------------
    print(f"\n=== Phase 1: Booting fresh TrueNAS {slot_version} VM for snap-00-fresh ===")
    labctl.start_vm(wait_ready=True)
    with labctl.TrueNasWssClient() as client:
        client.login_password(labctl.DEFAULT_ADMIN_USER, labctl.DEFAULT_ADMIN_PASS)
        version = str(client.call("system.version"))
        disks = fetch_unused_disks(client)
        print(f"Connected to {version}; unused disks detected: {len(disks)}")
        export_live_schema(client, version)
        initial_fp = get_tls_sha256()
        print(f"Initial TLS SHA-256 fingerprint: {initial_fp}")

    labctl.save_snapshot("snap-00-fresh", metadata={"version": version, "tls_sha256": initial_fp})

    # ------------------------------------------------------------------
    # 2. snap-01-mixed: Multi-pool + SPECIAL Vdev + Managed & Protected ACL
    # ------------------------------------------------------------------
    print("\n=== Phase 2: Provisioning mixed topologies & ACLs for snap-01-mixed ===")
    labctl.start_vm(snapshot="snap-00-fresh", wait_ready=True)
    with labctl.TrueNasWssClient(timeout=60.0) as client:
        client.login_password(labctl.DEFAULT_ADMIN_USER, labctl.DEFAULT_ADMIN_PASS)
        unused = fetch_unused_disks(client)
        by_serial = {str(d.get("serial", "")): str(d["name"]) for d in unused}
        print(f"Disk map by serial: {by_serial}")

        hdd4_1 = by_serial["PD-HDD4G-01"]
        hdd4_2 = by_serial["PD-HDD4G-02"]
        hdd4_3 = by_serial["PD-HDD4G-03"]
        hdd8_1 = by_serial["PD-HDD8G-01"]
        hdd8_2 = by_serial["PD-HDD8G-02"]
        nvme_1 = by_serial["PD-NVME-01"]
        nvme_2 = by_serial["PD-NVME-02"]

        # Pool 1: Standard editable 3x4G RAIDZ1
        print(f"Creating pool 'tank' (RAIDZ1: {hdd4_1}, {hdd4_2}, {hdd4_3})...")
        client.call_job("pool.create", [{
            "name": "tank",
            "encryption": False,
            "topology": {
                "data": [{"type": "RAIDZ1", "disks": [hdd4_1, hdd4_2, hdd4_3]}],
            },
        }])

        # Pool 2: Enterprise Mirror + NVMe SPECIAL metadata Vdev (triggers Pool Read-Only Guardrail!)
        print(f"Creating pool 'pro-vault' (MIRROR: {hdd8_1},{hdd8_2} + SPECIAL MIRROR: {nvme_1},{nvme_2})...")
        client.call_job("pool.create", [{
            "name": "pro-vault",
            "encryption": False,
            "topology": {
                "data": [{"type": "MIRROR", "disks": [hdd8_1, hdd8_2]}],
                "special": [{"type": "MIRROR", "disks": [nvme_1, nvme_2]}],
            },
        }])

        # Dataset 1: [PoolDeck]-managed FamilyPhotos SMB share
        print("Creating managed dataset 'tank/photos' + SMB share 'FamilyPhotos'...")
        client.call("pool.dataset.create", [{
            "name": "tank/photos",
            "share_type": "SMB",
            "comments": "[PoolDeck] Family Photos",
        }])
        client.call("sharing.smb.create", [{
            "path": "/mnt/tank/photos",
            "name": "FamilyPhotos",
            "comment": "[PoolDeck] Family Photos",
            "enabled": True,
        }])

        # Dataset 2: Enterprise CorpLegacy with explicit NFSv4 DENY ACE (triggers Dataset Read-Only Guardrail!)
        print("Creating complex ACL dataset 'pro-vault/corp-legacy' + SMB share 'CorpLegacy'...")
        client.call("pool.dataset.create", [{
            "name": "pro-vault/corp-legacy",
            "share_type": "SMB",
            "comments": "Legacy Corporate Share with Custom NFSv4 Rules",
        }])
        client.call("sharing.smb.create", [{
            "path": "/mnt/pro-vault/corp-legacy",
            "name": "CorpLegacy",
            "comment": "Legacy Corporate Share",
            "enabled": True,
        }])
        # Read existing NFSv4 ACL and append an explicit DENY entry for everyone@/nobody
        existing_acl = client.call("filesystem.getacl", ["/mnt/pro-vault/corp-legacy"])
        dacl = list(existing_acl.get("acl", []))
        dacl.append({
            "tag": "USER",
            "id": 65534,
            "type": "DENY",
            "perms": {"BASIC": "READ"},
            "flags": {"BASIC": "INHERIT"},
        })
        client.call_job("filesystem.setacl", [{
            "path": "/mnt/pro-vault/corp-legacy",
            "acltype": "NFS4",
            "dacl": dacl,
        }])

        # Start SMB service cleanly
        try:
            client.call_job("service.control", ["START", "cifs", {"silent": False}])
        except Exception as exc:
            print(f"Note: service.control(START, cifs) returned: {exc}")

        pools = client.call("pool.query")
        print(f"Verified {len(pools)} pools active: {[p['name'] + ':' + p['status'] for p in pools]}")

    labctl.save_snapshot("snap-01-mixed", metadata={"version": version, "tls_sha256": initial_fp})

    # ------------------------------------------------------------------
    # 3. snap-02-degraded: Hot-unplug 1 RAIDZ1 drive -> real DEGRADED pool
    # ------------------------------------------------------------------
    if not skip_degraded:
        print("\n=== Phase 3: Simulating physical disk failure for snap-02-degraded ===")
        labctl.start_vm(snapshot="snap-01-mixed", wait_ready=True)
        labctl.fault_action("unplug-disk", "hdd4g_3")
        with labctl.TrueNasWssClient(timeout=30.0) as client:
            client.login_password(labctl.DEFAULT_ADMIN_USER, labctl.DEFAULT_ADMIN_PASS)
            try:
                pools = client.call("pool.query")
                tank = next(p for p in pools if p["name"] == "tank")
                client.call("pool.scrub", [tank["id"], "START"])
            except Exception as exc:
                print(f"Scrub trigger note: {exc}")

            degraded = False
            for _ in range(30):
                pools = client.call("pool.query")
                tank = next(p for p in pools if p["name"] == "tank")
                if tank.get("status") == "DEGRADED" or not tank.get("healthy", True):
                    degraded = True
                    print(f"Confirmed real pool degradation: tank status={tank.get('status')}, healthy={tank.get('healthy')}")
                    break
                time.sleep(2.0)
            if not degraded:
                print("Note: pool will also boot DEGRADED because hdd4g_3 is omitted in snapshot metadata.")

        labctl.save_snapshot(
            "snap-02-degraded",
            metadata={
                "version": version,
                "tls_sha256": initial_fp,
                "omitted_disks": ["hdd4g_3"],
            },
        )

    # ------------------------------------------------------------------
    # 4. snap-03-cert-rotated: Rotate TLS certificate -> TOFU mismatch test
    # ------------------------------------------------------------------
    if not skip_cert:
        provision_cert_rotated(slot_version=slot_version, version=version, initial_fp=initial_fp)
    print("\nSNAPSHOT PROVISIONING COMPLETED SUCCESSFULLY!")


def provision_cert_rotated(
    slot_version: str = labctl.DEFAULT_VERSION,
    version: str | None = None,
    initial_fp: str | None = None,
) -> None:
    labctl.configure_version_slot(slot_version)
    print(f"\n=== Phase 4: Rotating TrueNAS {slot_version} TLS certificate for snap-03-cert-rotated ===")
    import subprocess
    import tempfile

    meta_path = labctl.SNAPS_DIR / "snap-01-mixed" / "metadata.json"
    if meta_path.exists():
        meta = json.loads(meta_path.read_text())
        version = version or meta.get("version", f"TrueNAS-{slot_version}")
        initial_fp = initial_fp or meta.get("tls_sha256")

    labctl.start_vm(snapshot="snap-01-mixed", wait_ready=True)
    if not initial_fp:
        initial_fp = get_tls_sha256()

    with tempfile.TemporaryDirectory(prefix="pooldeck_rot_") as tmpdir:
        cert_path = Path(tmpdir) / "cert.pem"
        key_path = Path(tmpdir) / "key.pem"
        subprocess.run([
            "openssl", "req", "-x509", "-newkey", "rsa:2048",
            "-keyout", str(key_path), "-out", str(cert_path),
            "-days", "365", "-nodes",
            "-subj", "/CN=truenas-rotated.local/O=PoolDeckLab",
            "-addext", "basicConstraints=critical,CA:FALSE",
            "-addext", "keyUsage=digitalSignature,keyEncipherment",
            "-addext", "extendedKeyUsage=serverAuth",
            "-addext", "subjectAltName=DNS:truenas-rotated.local,IP:127.0.0.1",
        ], check=True, capture_output=True)
        cert_pem = cert_path.read_text()
        key_pem = key_path.read_text()

    with labctl.TrueNasWssClient(timeout=60.0) as client:
        client.login_password(labctl.DEFAULT_ADMIN_USER, labctl.DEFAULT_ADMIN_PASS)
        for existing in client.call("certificate.query"):
            if existing.get("name") == "pooldeck_rotated_cert":
                client.call_job("certificate.delete", [existing["id"]])
        cert_result = client.call_job("certificate.create", [{
            "name": "pooldeck_rotated_cert",
            "create_type": "CERTIFICATE_CREATE_IMPORTED",
            "certificate": cert_pem,
            "privatekey": key_pem,
        }])
        new_cert_id = cert_result["id"] if isinstance(cert_result, dict) else cert_result
        print(f"Imported rotated leaf TLS certificate id={new_cert_id}")
        client.call("system.general.update", [{"ui_certificate": new_cert_id}])
        try:
            client.call("system.general.ui_restart")
        except Exception:
            pass

    time.sleep(6.0)
    labctl.wait_for_truenas_api(timeout=90.0)
    new_fp = get_tls_sha256()
    print(f"Rotated TLS SHA-256 fingerprint: {new_fp} (changed={new_fp != initial_fp})")
    if new_fp == initial_fp:
        raise RuntimeError("TLS certificate fingerprint did not change after rotation!")

    labctl.save_snapshot(
        "snap-03-cert-rotated",
        metadata={
            "version": version,
            "previous_tls_sha256": initial_fp,
            "tls_sha256": new_fp,
        },
    )


if __name__ == "__main__":
    p = argparse.ArgumentParser(description="Provision PoolDeck TrueNAS KVM snapshots")
    p.add_argument("--version", default=labctl.DEFAULT_VERSION)
    p.add_argument("--only-cert", action="store_true")
    p.add_argument("--skip-degraded", action="store_true")
    p.add_argument("--skip-cert", action="store_true")
    args = p.parse_args()
    if args.only_cert:
        provision_cert_rotated(slot_version=args.version)
    else:
        provision_all(
            slot_version=args.version,
            skip_degraded=args.skip_degraded,
            skip_cert=args.skip_cert,
        )
