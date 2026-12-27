#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

SOURCE="$TMP_DIR/SukiSU"
DIST="$TMP_DIR/dist"
PACKAGE="$DIST/SM-A146P-6.6.127-SUKISU-35204-test.zip"
mkdir -p "$SOURCE/kernel/core" "$DIST" "$TMP_DIR/package"
cat > "$SOURCE/kernel/core/init.c" <<'C'
int kernelsu_init(void)
{
    return 0;
}
C
cat > "$SOURCE/kernel/core/boot.c" <<'C'
device_initcall(kernelsu_init);
C
git -C "$SOURCE" init --quiet
git -C "$SOURCE" config user.name "Root artifact audit test"
git -C "$SOURCE" config user.email "root-artifact-audit@example.invalid"
git -C "$SOURCE" remote add origin https://git.nya.shirkneko.top:20003/shirkneko/SukiSU.git
git -C "$SOURCE" add kernel
git -C "$SOURCE" -c commit.gpgsign=false commit --quiet -m "Create SukiSU test source"
git -C "$SOURCE" tag c776d8ab
git -C "$SOURCE" checkout --quiet --detach c776d8ab
COMMIT="$(git -C "$SOURCE" rev-parse HEAD)"
FULL_VERSION="v3.0.1-7f4d1ffe@main"

cat > "$TMP_DIR/vmlinux.c" <<EOF
const char root_manager_version[] = "$FULL_VERSION";
int kernelsu_init(void) { return 0; }
int ksu_cred;
int main(void) { return kernelsu_init(); }
EOF
cc -o "$TMP_DIR/vmlinux" "$TMP_DIR/vmlinux.c"
nm -n --defined-only "$TMP_DIR/vmlinux" |
    awk '$3 == "kernelsu_init" || $3 == "ksu_cred" { print $1, $2, $3 }' \
    > "$DIST/System.map"
printf 'CONFIG_KSU=y\n' > "$DIST/kernel.config"
printf 'kernel image contains %s\n' "$FULL_VERSION" > "$DIST/Image"
cat > "$DIST/build.log" <<EOF
-- SukiSU version: 35204 [$FULL_VERSION]
-- KernelSU Manager signature size: 0x35c
-- KernelSU Manager signature hash: 947ae944f3de4ed4c21a7e4f7953ecf351bfa2b36239da37a34111ad29993eef
EOF
printf '%s\n' "$COMMIT" > "$DIST/root-manager-commit.txt"
printf '%s\n' "$(git -C "$SOURCE" remote get-url origin)" \
    > "$DIST/root-manager-repository.txt"
printf '35204\n' > "$DIST/root-manager-version.txt"
printf 'v3.0.1-7f4d1ffe@main\n' > "$DIST/root-manager-full-version.txt"
printf 'v3.0.1-7f4d1ffe\n' > "$DIST/root-manager-version-name.txt"
printf 'c776d8ab\n' > "$DIST/root-manager-ref.txt"
printf 'c776d8ab\n' > "$DIST/root-manager-tag.txt"
printf '%s\n' "$(basename "$PACKAGE")" > "$DIST/anykernel-filename.txt"

cp "$DIST/Image" "$TMP_DIR/package/Image"
cp "$ROOT/scripts/anykernel/anykernel.sh" "$TMP_DIR/package/anykernel.sh"
(
    cd "$TMP_DIR/package"
    zip -q "$PACKAGE" Image anykernel.sh
)

bash "$ROOT/scripts/verify_root_artifact.sh" \
    sukisu 6.6.127 "$(printf 'a%.0s' {1..40})" 6.6.127-majesty \
    35204 "$FULL_VERSION" "$SOURCE" "$DIST/kernel.config" "$DIST/Image" \
    "$TMP_DIR/vmlinux" "$DIST/System.map" "$DIST/build.log" "$PACKAGE" \
    "$ROOT/scripts/anykernel/anykernel.sh" "$DIST/root-integration-audit.txt" \
    >/dev/null
grep -Fq 'ROOT INTEGRATION AUDIT: PASS' "$DIST/root-integration-audit.txt"
grep -Fq 'device_initcall(kernelsu_init)' "$DIST/root-integration-audit.txt"
grep -Fq 'Packaged Image matches compiled Image: PASS' \
    "$DIST/root-integration-audit.txt"

echo "Root artifact audit verified linked symbols, final Image, and AnyKernel ZIP"
