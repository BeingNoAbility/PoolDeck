# PoolDeck Architecture

## Core Principles
1. **TrueNAS as Single Source of Truth**: PoolDeck stores no proprietary state database on the NAS. Live state is derived from TrueNAS JSON-RPC 2.0 APIs, keeping Desktop and Mobile clients naturally synchronized.
2. **Versioned Adapter Isolation**: Targets TrueNAS 25.04+ exclusively (`wss://<host>/api/current`). `TrueNasAdapterFactory` routes sessions to `TrueNasAdapterV25` or `TrueNasAdapterV26` based on `system.version` with per-capability graceful degradation.
3. **TOFU Self-Signed TLS Pinning**: Pure `dart:io` `HttpClient` + `WebSocket.connect` validates X.509 SHA-256 certificate fingerprints directly, avoiding WebView TLS restrictions and preventing MITM drift.
4. **Safety Guardrails & Dry-Run Execution Plans**:
   - Resources tagged `[PoolDeck]` or matching simplified standard templates are editable.
   - Complex native ACLs, AD/LDAP entries, or exotic Vdev topologies (`SPECIAL`, `DEDUP`, `DRAID`) are automatically placed under Read-Only Protection with a direct link to the native TrueNAS WebUI.
   - Every mutating workflow builds an inspectable `ExecutionPlan` of `ExecutionStep`s before execution.
5. **Dual Presentation Architecture**:
   - `lib/data/` + `lib/domain/` + `lib/ui/shared_view_models/`: 80% shared cross-platform logic.
   - `lib/ui/mobile/`: Dedicated mobile ergonomics (4-tab bottom bar, cards, bottom sheets).
   - `lib/ui/desktop/`: Dedicated desktop ergonomics (collapsible sidebar, Bento dashboard, drive grids, 1-click SMB mount).

## Milestones
- **M1 (Current)**: Scaffolding, EN/ZH i18n, WSS JSON-RPC 2.0 transport, TOFU TLS, LAN/Remote failover, mDNS, Secure Vault, V25/V26 adapters, Guardrail evaluator, Dry-Run preview, Fake TrueNAS server, independent Mobile & Desktop onboarding + health overview, CI contract check.
- **M2**: Guided Pool Creation wizard, 4-in-1 Shared Space wizard (Dataset + Family ACL Matrix + SMB + 1-click Desktop SMB mount).
- **M3**: Snapshot Time Machine & safe clone recovery, faulty drive identification & 4-step disk replacement wizard.
- **M4**: Tailscale 1-click remote setup, audited Custom Docker Compose orchestration (Immich, Jellyfin, FileBrowser), Family Connection Cards.
