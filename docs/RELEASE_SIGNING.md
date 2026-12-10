# PoolDeck Android Release Signing Guide

PoolDeck enforces **production signing** for all Android Release builds (`android/app/build.gradle.kts`). Signing public releases with ephemeral CI debug keystores breaks in-place upgrades (`INSTALL_FAILED_UPDATE_INCOMPATIBLE`) and forces users to uninstall, which permanently wipes Android Keystore credentials, TOFU certificate pins, and ConfigVault backup master keys.

## 1. Generate a Production Upload Keystore (Once, Offline)

```bash
keytool -genkeypair -v \
  -keystore pooldeck-release.jks \
  -keyalg RSA -keysize 4096 -validity 10000 \
  -alias pooldeck
```

Store `pooldeck-release.jks` securely in an offline password manager/vault. **Never commit `.jks`, `.keystore`, or `android/key.properties` to Git.**

## 2. Configure GitHub Actions Repository Secrets

Base64-encode the keystore:

```bash
base64 -w 0 pooldeck-release.jks
```

Add the following 4 secrets under **Settings → Secrets and variables → Actions**:

| Secret Name | Value |
|---|---|
| `ANDROID_KEYSTORE_BASE64` | Base64 output from above |
| `ANDROID_KEYSTORE_PASSWORD` | Keystore password |
| `ANDROID_KEY_ALIAS` | Key alias (e.g. `pooldeck`) |
| `ANDROID_KEY_PASSWORD` | Key password |

The tag release workflow (`.github/workflows/release.yml`) decodes the keystore into a temporary runner file, builds with R8 shrinking + `--obfuscate --split-debug-info`, verifies via `apksigner` that the signer is NOT `CN=Android Debug`, and publishes split APKs alongside `SHA256SUMS.txt`.

## 3. Local Release Builds

Create `android/key.properties` (gitignored):

```properties
storeFile=/absolute/path/to/pooldeck-release.jks
storePassword=...
keyAlias=pooldeck
keyPassword=...
```

For **non-production** local or PR verification of R8/obfuscated APK compilation without a production keystore, pass:

```bash
ALLOW_DEBUG_RELEASE_SIGNING=true flutter build apk --release --split-per-abi
```
