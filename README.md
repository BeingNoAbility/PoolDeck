# PoolDeck

**PoolDeck** is an open-source (Apache-2.0), 100% local-first, bilingual (English / 中文) native cross-platform control deck for **TrueNAS 25.04+ (Fangtooth / Goldeye / 26.x)**.

## Why PoolDeck?
- **Zero OS modification**: Runs against 100% official vanilla TrueNAS over the versioned JSON-RPC 2.0 WebSocket API (`/api/current`). Click official TrueNAS updates anytime.
- **Zero cloud lock-in**: Connects directly over your LAN (with mDNS discovery + TOFU self-signed TLS pinning) and switches seamlessly to your own encrypted remote endpoint (e.g. Tailscale).
- **Plain-language + Progressive Disclosure**: Everyday storage, health, permissions, and snapshots in clear human language — with an optional **Technical Details / Dry-Run Action Preview** before every write.
- **Read-Only Guardrails**: Existing TrueNAS power users can try PoolDeck safely. Complex native ACLs or exotic pool topologies are automatically protected in read-only mode with a 1-click escape hatch to native TrueNAS WebUI.
- **Independent Mobile & Desktop UI**: Shared domain & protocol core (80%) paired with dedicated thumb-friendly Mobile UI (`lib/ui/mobile/`) and high-density Desktop UI (`lib/ui/desktop/`).

## Feature Highlights (M1–M4 + v0.2–v0.6.1 Public Beta)
- **M1 — Foundation & Guardrails**: mDNS LAN discovery, TOFU X.509 SHA-256 cert pinning, 1-time password auto-minting device-scoped API keys, LAN→Remote auto-failover, V25/V26 adapter factory, Read-Only Guardrails, and transparent Dry-Run Action Preview.
- **M2 — Guided Storage & Family Spaces**: Plain-language ZFS Pool Creation Wizard (with mixed-drive bottleneck math), 4-in-1 Shared Space Wizard (Dataset + NFSv4 Family ACL + SMB + `cifs` + daily snapshots), Family Connection Cards, and Desktop 1-click SMB mounting.
- **M3 — Time Machine & Guided Disk Swap**: Automated ZFS snapshot presets, non-destructive Safe Clone Recovery (+ optional temporary SMB share), strong-warning Rollback, single-snapshot deletion (`pool.snapshot.delete`), faulty drive S/N last-6 identification, capacity safety filter, and 4-step live ZFS Resilver Disk Replacement Wizard.
- **M4 — Zero-Relay Remote & Audited Apps**: 1-click TrueNAS Docker Apps Engine setup (`docker.update`), zero-relay Tailscale Remote Access wizard (redacted auth-key preview + automatic remote endpoint binding), and version-pinned Custom Docker Compose templates.
- **v0.2–v0.5.1 — Trust, Security Hardening & Live-VM Parity**:
  - **Dual Read-Only Inspection & RBAC**: First-screen choice between Read-Only Inspection (zero `api_key.create`, transport-layer write block) and Full Management, plus non-admin `READONLY_ADMIN` API key login and full 2FA (TOTP) login support.
  - **Config Vault (`PDV2` AAD AES-256-GCM) & Home Safety Baseline**: Downloads official TrueNAS `config.save` archives over TOFU-pinned HTTPS, encrypts sensitive backups at rest (`0600` `.tar.pdenc`) with plain-language cross-device decrypt-to-USB export (native Android SAF), paired with a 7-item Home Safety Baseline checklist and declarative audit timeline diffs.
  - **Android & Transport Security**: `android:allowBackup="false"`, cleartext-disabled `network_security_config.xml`, expired self-signed TrueNAS cert TOFU compatibility, optional `FLAG_SECURE` privacy toggle, `SessionPhase` keepalive & auto-reconnect, and live System Pulse telemetry (`reporting.get_data`).
- **v0.6–v0.6.1 — 3-Layer App Center, Live Container Logs, File Browser & Architectural Hardening**:
  - **3-Layer Hybrid App Center**: Combines curated home scenarios (`assets/templates/core_scenarios.json`), TrueNAS's official 570-app Catalog (`catalog.get_app_details` with dynamic multi-mount `Additional Storage`, relevance-ranked search putting exact matches like `jellyfin` #1, 100% pure-local bilingual category icons, upgrade summary, rollback & convert-to-custom), and a universal 4-rule Docker Compose importer with TrueNAS reserved-port & red/yellow security linting plus opt-in `x-casaos` ZIP community store subscriptions (0 default external sources).
  - **Unified Dataset Write Guardrail (`DatasetWritePolicy`)**: 3-layer defense (Domain → shared `PoolDeckStorageMountPicker` → `NasRepository` hard gate) blocking automatic `filesystem.setacl` on protected complex-ACL datasets and all nested subdirectories.
  - **Live Container Logs & Lightweight File Browser**: Real-time `app.container_log_follow` log viewer, plus built-in image/text preview, TOFU HTTPS download, `mkdir`, and ≤50 MB upload with 1-tap bridges to FileBrowser or SMB Family Cards.
  - **Performance & 4-Platform Distribution**: Virtualized lazy Marketplace rendering + bounded image cache, canonical `EndpointAddress` custom-port preservation, Android `--split-per-abi` lean APKs (~22 MB `arm64-v8a`), and automated 4-platform GitHub Releases (**Linux x64 / Windows x64 / macOS / Android**) with `SHA256SUMS.txt`.

## Downloads (Public Beta)

Pre-built binaries for **Linux x64**, **Windows x64**, **macOS**, and **Android (`arm64-v8a` ~22 MB / `armeabi-v7a`)** with `SHA256SUMS.txt` are published automatically on [GitHub Releases](https://github.com/BeingNoAbility/PoolDeck/releases).

## Quick Start

```bash
flutter pub get
flutter gen-l10n
flutter analyze
flutter test
dart run tool/api_contract_test/check_contracts.dart --fixture test/fixtures/truenas_25_10_live_schema.json
flutter run -d linux   # or macos / windows / android / ios
```

Launch the app and click **Try Built-in Demo NAS** to explore PoolDeck immediately against an embedded local TrueNAS 25.10 JSON-RPC 2.0 simulator, or connect directly to your own TrueNAS 25.04+ server/VM.

## License
Apache-2.0 — see [LICENSE](LICENSE). TrueNAS is a registered trademark of iXsystems, Inc.; PoolDeck is an independent open-source client project.
