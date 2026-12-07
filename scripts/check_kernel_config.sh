
#!/usr/bin/env bash

set -euo pipefail

CONFIG_FILE="${1:-}"
ROOT_FLAVOR="${2:-}"

if [[ -z "$CONFIG_FILE" || -z "$ROOT_FLAVOR" ]]; then
    echo "Usage: $0 <kernel-config> <root-flavor>"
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

# Shared kernel requirements
check_config MODVERSIONS y
check_config KPROBES y
check_config OVERLAY_FS y
check_config TMPFS_XATTR y
check_config TMPFS_POSIX_ACL y

# Root-flavor requirements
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
        ;;
    sukisu|next)
        check_config KSU y
        check_config SECURITY_DEFEX n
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
