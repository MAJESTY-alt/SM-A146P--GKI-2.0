#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
KERNEL_DIR="${KERNEL_DIR:-$ROOT/kernel-6.6}"
CONFIG_FILE="${1:?Usage: $0 <generated-kernel-config>}"

die() {
    printf 'ERROR: %s\n' "$*" >&2
    exit 1
}

check_config() {
    local symbol="$1" expected="$2" actual
    actual="$("$KERNEL_DIR/scripts/config" --file "$CONFIG_FILE" --state "$symbol")"
    [[ "$actual" == "$expected" ]] ||
        die "Requested CONFIG_${symbol}=${expected}, but final .config has ${actual:-undefined}; dependency or source support is unavailable"
}

check_config_disabled() {
    local symbol="$1" actual
    actual="$("$KERNEL_DIR/scripts/config" --file "$CONFIG_FILE" --state "$symbol")"
    [[ "$actual" == "n" || "$actual" == "undef" || -z "$actual" ]] ||
        die "Expected CONFIG_${symbol} to be disabled, but final .config has $actual"
}

case "${LTO_MODE:-default}" in
    default) ;;
    none)
        check_config LTO_NONE y
        check_config_disabled LTO_CLANG_THIN
        check_config_disabled LTO_CLANG_FULL
        ;;
    thin)
        check_config LTO_CLANG_THIN y
        check_config_disabled LTO_CLANG_FULL
        ;;
    full)
        check_config LTO_CLANG_FULL y
        check_config_disabled LTO_CLANG_THIN
        ;;
    *) die "Invalid LTO_MODE '${LTO_MODE}'" ;;
esac

if [[ "${MEMORY_PROFILE:-default}" == "expanded" ]]; then
    check_config SWAP y
    check_config KSM y
    check_config COMPACTION y
fi

if [[ "${STORAGE_PROFILE:-default}" == "expanded" ]]; then
    check_config MQ_IOSCHED_DEADLINE y
    check_config MQ_IOSCHED_KYBER y
    check_config IOSCHED_BFQ y
    check_config NTFS3_FS y
fi

if [[ "${NETWORK_PROFILE:-default}" == "expanded" ]]; then
    check_config TCP_CONG_BBR y
    check_config TCP_CONG_CUBIC y
    check_config TCP_CONG_WESTWOOD y
fi

if [[ "${DEBUGGING_PROFILE:-default}" == "expanded" ]]; then
    check_config FTRACE y
    check_config FUNCTION_TRACER y
    check_config KPROBE_EVENTS y
    check_config KALLSYMS_ALL y
fi

if [[ "${FEATURE_ZRAM_WRITEBACK:-true}" == "true" ]]; then
    if [[ "${KERNEL_SOURCE:-6.6.89}" == "6.6.127" ]]; then
        check_config ZRAM m
    else
        check_config ZRAM y
    fi
    check_config ZRAM_WRITEBACK y
else
    check_config ZRAM m
    check_config ZRAM_WRITEBACK n
fi

if [[ "${FEATURE_IPV6_NAT_IPSET:-false}" == "true" ]]; then
    check_config IPV6 y
    check_config IP6_NF_NAT y
    check_config IP_SET y
else
    check_config IP6_NF_NAT n
    if [[ "${FEATURE_DROIDSPACES:-false}" != "true" ]]; then
        check_config IP_SET n
    fi
fi

if [[ "${FEATURE_TTL:-false}" == "true" ]]; then
    check_config IP_NF_TARGET_TTL y
    check_config NETFILTER_XT_TARGET_HL y
else
    check_config IP_NF_TARGET_TTL n
    check_config NETFILTER_XT_TARGET_HL n
fi

if [[ "${FEATURE_DROIDSPACES:-false}" == "true" ]]; then
    for symbol in \
        SYSVIPC POSIX_MQUEUE IPC_NS PID_NS USER_NS DEVTMPFS \
        NETFILTER_XT_MATCH_ADDRTYPE NETFILTER_XT_TARGET_LOG \
        IP_NF_TARGET_REJECT IP6_NF_TARGET_REJECT NETFILTER_XT_MATCH_RECENT \
        IP_SET IP_SET_HASH_IP IP_SET_HASH_NET NETFILTER_XT_SET; do
        check_config "$symbol" y
    done
fi

if [[ "${FEATURE_NOMOUNT:-false}" == "true" ]]; then
    check_config NOMOUNT y
else
    check_config_disabled NOMOUNT
fi

if [[ "${FEATURE_SUSFS:-true}" == "false" ]]; then
    case "${KSU:-next}" in
        next|finasu|sukisu)
            check_config KSU_SUSFS n
            if [[ "${KSU:-next}" == "sukisu" ]]; then
                check_config KSU_SUSFS_INLINE_HOOK n
            fi
            ;;
        kazesu|none) ;;
        bakasu)
            die "BakaSU's checked-in integration requires SUSFS"
            ;;
        *)
            die "Cannot verify SUSFS selection for root manager '${KSU}'"
            ;;
    esac
fi

printf 'Optional feature selections verified against %s\n' "$CONFIG_FILE"
