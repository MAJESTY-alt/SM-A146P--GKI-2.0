#!/usr/bin/env bash
set -euo pipefail

SOURCE="${1:?Usage: $0 <source> <version> <tag> <build-log>}"
VERSION="${2:?Missing expected numeric manager version}"
TAG="${3:?Missing selected manager release tag}"
BUILD_LOG="${4:?Missing kernel build log}"

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "$ROOT/scripts/finasu_manager_identity.sh"

die() {
    printf 'ERROR: FinaSU manager APK verification: %s\n' "$*" >&2
    exit 1
}

[[ "$VERSION" =~ ^[0-9]+$ ]] || die "invalid numeric manager version: $VERSION"
[[ "$TAG" =~ ^v?[A-Za-z0-9._+-]+$ ]] || die "invalid release tag: $TAG"
[[ "$(git -C "$SOURCE" rev-parse "$TAG^{commit}")" == \
   "$(git -C "$SOURCE" rev-parse HEAD)" ]] ||
    die "selected source commit is not the selected release tag $TAG"

APK_NAME="FinaSU_${TAG}_${VERSION}-release.apk"
APK_URL="https://github.com/LyraVoid/FinaSU/releases/download/${TAG}/${APK_NAME}"
TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT
APK="$TMP_DIR/$APK_NAME"
curl -fL --retry 5 --retry-delay 5 "$APK_URL" -o "$APK"

SOURCE_PACKAGE="$(
    sed -nE \
        's/.*defaultManagerPackageName = if \(isPrBuild\) "[^"]+" else "([^"]+)".*/\1/p' \
        "$SOURCE/manager/app/build.gradle.kts" | head -n1
)"
[[ "$SOURCE_PACKAGE" == "$FINASU_MANAGER_PACKAGE" ]] ||
    die "source manager package is $SOURCE_PACKAGE, expected $FINASU_MANAGER_PACKAGE"

BADGING="$(aapt dump badging "$APK")"
APK_PACKAGE="$(sed -nE "s/^package: name='([^']+)'.*/\\1/p" <<< "$BADGING" | head -n1)"
APK_VERSION_CODE="$(sed -nE "s/^package:.*versionCode='([^']+)'.*/\\1/p" <<< "$BADGING" | head -n1)"
APK_VERSION_NAME="$(sed -nE "s/^package:.*versionName='([^']+)'.*/\\1/p" <<< "$BADGING" | head -n1)"
[[ "$APK_PACKAGE" == "$FINASU_MANAGER_PACKAGE" ]] ||
    die "APK package is $APK_PACKAGE, expected $FINASU_MANAGER_PACKAGE"
[[ "$APK_VERSION_CODE" == "$VERSION" ]] ||
    die "APK version code is $APK_VERSION_CODE, expected $VERSION"
[[ "$APK_VERSION_NAME" == "$TAG" ]] ||
    die "APK version name is $APK_VERSION_NAME, expected $TAG"

SIGNER_OUTPUT="$(apksigner verify --verbose --print-certs "$APK")" ||
    die "apksigner rejected the manager APK"
grep -Fq 'Verified using v2 scheme (APK Signature Scheme v2): true' \
    <<< "$SIGNER_OUTPUT" ||
    die "manager APK has no verified v2 signature"
APK_SIGNATURE_HASH="$(
    sed -nE \
        's/^Signer #1 certificate SHA-256 digest: ([0-9a-f]{64})$/\1/p' \
        <<< "$SIGNER_OUTPUT" | head -n1
)"
[[ "$APK_SIGNATURE_HASH" == "$FINASU_MANAGER_SIGNATURE_HASH" ]] ||
    die "APK signer hash $APK_SIGNATURE_HASH does not match expected FinaSU signer $FINASU_MANAGER_SIGNATURE_HASH"

LOG_SIGNATURE_HASH="$(
    sed -nE 's/^.*KernelSU Manager signature hash2:[[:space:]]*([0-9a-f]{64}).*$/\1/p' \
        "$BUILD_LOG" | tail -n1
)"
LOG_SIGNATURE_SIZE="$(
    sed -nE 's/^.*KernelSU Manager signature size2:[[:space:]]*(0x[0-9a-fA-F]+).*$/\1/p' \
        "$BUILD_LOG" | tail -n1
)"
[[ "$LOG_SIGNATURE_HASH" == "$APK_SIGNATURE_HASH" ]] ||
    die "compiled second signature $LOG_SIGNATURE_HASH does not match APK signer $APK_SIGNATURE_HASH"
[[ "$LOG_SIGNATURE_SIZE" == "$FINASU_MANAGER_SIGNATURE_SIZE" ]] ||
    die "compiled second signature size $LOG_SIGNATURE_SIZE does not match configured certificate size $FINASU_MANAGER_SIGNATURE_SIZE"
grep -Fq "KernelSU Manager package name: $FINASU_MANAGER_PACKAGE" "$BUILD_LOG" ||
    die "kernel build did not embed manager package $FINASU_MANAGER_PACKAGE"
grep -Fq 'KernelSU Manager second signature is a release key' "$BUILD_LOG" ||
    die "kernel build does not mark the FinaSU signing key as a release key"

printf 'FinaSU manager APK: %s\n' "$APK_NAME"
printf 'FinaSU manager source: %s (%s)\n' "$TAG" "$(git -C "$SOURCE" rev-parse HEAD)"
printf 'FinaSU manager package/version: %s / %s (%s)\n' \
    "$APK_PACKAGE" "$APK_VERSION_CODE" "$APK_VERSION_NAME"
printf 'FinaSU manager APK SHA-256: %s\n' "$(sha256sum "$APK" | cut -d' ' -f1)"
printf 'FinaSU manager signer SHA-256: %s (matched compiled size %s)\n' \
    "$APK_SIGNATURE_HASH" "$LOG_SIGNATURE_SIZE"
