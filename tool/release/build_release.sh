#!/usr/bin/env bash
# PoolDeck local reproducible release & verification build script.
# Runs all quality gates (analyze, full tests, API contracts) and packages:
#   - Linux x64 portable tar.gz
#   - Android split-per-abi Release APKs (lean arm64-v8a ~22-28 MB primary)
#   - Android universal Release APK (optional compat fallback)
#   - SHA256SUMS.txt
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT_DIR"

VERSION="${1:-v1.2.2}"
OUT_DIR="$ROOT_DIR/dist/$VERSION"
mkdir -p "$OUT_DIR"

echo "==> [1/6] Static Analysis (flutter analyze)"
flutter analyze

echo "==> [2/6] Full Automated Test Suite (flutter test)"
flutter test

echo "==> [3/6] TrueNAS 25.10.7 & 27.0.0 API Contract & Parameter Schema Gates"
dart run tool/api_contract_test/check_contracts.dart \
  --fixture test/fixtures/truenas_25_10_7_contracts_schema.json
dart run tool/api_contract_test/check_contracts.dart \
  --fixture test/fixtures/truenas_27_0_0_contracts_schema.json

echo "==> [4/6] Building Linux x64 Release Bundle"
flutter build linux --release
tar -C build/linux/x64/release/bundle -czf "$OUT_DIR/pooldeck-${VERSION}-linux-x64.tar.gz" .

echo "==> [5/6] Building Android Split-Per-ABI Release APKs (lean arm64-v8a primary)"
flutter build apk --release --split-per-abi
cp build/app/outputs/flutter-apk/app-arm64-v8a-release.apk \
  "$OUT_DIR/pooldeck-${VERSION}-android-arm64-v8a.apk"
if [[ -f build/app/outputs/flutter-apk/app-armeabi-v7a-release.apk ]]; then
  cp build/app/outputs/flutter-apk/app-armeabi-v7a-release.apk \
    "$OUT_DIR/pooldeck-${VERSION}-android-armeabi-v7a.apk"
fi

echo "==> [6/6] Generating SHA-256 Checksums"
(
  cd "$OUT_DIR"
  sha256sum pooldeck-"${VERSION}"-* > SHA256SUMS.txt
)

echo "==> Release artifacts ready in $OUT_DIR:"
ls -lh "$OUT_DIR"
cat "$OUT_DIR/SHA256SUMS.txt"
