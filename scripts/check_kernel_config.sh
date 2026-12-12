
#!/usr/bin/env bash
set -euo pipefail

CONFIG_FILE="${1:-}"
ROOT_FLAVOR="${2:-}"
SUSFS_ENABLED="${3:-0}"
ROOT_MODE="${4:-builtin}"

if [[ -z "$CONFIG_FILE" || -z "$ROOT_FLAVOR" ]]; then
    echo "Usage: $0 <kernel-config> <root-flavor> [susfs-enabled] [builtin|lkm]"
    exit 1
fi

if [[ ! -f "$CONFIG_FILE" ]]; then
    echo "ERROR: Kernel config not found: $CONFIG_FILE"
    exit 1
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
KERNEL_DIR="$(cd "$SCRIPT_DIR/../kernel-6.6" && pwd)"

check_config() {
    local name="$1"
    local expected="$2"
    local actual

    actual="$(
        "$KERNEL_DIR/scripts/config" \
            --file "$CONFIG_FILE" \
            --state "$name"
    )"

    if [[ "$actual" != "$expected" ]]; then
        echo "ERROR: CONFIG_${name}"
        echo "Expected: ${expected}"
        echo "Actual: ${actual:-undefined}"
        return 1
    fi

    echo "OK: CONFIG_${name}=${expected}"
}

case "$ROOT_MODE" in
    builtin) EXPECTED_KSU="y" ;;
    lkm) EXPECTED_KSU="m" ;;
    *)
        echo "ERROR: Unknown root mode: $ROOT_MODE"
        exit 1
        ;;
esac

echo "Checking Galaxy A14 5G kernel configuration..."
echo "Root flavor: $ROOT_FLAVOR"
echo "Root mode: $ROOT_MODE"
echo "SUSFS enabled: $SUSFS_ENABLED"

check_config MODVERSIONS y
check_config KPROBES y
check_config OVERLAY_FS y
check_config TMPFS_XATTR y
check_config TMPFS_POSIX_ACL y
check_config KSU "$EXPECTED_KSU"

if [[ "$ROOT_MODE" == "lkm" ]]; then
    check_config MODULES y
    check_config MODULE_UNLOAD y
    check_config KALLSYMS y
    check_config KALLSYMS_ALL y
fi

case "$ROOT_FLAVOR" in
    finasu)
        check_config KALLSYMS_ALL y
        check_config EXT4_FS y
        check_config HEADERS_INSTALL y
        check_config SECURITY_DEFEX n
        ;;

    sukisu)
        check_config EXT4_FS y
        check_config SECURITY_DEFEX n

        if [[ "$ROOT_MODE" == "lkm" ]]; then
            check_config KALLSYMS_ALL y
        fi
        ;;

    *)
        echo "ERROR: Unknown root flavor: $ROOT_FLAVOR"
        exit 1
        ;;
esac

if [[ "$SUSFS_ENABLED" == "1" ]]; then
    if [[ "$ROOT_MODE" == "lkm" ]]; then
        echo "ERROR: SUSFS cannot be enabled in this LKM configuration."
        exit 1
    fi

    check_config KSU_SUSFS y
    check_config KSU_SUSFS_PRIORITY_UID_FILTER y

    if [[ "$ROOT_FLAVOR" == "sukisu" ]]; then
        check_config KSU_SUSFS_INLINE_HOOK y
    fi
fi

echo
echo "All configuration checks passed for $ROOT_FLAVOR ($ROOT_MODE)."
