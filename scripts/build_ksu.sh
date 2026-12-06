
#!/usr/bin/env bash
# Galaxy A14 5G GKI 2.0 kernel builder
# Root flavors: SukiSU, KernelSU-Next, FinaSU, KazeSU, host, none.

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
KERNEL_DIR="$ROOT/kernel-6.6"
DM_DIR="$ROOT/kernel/kernel_device_modules-6.6"
KMI="android15-6.6"

KSU="${KSU:-sukisu}"

case "$KSU" in
    sukisu)
        KSU_MODE="${KSU_MODE:-lkm}"
        KSU_REF="${KSU_REF:-v3.0.0}"
        KSU_REPO="${KSU_REPO:-https://github.com/SukiSU-Ultra/SukiSU-Ultra.git}"
        KSU_DIRNAME="SukiSU-Ultra"
        ;;
    next)
        KSU_MODE="${KSU_MODE:-builtin}"
        KSU_REF="${KSU_REF:-v3.4.2}"
        KSU_REPO="${KSU_REPO:-https://github.com/KernelSU-Next/KernelSU-Next.git}"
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
    host)
        KSU_MODE="host"
        ;;
    none)
        KSU_MODE="none"
        ;;
    *)
        echo "KSU must be sukisu, next, finasu, kazesu, host or none" >&2
        exit 1
        ;;
esac

case "$KSU_MODE" in
    lkm|builtin|host|none) ;;
    *)
        echo "KSU_MODE must be lkm or builtin" >&2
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

    if [ ! -d "$KSU_SRC/.git" ]; then
        log "Cloning $KSU_DIRNAME"
        git clone --quiet "$KSU_REPO" "$KSU_SRC"
    fi

    git -C "$KSU_SRC" fetch --quiet --tags origin
    git -C "$KSU_SRC" checkout --quiet "$KSU_REF"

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
elif [ "$KSU" = kazesu ]; then
    setup_kazesu
else
    case "$KSU_MODE" in
        builtin)
            fetch_ksu
            setup_builtin
            ;;
        lkm)
            fetch_ksu
            remove_builtin
            ;;
        host)
            remove_builtin
            ;;
        none)
            remove_builtin
            ;;
    esac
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
    LOCALVERSION="$LOCALVERSION_SUFFIX"
    -j"$JOBS"
)

# Official FinaSU Manager signature.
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

if [ "$KSU" = finasu ]; then
    FRAGMENTS+=("$ROOT/scripts/configs/finasu.config")
elif [ "$KSU" = kazesu ]; then
    FRAGMENTS+=("$ROOT/scripts/configs/kazesu.configs")
elif [ "$KSU_MODE" = builtin ]; then
    FRAGMENTS+=("$ROOT/scripts/configs/ksu.config")
fi

[ "$KSU_MODE" = host ] && \
    FRAGMENTS+=("$ROOT/scripts/configs/lkm-host.config")

[ -n "$EXTRA_CONFIG" ] && FRAGMENTS+=("$EXTRA_CONFIG")

log "Generating kernel configuration"

KCONFIG_CONFIG="$BUILD_OBJ/.config" \
    "$KERNEL_DIR/scripts/kconfig/merge_config.sh" \
    -m -O "$BUILD_OBJ" "${FRAGMENTS[@]}" >/dev/null

make "${MAKE_ARGS[@]}" olddefconfig >/dev/null

check_cfg() {
    local got

    got=$("$KERNEL_DIR/scripts/config" \
        --file "$BUILD_OBJ/.config" --state "$1")

    [ "$got" = "$2" ] || \
        die "CONFIG_$1=$got (expected $2)"
}

check_cfg MODVERSIONS y
check_cfg KPROBES y

case "$KSU" in
    finasu)
        check_cfg KSU y
        check_cfg KALLSYMS_ALL y
        check_cfg EXT4_FS y
        check_cfg HEADERS_INSTALL y
        check_cfg SECURITY_DEFEX n
        ;;
    kazesu)
        check_cfg KSU y
        check_cfg KPM y
        check_cfg KALLSYMS_ALL y
        check_cfg SECURITY_DEFEX n
        ;;
    *)
        case "$KSU_MODE" in
            builtin)
                check_cfg KSU y
                check_cfg SECURITY_DEFEX n
                ;;
            host)
                check_cfg KSU undef
                check_cfg SECURITY_DEFEX n
                check_cfg MODULE_SIG_FORCE n
                ;;
            *)
                check_cfg KSU undef
                ;;
        esac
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

# --------------------------------------------------------- LKM build

if [ "$KSU_MODE" = lkm ]; then
    log "Building kernelsu.ko ($KSU_DIRNAME)"

    cp "$BUILD_OBJ/vmlinux.symvers" "$BUILD_OBJ/Module.symvers"

    make "${MAKE_ARGS[@]}" modules_prepare >/dev/null

    KO_SRC="$KSU_SRC/kernel"

    KSU_ARGS=(CONFIG_KSU=m KBUILD_MODPOST_WARN=1)

    [ "$KSU" = sukisu ] && KSU_ARGS+=(CONFIG_KPM=y)

    make "${MAKE_ARGS[@]}" M="$KO_SRC" \
        "${KSU_ARGS[@]}" clean >/dev/null 2>&1 || true

    make "${MAKE_ARGS[@]}" M="$KO_SRC" \
        "${KSU_ARGS[@]}" modules

    KO="$DIST/${KMI}_kernelsu.ko"

    cp "$KO_SRC/kernelsu.ko" "$KO"
    llvm-strip -d "$KO"

    : > "$BUILD_OBJ/empty"

    llvm-objcopy --update-section \
        __versions="$BUILD_OBJ/empty" "$KO"

    if [ -f "$KO_SRC/tools/check_symbol.c" ]; then
        cc -O2 -o "$BUILD_OBJ/check_symbol" \
            "$KO_SRC/tools/check_symbol.c"

        "$BUILD_OBJ/check_symbol" "$KO" "$BUILD_OBJ/vmlinux"
    fi

    HASH=$("$KERNEL_DIR/scripts/config" \
        --file "$BUILD_OBJ/.config" --state MODULE_SIG_HASH)

    "$BUILD_OBJ/scripts/sign-file" "$HASH" \
        "$DM_DIR/certs/mtk_signing_key.pem" \
        "$BUILD_OBJ/certs/signing_key.x509" "$KO"

    VERMAGIC=$(grep -a -o -m1 \
        'vermagic=[[:print:]]*' "$KO" || true)

    log "kernelsu.ko ready: $VERMAGIC"
fi

log "Build complete: $RELEASE"
ls -la "$DIST"
