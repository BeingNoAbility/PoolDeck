#!/usr/bin/env bash
# PoolDeck local reproducible release & verification build script.
# Runs all quality gates (analyze, full tests, API contracts, mutation audit)
# and packages:
#   - Linux x64 portable tar.gz
#   - Android split-per-abi Release APKs (arm64-v8a primary + armeabi-v7a)
#   - SHA256SUMS.txt
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT_DIR"

PUBSPEC_VER="$(sed -n 's/^version:[[:space:]]*\([0-9.]*\).*/\1/p' pubspec.yaml | head -n 1)"
VERSION="${1:-v${PUBSPEC_VER}}"
OUT_DIR="$ROOT_DIR/dist/$VERSION"
mkdir -p "$OUT_DIR"

echo "==> [1/7] Static Analysis (flutter analyze)"
flutter analyze

echo "==> [2/7] Full Automated Test Suite (flutter test)"
flutter test

echo "==> [3/7] TrueNAS 25.10.7 & 27.0.0 API Contract & Parameter Schema Gates"
dart run tool/api_contract_test/check_contracts.dart \
  --fixture test/fixtures/truenas_25_10_7_contracts_schema.json
dart run tool/api_contract_test/check_contracts.dart \
  --fixture test/fixtures/truenas_27_0_0_contracts_schema.json

echo "==> [4/7] Sandboxed Security & Domain Mutation Gate"
dart run tool/mutation_test/run_mutations.dart --jobs 2

echo "==> [5/7] Building Linux x64 Release Bundle"
flutter build linux --release
tar -C build/linux/x64/release/bundle -czf "$OUT_DIR/pooldeck-${VERSION}-linux-x64.tar.gz" .

echo "==> [6/7] Building Android Split-Per-ABI Release APKs (lean arm64-v8a primary)"
flutter build apk --release --split-per-abi
cp build/app/outputs/flutter-apk/app-arm64-v8a-release.apk \
  "$OUT_DIR/pooldeck-${VERSION}-android-arm64-v8a.apk"
if [[ -f build/app/outputs/flutter-apk/app-armeabi-v7a-release.apk ]]; then
  cp build/app/outputs/flutter-apk/app-armeabi-v7a-release.apk \
    "$OUT_DIR/pooldeck-${VERSION}-android-armeabi-v7a.apk"
fi

echo "==> [7/7] Generating SHA-256 Checksums"
(
  cd "$OUT_DIR"
  sha256sum pooldeck-"${VERSION}"-* > SHA256SUMS.txt
)

echo "==> Release artifacts ready in $OUT_DIR:"
ls -lh "$OUT_DIR"
cat "$OUT_DIR/SHA256SUMS.txt"
