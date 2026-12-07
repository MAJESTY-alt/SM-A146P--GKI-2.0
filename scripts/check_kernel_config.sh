
#!/usr/bin/env bash

set -euo pipefail

CONFIG_FILE="${1:-}"

if [[ -z "$CONFIG_FILE" ]]; then
    echo "Usage: $0 <kernel-config>"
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
        echo "Actual:   ${actual:-undefined}"
        return 1
    fi

    echo "OK: CONFIG_${name}=${expected}"
}

echo "Checking Galaxy A14 5G kernel configuration..."

check_config MODVERSIONS y
check_config KPROBES y
check_config OVERLAY_FS y
check_config TMPFS_XATTR y
check_config TMPFS_POSIX_ACL y

echo
echo "Kernel configuration checks passed."
