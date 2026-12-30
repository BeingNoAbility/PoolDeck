#!/usr/bin/env bash
# PoolDeck local reproducible release & verification build script.
# Runs all quality gates (analyze, guardrails, full tests, API contracts, mutation audit)
# and packages:
#   - Linux x64 portable tar.gz
#   - Android GitHub-channel split-per-abi Release APKs (arm64-v8a + armeabi-v7a)
#   - Optional Google Play AAB (`--play`, requires isolated android/play-key.properties
#     or POOLDECK_PLAY_KEYSTORE_*; NEVER falls back to the GitHub keystore)
#   - SHA256SUMS.txt
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT_DIR"

BUILD_PLAY=0
VERSION=""
for arg in "$@"; do
  case "$arg" in
    --play) BUILD_PLAY=1 ;;
    *) VERSION="$arg" ;;
  esac
done

PUBSPEC_VER="$(sed -n 's/^version:[[:space:]]*\([0-9.]*\).*/\1/p' pubspec.yaml | head -n 1)"
VERSION="${VERSION:-v${PUBSPEC_VER}}"
OUT_DIR="$ROOT_DIR/dist/$VERSION"
mkdir -p "$OUT_DIR"

echo "==> [1/8] Static Analysis (flutter analyze)"
flutter analyze

echo "==> [2/8] Architecture, Security & Design-System Guardrail Gate (AG-01..AG-26)"
dart run tool/arch_guard/check_architecture.dart

echo "==> [3/8] Full Automated Test Suite (flutter test)"
flutter test

echo "==> [4/8] TrueNAS 25.10.7 & 27.0.0 API Contract & Parameter Schema Gates"
dart run tool/api_contract_test/check_contracts.dart \
  --fixture test/fixtures/truenas_25_10_7_contracts_schema.json
dart run tool/api_contract_test/check_contracts.dart \
  --fixture test/fixtures/truenas_27_0_0_contracts_schema.json

echo "==> [5/8] Sandboxed Security & Domain Mutation Gate (100% real kills)"
dart run tool/mutation_test/run_mutations.dart --jobs 2

echo "==> [6/8] Building Linux x64 Release Bundle"
flutter build linux --release --dart-define=POOLDECK_DIST_CHANNEL=github
tar -C build/linux/x64/release/bundle -czf "$OUT_DIR/pooldeck-${VERSION}-linux-x64.tar.gz" .

echo "==> [7/8] Building Android GitHub Split-Per-ABI Obfuscated Release APKs"
flutter build apk --release --split-per-abi --flavor github \
  --dart-define=POOLDECK_DIST_CHANNEL=github \
  --obfuscate --split-debug-info=build/symbols/android-github
cp build/app/outputs/flutter-apk/app-arm64-v8a-github-release.apk \
  "$OUT_DIR/pooldeck-${VERSION}-android-arm64-v8a.apk"
if [[ -f build/app/outputs/flutter-apk/app-armeabi-v7a-github-release.apk ]]; then
  cp build/app/outputs/flutter-apk/app-armeabi-v7a-github-release.apk \
    "$OUT_DIR/pooldeck-${VERSION}-android-armeabi-v7a.apk"
fi

if [[ "$BUILD_PLAY" -eq 1 ]]; then
  echo "==> [7b/8] Building Google Play Release AAB (isolated Play upload key)"
  flutter build appbundle --release --flavor play \
    --dart-define=POOLDECK_DIST_CHANNEL=play \
    --obfuscate --split-debug-info=build/symbols/android-play
  cp build/app/outputs/bundle/playRelease/app-play-release.aab \
    "$OUT_DIR/pooldeck-${VERSION}-play.aab"
fi

echo "==> [8/8] Generating SHA-256 Checksums"
(
  cd "$OUT_DIR"
  sha256sum pooldeck-"${VERSION}"-linux-* pooldeck-"${VERSION}"-android-* > SHA256SUMS.txt
)

echo "==> Release artifacts ready in $OUT_DIR:"
ls -lh "$OUT_DIR"
cat "$OUT_DIR/SHA256SUMS.txt"
