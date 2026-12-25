# PoolDeck Android Multi-Channel Signing & Google Play Guide

PoolDeck enforces **strict per-channel production signing** in `android/app/build.gradle.kts`. Signing public builds with ephemeral debug keystores breaks in-place upgrades (`INSTALL_FAILED_UPDATE_INCOMPATIBLE`), and cross-signing Google Play builds with the GitHub release key risks irreversible store key mismatches.

---

## 1. Android Application IDs & Build Variants

All platforms use the unified base identifier **`io.github.beingnoability.pooldeck`**. On Android, `productFlavors` (`channel`) and `buildTypes` allow Google Play Release, GitHub Release, and local Debug builds to coexist on the same device with isolated storage and Android Keystore entries:

| Variant | Application ID | Launcher Label | Signing Key Source | Distribution |
|---|---|---|---|---|
| `playRelease` | `io.github.beingnoability.pooldeck` | `PoolDeck` | `POOLDECK_PLAY_KEYSTORE_*` or `android/play-key.properties` | `.aab` → Google Play Store (Actions Artifact only) |
| `githubRelease` | `io.github.beingnoability.pooldeck.github` | `PoolDeck` | `POOLDECK_KEYSTORE_*` or `android/key.properties` | split `.apk` → GitHub Releases |
| `playDebug` | `io.github.beingnoability.pooldeck.debug` | `PoolDeck Dev` | Android debug keystore | Local development & live QA |
| `githubDebug` | `io.github.beingnoability.pooldeck.github.debug` | `PoolDeck Dev` | Android debug keystore | Local development & live QA |

> **Zero Cross-Fallback Guarantee:** `playRelease` **never** falls back to `ANDROID_KEYSTORE_*` / `android/key.properties`, and `githubRelease` **never** falls back to `PLAY_UPLOAD_KEYSTORE_*` / `android/play-key.properties`. Any missing or partial configuration fails fast with `GradleException`.

---

## 2. Generate Production Keystores (Offline)

- **GitHub Direct-Install Release Key (`pooldeck-release.jks`)** — signs GitHub split APKs directly:
  ```bash
  keytool -genkeypair -v \
    -keystore pooldeck-release.jks \
    -keyalg RSA -keysize 4096 -validity 10000 \
    -alias pooldeck
  ```
- **Google Play Upload Key** — used to sign `.aab` uploads for Google Play App Signing (multiple apps under the same Google Play Developer account may safely share a single 4096-bit RSA Play Upload Key, because Google Play generates a distinct App Signing Key per app):
  ```bash
  keytool -genkeypair -v \
    -keystore pooldeck-play-upload.jks \
    -keyalg RSA -keysize 4096 -validity 10000 \
    -alias play-upload
  ```

Store all `.jks` files securely in an offline vault. **Never commit `.jks`, `.keystore`, `android/key.properties`, or `android/play-key.properties` to Git.**

---

## 3. GitHub Actions Repository Secrets

Base64-encode each keystore:

```bash
base64 -w 0 /path/to/keystore.jks
```

Configure under **Settings → Secrets and variables → Actions**:

### GitHub Release APK Secrets (Required for `package_android_github`)

| Secret Name | Value |
|---|---|
| `ANDROID_KEYSTORE_BASE64` | Base64 of GitHub release `.jks` |
| `ANDROID_KEYSTORE_PASSWORD` | Keystore password |
| `ANDROID_KEY_ALIAS` | Key alias (e.g. `pooldeck`) |
| `ANDROID_KEY_PASSWORD` | Key password |

### Google Play AAB Secrets (Reserved for `package_android_play`, Zero Fallback)

| Secret Name | Value |
|---|---|
| `PLAY_UPLOAD_KEYSTORE_BASE64` | Base64 of Play Upload Key `.jks` |
| `PLAY_UPLOAD_KEYSTORE_PASSWORD` | Keystore password |
| `PLAY_UPLOAD_KEY_ALIAS` | Key alias |
| `PLAY_UPLOAD_KEY_PASSWORD` | Key password |

Behavior in `.github/workflows/release.yml`:
- **0 / 4 Play secrets set:** `package_android_play` skips cleanly with an explicit notice (unless manually triggered via `workflow_dispatch` with `require_play_aab=true`, which fails fast). GitHub 4-platform releases proceed normally.
- **1–3 / 4 Play secrets set (partial):** fails fast (`exit 1`) to prevent silent misconfiguration.
- **4 / 4 Play secrets set:** builds `app-play-release.aab` with `--obfuscate --split-debug-info` + native `SYMBOL_TABLE`, verifies the signature via `jarsigner` (rejecting `CN=Android Debug`), verifies 16 KB ELF alignment across all `arm64-v8a` / `x86_64` `.so` libraries, and archives `play-store-aab` and `play-store-symbols` (including R8 `mapping.txt`) strictly as Actions Artifacts (never published to public GitHub Release downloads).

---

## 4. Local Development & Builds

Because Android defines `play` and `github` product flavors, pass `--flavor` to Android Flutter commands:

```bash
# Local debug run on a connected Android device (coexists as "PoolDeck Dev")
flutter run -d android --flavor github
flutter run -d android --flavor play

# Local production release builds (gitignored android/key.properties & android/play-key.properties)
flutter build apk --release --split-per-abi --flavor github --obfuscate --split-debug-info=build/symbols/android-github
flutter build appbundle --release --flavor play --obfuscate --split-debug-info=build/symbols/android-play

# Non-production local/CI verification without production keystores
ALLOW_DEBUG_RELEASE_SIGNING=true flutter build apk --release --split-per-abi --flavor github
ALLOW_DEBUG_RELEASE_SIGNING=true flutter build appbundle --release --flavor play
```

Gitignored local properties format (`android/key.properties` for GitHub, `android/play-key.properties` for Play):

```properties
storeFile=/absolute/path/to/keystore.jks
storePassword=...
keyAlias=...
keyPassword=...
```

---

## 5. Google Play Console Submission Checklist

- **App Access (Reviewer Guide):** Instruct Play reviewers to tap **Try Built-in Demo NAS** on the first-launch screen to test all features offline without needing a real TrueNAS server.
- **App Review Notes (Remote Docker Compose Clarification):** Clarify that the App Marketplace and custom Docker Compose import only configure Docker containers remotely on the user's own TrueNAS server; the Android app never downloads, installs, or executes external code/APKs locally.
- **Privacy Policy & Data Safety:** Submit `https://github.com/BeingNoAbility/PoolDeck/blob/main/PRIVACY.md` in Play Console (also accessible inside the app under **Settings → Privacy Policy**), and declare zero data collection / zero sharing in the Data Safety form.
- **Naming & Branding:** Publish under the title **`PoolDeck`** (subtitle e.g. `Control Deck for TrueNAS`) and note that it is an independent open-source client unaffiliated with iXsystems.
- **Version Code Monotonicity:** Always upload Play `.aab` bundles built by CI (`--build-number="${{ github.run_number }}"`) or strictly increasing `versionCode` values so Play Console never rejects a build for a lower `versionCode`.
- **Large-Screen Assets:** Include tablet/landscape screenshots showcasing PoolDeck's `>= 900dp` sidebar workspace for improved Play Store presentation on tablets and foldables.
