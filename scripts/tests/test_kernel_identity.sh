#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
source "$ROOT/scripts/kernel_identity.sh"

TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

write_makefile() {
    cat > "$1" <<EOF
VERSION = 6
PATCHLEVEL = 6
SUBLEVEL = $2
EOF
}

write_makefile "$TMP_DIR/Makefile-89" 89
write_makefile "$TMP_DIR/Makefile-127" 127

[[ "$(kernel_source_validate_makefile 6.6.89 "$TMP_DIR/Makefile-89")" == 6.6.89 ]]
[[ "$(kernel_source_validate_makefile 6.6.127 "$TMP_DIR/Makefile-127")" == 6.6.127 ]]

RELEASE_89="6.6.89$(kernel_source_localversion 6.6.89)"
RELEASE_127="6.6.127$(kernel_source_localversion 6.6.127)"
[[ "$RELEASE_89" == 6.6.89-android15-8-A146PXXULEZJ3-MAJESTY ]]
[[ "$RELEASE_127" == 6.6.127-A146PXXULEZJ3-MAJESTY ]]

KLEAF_OUT="$TMP_DIR/kleaf-out"
mkdir -p "$KLEAF_OUT/include/config"
printf 'CONFIG_LOCALVERSION=%s\n' \
    "$(kernel_source_localversion 6.6.127)" > "$KLEAF_OUT/include/config/auto.conf"
printf '# CONFIG_LOCALVERSION_AUTO is not set\n' \
    >> "$KLEAF_OUT/include/config/auto.conf"
: > "$KLEAF_OUT/localversion"
NATIVE_RELEASE="$(
    cd "$KLEAF_OUT"
    KERNELVERSION=6.6.127 LOCALVERSION= \
        "$ROOT/kernel-6.6/scripts/setlocalversion" "$ROOT/kernel-6.6"
)"
[[ "$NATIVE_RELEASE" == "$RELEASE_127" ]]

if kernel_source_validate_makefile 6.6.89 "$TMP_DIR/Makefile-127" >/dev/null 2>&1; then
    echo "Mismatched kernel source version was accepted" >&2
    exit 1
fi
if kernel_source_expected_version 6.6.128 >/dev/null 2>&1; then
    echo "Unsupported kernel source was accepted" >&2
    exit 1
fi
if KERNEL_SOURCE=6.6.89 KERNEL_VERSION=6.6.127 \
    bash "$ROOT/scripts/build_ksu.sh" >/dev/null 2>&1; then
    echo "A 6.6.127 version was accepted for a 6.6.89 build" >&2
    exit 1
fi

echo "Kernel source version and release identities passed"
