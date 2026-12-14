<div align="center">

<img src="assets/branding/pooldeck_logo.svg" alt="PoolDeck Logo" width="112" height="112" />

# PoolDeck

**A calm, local-first, plain-language control deck for TrueNAS 25.10+ (25.10 / 26.x / 27.x / 28.x)**

**English** · [简体中文](README.zh-CN.md)

[![License: Apache-2.0](https://img.shields.io/badge/License-Apache--2.0-0284C7.svg)](LICENSE)
[![TrueNAS 25.10+ / 27.x](https://img.shields.io/badge/TrueNAS-25.10%2B%20%2F%2026.x--28.x-0D9488.svg)](https://www.truenas.com/)
[![Platforms](https://img.shields.io/badge/Platforms-Linux%20%7C%20Windows%20%7C%20macOS%20%7C%20Android-1E293B.svg)](https://github.com/BeingNoAbility/PoolDeck/releases)
[![CI](https://github.com/BeingNoAbility/PoolDeck/actions/workflows/ci.yml/badge.svg)](https://github.com/BeingNoAbility/PoolDeck/actions/workflows/ci.yml)
[![Sponsor](https://img.shields.io/badge/Sponsor-Afdian-946CE6.svg?logo=githubsponsors&logoColor=white)](https://afdian.com/a/BeingNoAbility)

<br />

<img src="docs/images/en/desktop_overview.png" alt="PoolDeck Desktop Overview" width="100%" />

</div>

---

## What Is PoolDeck?

**PoolDeck** is an open-source, local-first desktop and mobile client for **TrueNAS** (Linux, Windows, macOS, and Android). It brings a clear, everyday control surface — visual drive bays, live System Pulse, family shared spaces, Time Machine snapshots, 3-2-1 backup, curated apps, KVM VMs, LXC containers, and system operations — directly over TrueNAS's official JSON-RPC 2.0 WebSocket API (`/api/current`).

### Highlights

- **Official API & Adaptive Version Guard**: Connects directly to `/api/current` using versioned protocol dialects (`TrueNAS 25.10` and `27.0+`). On connect, PoolDeck inspects the server's live `core.get_methods` JSON Schema locally: features unavailable on the connected TrueNAS release are automatically hidden, and any write RPC with an incompatible schema is greyed out, locked on the client, and paired with a direct link to the native TrueNAS WebUI.
- **Simple / Pro Dual-Mode Workspace**: Starts in a focused **Simple Mode**, while **Smart Presence** automatically surfaces active VMs, LXC containers, NFS shares, or replication tasks with live counts so existing setups stay immediately visible. Press **`Ctrl/⌘ + K`** anytime to jump to any screen or switch to **Pro Mode** in one click.
- **Safe Operational Defaults**: Defaults to **Read-Only Mode** on initial sign-in (with native `READONLY_ADMIN` and server-side read-only session support), lets you choose credential storage explicitly (revocable Device API Key, OS Keychain password, or session-only), protects complex ZFS ACLs automatically, and shows an explicit **Dry-Run** action preview before every write.
- **Local-First Security**: mDNS LAN discovery, TOFU SHA-256 TLS certificate pinning, automatic LAN ↔ remote endpoint failover (Tailscale, ZeroTier, WireGuard, DDNS, custom ports), biometric app lock, AES-256-GCM encrypted Config Vault with HMAC index verification, and an in-memory Demo NAS sandbox.

---

## Screenshots

### Visual Storage, Drive Bays & 3-2-1 Data Protection
Monitor ZFS pool health, expandable color-coded drive bays (`Data`, `Special`, `L2ARC`, `SLOG`, `Spare`), 24-hour thermal telemetry, native + optional Scrutiny S.M.A.R.T. health fusion, scheduled Scrub / Auto-TRIM / S.M.A.R.T. self-tests, and all five backup engines (Periodic Snapshots, Cloud Sync, Encrypted Restic, ZFS Replication, Rsync).

<table>
  <tr>
    <td width="50%">
      <img src="docs/images/en/desktop_storage.png" alt="Storage Pools and Drive Bays" width="100%" />
      <p align="center"><sub>Storage Pools, Expanded Drive Bays & Read-Only Guardrail</sub></p>
    </td>
    <td width="50%">
      <img src="docs/images/en/desktop_protection.png" alt="3-2-1 Data Protection Hub" width="100%" />
      <p align="center"><sub>3-2-1 Data Protection Hub & Backup Engines</sub></p>
    </td>
  </tr>
</table>

### Family Shared Spaces & Unified App Center
Create isolated SMB spaces with family permissions, Time Machine snapshots, 1-click SMB mounting, live SMB session inspection, WebShare, Native S3, TrueSearch, and a lightweight file browser — alongside Curated Home Apps, the 570+ Official TrueNAS Catalog, a security-linted Docker Compose importer, live container logs, KVM VMs, and LXC containers.

<table>
  <tr>
    <td width="50%">
      <img src="docs/images/en/desktop_spaces.png" alt="Family Shared Spaces" width="100%" />
      <p align="center"><sub>Family Shared Spaces, Permissions & Time Machine</sub></p>
    </td>
    <td width="50%">
      <img src="docs/images/en/desktop_apps.png" alt="Unified App Center" width="100%" />
      <p align="center"><sub>Curated Scenarios, Official Catalog, Compose & Virtualization</sub></p>
    </td>
  </tr>
</table>

### Pro Operations Hub & Global `Ctrl/⌘ + K` Command Palette
Manage alerts, SMTP/UPS/SSH/SMB/NFS/FTP services, 60-second anti-lockout networking (with 1-click VM Bridge `br0`), Cron & Init/Shutdown scripts, Boot Environments, 2FA, TLS/ACME certificates, and 21 in-app Security Audit checks.

<table>
  <tr>
    <td width="50%">
      <img src="docs/images/en/desktop_system_pro.png" alt="Pro Mode System Operations" width="100%" />
      <p align="center"><sub>Pro Mode System Ops & 60s Anti-Lockout Network Console</sub></p>
    </td>
    <td width="50%">
      <img src="docs/images/en/desktop_command_palette.png" alt="Global Command Palette" width="100%" />
      <p align="center"><sub>Global Ctrl/⌘ + K Command Palette</sub></p>
    </td>
  </tr>
</table>

### Native Mobile Experience (Android)
Thumb-friendly 4-tab layout with instant server switching, live status & alerts, shared spaces, file browser, App Center, and native Android SAF streaming uploads & backups.

<p align="center">
  <img src="docs/images/en/mobile_showcase.png" alt="PoolDeck Mobile App Showcase" width="100%" />
</p>

---

## Feature Overview

| Area | Capabilities |
| :--- | :--- |
| **Storage & Drive Health** | Animated pool gauges, expandable drive bays with 24h thermal telemetry & `disk.update` settings, layered native + optional **Scrutiny S.M.A.R.T.** health inspection, guided Pool Wizard & 4-step Serial-Number Disk Replacement, Scrub schedules, SSD Auto-TRIM, Pool Lifecycle (Import / Expand / Attach Mirror / ZFS Upgrade / Safe Export), and **Scheduled S.M.A.R.T. Self-Tests** (Short / Long / Conveyance via official `cronjob.*` + serial-pinned `smartctl`). |
| **Live System Pulse** | Real-time CPU sparkline, 3-segment Memory breakdown (Services / ZFS ARC / Free), and active NIC RX/TX throughput via incremental 2-minute `reporting.get_data` polling with 5 configurable refresh presets and automatic background pause. |
| **3-2-1 Data Protection** | Unified 3-2-1 posture dashboard, guided backup wizard, Periodic Snapshots, Cloud Sync (with inline credential creation & verification), Encrypted Restic Cloud Backup, ZFS Replication (local & SSH), Rsync Tasks, and SSH Keychain (Ed25519 generation & host-key scan). |
| **Spaces, Sharing & Accounts** | 4-in-1 SMB Shared Space Wizard, SMB Share & Share-ACL editor, live **SMB sessions & open file locks** (`smb.status`), **WebShare**, **Native S3** buckets & access keys, **TrueSearch** file search, All-Datasets parent-child tree with inline property editor & encrypted dataset unlock/lock, Time Machine snapshots (safe clone & rollback), lightweight File Browser (preview, TOFU HTTPS download, 64 KB streaming upload), NFS CRUD, iSCSI/NVMe-oF read-only monitor, and local Users & Groups (with SSH public key & custom GID). |
| **Apps & Virtualization** | Curated Home Scenarios (Immich, Jellyfin, Tailscale/ZeroTier, qBittorrent, Syncthing, FileBrowser, OpenList), 570+ Official TrueNAS Catalog with multi-mount storage, GPU toggles & sequential bulk upgrades, security-linted Docker Compose importer + opt-in community stores, live container logs (`app.container_log_follow`), **KVM Virtual Machines** (presets, noVNC/SPICE console, hardware devices, clone, safe delete), and **LXC System Containers**. |
| **System Operations** | One-Click **Recommended Care Pack** (timezone/NTP/HTTPS + monthly Scrub + Auto-TRIM + SMART in one Dry-Run), unified SMTP/Alerts & USB **UPS** protection, System Services console (`service.control`, SSH key guard, SMB/NFS/FTP), **60s Anti-Lockout Network Console** & `br0` VM Bridge Wizard, Cron & Init/Shutdown scripts, OS Boot Environments, locally verified 2FA (RFC 6238), TLS Certificates & ACME DNS-01 authenticators, and API Keys manager. |
| **Security & Config Vault** | TOFU SHA-256 certificate pinning, biometric app lock with strict focus/semantics isolation, OS Keychain-backed **AES-256-GCM (`PDV2`) Config Vault** with HMAC-verified index & official `config.upload` full-system restore, and **21-Check Security Audit** with in-app guided remediation. |

---

## Download & Installation

Pre-built binaries and `SHA256SUMS.txt` are published on [GitHub Releases](https://github.com/BeingNoAbility/PoolDeck/releases):

| Platform | Package | Notes |
| :--- | :--- | :--- |
| **Linux (x64)** | `pooldeck-*-linux-x64.tar.gz` | Extract and run `./pooldeck` (requires GTK 3 & `libsecret`) |
| **Windows (x64)** | `pooldeck-*-windows-x64.zip` | Extract and run `pooldeck.exe` |
| **macOS** | `pooldeck-*-macos-*.zip` | Extract `pooldeck.app` to Applications |
| **Android (ARM64)** | `pooldeck-*-android-arm64-v8a.apk` | Recommended for 64-bit Android devices (R8-optimized, ~24 MB) |
| **Android (ARMv7)** | `pooldeck-*-android-armeabi-v7a.apk` | For 32-bit ARM Android devices (~22 MB) |

> **System Requirements**: Recommended for **TrueNAS 25.10 or newer (25.10 / 26.x / 27.x / 28.x)** via `/api/current`. Older releases that expose `/api/current` can still connect with a version notice, while unsupported features are automatically hidden or locked; upgrading to TrueNAS 25.10+ is recommended.

---

## Quick Start

1. **Try Without Hardware**: Launch PoolDeck and click **Try Built-in Demo NAS** to explore every screen, guardrail, App Center, and Time Machine against a local in-memory TrueNAS simulator.
2. **Connect Your TrueNAS**:
   - Pick your server from LAN mDNS auto-discovery or enter its LAN IP/hostname (custom ports such as `192.168.1.50:8443` and optional remote VPN/DDNS endpoints are supported).
   - Verify and pin the SHA-256 TLS certificate fingerprint on first connect (TOFU).
   - Start in **Read-Only Mode**, or switch to **Full Management Mode** whenever you are ready to make changes.

---

## Build from Source

Requires **Flutter 3.50.1+ (Dart 3.14+)** and **JDK 21** (for Android builds).

```bash
flutter pub get
flutter gen-l10n
flutter analyze
flutter test
dart run tool/api_contract_test/check_contracts.dart --fixture test/fixtures/truenas_25_10_7_contracts_schema.json
dart run tool/api_contract_test/check_contracts.dart --fixture test/fixtures/truenas_27_0_0_contracts_schema.json

# Run locally
flutter run -d linux   # or windows / macos / android
```

For production Android release signing configuration, see [docs/RELEASE_SIGNING.md](docs/RELEASE_SIGNING.md).

---

## Support the Project

PoolDeck is free and open-source under the Apache-2.0 license. If PoolDeck saves you time managing your TrueNAS server, you can support ongoing development on [Afdian](https://afdian.com/a/BeingNoAbility) or via the GitHub **Sponsor** button.

---

## License & Disclaimer

Licensed under the **Apache License 2.0** — see [LICENSE](LICENSE).

TrueNAS is a registered trademark of iXsystems, Inc. PoolDeck is an independent open-source client project and is not affiliated with or endorsed by iXsystems, Inc.
