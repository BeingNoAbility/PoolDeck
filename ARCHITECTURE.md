# PoolDeck Architecture

PoolDeck is a local-first, cross-platform Flutter client (Linux, Windows, macOS, Android) for **TrueNAS 25.10+** (`25.10` / `26.x` / `27.x` / `28.x`). It talks directly to TrueNAS's official JSON-RPC 2.0 WebSocket API (`/api/current`) with zero cloud relay, zero proprietary database on the NAS, and strict machine-enforced architectural boundaries.

---

## 1. Core Architectural Invariants

1. **TrueNAS as Single Source of Truth**: All cluster state (pools, physical disks, datasets, ACLs, shares, apps, VMs, LXC containers, tasks, services, network interfaces, boot environments, alerts) is queried directly from TrueNAS JSON-RPC 2.0 APIs.
2. **Versioned Dialect & Runtime Schema Guard**:
   - `TrueNasAdapterFactory` binds every session to a versioned `TrueNasApiDialect` (`TrueNasDialectV2510` or `TrueNasDialectV270`) and computes `ServerCapabilities` from both `system.version` and live `core.get_methods` introspection.
   - Mutating RPCs whose live parameter schema drifts incompatibly are automatically locked at the transport layer (`TrueNasRpcClient.assertMethodAllowed`) before any frame leaves the client.
3. **Cold Keychain vs. Hot Preferences Separation**:
   - **Cold Security Vault (`SecureVaultService`)** stores exclusively high-sensitivity secrets (API keys, optional hardware-keychain passwords, TOFU SHA-256 certificate pins, Config Vault AES-256 master key, server profiles, biometric lock flag) with **Fail-Closed `VaultReadResult<T>`** semantics (`VaultFound` / `VaultAbsent` / `VaultUnavailable`). Transient OS keychain read errors never overwrite saved profiles, never regenerate AES keys, and never fail-open biometrics.
   - **Hot UI Preferences (`UiPreferencesStore`)** stores non-sensitive UI state (theme mode, locale, Simple/Pro workspace mode, refresh cadence, per-server collapsible card expansion memory) in local JSON storage so UI interaction never hammers the OS keychain.
4. **Hard Root Biometric Gate & Local-First Crypto**:
   - When biometric lock is enabled (or `VaultUnavailable` on a biometric-capable device), `PoolDeckApp` mounts a dedicated lock screen at the root **before** mounting `GoRouter`, onboarding, or any auto-reconnect logic. Zero API keys are read until authentication succeeds.
   - Official TrueNAS configuration archives (`core.download(config.save)`) are encrypted locally with AES-256-GCM + `serverId|backupId` AAD binding (`PDV2` format) and indexed under an HMAC-SHA256-verified manifest.
   - Self-signed TLS certificates use Trust-On-First-Use (TOFU) SHA-256 pinning over `SecurityContext(withTrustedRoots: false)` keyed by `TofuCertVerifier.serverKeyFor(uri)` (full IPv6 & custom-port fidelity via `EndpointAddress`).
5. **Unified Health Truth (`SystemHealthAggregator`)**:
   - A single pure-Dart domain engine fuses ZFS pool topology, active TrueNAS alerts, Layer-1 media-aware native drive telemetry (HDD / SATA SSD / NVMe), and optional Layer-2 **Scrutiny** SMART telemetry.
   - **Orthogonal ZFS Semantics**: Pool capacity rings reflect ZFS state & capacity usage only; per-drive SMART/thermal alerts surface via dedicated drive-health pills and elevate overall system posture without conflating ZFS pool state with SMART status.
   - Physical drives are correlated strictly by serial number when present (never falling back to Linux `/dev/sdX` letters on serial miss) and strip Linux partition suffixes (`nvme3n1p1` -> `nvme3n1`).
6. **Defense-in-Depth Guardrails & Inspectable Dry-Run**:
   - `HostPathSecurityPolicy` normalizes all POSIX paths (`..`, `//`, trailing `/`) before any `/mnt/` or container bind-mount check; `DatasetWritePolicy` enforces protected-dataset boundaries (explicit `DENY` ACEs, POSIX ACLs, locked encrypted datasets, directory-service UIDs, `SPECIAL`/`DEDUP`/`DRAID` vdevs) across every wizard and repository.
   - External app stores stream-decompress inside a bounded byte accumulator (`_BoundedOutputStream`) against forged-header ZIP bombs and block SSRF / scheme-downgrade redirects.
   - Every mutating workflow builds a typed `ExecutionPlan` rendered in `DryRunPreviewDialog` with `jq`-style 2-space indented syntax-highlighted JSON (`JqJsonPreview`).
7. **Zero-Ternary Localization (`LocalizedMessage` + ARB)**:
   - Pure-Dart domain & data layers emit typed `LocalizedMessage` values backed by sealed `L10nKey` enums (`DomainModelL10nKey`, `UseCasePlanL10nKey`, `ConfigAuditL10nKey`).
   - `AppLocalizations` resolves every key exhaustively at the UI boundary via `l10n_message_resolver.dart` using Flutter's standard `app_en.arb` / `app_zh.arb` bundles—zero hardcoded `isZh ?` ternaries and zero raw CJK string literals outside `lib/l10n/` and local demo fixtures.

---

## 2. Layered Module Structure

```text
lib/
├── app.dart                      # Root bootstrap, hard biometric gate & provider wiring
├── data/
│   ├── adapters/                 # TrueNasAdapterV25 (modular part-mixins), dialect factory, capabilities
│   ├── models/                   # Immutable DTOs, EndpointAddress, Scrutiny DTOs
│   ├── repositories/             # NasRepository, SystemOps, DataProtection, SharingAndPool, NetworkAndAuto, Virtualization
│   └── services/
│       ├── apps/                 # ExternalAppStoreService, ScrutinyRestClient, SyncthingRestClient
│       ├── demo/                 # EmbeddedDemoTrueNasServer (in-memory & loopback sandbox, modularized by RPC domain)
│       ├── os_bridge/            # SecureVaultService, UiPreferencesStore, ConfigVaultService, mDNS, SMB mounter, Android SAF
│       └── transport/            # TrueNasRpcClient (maxInFlight semaphore + isolate JSON decode), TofuCertVerifier, EndpointResolver
├── domain/
│   ├── guardrails/               # HostPathSecurityPolicy, DatasetWritePolicy, GuardrailEvaluator
│   ├── models/                   # DashboardSnapshot, ExecutionPlan, LocalizedMessage, API Compatibility contracts
│   └── use_cases/                # SystemHealthAggregator, DiskNativeHealthEvaluator, ComposeAdapterAndLinter,
│                                 # ConfigAuditUseCase, SmartTestScheduleUseCase, Pool/Space/TimeMachine/CuratedApps use cases
├── l10n/                         # Standard ARB bundles (app_en.arb, app_zh.arb) + generated AppLocalizations
└── ui/
    ├── core/                     # PoolDeckSemanticColors (WCAG AA), PoolDeckRadius, navigation registry, shared widgets
    ├── shared_view_models/       # ChangeNotifier ViewModels (only UI sub-package permitted to depend on data/services)
    ├── desktop/                  # DesktopShell (204px sidebar, 56px top bar, Ctrl/⌘+K, shortcuts), Bento dashboard, split panes
    ├── mobile/                   # MobileShell (5-tab NavigationBar, dual-line AppBar, PoolDeckSwipeTabBar, 390px ergonomics)
    └── {accounts,ops,protection,sharing,storage,virtualization}/  # Feature views shared across Desktop & Mobile
```

---

## 3. Permanent CI Guardrails (`tool/arch_guard/check_architecture.dart`)

PoolDeck enforces **10 zero-allowlist, zero-ratchet rules** on every commit and PR in `.github/workflows/ci.yml`:

| Rule | Guarantee |
| :--- | :--- |
| **AG-01** | Every hand-written `.dart` file in `lib/` (excluding `lib/l10n/generated/`) is `<= 800 LOC`. |
| **AG-02** | `lib/ui/**` (outside `lib/ui/shared_view_models/`) never imports `data/services/` or `data/adapters/`. |
| **AG-03** | Zero synchronous `Process.runSync` calls anywhere in `lib/`. |
| **AG-04** | Zero naive `.split(':').first` host extraction (all host parsing uses `EndpointAddress.extractHost`). |
| **AG-05** | Zero `fontSize < 11.0` and zero `Transform.scale(...Switch)` in `lib/ui/`. |
| **AG-06** | Zero raw `Colors.<hue>` literals (outside theme/QR) and zero `BorderRadius.circular(18)` in `lib/ui/`. |
| **AG-07** | Zero silent empty `catch (_) {}` blocks in `os_bridge/`, `transport/`, or `guardrails/`. |
| **AG-08** | `lsblk` shell templates in `lib/domain/` require `-p` (full `/dev/...` paths) and forbid `smartctl ... \|\| true`. |
| **AG-09** | Zero hardcoded `isZh ?` / `isChinese ?` ternaries and zero raw CJK code literals outside `lib/l10n/` & demo fixtures. |
| **AG-10** | Zero UI preference APIs on `SecureVaultService` (strict Cold Vault vs. Hot Preferences separation). |

---

## 4. Verification Pyramid

1. **Static Gates**: `flutter analyze` (0 issues) + `dart run tool/arch_guard/check_architecture.dart` (AG-01..AG-10, 0 violations).
2. **Automated Test Suite (`flutter test`)**: 415+ tests covering Zero-Trust security PoCs, WCAG 2.1 AA contrast math, multi-viewport layout geometry + 6 Linux-pinned golden PNGs, combinatorial UI matrix crawler (`25.10.7` & `27.0.0` × Light/Dark × Simple/Pro × Admin/RO × EN/ZH), heavy-scale virtualization & leak tests, and RPC surface parity.
3. **Dual-Version Official Schema Contracts**: `tool/api_contract_test/check_contracts.dart` verifies every RPC call and parameter shape against official TrueNAS `25.10.7` and `27.0.0` JSON schemas.
4. **Sandboxed Mutation Testing**: `tool/mutation_test/run_mutations.dart` injects 53 curated security & domain defects across 12 modules in isolated sandboxes and requires a **100% kill rate**.
5. **Real-Device & Live KVM E2E**: `tool/vm_lab/labctl.py` drives reproducible snapshot-backed TrueNAS `25.10.7` and `27.0.0` KVM VMs (`verify` & `--full-matrix`), complemented by `integration_test/real_device_smoke_test.dart` on Linux Desktop and Android.
