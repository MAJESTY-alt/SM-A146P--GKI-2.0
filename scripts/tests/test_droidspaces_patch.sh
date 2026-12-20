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
cp "$TMP_DIR/kernel-6.6/include/linux/sched.h" "$TMP_DIR/sched.original.h"

git -C "$TMP_DIR" apply --unidiff-zero --check --directory=kernel-6.6 "$PATCH"
git -C "$TMP_DIR" apply --unidiff-zero --directory=kernel-6.6 "$PATCH"

SCHED_HEADER="$TMP_DIR/kernel-6.6/include/linux/sched.h"
check_directive_balance() {
    local file="$1"
    awk '
        /^[[:space:]]*#[[:space:]]*(if|ifdef|ifndef)([[:space:]]|$)/ {
            depth++
            next
        }
        /^[[:space:]]*#[[:space:]]*(else|elif)([[:space:]]|$)/ {
            if (depth == 0) {
                printf "Unmatched %s in %s:%d\n", $2, FILENAME, FNR > "/dev/stderr"
                failed = 1
            }
            next
        }
        /^[[:space:]]*#[[:space:]]*endif([[:space:]]|$)/ {
            if (depth == 0) {
                printf "Unmatched #endif in %s:%d\n", FILENAME, FNR > "/dev/stderr"
                failed = 1
            } else {
                depth--
            }
        }
        END {
            if (depth != 0) {
                printf "%s has %d unterminated conditional directive(s)\n", FILENAME, depth > "/dev/stderr"
                failed = 1
            }
            exit failed
        }
    ' "$file"
}

check_directive_balance "$TMP_DIR/sched.original.h"
check_directive_balance "$SCHED_HEADER"
grep -Fq 'ANDROID_KABI_USE(6, struct sysv_sem sysvsem);' "$SCHED_HEADER"
grep -Fq '_ANDROID_KABI_REPLACE(ANDROID_KABI_RESERVE(7); ANDROID_KABI_RESERVE(8), struct sysv_shm sysvshm);' \
    "$SCHED_HEADER"
grep -Fq '// struct sysv_sem' "$SCHED_HEADER"
grep -Fq '// struct sysv_shm' "$SCHED_HEADER"

echo "Droidspaces SYSVIPC ABI patch applied and verified"
