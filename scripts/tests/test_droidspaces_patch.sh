#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
KERNEL_DIR="$ROOT/kernel-6.6"
PATCH="$ROOT/scripts/patches/droidspaces-fix-sysvipc-kabi.patch"
TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

mkdir -p "$TMP_DIR/kernel-6.6/include/linux"
cp "$KERNEL_DIR/include/linux/sched.h" \
    "$TMP_DIR/kernel-6.6/include/linux/sched.h"

git -C "$TMP_DIR" apply --ignore-space-change --check --directory=kernel-6.6 "$PATCH"
git -C "$TMP_DIR" apply --ignore-space-change --directory=kernel-6.6 "$PATCH"

SCHED_HEADER="$TMP_DIR/kernel-6.6/include/linux/sched.h"
grep -Fq 'ANDROID_KABI_USE(6, struct sysv_sem sysvsem);' "$SCHED_HEADER"
grep -Fq '_ANDROID_KABI_REPLACE(ANDROID_KABI_RESERVE(7); ANDROID_KABI_RESERVE(8), struct sysv_shm sysvshm);' \
    "$SCHED_HEADER"

echo "Droidspaces SYSVIPC ABI patch applied and verified"
