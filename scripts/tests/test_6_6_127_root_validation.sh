#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

SOURCE="$TMP_DIR/FinaSU"
INTEGRATION_ROOT="$TMP_DIR/kernel"
mkdir -p "$SOURCE/kernel/core" "$INTEGRATION_ROOT/drivers"
cat > "$SOURCE/kernel/core/init.c" <<'C'
module_init(kernelsu_init);
C
git -C "$SOURCE" init --quiet
git -C "$SOURCE" config user.name "Root integration test"
git -C "$SOURCE" config user.email "root-validation@example.invalid"
git -C "$SOURCE" remote add origin https://github.com/LyraVoid/FinaSU.git
git -C "$SOURCE" add kernel/core/init.c
git -C "$SOURCE" -c commit.gpgsign=false commit --quiet -m "Add integration fixture"
COMMIT="$(git -C "$SOURCE" rev-parse HEAD)"
ln -s "$SOURCE/kernel" "$INTEGRATION_ROOT/drivers/kernelsu"

VERSION=33457
FULL_VERSION="v2.2.0-${COMMIT:0:8}@HEAD"
printf 'CONFIG_KSU=y\n' > "$TMP_DIR/kernel.config"
printf 'kernel image %s\n' "$FULL_VERSION" > "$TMP_DIR/Image"
printf 'linked vmlinux %s\n' "$FULL_VERSION" > "$TMP_DIR/vmlinux"
printf 'ffffffc000010000 t kernelsu_init\n' > "$TMP_DIR/System.map"
cat > "$TMP_DIR/build.log" <<EOF
KLEAF root version argument: $VERSION
-- KernelSU version: $VERSION
-- KernelSU version full: $FULL_VERSION
EOF

bash "$ROOT/scripts/validate_6_6_127_root.sh" \
    finasu https://github.com/LyraVoid/FinaSU.git "$COMMIT" "$VERSION" \
    "$SOURCE" "$INTEGRATION_ROOT/drivers/kernelsu" \
    "$TMP_DIR/kernel.config" "$TMP_DIR/Image" "$TMP_DIR/vmlinux" \
    "$TMP_DIR/System.map" "$TMP_DIR/build.log"

if bash "$ROOT/scripts/validate_6_6_127_root.sh" \
    finasu https://github.com/LyraVoid/FinaSU.git "$COMMIT" 16 \
    "$SOURCE" "$INTEGRATION_ROOT/drivers/kernelsu" \
    "$TMP_DIR/kernel.config" "$TMP_DIR/Image" "$TMP_DIR/vmlinux" \
    "$TMP_DIR/System.map" "$TMP_DIR/build.log" >/dev/null 2>&1; then
    echo "Fallback version was accepted by root integration validation" >&2
    exit 1
fi

cp -a "$SOURCE/kernel" "$INTEGRATION_ROOT/drivers/kernelsu-copy"
if bash "$ROOT/scripts/validate_6_6_127_root.sh" \
    finasu https://github.com/LyraVoid/FinaSU.git "$COMMIT" "$VERSION" \
    "$SOURCE" "$INTEGRATION_ROOT/drivers/kernelsu-copy" \
    "$TMP_DIR/kernel.config" "$TMP_DIR/Image" "$TMP_DIR/vmlinux" \
    "$TMP_DIR/System.map" "$TMP_DIR/build.log" >/dev/null 2>&1; then
    echo "A copied manager source without Git context was accepted" >&2
    exit 1
fi

if KERNEL_SOURCE=6.6.127 KERNEL_VERSION=6.6.127 KSU=sukisu \
    KSU_REPO=https://github.com/SukiSU/SukiSU.git OUT_DIR="$TMP_DIR/out" \
    bash "$ROOT/scripts/build_ksu.sh" > "$TMP_DIR/repository-check.log" 2>&1; then
    echo "An unexpected SukiSU repository URL was accepted" >&2
    exit 1
fi
grep -Fq 'Unexpected 6.6.127 sukisu repository URL' \
    "$TMP_DIR/repository-check.log"

mkdir -p "$TMP_DIR/anykernel"
cp "$TMP_DIR/Image" "$TMP_DIR/anykernel/Image"
cp "$ROOT/scripts/anykernel/anykernel.sh" "$TMP_DIR/anykernel/anykernel.sh"
(
    cd "$TMP_DIR/anykernel"
    zip -q "$TMP_DIR/SM-A146P-6.6.127-test.zip" Image anykernel.sh
)
unzip -t "$TMP_DIR/SM-A146P-6.6.127-test.zip" >/dev/null
unzip -p "$TMP_DIR/SM-A146P-6.6.127-test.zip" Image | cmp - "$TMP_DIR/Image"
unzip -p "$TMP_DIR/SM-A146P-6.6.127-test.zip" anykernel.sh |
    cmp - "$ROOT/scripts/anykernel/anykernel.sh"

echo "6.6.127 built-in root integration validation passed"
