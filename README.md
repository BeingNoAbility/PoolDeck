<div align="center">

<img src="assets/branding/pooldeck_logo.svg" alt="PoolDeck Logo" width="108" height="108" />

# PoolDeck

**A calm, local-first desktop & mobile app for TrueNAS 25.10+**

**English** · [简体中文](README.zh-CN.md)

[![License: Apache-2.0](https://img.shields.io/badge/License-Apache--2.0-0284C7.svg)](LICENSE)
[![TrueNAS 25.10+ / 27.x](https://img.shields.io/badge/TrueNAS-25.10%2B%20%2F%2027.x-0D9488.svg)](https://www.truenas.com/)
[![Platforms](https://img.shields.io/badge/Platforms-Linux%20%7C%20Windows%20%7C%20macOS%20%7C%20Android-1E293B.svg)](https://github.com/BeingNoAbility/PoolDeck/releases)
[![CI](https://github.com/BeingNoAbility/PoolDeck/actions/workflows/ci.yml/badge.svg)](https://github.com/BeingNoAbility/PoolDeck/actions/workflows/ci.yml)
[![Sponsor on Ko-fi](https://img.shields.io/badge/Sponsor-Ko--fi-FF5E5B.svg?logo=kofi&logoColor=white)](https://ko-fi.com/beingnoability)
[![Sponsor on Afdian](https://img.shields.io/badge/Sponsor-Afdian-946CE6.svg?logo=githubsponsors&logoColor=white)](https://afdian.com/a/BeingNoAbility)

<br />

<img src="docs/images/en/desktop_overview.png" alt="PoolDeck Desktop Overview" width="100%" />

</div>

---

## Why PoolDeck?

**PoolDeck** is a free, open-source app for **Linux**, **Windows**, **macOS**, and **Android** that connects straight to your TrueNAS server — no cloud account, no relay servers, and no changes to your NAS.

- **Simple when you want calm, Pro when you need power**: Start in a plain-language **Simple Mode** for everyday home NAS tasks, or switch to **Pro Mode** anytime for full ZFS, virtualization, networking, and system controls. Press **`Ctrl/⌘ + K`** on desktop to jump directly to any pool, share, VM, or setting.
- **Built for daily clarity**: See storage health, all physical drives, live CPU/RAM/network pulse, active workloads, and global background jobs & alerts at a glance. High-density collapsible cards remember your open/closed state per server so large setups stay effortless to browse.
- **Safe before anything changes**: Connects in **Management Mode** by default so you can get work done right away — while every write shows a clear preview before running, destructive actions require explicit confirmation, and an optional one-tap **Read-Only Lock** (plus full support for TrueNAS read-only accounts) lets you inspect worry-free.
- **Works anywhere**: Automatic LAN discovery, seamless switching between LAN and your remote VPN/domain (Tailscale, ZeroTier, WireGuard, or DDNS), and smooth swipeable sub-tabs on Android.

---

## Screenshots

<table>
  <tr>
    <td width="50%">
      <img src="docs/images/en/desktop_storage.png" alt="Storage Pools and Drive Bays" width="100%" />
      <p align="center"><sub><b>Storage & Drive Bays</b> — Visual pool rings, drive temperatures & S.M.A.R.T. health</sub></p>
    </td>
    <td width="50%">
      <img src="docs/images/en/desktop_protection.png" alt="3-2-1 Data Protection Hub" width="100%" />
      <p align="center"><sub><b>3-2-1 Backup</b> — Snapshots, Cloud Sync, Restic, ZFS Replication & Rsync</sub></p>
    </td>
  </tr>
  <tr>
    <td width="50%">
      <img src="docs/images/en/desktop_spaces.png" alt="Family Shared Spaces" width="100%" />
      <p align="center"><sub><b>Shared Spaces & Files</b> — Family folders, permissions, version history & file browser</sub></p>
    </td>
    <td width="50%">
      <img src="docs/images/en/desktop_apps.png" alt="Unified App Center" width="100%" />
      <p align="center"><sub><b>App Center</b> — Curated home apps, 570+ Official Catalog, Docker Compose & live logs</sub></p>
    </td>
  </tr>
  <tr>
    <td width="50%">
      <img src="docs/images/en/desktop_virtualization.png" alt="Dedicated Virtualization Workspace" width="100%" />
      <p align="center"><sub><b>Virtualization</b> — KVM virtual machines (web console) & TrueNAS 27.0 LXC containers</sub></p>
    </td>
    <td width="50%">
      <img src="docs/images/en/desktop_system_pro.png" alt="System Operations Hub" width="100%" />
      <p align="center"><sub><b>System Operations</b> — Services, anti-lockout networking, alerts, UPS, 2FA & backups</sub></p>
    </td>
  </tr>
</table>

<p align="center">
  <img src="docs/images/en/desktop_command_palette.png" alt="Global Command Palette" width="80%" />
  <br />
  <sub><b>Global Quick Jump (<code>Ctrl/⌘ + K</code>)</b> — Search live pools, shares, VMs, commands & screens</sub>
</p>

<p align="center">
  <img src="docs/images/en/mobile_showcase.png" alt="PoolDeck Mobile App Showcase" width="100%" />
  <br />
  <sub><b>Android App</b> — 5-tab navigation, swipeable sub-tabs, 2-column drive bays & quick server switcher</sub>
</p>

---

## What You Can Do

| Area | Highlights |
| :--- | :--- |
| **Overview & Live Pulse** | Unified system health banner, all-drive health matrix, active apps/VMs & 3-2-1 summary, live CPU/RAM/network charts, configurable refresh rate, global 60-second anti-lockout network bar, and unified **Activity Center** (Alerts & Background Jobs). |
| **Storage & Drive Health** | Pool creation & lifecycle (import, expand, mirror attach, safe export), visual drive bays with media-aware thermal alerts (HDD / SATA SSD / NVMe), native + optional **Scrutiny** S.M.A.R.T. health, guided disk replacement, Scrub, Auto-TRIM, and scheduled S.M.A.R.T. self-tests. |
| **Shared Spaces & Files** | One-step SMB shared spaces, family member & group permissions, live SMB sessions, **File Version History** (snapshot clone & rollback), lightweight file browser & streaming uploads, NFS, iSCSI/NVMe-oF monitoring, plus TrueNAS 27.0 **WebShare**, **Native S3**, and **TrueSearch**. |
| **3-2-1 Data Protection** | Guided 3-2-1 backup setup covering Periodic Snapshots, Cloud Sync, encrypted Restic backups, ZFS Replication, Rsync tasks, and SSH keys. |
| **Apps & Virtualization** | Curated home setups (Immich, Jellyfin, qBittorrent, Syncthing, Tailscale/ZeroTier, FileBrowser, OpenList), 570+ Official TrueNAS Catalog apps, Docker Compose import with safety checks, live container logs, KVM VMs with web console, and TrueNAS 27.0 LXC containers. |
| **System & Security** | One-click Auto-Care Pack, email/alert & UPS setup, system services, 60-second anti-lockout networking & VM bridge wizard, cron/init scripts, boot environment rollback, 2FA, TLS/ACME certificates, 21-check security audit, and encrypted full-system Config Vault backups. |

---

## Download & Quick Start

Grab the latest release and `SHA256SUMS.txt` from [GitHub Releases](https://github.com/BeingNoAbility/PoolDeck/releases):

| Platform | Package | Notes |
| :--- | :--- | :--- |
| **Linux (x64)** | `pooldeck-*-linux-x64.tar.gz` | Extract and run `./pooldeck` (requires GTK 3 & `libsecret`) |
| **Windows (x64)** | `pooldeck-*-windows-x64.zip` | Extract and run `pooldeck.exe` |
| **macOS (Universal)** | `pooldeck-*-macos-universal.zip` | Move `pooldeck.app` to Applications (Apple Silicon & Intel) |
| **Android (ARM64 / ARMv7)** | `pooldeck-*-android-*.apk` | Choose `arm64-v8a` for modern 64-bit phones, or `armeabi-v7a` for 32-bit |

> **Compatibility**: Built for **TrueNAS 25.10 and newer (25.10 / 26.x / 27.x / 28.x)**. Older releases with `/api/current` can still connect with an upgrade notice while unsupported features stay safely hidden or locked.

### Getting Started in 2 Steps
1. **Try without a NAS**: Tap **Try Built-in Demo NAS** on the welcome screen to explore every feature locally in a safe sandbox.
2. **Connect your TrueNAS**: Pick your server from LAN auto-discovery (or enter its IP/domain & port), confirm the TLS certificate fingerprint on first login, and choose how to store credentials (revocable API key, OS keychain password, or session-only). You sign in ready to manage — and can switch on **Read-Only Lock** anytime from the top bar.

---

## Under the Hood & Build from Source

<details>
<summary><b>Technical Architecture & Security Summary</b></summary>

- **Direct Official Protocol**: Connects solely to TrueNAS's official JSON-RPC 2.0 WebSocket API (`/api/current`) with versioned dialects (`25.10` and `27.0+`) and runtime `core.get_methods` JSON Schema inspection to auto-lock any write RPC with breaking parameter drift.
- **Inspectable Execution**: Pre-flight Dry-Run previews format every underlying JSON-RPC call like `jq` (2-space indentation, WCAG AA light/dark syntax highlighting, full-screen viewer, one-click copy).
- **Local-First Security**: Hard root biometric lock gate, Fail-Closed OS Keychain separation from UI preferences, SHA-256 TOFU TLS certificate pinning, optional Android `FLAG_SECURE`, OS Keychain-backed AES-256-GCM encrypted Config Vault with HMAC index verification, and TrueNAS 27.0 server-side `privilege.become_readonly` support.
- **Verification**: Backed by 415+ automated unit/widget/golden/security-PoC/chaos tests, a 10-rule CI architecture guardrail gate (`AG-01..AG-10`), dual-version TrueNAS schema contract gates (`25.10.7` & `27.0.0`), and a 53-mutant security mutation suite (100% kill rate). See [ARCHITECTURE.md](ARCHITECTURE.md) for full details.

</details>

Requires **Flutter 3.50.1+ (Dart 3.14+)** and **JDK 21** (for Android):

```bash
flutter pub get && flutter gen-l10n
flutter analyze && flutter test
flutter run -d linux                    # or windows / macos
flutter run -d android --flavor github  # or --flavor play
```

Android multi-channel signing & Google Play guidelines live in [docs/RELEASE_SIGNING.md](docs/RELEASE_SIGNING.md). Privacy commitments are documented in [PRIVACY.md](PRIVACY.md).

---

## Support & License

PoolDeck is free and open-source under the **Apache License 2.0** ([LICENSE](LICENSE)). If it makes managing your NAS more enjoyable, you can support ongoing development on [Ko-fi](https://ko-fi.com/beingnoability) or [Afdian](https://afdian.com/a/BeingNoAbility) (also available via the GitHub **Sponsor** button).

<sub>TrueNAS is a registered trademark of iXsystems, Inc. PoolDeck is an independent open-source client project and is not affiliated with or endorsed by iXsystems, Inc.</sub>
