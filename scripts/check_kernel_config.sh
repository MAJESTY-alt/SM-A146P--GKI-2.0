
#!/usr/bin/env bash
set -euo pipefail

CONFIG_FILE="${1:-}"
ROOT_FLAVOR="${2:-}"
SUSFS_ENABLED="${3:-1}"

if [[ -z "$CONFIG_FILE" || -z "$ROOT_FLAVOR" ]]; then
    echo "Usage: $0 <kernel-config> <root-flavor> [susfs-enabled]"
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

echo "Checking Galaxy A14 5G kernel configuration..."
echo "Root flavor: $ROOT_FLAVOR"
echo "SUSFS enabled: $SUSFS_ENABLED"

check_config MODVERSIONS y
check_config KPROBES y
check_config OVERLAY_FS y
check_config TMPFS_XATTR y
check_config TMPFS_POSIX_ACL y

case "$ROOT_FLAVOR" in
    kazesu)
        check_config KSU y
        check_config KPM y
        check_config KALLSYMS_ALL y
        check_config SECURITY_DEFEX n
        ;;

    finasu)
        check_config KSU y
        check_config KALLSYMS_ALL y
        check_config EXT4_FS y
        check_config HEADERS_INSTALL y
        check_config SECURITY_DEFEX n

        if [[ "$SUSFS_ENABLED" == "1" ]]; then
            check_config KSU_SUSFS y
            check_config KSU_SUSFS_PRIORITY_UID_FILTER y
        fi
        ;;

    sukisu)
        check_config KSU y
        check_config EXT4_FS y
        check_config SECURITY_DEFEX n

        if [[ "$SUSFS_ENABLED" == "1" ]]; then
            check_config KSU_SUSFS y
            check_config KSU_SUSFS_INLINE_HOOK y
            check_config KSU_SUSFS_PRIORITY_UID_FILTER y
        fi
        ;;
    
    bakasu)
        check_config KSU y
        check_config KSU_SUSFS y
        check_config KSU_TRACEPOINT_HOOK n
        check_config KSU_SUSFS_SUS_PATH y
        check_config KSU_SUSFS_SUS_MOUNT y
        check_config KSU_SUSFS_SUS_KSTAT y
        check_config KSU_SUSFS_SPOOF_UNAME y
        check_config KSU_SUSFS_ENABLE_LOG y
        check_config KSU_SUSFS_HIDE_KSU_SUSFS_SYMBOLS y
        check_config KSU_SUSFS_SPOOF_CMDLINE_OR_BOOTCONFIG y
        check_config KSU_SUSFS_OPEN_REDIRECT y
        check_config KSU_SUSFS_SUS_MAP y
        check_config KSU_SUSFS_PRIORITY_UID_FILTER y
        check_config KALLSYMS_ALL y
        check_config KPROBES y
        check_config EXT4_FS y
        check_config SECURITY_DEFEX n
        ;;

    next)
        check_config KSU y
        check_config SECURITY_DEFEX n

        if [[ "$SUSFS_ENABLED" == "1" ]]; then
            check_config KSU_SUSFS y
            check_config KSU_SUSFS_SUS_PATH y
            check_config KSU_SUSFS_SUS_MOUNT y
            check_config KSU_SUSFS_SUS_KSTAT y
            check_config KSU_SUSFS_SPOOF_UNAME y
            check_config KSU_SUSFS_ENABLE_LOG y
            check_config KSU_SUSFS_HIDE_KSU_SUSFS_SYMBOLS y
            check_config KSU_SUSFS_SPOOF_CMDLINE_OR_BOOTCONFIG y
            check_config KSU_SUSFS_OPEN_REDIRECT y
            check_config KSU_SUSFS_SUS_MAP y
            check_config KSU_SUSFS_PRIORITY_UID_FILTER y
        fi
        ;;

    none)
        check_config KSU undef
        ;;

    *)
        echo "ERROR: Unknown root flavor: $ROOT_FLAVOR"
        exit 1
        ;;
esac

echo
echo "All configuration checks passed for $ROOT_FLAVOR."
