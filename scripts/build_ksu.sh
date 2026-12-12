
#!/usr/bin/env bash
# Galaxy A14 5G GKI 2.0 builder
# Supports FinaSU and SukiSU-Nova in builtin and LKM modes.

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
KERNEL_DIR="$ROOT/kernel-6.6"
DM_DIR="$ROOT/kernel/kernel_device_modules-6.6"

KSU="${KSU:-finasu}"
KSU_MODE="${KSU_MODE:-builtin}"

FINASU_REPO="${FINASU_REPO:-https://github.com/LyraVoid/FinaSU.git}"
FINASU_REF="${FINASU_REF:-}"

KSU_REPO="${KSU_REPO:-https://github.com/SukiSU-Nova/SukiSU-Nova.git}"
KSU_BRANCH="${KSU_BRANCH:-builtin-new}"
KSU_REF="${KSU_REF:-}"

CLANG_DIR="${CLANG_DIR:-}"
JOBS="${JOBS:-$(nproc)}"
OUT_DIR="${OUT_DIR:-$ROOT/out}"
LOCALVERSION_SUFFIX="${LOCALVERSION_SUFFIX:-}"
EXTRA_CONFIG="${EXTRA_CONFIG:-}"

BUILD_OBJ="$OUT_DIR/obj"
DIST="$OUT_DIR/dist"

log() {
    printf '\n\033[1;32m==> %s\033[0m\n' "$*"
}

die() {
    printf '\033[1;31mERROR: %s\033[0m\n' "$*" >&2
    exit 1
}

case "$KSU" in
    finasu|sukisu) ;;
    *) die "KSU must be finasu or sukisu" ;;
esac

case "$KSU_MODE" in
    builtin|lkm) ;;
    *) die "KSU_MODE must be builtin or lkm" ;;
esac

FINASU_SRC="$ROOT/FinaSU"
KSU_SRC=""

# ---------------------------------------------------------
# Kernel branding
# ---------------------------------------------------------

KERNEL_COMMIT="$(git -C "$KERNEL_DIR" rev-parse --short=12 HEAD)"

KERNEL_DIRTY=""
if [ -n "$(git -C "$KERNEL_DIR" status --porcelain --untracked-files=no)" ]; then
    KERNEL_DIRTY="-dirty"
fi

LOCALVERSION_SUFFIX="${LOCALVERSION_SUFFIX#-}"
LOCALVERSION_SUFFIX="${LOCALVERSION_SUFFIX:-MAJESTY}"

KERNEL_LOCALVERSION="-android15-8-g${KERNEL_COMMIT}${KERNEL_DIRTY}-${LOCALVERSION_SUFFIX}"

log "Kernel commit: $KERNEL_COMMIT"
log "Kernel release suffix: $KERNEL_LOCALVERSION"
log "Root flavor: $KSU"
log "Root mode: $KSU_MODE"

# ---------------------------------------------------------
# Toolchain
# ---------------------------------------------------------

if [ -n "$CLANG_DIR" ]; then
    [ -x "$CLANG_DIR/bin/clang" ] || die "Clang not found: $CLANG_DIR/bin/clang"
    export PATH="$CLANG_DIR/bin:$PATH"
fi

command -v clang >/dev/null || die "clang not found"
command -v ld.lld >/dev/null || die "ld.lld not found"

log "Toolchain: $(clang --version | head -1)"

# ---------------------------------------------------------
# Fetch FinaSU
# ---------------------------------------------------------

latest_finasu_tag() {
    local tag

    tag="$(
        git -C "$FINASU_SRC" for-each-ref \
            --sort=-version:refname \
            --format='%(refname:short)' refs/tags |
        grep -E '^v[0-9]+\.[0-9]+\.[0-9]+$' |
        head -n 1 || true
    )"

    [ -n "$tag" ] || die "No stable FinaSU release tag found."
    printf '%s\n' "$tag"
}

fetch_finasu() {
    log "Fetching FinaSU repository"

    if [ ! -d "$FINASU_SRC/.git" ]; then
        git clone "$FINASU_REPO" "$FINASU_SRC"
    else
        git -C "$FINASU_SRC" remote set-url origin "$FINASU_REPO"
    fi

    git -C "$FINASU_SRC" fetch --quiet --force --tags origin

    local selected_ref
    if [ -n "$FINASU_REF" ]; then
        selected_ref="$FINASU_REF"
    else
        selected_ref="$(latest_finasu_tag)"
    fi

    log "Selected FinaSU ref: $selected_ref"

    git -C "$FINASU_SRC" checkout --quiet --detach "$selected_ref"

    [ -f "$FINASU_SRC/kernel/setup.sh" ] ||
        die "FinaSU kernel/setup.sh not found"

    KSU_SRC="$FINASU_SRC"

    log "FinaSU commit: $(git -C "$FINASU_SRC" rev-parse --short=12 HEAD)"
}

# ---------------------------------------------------------
# Fetch SukiSU-Nova
# ---------------------------------------------------------

fetch_sukisu() {
    KSU_SRC="$KERNEL_DIR/SukiSU-Nova"

    log "Fetching SukiSU-Nova branch: $KSU_BRANCH"

    if [ ! -d "$KSU_SRC/.git" ]; then
        git clone --quiet --single-branch \
            --branch "$KSU_BRANCH" \
            "$KSU_REPO" "$KSU_SRC"
    else
        git -C "$KSU_SRC" remote set-url origin "$KSU_REPO"
    fi

    git -C "$KSU_SRC" fetch --quiet origin \
        "+refs/heads/$KSU_BRANCH:refs/remotes/origin/$KSU_BRANCH"

    if [ -n "$KSU_REF" ]; then
        git -C "$KSU_SRC" checkout --quiet --detach "$KSU_REF"
    else
        git -C "$KSU_SRC" checkout --quiet -B \
            "$KSU_BRANCH" "refs/remotes/origin/$KSU_BRANCH"
    fi

    log "SukiSU-Nova commit: $(git -C "$KSU_SRC" rev-parse --short=12 HEAD)"
}

# ---------------------------------------------------------
# Kernel integration hooks
# ---------------------------------------------------------

restore_hooks() {
    rm -f "$KERNEL_DIR/drivers/kernelsu"

    sed -i '/^obj-$(CONFIG_KSU) += kernelsu\/$/d' \
        "$KERNEL_DIR/drivers/Makefile"

    sed -i '/^source "drivers\/kernelsu\/Kconfig"$/d' \
        "$KERNEL_DIR/drivers/Kconfig"
}

setup_sukisu() {
    ln -sfn "../SukiSU-Nova/kernel" \
        "$KERNEL_DIR/drivers/kernelsu"

    grep -q 'kernelsu/' "$KERNEL_DIR/drivers/Makefile" || \
        printf 'obj-$(CONFIG_KSU) += kernelsu/\n' \
        >> "$KERNEL_DIR/drivers/Makefile"

    grep -q 'drivers/kernelsu/Kconfig' "$KERNEL_DIR/drivers/Kconfig" || \
        sed -i '/^endmenu/i source "drivers/kernelsu/Kconfig"' \
        "$KERNEL_DIR/drivers/Kconfig"
}

setup_finasu() {
    log "Running FinaSU kernel setup"

    (
        cd "$KERNEL_DIR"
        FINASU_DIR="$FINASU_SRC" \
            "$FINASU_SRC/kernel/setup.sh" --dir "$FINASU_SRC"
    )
}

if [ "$KSU" = finasu ]; then
    fetch_finasu
    setup_finasu
else
    fetch_sukisu
    setup_sukisu
fi

trap restore_hooks EXIT

# ---------------------------------------------------------
# SUSFS
# ---------------------------------------------------------

SUSFS_ENABLED=0

if [ "$KSU_MODE" = "builtin" ] && [ "${SKIP_SUSFS:-0}" != "1" ]; then
    SUSFS_ENABLED=1
fi

if [ "$SUSFS_ENABLED" = "1" ]; then
    log "Preparing SUSFS for $KSU"

    bash "$ROOT/scripts/susfs/prepare_susfs.sh" \
        "$KERNEL_DIR" "$KSU_SRC" "$KSU"
else
    log "SUSFS disabled"
fi

# ---------------------------------------------------------
# Build arguments
# ---------------------------------------------------------

MAKE_ARGS=(
    -C "$KERNEL_DIR"
    O="$BUILD_OBJ"
    ARCH=arm64
    LLVM=1
    LLVM_IAS=1
    CROSS_COMPILE=aarch64-linux-gnu-
    KCFLAGS="-D__ANDROID_COMMON_KERNEL__"
    DEVICE_MODULES_REL_DIR="$DM_DIR"
    LOCALVERSION="$KERNEL_LOCALVERSION"
    -j"$JOBS"
)

KSU_EXTRA_ARGS=()

if [ "$KSU" = finasu ]; then
    KSU_EXTRA_ARGS+=(
        KSU_REQUIRE_PREINIT=1
        KSU_EXPECTED_SIZE2=0x02cc
        KSU_EXPECTED_HASH2=2d89b50aaf1db013c2b6738f973f48b62ea21a3a8d7216bfec3521065d448458
        KSU_SECOND_SIGNATURE_RELEASE=1
    )
fi

export KBUILD_BUILD_USER="${KBUILD_BUILD_USER:-build}"
export KBUILD_BUILD_HOST="${KBUILD_BUILD_HOST:-a14xm}"

mkdir -p "$BUILD_OBJ" "$DIST"

# ---------------------------------------------------------
# Kernel configuration
# ---------------------------------------------------------

FRAGMENTS=(
    "$KERNEL_DIR/arch/arm64/configs/gki_defconfig"
    "$DM_DIR/arch/arm64/configs/mediatek-bazel_defconfig"
    "$DM_DIR/kernel/configs/mt6833_overlay.config"
    "$DM_DIR/kernel/configs/S96901AA1.config"
    "$DM_DIR/kernel/configs/S96901AA1_debug.config"
)

if [ "$KSU_MODE" = "lkm" ]; then
    FRAGMENTS+=("$ROOT/scripts/configs/${KSU}-lkm.config")
else
    FRAGMENTS+=("$ROOT/scripts/configs/${KSU}.config")
fi

FRAGMENTS+=("$ROOT/scripts/configs/mountify.config")

if [ "$SUSFS_ENABLED" = "1" ]; then
    FRAGMENTS+=("$ROOT/scripts/configs/susfs.config")
fi

[ -n "$EXTRA_CONFIG" ] && FRAGMENTS+=("$EXTRA_CONFIG")

log "Generating kernel configuration"

KCONFIG_CONFIG="$BUILD_OBJ/.config" \
    "$KERNEL_DIR/scripts/kconfig/merge_config.sh" \
    -m -O "$BUILD_OBJ" "${FRAGMENTS[@]}" >/dev/null

# Force SUSFS off when it is not being built.
if [ "$SUSFS_ENABLED" = "0" ]; then
    "$KERNEL_DIR/scripts/config" --file "$BUILD_OBJ/.config" \
        --disable KSU_SUSFS \
        --disable KSU_SUSFS_INLINE_HOOK \
        --disable KSU_SUSFS_PRIORITY_UID_FILTER
fi

make "${MAKE_ARGS[@]}" olddefconfig

log "Validating kernel configuration"

bash "$ROOT/scripts/check_kernel_config.sh" \
    "$BUILD_OBJ/.config" "$KSU" "$SUSFS_ENABLED" "$KSU_MODE"

# ---------------------------------------------------------
# Config-only exit
# ---------------------------------------------------------

if [ "${CONFIG_ONLY:-0}" = "1" ]; then
    cp "$BUILD_OBJ/.config" "$DIST/kernel.config"
    log "CONFIG_ONLY=1: configuration generated"
    exit 0
fi

# ---------------------------------------------------------
# Build kernel image
# ---------------------------------------------------------

log "Building Image with $JOBS jobs"

make "${MAKE_ARGS[@]}" Image Image.gz

cp "$BUILD_OBJ/arch/arm64/boot/Image" "$DIST/"
cp "$BUILD_OBJ/arch/arm64/boot/Image.gz" "$DIST/"
cp "$BUILD_OBJ/.config" "$DIST/kernel.config"
cp "$BUILD_OBJ/System.map" "$DIST/"

if command -v lz4 >/dev/null; then
    lz4 -f -l -12 --favor-decSpeed \
        "$DIST/Image" "$DIST/Image.lz4" >/dev/null
fi

RELEASE="$(cat "$BUILD_OBJ/include/config/kernel.release")"
echo "$RELEASE" > "$DIST/kernel.release"

# ---------------------------------------------------------
# Build LKM
# ---------------------------------------------------------

if [ "$KSU_MODE" = "lkm" ]; then
    log "Preparing external KernelSU module"

    test -s "$BUILD_OBJ/vmlinux.symvers" ||
        die "vmlinux.symvers not found after kernel build"

    cp "$BUILD_OBJ/vmlinux.symvers" "$BUILD_OBJ/Module.symvers"

    make "${MAKE_ARGS[@]}" modules_prepare

    KSU_MAKE_ARGS=(
        CONFIG_KSU=m
        KBUILD_MODPOST_WARN=1
        "${KSU_EXTRA_ARGS[@]}"
    )

    log "Compiling $KSU kernelsu.ko"

    make "${MAKE_ARGS[@]}" \
        M="$KSU_SRC/kernel" \
        "${KSU_MAKE_ARGS[@]}" \
        modules

    KO_SOURCE="$KSU_SRC/kernel/kernelsu.ko"
    KO_DEST="$DIST/android15-6.6_kernelsu.ko"

    [ -s "$KO_SOURCE" ] ||
        die "LKM output not found: $KO_SOURCE"

    cp "$KO_SOURCE" "$KO_DEST"

    command -v llvm-strip >/dev/null ||
        die "llvm-strip not found"

    llvm-strip -d "$KO_DEST"

    
    # Check unresolved symbols against this kernel's vmlinux.
    if [ -f "$KSU_SRC/kernel/tools/check_symbol.c" ]; then
        CHECKER="$KSU_SRC/kernel/tools/check_symbol.c"

        if [ "$KSU" = "finasu" ] && [ "$KSU_MODE" = "lkm" ]; then
            python3 "$ROOT/scripts/patch_finasu_lkm_checker.py" "$CHECKER"
        fi

        cc -O2 \
            -o "$BUILD_OBJ/check_symbol" \
            "$CHECKER"

        "$BUILD_OBJ/check_symbol" "$KO_DEST" "$BUILD_OBJ/vmlinux"
    else
        die "KernelSU symbol checker is missing"
    fi

    # Sign with the device module signing key.
        # Sign with the device module signing key.
    HASH="$("$KERNEL_DIR/scripts/config" \
        --file "$BUILD_OBJ/.config" --state MODULE_SIG_HASH)"

    SIGN_FILE="$BUILD_OBJ/scripts/sign-file"
    PRIVATE_KEY="$DM_DIR/certs/mtk_signing_key.pem"
    CERTIFICATE="$BUILD_OBJ/certs/signing_key.x509"

    [ -x "$SIGN_FILE" ] || die "Kernel sign-file tool not found"
    [ -f "$PRIVATE_KEY" ] || die "MTK module signing key not found"
    [ -f "$CERTIFICATE" ] || die "Kernel signing certificate not found"

    "$SIGN_FILE" "$HASH" "$PRIVATE_KEY" "$CERTIFICATE" "$KO_DEST"

    # Export compatibility information for LKM verification.
    cp "$CERTIFICATE" "$DIST/module-signing-cert.x509"
    cp "$BUILD_OBJ/Module.symvers" "$DIST/Module.symvers"

    sha256sum \
        "$KO_DEST" \
        "$DIST/module-signing-cert.x509" \
        "$DIST/Module.symvers" \
        > "$DIST/lkm-sha256.txt"

    log "LKM created and signed:"
    ls -lh \
        "$KO_DEST" \
        "$DIST/module-signing-cert.x509" \
        "$DIST/Module.symvers" \
        "$DIST/lkm-sha256.txt"

# ---------------------------------------------------------
# Build manifest
# ---------------------------------------------------------

get_revision() {
    local dir="$1"

    if git -C "$dir" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
        git -C "$dir" rev-parse HEAD
    else
        echo "unknown"
    fi
}

{
    echo "Device: Samsung Galaxy A14 5G"
    echo "Model: SM-A146P"
    echo "Platform: MT6833"
    echo "Android target: 15"
    echo "Kernel target: 6.6"
    echo "Root flavor: $KSU"
    echo "Root mode: $KSU_MODE"
    echo "SUSFS enabled: $SUSFS_ENABLED"
    echo "Kernel release: $RELEASE"
    echo "Kernel source revision: $(get_revision "$KERNEL_DIR")"
    echo "Device modules revision: $(get_revision "$DM_DIR")"
    echo "Root manager source revision: $(get_revision "$KSU_SRC")"
    echo "Compiler: $(clang --version | head -n1)"
    echo "Build date UTC: $(date -u +%Y-%m-%dT%H:%M:%SZ)"
    echo "Config SHA256:"
    sha256sum "$BUILD_OBJ/.config"
} > "$DIST/build-manifest.txt"

log "Build completed"
ls -lh "$DIST"
