
#!/usr/bin/env bash
# Galaxy A14 5G GKI 2.0 kernel builder
# FinaSU and SukiSU-Nova only

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
KERNEL_DIR="$ROOT/kernel-6.6"
DM_DIR="$ROOT/kernel/kernel_device_modules-6.6"

KSU="${KSU:-finasu}"

FINASU_REPO="${FINASU_REPO:-https://github.com/LyraVoid/FinaSU.git}"
FINASU_REF="${FINASU_REF:-}"

KSU_REPO="${KSU_REPO:-https://github.com/SukiSU-Nova/SukiSU-Nova.git}"
KSU_BRANCH="${KSU_BRANCH:-builtin-new}"
KSU_REF="${KSU_REF:-}"

case "$KSU" in
    finasu|sukisu) ;;
    *)
        echo "KSU must be finasu or sukisu" >&2
        exit 1
        ;;
esac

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

# ---------------------------------------------------------
# Toolchain
# ---------------------------------------------------------

if [ -n "$CLANG_DIR" ]; then
    [ -x "$CLANG_DIR/bin/clang" ] || die "Clang not found"
    export PATH="$CLANG_DIR/bin:$PATH"
fi

command -v clang >/dev/null || die "clang not found"
command -v ld.lld >/dev/null || die "ld.lld not found"

log "Toolchain: $(clang --version | head -1)"
log "Root flavor: $KSU"

# ---------------------------------------------------------
# Source directories
# ---------------------------------------------------------

FINASU_SRC="$ROOT/FinaSU"
KSU_SRC=""

# ---------------------------------------------------------
# Automatic FinaSU update
# ---------------------------------------------------------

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
        log "Using manually selected FinaSU ref: $selected_ref"
    else
        selected_ref="$(latest_finasu_tag)"
        log "Latest stable FinaSU release: $selected_ref"
    fi

    git -C "$FINASU_SRC" checkout --quiet --detach "$selected_ref"

    [ -f "$FINASU_SRC/kernel/setup.sh" ] ||
        die "FinaSU kernel/setup.sh not found"

    KSU_SRC="$FINASU_SRC"

    log "FinaSU commit: $(git -C "$FINASU_SRC" rev-parse --short=12 HEAD)"
}

# ---------------------------------------------------------
# Automatic SukiSU-Nova update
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
        log "Using manually selected SukiSU ref: $KSU_REF"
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
    sed -i '/^obj-$(CONFIG_KSU) += kernelsu\/$/d' \
        "$KERNEL_DIR/drivers/Makefile"

    sed -i '/^source "drivers\/kernelsu\/Kconfig"$/d' \
        "$KERNEL_DIR/drivers/Kconfig"
}

remove_builtin() {
    rm -f "$KERNEL_DIR/drivers/kernelsu"
    restore_hooks
}

setup_builtin() {
    ln -sfn "../SukiSU-Nova/kernel" \
        "$KERNEL_DIR/drivers/kernelsu"

    trap restore_hooks EXIT

    grep -q 'kernelsu/' "$KERNEL_DIR/drivers/Makefile" || \
        printf 'obj-$(CONFIG_KSU) += kernelsu/\n' \
        >> "$KERNEL_DIR/drivers/Makefile"

    grep -q 'drivers/kernelsu/Kconfig' "$KERNEL_DIR/drivers/Kconfig" || \
        sed -i '/^endmenu/i source "drivers/kernelsu/Kconfig"' \
        "$KERNEL_DIR/drivers/Kconfig"
}

# ---------------------------------------------------------
# FinaSU integration
# ---------------------------------------------------------

setup_finasu() {
    remove_builtin

    trap restore_hooks EXIT

    log "Running FinaSU kernel setup"

    (
        cd "$KERNEL_DIR"
        FINASU_DIR="$FINASU_SRC" \
            "$FINASU_SRC/kernel/setup.sh" --dir "$FINASU_SRC"
    )
}

# ---------------------------------------------------------
# Select root integration
# ---------------------------------------------------------

if [ "$KSU" = finasu ]; then
    fetch_finasu
    setup_finasu
else
    fetch_sukisu
    setup_builtin
fi

# ---------------------------------------------------------
# SUSFS
# ---------------------------------------------------------

SUSFS_ENABLED=0

if [ "${SKIP_SUSFS:-0}" != 1 ]; then
    SUSFS_ENABLED=1
fi

if [ "$SUSFS_ENABLED" = 1 ]; then
    log "Preparing SUSFS for $KSU"

    bash "$ROOT/scripts/susfs/prepare_susfs.sh" \
        "$KERNEL_DIR" "$KSU_SRC" "$KSU"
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

if [ "$KSU" = finasu ]; then
    MAKE_ARGS+=(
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
# Configuration
# ---------------------------------------------------------

FRAGMENTS=(
    "$KERNEL_DIR/arch/arm64/configs/gki_defconfig"
    "$DM_DIR/arch/arm64/configs/mediatek-bazel_defconfig"
    "$DM_DIR/kernel/configs/mt6833_overlay.config"
    "$DM_DIR/kernel/configs/S96901AA1.config"
    "$DM_DIR/kernel/configs/S96901AA1_debug.config"
)

case "$KSU" in
    finasu)
        FRAGMENTS+=("$ROOT/scripts/configs/finasu.config")
        ;;
    sukisu)
        FRAGMENTS+=("$ROOT/scripts/configs/sukisu.config")
        ;;
esac

FRAGMENTS+=("$ROOT/scripts/configs/mountify.config")

if [ "$SUSFS_ENABLED" = 1 ]; then
    FRAGMENTS+=("$ROOT/scripts/configs/susfs.config")
fi

[ -n "$EXTRA_CONFIG" ] && FRAGMENTS+=("$EXTRA_CONFIG")

log "Generating kernel configuration"

KCONFIG_CONFIG="$BUILD_OBJ/.config" \
    "$KERNEL_DIR/scripts/kconfig/merge_config.sh" \
    -m -O "$BUILD_OBJ" "${FRAGMENTS[@]}" >/dev/null

make "${MAKE_ARGS[@]}" olddefconfig >/dev/null

echo "==> Performance config verification"

for cfg in CPU_FREQ_GOV_SCHEDUTIL CPU_FREQ_GOV_PERFORMANCE PSI UCLAMP_TASK UCLAMP_TASK_GROUP SCHEDSTATS; do
    "$KERNEL_DIR/scripts/config" --file "$BUILD_OBJ/.config" --state "$cfg"
done

echo "==> Validating kernel configuration"

bash "$ROOT/scripts/check_kernel_config.sh" \
    "$BUILD_OBJ/.config" "$KSU" "$SUSFS_ENABLED"

check_cfg() {
    local got

    got=$("$KERNEL_DIR/scripts/config" \
        --file "$BUILD_OBJ/.config" --state "$1")

    [ "$got" = "$2" ] || \
        die "CONFIG_$1=$got (expected $2)"
}

check_cfg MODVERSIONS y
check_cfg KPROBES y
check_cfg OVERLAY_FS y
check_cfg TMPFS_XATTR y
check_cfg TMPFS_POSIX_ACL y

case "$KSU" in
    finasu)
        check_cfg KSU y
        check_cfg KALLSYMS_ALL y
        check_cfg EXT4_FS y
        check_cfg HEADERS_INSTALL y
        check_cfg SECURITY_DEFEX n

        if [ "$SUSFS_ENABLED" = 1 ]; then
            check_cfg KSU_SUSFS y
            check_cfg KSU_SUSFS_PRIORITY_UID_FILTER y
        fi
        ;;
    sukisu)
        check_cfg KSU y
        check_cfg EXT4_FS y
        check_cfg SECURITY_DEFEX n

        if [ "$SUSFS_ENABLED" = 1 ]; then
            check_cfg KSU_SUSFS y
            check_cfg KSU_SUSFS_INLINE_HOOK y
            check_cfg KSU_SUSFS_PRIORITY_UID_FILTER y
        fi
        ;;
esac

if [ "${CONFIG_ONLY:-0}" = 1 ]; then
    cp "$BUILD_OBJ/.config" "$DIST/kernel.config"
    log "CONFIG_ONLY=1: configuration generated"
    exit 0
fi

# ---------------------------------------------------------
# Kernel build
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

RELEASE=$(cat "$BUILD_OBJ/include/config/kernel.release")
echo "$RELEASE" > "$DIST/kernel.release"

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

log "Build manifest generated"
