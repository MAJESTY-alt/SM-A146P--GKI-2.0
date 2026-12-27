#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

SOURCE="$TMP_DIR/FinaSU"
INTEGRATION_ROOT="$TMP_DIR/kernel"
mkdir -p "$SOURCE/kernel/core" "$INTEGRATION_ROOT/drivers"
cat > "$SOURCE/kernel/core/init.c" <<'C'
static int __init kernelsu_init(void)
{
    return 0;
}
C
cat > "$SOURCE/kernel/core/boot.c" <<'C'
device_initcall(kernelsu_init);
C
git -C "$SOURCE" init --quiet
git -C "$SOURCE" config user.name "Root integration test"
git -C "$SOURCE" config user.email "root-validation@example.invalid"
git -C "$SOURCE" remote add origin https://github.com/LyraVoid/FinaSU.git
git -C "$SOURCE" add kernel/core/init.c
git -C "$SOURCE" add kernel/core/boot.c
git -C "$SOURCE" -c commit.gpgsign=false commit --quiet -m "Add initial integration fixture"
printf 'version fixture\n' > "$SOURCE/kernel/core/version-fixture.c"
git -C "$SOURCE" add kernel/core/version-fixture.c
git -C "$SOURCE" -c commit.gpgsign=false commit --quiet -m "Add second integration fixture"
git -C "$SOURCE" tag v9.8.7
git -C "$SOURCE" checkout --quiet --detach v9.8.7
COMMIT="$(git -C "$SOURCE" rev-parse HEAD)"
ln -s "$SOURCE/kernel" "$INTEGRATION_ROOT/drivers/kernelsu"

MANAGER_INFO="$(
    KERNEL_DIR="$TMP_DIR" bash "$ROOT/scripts/resolve_manager_version.sh" \
        "$TMP_DIR" finasu
)"
VERSION=""
GIT_VERSION=""
FULL_VERSION=""
while IFS='=' read -r key value; do
    case "$key" in
        ROOT_VERSION) VERSION="$value" ;;
        ROOT_GIT_VERSION) GIT_VERSION="$value" ;;
        ROOT_VERSION_FULL) FULL_VERSION="$value" ;;
    esac
done <<< "$MANAGER_INFO"
[[ "$GIT_VERSION" == "$(git -C "$SOURCE" rev-list --count HEAD)" ]]
[[ "$VERSION" -eq "$((30000 + GIT_VERSION))" ]]
[[ "$FULL_VERSION" == "v9.8.7-${COMMIT:0:8}@HEAD" ]]

cat > "$TMP_DIR/final-version.mk" <<'MAKE'
ifdef KSU_GIT_VERSION_VALID
$(eval KSU_VERSION=$(shell expr 30000 + $(KSU_GIT_VERSION)))
$(info -- KernelSU version: $(KSU_VERSION))
KSU_VERSION_FULL := v0.0.0-00000000@unknown
$(info -- KernelSU version full: $(KSU_VERSION_FULL))
else
$(warning KSU_GIT_VERSION not defined!)
KSU_VERSION := 16
KSU_VERSION_FULL := v0.0.0-00000000@unknown
$(info -- KernelSU version: $(KSU_VERSION))
$(info -- KernelSU version full: $(KSU_VERSION_FULL))
endif
all:
	@:
MAKE
KBUILD_OUTPUT="$(
    make --no-print-directory -f "$TMP_DIR/final-version.mk" \
        KSU_GIT_VERSION_VALID=1 KSU_GIT_VERSION="$GIT_VERSION" \
        KSU_VERSION="$VERSION" KSU_VERSION_FULL="$FULL_VERSION"
)"
grep -Fxq -- "-- KernelSU version: $VERSION" <<< "$KBUILD_OUTPUT"
grep -Fxq -- "-- KernelSU version full: $FULL_VERSION" <<< "$KBUILD_OUTPUT"
! grep -Fq 'KSU_GIT_VERSION not defined' <<< "$KBUILD_OUTPUT"

printf 'CONFIG_KSU=y\n' > "$TMP_DIR/kernel.config"
printf 'kernel image %s\n' "$FULL_VERSION" > "$TMP_DIR/Image"
cat > "$TMP_DIR/vmlinux.c" <<EOF
const char root_manager_version[] = "$FULL_VERSION";
int kernelsu_init(void) { return 0; }
int ksu_cred;
int main(void) { return kernelsu_init(); }
EOF
cc -o "$TMP_DIR/vmlinux" "$TMP_DIR/vmlinux.c"
printf 'ffffffc000010000 t kernelsu_init\nffffffc000010010 B ksu_cred\n' \
    > "$TMP_DIR/System.map"
cat > "$TMP_DIR/build.log" <<EOF
KLEAF root version argument: $VERSION
KLEAF root Git version argument: $GIT_VERSION
KLEAF root Git tag argument: 9.8.7
-- KernelSU version: $VERSION
-- KernelSU version full: $FULL_VERSION
EOF

bash "$ROOT/scripts/validate_6_6_127_root.sh" \
    finasu https://github.com/LyraVoid/FinaSU.git "$COMMIT" "$VERSION" \
    "$SOURCE" "$INTEGRATION_ROOT/drivers/kernelsu" \
    "$TMP_DIR/kernel.config" "$TMP_DIR/Image" "$TMP_DIR/vmlinux" \
    "$TMP_DIR/System.map" "$TMP_DIR/build.log" "$FULL_VERSION"

cp "$TMP_DIR/build.log" "$TMP_DIR/build.log.with-tag"
sed -i '/KLEAF root Git tag argument:/d' "$TMP_DIR/build.log"
if bash "$ROOT/scripts/validate_6_6_127_root.sh" \
    finasu https://github.com/LyraVoid/FinaSU.git "$COMMIT" "$VERSION" \
    "$SOURCE" "$INTEGRATION_ROOT/drivers/kernelsu" \
    "$TMP_DIR/kernel.config" "$TMP_DIR/Image" "$TMP_DIR/vmlinux" \
    "$TMP_DIR/System.map" "$TMP_DIR/build.log" "$FULL_VERSION" \
    >/dev/null 2>&1; then
    echo "Missing FinaSU KLEAF Git tag metadata was accepted" >&2
    exit 1
fi
cp "$TMP_DIR/build.log.with-tag" "$TMP_DIR/build.log"

printf '/* device_initcall(kernelsu_init); */\n' \
    > "$SOURCE/kernel/core/boot.c"
if bash "$ROOT/scripts/check_manager_init_registration.sh" "$SOURCE/kernel" \
    >/dev/null 2>&1; then
    echo "A commented-out manager initcall was accepted" >&2
    exit 1
fi

if bash "$ROOT/scripts/validate_6_6_127_root.sh" \
    finasu https://github.com/LyraVoid/FinaSU.git "$COMMIT" 16 \
    "$SOURCE" "$INTEGRATION_ROOT/drivers/kernelsu" \
    "$TMP_DIR/kernel.config" "$TMP_DIR/Image" "$TMP_DIR/vmlinux" \
    "$TMP_DIR/System.map" "$TMP_DIR/build.log" "$FULL_VERSION" \
    >/dev/null 2>&1; then
    echo "Fallback version was accepted by root integration validation" >&2
    exit 1
fi

cp -a "$SOURCE/kernel" "$INTEGRATION_ROOT/drivers/kernelsu-copy"
if bash "$ROOT/scripts/validate_6_6_127_root.sh" \
    finasu https://github.com/LyraVoid/FinaSU.git "$COMMIT" "$VERSION" \
    "$SOURCE" "$INTEGRATION_ROOT/drivers/kernelsu-copy" \
    "$TMP_DIR/kernel.config" "$TMP_DIR/Image" "$TMP_DIR/vmlinux" \
    "$TMP_DIR/System.map" "$TMP_DIR/build.log" "$FULL_VERSION" \
    >/dev/null 2>&1; then
    echo "A copied manager source without Git context was accepted" >&2
    exit 1
fi

printf 'device_initcall(kernelsu_init);\n' > "$SOURCE/kernel/core/boot.c"
git -C "$SOURCE" remote set-url origin \
    https://git.nya.shirkneko.top:20003/shirkneko/SukiSU.git
SUKISU_FULL_VERSION="v3.0.1-7f4d1ffe@main"
cat > "$TMP_DIR/vmlinux-sukisu.c" <<EOF
const char root_manager_version[] = "$SUKISU_FULL_VERSION";
int kernelsu_init(void) { return 0; }
int ksu_cred;
int main(void) { return kernelsu_init(); }
EOF
cc -o "$TMP_DIR/vmlinux-sukisu" "$TMP_DIR/vmlinux-sukisu.c"
printf 'kernel image %s\n' "$SUKISU_FULL_VERSION" > "$TMP_DIR/Image-sukisu"
cat > "$TMP_DIR/build-sukisu.log" <<EOF
KLEAF root version argument: 35204
-- SukiSU version: 35204 [$SUKISU_FULL_VERSION]
EOF
bash "$ROOT/scripts/validate_6_6_127_root.sh" \
    sukisu https://git.nya.shirkneko.top:20003/shirkneko/SukiSU.git \
    "$COMMIT" 35204 "$SOURCE" "$INTEGRATION_ROOT/drivers/kernelsu" \
    "$TMP_DIR/kernel.config" "$TMP_DIR/Image-sukisu" \
    "$TMP_DIR/vmlinux-sukisu" "$TMP_DIR/System.map" \
    "$TMP_DIR/build-sukisu.log" "$SUKISU_FULL_VERSION"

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
