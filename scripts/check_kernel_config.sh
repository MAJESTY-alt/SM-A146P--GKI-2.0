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
KERNEL_DIR="${KERNEL_DIR:-$(cd "$SCRIPT_DIR/../kernel-6.6" && pwd)}"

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

check_config_any() {
    local name="$1"
    shift
    local actual

    actual="$(
        "$KERNEL_DIR/scripts/config" \
            --file "$CONFIG_FILE" \
            --state "$name"
    )"

    for expected in "$@"; do
        if [[ "$actual" == "$expected" ]]; then
            echo "OK: CONFIG_${name}=${actual}"
            return 0
        fi
    done

    echo "ERROR: CONFIG_${name}"
    echo "Expected one of: $*"
    echo "Actual: ${actual:-undefined}"
    return 1
}

echo "Checking Galaxy A14 5G kernel configuration..."
echo "Root flavor: $ROOT_FLAVOR"
echo "SUSFS enabled: $SUSFS_ENABLED"

if [[ "$ROOT_FLAVOR" == "bakasu" && "$SUSFS_ENABLED" != "1" ]]; then
    echo "ERROR: BakaSU's checked-in integration requires SUSFS."
    exit 1
fi

check_config SECURITY_SELINUX y
check_config DM_VERITY y
check_config WT_SECURITY_MODULE m
check_config WT_SECUREBOOT_FUSE m
check_config_any SECURITY_DSMS n undef
check_config_any FIVE n undef
check_config_any PROCA n undef
check_config_any SECURITY_KUMIHO n undef
check_config_any RKP undef
check_config_any RKP_NS_PROT undef
check_config_any KDP undef
check_config_any KDP_NS undef
check_config_any CFP undef
check_config_any KNOX_NCM undef

case "$ROOT_FLAVOR" in
    none)
        check_config SECURITY_DEFEX y
        check_config SECURITY_DEFEX_USER y
        ;;
    next|finasu|sukisu|kazesu|bakasu)
        check_config SECURITY_DEFEX n
        check_config_any SECURITY_DEFEX_USER n undef
        ;;
    *)
        echo "ERROR: Unknown root flavor: $ROOT_FLAVOR"
        exit 1
        ;;
esac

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
        ;;

    finasu)
        check_config KSU y
        check_config KALLSYMS_ALL y
        check_config EXT4_FS y
        check_config HEADERS_INSTALL y

        if [[ "$SUSFS_ENABLED" == "1" ]]; then
            check_config KSU_SUSFS y
            check_config KSU_SUSFS_PRIORITY_UID_FILTER y
        fi
        ;;

    sukisu)
        check_config KSU y
        check_config EXT4_FS y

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
        check_config KALLSYMS_ALL y
        check_config KPROBES y
        check_config EXT4_FS y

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
        ;;

    next)
        check_config KSU y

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
esac

if [[ "$SUSFS_ENABLED" != "1" && "$ROOT_FLAVOR" != "bakasu" ]]; then
    check_config_any KSU_SUSFS n undef
fi

echo
echo "All configuration checks passed for $ROOT_FLAVOR."
