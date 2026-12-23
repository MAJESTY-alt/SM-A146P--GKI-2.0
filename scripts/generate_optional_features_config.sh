#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
KERNEL_DIR="${KERNEL_DIR:-$ROOT/kernel-6.6}"
DM_DIR="${DM_DIR:-$ROOT/kernel/kernel_device_modules-6.6}"
OUTPUT="${1:?Usage: $0 <output-config-fragment>}"

LTO_MODE="${LTO_MODE:-default}"
MEMORY_PROFILE="${MEMORY_PROFILE:-default}"
STORAGE_PROFILE="${STORAGE_PROFILE:-default}"
NETWORK_PROFILE="${NETWORK_PROFILE:-default}"
DEBUGGING_PROFILE="${DEBUGGING_PROFILE:-default}"
FEATURE_SUSFS="${FEATURE_SUSFS:-true}"
FEATURE_DROIDSPACES="${FEATURE_DROIDSPACES:-false}"
FEATURE_NOMOUNT="${FEATURE_NOMOUNT:-false}"
FEATURE_ZRAM_WRITEBACK="${FEATURE_ZRAM_WRITEBACK:-true}"
FEATURE_IPV6_NAT_IPSET="${FEATURE_IPV6_NAT_IPSET:-false}"
FEATURE_TTL="${FEATURE_TTL:-false}"
KSU="${KSU:-next}"
KERNEL_SOURCE="${KERNEL_SOURCE:-6.6.89}"

die() {
    printf 'ERROR: %s\n' "$*" >&2
    exit 1
}

check_choice() {
    local name="$1" value="$2"
    shift 2
    local allowed

    for allowed in "$@"; do
        [[ "$value" == "$allowed" ]] && return 0
    done
    die "Invalid $name '$value' (allowed: $*)"
}

check_boolean() {
    case "$2" in
        true|false) ;;
        *) die "Invalid $1 '$2' (expected true or false)" ;;
    esac
}

assert_symbol() {
    local symbol="$1"
    if ! grep -R -q -E "^(menu)?config[[:space:]]+${symbol}([[:space:]]|$)" \
        --include='Kconfig*' "$KERNEL_DIR" "$DM_DIR"; then
        die "CONFIG_${symbol} has no Kconfig definition in the checked kernel sources"
    fi
}

set_symbol() {
    local symbol="$1" value="$2"
    assert_symbol "$symbol"
    if [[ "$value" == "n" ]]; then
        printf '# CONFIG_%s is not set\n' "$symbol" >> "$OUTPUT"
    else
        printf 'CONFIG_%s=%s\n' "$symbol" "$value" >> "$OUTPUT"
    fi
}

check_choice LTO_MODE "$LTO_MODE" default none thin full
check_choice MEMORY_PROFILE "$MEMORY_PROFILE" default expanded
check_choice STORAGE_PROFILE "$STORAGE_PROFILE" default expanded
check_choice NETWORK_PROFILE "$NETWORK_PROFILE" default expanded
check_choice DEBUGGING_PROFILE "$DEBUGGING_PROFILE" default expanded
check_boolean FEATURE_SUSFS "$FEATURE_SUSFS"
check_boolean FEATURE_DROIDSPACES "$FEATURE_DROIDSPACES"
check_boolean FEATURE_NOMOUNT "$FEATURE_NOMOUNT"
check_boolean FEATURE_ZRAM_WRITEBACK "$FEATURE_ZRAM_WRITEBACK"
check_boolean FEATURE_IPV6_NAT_IPSET "$FEATURE_IPV6_NAT_IPSET"
check_boolean FEATURE_TTL "$FEATURE_TTL"

if [[ "$KSU" == "bakasu" && "$FEATURE_SUSFS" == "false" ]]; then
    die "BakaSU's checked-in integration requires SUSFS; disable SUSFS only with another root manager"
fi

mkdir -p "$(dirname "$OUTPUT")"
: > "$OUTPUT"

case "$LTO_MODE" in
    default) ;;
    none)
        set_symbol LTO_NONE y
        set_symbol LTO_CLANG_THIN n
        set_symbol LTO_CLANG_FULL n
        ;;
    thin)
        set_symbol LTO_NONE n
        set_symbol LTO_CLANG_THIN y
        set_symbol LTO_CLANG_FULL n
        ;;
    full)
        set_symbol LTO_NONE n
        set_symbol LTO_CLANG_THIN n
        set_symbol LTO_CLANG_FULL y
        ;;
esac

if [[ "$MEMORY_PROFILE" == "expanded" ]]; then
    set_symbol SWAP y
    set_symbol KSM y
    set_symbol COMPACTION y
fi

if [[ "$STORAGE_PROFILE" == "expanded" ]]; then
    set_symbol MQ_IOSCHED_DEADLINE y
    set_symbol MQ_IOSCHED_KYBER y
    set_symbol IOSCHED_BFQ y
    set_symbol NTFS3_FS y
fi

if [[ "$NETWORK_PROFILE" == "expanded" ]]; then
    set_symbol TCP_CONG_BBR y
    set_symbol TCP_CONG_CUBIC y
    set_symbol TCP_CONG_WESTWOOD y
fi

if [[ "$DEBUGGING_PROFILE" == "expanded" ]]; then
    set_symbol FTRACE y
    set_symbol FUNCTION_TRACER y
    set_symbol KPROBE_EVENTS y
    set_symbol KALLSYMS_ALL y
fi

if [[ "$FEATURE_ZRAM_WRITEBACK" == "true" ]]; then
    if [[ "$KERNEL_SOURCE" == "6.6.127" ]]; then
        set_symbol ZRAM m
    else
        set_symbol ZRAM y
    fi
    set_symbol ZRAM_WRITEBACK y
else
    set_symbol ZRAM m
    set_symbol ZRAM_WRITEBACK n
fi

if [[ "$FEATURE_IPV6_NAT_IPSET" == "true" ]]; then
    set_symbol IPV6 y
    set_symbol IP6_NF_NAT y
    set_symbol IP_SET y
else
    set_symbol IP6_NF_NAT n
    set_symbol IP_SET n
fi

if [[ "$FEATURE_TTL" == "true" ]]; then
    set_symbol IP_NF_TARGET_TTL y
    set_symbol NETFILTER_XT_TARGET_HL y
else
    set_symbol IP_NF_TARGET_TTL n
    set_symbol NETFILTER_XT_TARGET_HL n
fi

if [[ "$FEATURE_DROIDSPACES" == "true" ]]; then
    set_symbol SYSVIPC y
    set_symbol POSIX_MQUEUE y
    set_symbol IPC_NS y
    set_symbol PID_NS y
    set_symbol USER_NS y
    set_symbol DEVTMPFS y
    set_symbol NETFILTER_XT_MATCH_ADDRTYPE y
    set_symbol NETFILTER_XT_TARGET_LOG y
    set_symbol IP_NF_TARGET_REJECT y
    set_symbol IP6_NF_TARGET_REJECT y
    set_symbol NETFILTER_XT_MATCH_RECENT y
    set_symbol IP_SET y
    set_symbol IP_SET_HASH_IP y
    set_symbol IP_SET_HASH_NET y
    set_symbol NETFILTER_XT_SET y
fi

if [[ "$FEATURE_NOMOUNT" == "true" ]]; then
    printf 'CONFIG_NOMOUNT=y\n' >> "$OUTPUT"
else
    printf '# CONFIG_NOMOUNT is not set\n' >> "$OUTPUT"
fi

if [[ "$FEATURE_SUSFS" == "false" && "$KSU" != "kazesu" && "$KSU" != "none" ]]; then
    for symbol in \
        KSU_SUSFS KSU_SUSFS_SUS_PATH KSU_SUSFS_SUS_MOUNT \
        KSU_SUSFS_SUS_KSTAT KSU_SUSFS_SPOOF_UNAME KSU_SUSFS_ENABLE_LOG \
        KSU_SUSFS_HIDE_KSU_SUSFS_SYMBOLS \
        KSU_SUSFS_SPOOF_CMDLINE_OR_BOOTCONFIG KSU_SUSFS_OPEN_REDIRECT \
        KSU_SUSFS_SUS_MAP KSU_SUSFS_PRIORITY_UID_FILTER \
        KSU_SUSFS_INLINE_HOOK; do
        printf '# CONFIG_%s is not set\n' "$symbol" >> "$OUTPUT"
    done
fi

printf 'Generated optional feature fragment: %s\n' "$OUTPUT"
