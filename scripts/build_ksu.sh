
#!/usr/bin/env bash
# Galaxy A14 5G GKI 2.0 kernel builder
# Root flavors: KernelSU-Next, FinaSU, SukiSU-Nova, KazeSU, none.

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
KERNEL_DIR="$ROOT/kernel-6.6"
DM_DIR="$ROOT/kernel/kernel_device_modules-6.6"

KSU="${KSU:-next}"

case "$KSU" in
    sukisu)
        KSU_MODE="builtin"
        KSU_REF="${KSU_REF:-5a3ec4145059ed2c4f22c70a16a28a616e104c33}"
        KSU_REPO="${KSU_REPO:-https://github.com/SukiSU-Nova/SukiSU-Nova.git}"
        KSU_BRANCH="builtin-new"
        KSU_DIRNAME="SukiSU-Nova"
        ;;
        next)
        KSU_MODE="builtin"
        KSU_REF="${KSU_REF:-9629ddc1f9575f8bf3e46608e6228ca161b0ded4}"
        KSU_REPO="${KSU_REPO:-https://github.com/pershoot/KernelSU-Next.git}"
        KSU_BRANCH="dev-susfs"
        KSU_DIRNAME="KernelSU-Next"
        ;;
    finasu)
        KSU_MODE="builtin"
        FINASU_REF="${FINASU_REF:-v1.8.2}"
        FINASU_REPO="${FINASU_REPO:-https://github.com/LyraVoid/FinaSU.git}"
        FINASU_DIRNAME="FinaSU"
        ;;
    kazesu)
        KSU_MODE="builtin"
        KAZESU_REF="${KAZESU_REF:-6b9209f5d76b38c5f91ac28fa151c9736ec0da09}"
        KSU_DIRNAME="KernelSU"
        ;;
    none)
        KSU_MODE="none"
        ;;
    *)
        echo "KSU must be next, finasu, sukisu, kazesu or none" >&2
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

# --------------------------------------------------------- kernel branding

KERNEL_COMMIT="$(git -C "$KERNEL_DIR" rev-parse --short=12 HEAD)"

KERNEL_DIRTY=""
if [ -n "$(git -C "$KERNEL_DIR" status --porcelain --untracked-files=no)" ]; then
    KERNEL_DIRTY="-dirty"
fi

LOCALVERSION_SUFFIX="${LOCALVERSION_SUFFIX#-}"
LOCALVERSION_SUFFIX="${LOCALVERSION_SUFFIX:-MAJESTY}"

KERNEL_LOCALVERSION="-android15-8-g${KERNEL_COMMIT}${KERNEL_DIRTY}-${LOCALVERSION_SUFFIX}"

log "Kernel source commit: $KERNEL_COMMIT"
log "Kernel source status: ${KERNEL_DIRTY:-clean}"
log "Kernel release suffix: $KERNEL_LOCALVERSION"

# --------------------------------------------------------- toolchain

if [ -n "$CLANG_DIR" ]; then
    [ -x "$CLANG_DIR/bin/clang" ] || die "No clang found in $CLANG_DIR/bin"
    export PATH="$CLANG_DIR/bin:$PATH"
fi

command -v clang >/dev/null || die "clang not found"
command -v ld.lld >/dev/null || die "ld.lld not found"

log "Toolchain: $(clang --version | head -1)"
log "Root flavor: KSU=$KSU MODE=$KSU_MODE"

# --------------------------------------------------------- KSU source

KSU_SRC=""

fetch_ksu() {
    KSU_SRC="$KERNEL_DIR/$KSU_DIRNAME"

    if [ "$KSU" = sukisu ]; then
        if [ ! -d "$KSU_SRC/.git" ]; then
            log "Cloning SukiSU-Nova branch $KSU_BRANCH"
            git clone --quiet --single-branch \
                --branch "$KSU_BRANCH" "$KSU_REPO" "$KSU_SRC"
        else
            git -C "$KSU_SRC" remote set-url origin "$KSU_REPO"
            git -C "$KSU_SRC" fetch --quiet origin "$KSU_BRANCH"
        fi

        git -C "$KSU_SRC" checkout --quiet -B "$KSU_BRANCH" "$KSU_REF"

    elif [ "$KSU" = next ]; then
        if [ ! -d "$KSU_SRC/.git" ]; then
            log "Cloning KernelSU-Next SUSFS branch: $KSU_BRANCH"
            git clone --quiet --single-branch \
                --branch "$KSU_BRANCH" "$KSU_REPO" "$KSU_SRC"
        else
            git -C "$KSU_SRC" remote set-url origin "$KSU_REPO"
            git -C "$KSU_SRC" fetch --quiet origin "$KSU_BRANCH"
        fi

        git -C "$KSU_SRC" checkout --quiet "$KSU_REF"

    else
        if [ ! -d "$KSU_SRC/.git" ]; then
            log "Cloning $KSU_DIRNAME"
            git clone --quiet "$KSU_REPO" "$KSU_SRC"
        else
            git -C "$KSU_SRC" remote set-url origin "$KSU_REPO"
        fi

        git -C "$KSU_SRC" fetch --quiet --tags origin
        git -C "$KSU_SRC" checkout --quiet "$KSU_REF"
    fi

    log "$KSU_DIRNAME: $(git -C "$KSU_SRC" describe --tags --always)"
}
# --------------------------------------------------------- hooks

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
    ln -sfn "../$KSU_DIRNAME/kernel" \
        "$KERNEL_DIR/drivers/kernelsu"

    trap restore_hooks EXIT

    grep -q 'kernelsu/' "$KERNEL_DIR/drivers/Makefile" || \
        printf 'obj-$(CONFIG_KSU) += kernelsu/\n' \
        >> "$KERNEL_DIR/drivers/Makefile"

    grep -q 'drivers/kernelsu/Kconfig' "$KERNEL_DIR/drivers/Kconfig" || \
        sed -i '/^endmenu/i source "drivers/kernelsu/Kconfig"' \
        "$KERNEL_DIR/drivers/Kconfig"
}

# --------------------------------------------------------- FinaSU

setup_finasu() {
    FINASU_SRC="$ROOT/$FINASU_DIRNAME"

    remove_builtin

    if [ ! -d "$FINASU_SRC/.git" ]; then
        log "Cloning FinaSU $FINASU_REF"

        git clone --quiet --depth=1 \
            --branch "$FINASU_REF" \
            "$FINASU_REPO" "$FINASU_SRC"
    else
        git -C "$FINASU_SRC" fetch --quiet --tags origin
        git -C "$FINASU_SRC" checkout --quiet "$FINASU_REF"
    fi

    [ -f "$FINASU_SRC/kernel/setup.sh" ] || \
        die "FinaSU kernel/setup.sh not found"

    log "FinaSU source: $(git -C "$FINASU_SRC" describe --tags --always)"

    trap restore_hooks EXIT

    log "Running official FinaSU kernel setup"

    (
        cd "$KERNEL_DIR"
        FINASU_DIR="$FINASU_SRC" \
            "$FINASU_SRC/kernel/setup.sh" --dir "$FINASU_SRC"
    )
}

# --------------------------------------------------------- KazeSU

setup_kazesu() {
    log "Setting up KazeSU from official GitHub repository"

    remove_builtin

    KAZESU_REPO="https://github.com/KazeSU/KazeSU.git"
    KAZESU_SRC="$KERNEL_DIR/KernelSU"

    if [ -d "$KAZESU_SRC/.git" ]; then
        log "Updating existing KazeSU source"
        git -C "$KAZESU_SRC" remote set-url origin "$KAZESU_REPO"
        git -C "$KAZESU_SRC" fetch --quiet --tags origin
    else
        rm -rf "$KAZESU_SRC"
        log "Cloning KazeSU from GitHub"
        git clone --quiet "$KAZESU_REPO" "$KAZESU_SRC"
    fi

    if [ -n "$KAZESU_REF" ]; then
        log "Checking out KazeSU ref: $KAZESU_REF"
        git -C "$KAZESU_SRC" checkout --quiet "$KAZESU_REF"
    else
        LATEST_TAG=$(git -C "$KAZESU_SRC" tag --sort=-version:refname | head -n1)

        if [ -n "$LATEST_TAG" ]; then
            log "Using latest KazeSU tag: $LATEST_TAG"
            git -C "$KAZESU_SRC" checkout --quiet "$LATEST_TAG"
        else
            log "No tags found; using the default GitHub branch"
        fi
    fi

    [ -d "$KAZESU_SRC/kernel" ] || \
        die "KazeSU kernel directory not found"

    log "KazeSU version: $(git -C "$KAZESU_SRC" describe --tags --always)"

    setup_builtin

    log "KazeSU built-in integration completed"
}

# --------------------------------------------------------- select integration

if [ "$KSU" = finasu ]; then
    setup_finasu
    KSU_SRC="$ROOT/$FINASU_DIRNAME"
elif [ "$KSU" = kazesu ]; then
    setup_kazesu
    KSU_SRC="$KERNEL_DIR/$KSU_DIRNAME"
elif [ "$KSU" = none ]; then
    remove_builtin
else
    fetch_ksu
    setup_builtin
fi

# --------------------------------------------------------- SUSFS preparation

SUSFS_ENABLED=0

if [ "${SKIP_SUSFS:-0}" != 1 ]; then
    case "$KSU" in
        finasu|sukisu|next)
            SUSFS_ENABLED=1
            ;;
        kazesu)
            log "SUSFS skipped for KazeSU"
            ;;
    esac
fi

if [ "$SUSFS_ENABLED" = 1 ]; then
    log "Preparing SUSFS for $KSU"

    bash "$ROOT/scripts/susfs/prepare_susfs.sh" \
        "$KERNEL_DIR" "$KSU_SRC" "$KSU"
fi

# --------------------------------------------------------- build arguments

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

# --------------------------------------------------------- configuration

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
    kazesu)
        FRAGMENTS+=("$ROOT/scripts/configs/kazesu.configs")
        ;;
    next)
        FRAGMENTS+=("$ROOT/scripts/configs/ksu.config")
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

echo "==> Validating kernel configuration..."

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
        check_cfg SECURITY_DEFEX n

        if [ "$SUSFS_ENABLED" = 1 ]; then
            check_cfg KSU_SUSFS y
            check_cfg KSU_SUSFS_INLINE_HOOK y
            check_cfg KSU_SUSFS_PRIORITY_UID_FILTER y
        fi
        ;;
    kazesu)
        check_cfg KSU y
        check_cfg KPM y
        check_cfg KALLSYMS_ALL y
        check_cfg SECURITY_DEFEX n
        ;;
    none)
        check_cfg KSU undef
        ;;
       
    next)
        check_cfg KSU y
        check_cfg SECURITY_DEFEX n

        if [ "$SUSFS_ENABLED" = 1 ]; then
            check_cfg KSU_SUSFS y
            check_cfg KSU_SUSFS_PRIORITY_UID_FILTER y
        fi
        ;;
    *)
        check_cfg KSU y
        check_cfg SECURITY_DEFEX n
        ;;
esac

if [ "${CONFIG_ONLY:-0}" = 1 ]; then
    cp "$BUILD_OBJ/.config" "$DIST/kernel.config"
    log "CONFIG_ONLY=1: configuration generated"
    exit 0
fi

# --------------------------------------------------------- kernel build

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

# --------------------------------------------------------- build manifest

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
    echo "Compiler: $(clang --version | head -n1)"
    echo "Build date UTC: $(date -u +%Y-%m-%dT%H:%M:%SZ)"
    echo "Config SHA256:"
    sha256sum "$BUILD_OBJ/.config"
} > "$DIST/build-manifest.txt"

log "Build manifest generated: $DIST/build-manifest.txt"
