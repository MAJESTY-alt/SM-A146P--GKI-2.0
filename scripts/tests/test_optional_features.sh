#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
GENERATOR="$ROOT/scripts/generate_optional_features_config.sh"
TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

run_generator() {
    local output="$1"
    shift
    env "$@" bash "$GENERATOR" "$output"
}

run_generator "$TMP_DIR/default.config" \
    KSU=next LTO_MODE=default MEMORY_PROFILE=default \
    STORAGE_PROFILE=default NETWORK_PROFILE=default DEBUGGING_PROFILE=default \
    FEATURE_SUSFS=true FEATURE_DROIDSPACES=false FEATURE_NOMOUNT=false \
    FEATURE_IPV6_NAT_IPSET=false FEATURE_TTL=false

grep -q '^CONFIG_ZRAM=y$' "$TMP_DIR/default.config"
grep -q '^CONFIG_ZSMALLOC=y$' "$TMP_DIR/default.config"
grep -q '^CONFIG_ZRAM_WRITEBACK=y$' "$TMP_DIR/default.config"
grep -q '^# CONFIG_IP6_NF_NAT is not set$' "$TMP_DIR/default.config"
grep -q '^# CONFIG_IP_NF_TARGET_TTL is not set$' "$TMP_DIR/default.config"
! grep -q '^CONFIG_SYSVIPC=y$' "$TMP_DIR/default.config"
! grep -q '^CONFIG_IP_SET_HASH_IP=y$' "$TMP_DIR/default.config"
grep -q '^# CONFIG_NOMOUNT is not set$' "$TMP_DIR/default.config"

run_generator "$TMP_DIR/kleaf.config" \
    KERNEL_SOURCE=6.6.127 KSU=next LTO_MODE=default \
    MEMORY_PROFILE=default STORAGE_PROFILE=default NETWORK_PROFILE=default \
    DEBUGGING_PROFILE=default FEATURE_SUSFS=true FEATURE_DROIDSPACES=false \
    FEATURE_NOMOUNT=false \
    FEATURE_IPV6_NAT_IPSET=false FEATURE_TTL=false

grep -q '^CONFIG_ZRAM=y$' "$TMP_DIR/kleaf.config"
grep -q '^CONFIG_ZSMALLOC=y$' "$TMP_DIR/kleaf.config"
grep -q '^CONFIG_ZRAM_WRITEBACK=y$' "$TMP_DIR/kleaf.config"

cat > "$TMP_DIR/kleaf-final.config" <<'CONFIG'
CONFIG_ZRAM=y
CONFIG_ZSMALLOC=y
CONFIG_ZRAM_WRITEBACK=y
# CONFIG_IP6_NF_NAT is not set
# CONFIG_IP_SET is not set
# CONFIG_IP_NF_TARGET_TTL is not set
# CONFIG_NETFILTER_XT_TARGET_HL is not set
# CONFIG_NOMOUNT is not set
CONFIG
KERNEL_SOURCE=6.6.127 \
    bash "$ROOT/scripts/verify_optional_features_config.sh" "$TMP_DIR/kleaf-final.config"
KERNEL_SOURCE=6.6.89 \
    bash "$ROOT/scripts/verify_optional_features_config.sh" "$TMP_DIR/kleaf-final.config"

cat > "$TMP_DIR/module-zram.config" <<'CONFIG'
CONFIG_ZRAM=m
CONFIG_ZSMALLOC=m
CONFIG_ZRAM_WRITEBACK=y
# CONFIG_IP6_NF_NAT is not set
# CONFIG_IP_SET is not set
# CONFIG_IP_NF_TARGET_TTL is not set
# CONFIG_NETFILTER_XT_TARGET_HL is not set
# CONFIG_NOMOUNT is not set
CONFIG
for source in 6.6.89 6.6.127; do
    if KERNEL_SOURCE="$source" \
        bash "$ROOT/scripts/verify_optional_features_config.sh" \
            "$TMP_DIR/module-zram.config" 2>/dev/null; then
        echo "Expected $source module-mode ZRAM config to fail verification" >&2
        exit 1
    fi
done

run_generator "$TMP_DIR/expanded.config" \
    KSU=sukisu LTO_MODE=thin MEMORY_PROFILE=expanded \
    STORAGE_PROFILE=expanded NETWORK_PROFILE=expanded DEBUGGING_PROFILE=expanded \
    FEATURE_SUSFS=false FEATURE_DROIDSPACES=true FEATURE_NOMOUNT=true \
    FEATURE_IPV6_NAT_IPSET=true FEATURE_TTL=true

grep -q '^CONFIG_LTO_CLANG_THIN=y$' "$TMP_DIR/expanded.config"
grep -q '^CONFIG_KSM=y$' "$TMP_DIR/expanded.config"
grep -q '^CONFIG_IOSCHED_BFQ=y$' "$TMP_DIR/expanded.config"
grep -q '^CONFIG_TCP_CONG_WESTWOOD=y$' "$TMP_DIR/expanded.config"
grep -q '^CONFIG_FUNCTION_TRACER=y$' "$TMP_DIR/expanded.config"
grep -q '^CONFIG_ZRAM=y$' "$TMP_DIR/expanded.config"
grep -q '^CONFIG_ZSMALLOC=y$' "$TMP_DIR/expanded.config"
grep -q '^CONFIG_ZRAM_WRITEBACK=y$' "$TMP_DIR/expanded.config"
grep -q '^CONFIG_IP6_NF_NAT=y$' "$TMP_DIR/expanded.config"
grep -q '^CONFIG_IP_SET=y$' "$TMP_DIR/expanded.config"
grep -q '^CONFIG_IP_NF_TARGET_TTL=y$' "$TMP_DIR/expanded.config"
grep -q '^# CONFIG_KSU_SUSFS is not set$' "$TMP_DIR/expanded.config"
grep -q '^CONFIG_SYSVIPC=y$' "$TMP_DIR/expanded.config"
grep -q '^CONFIG_IP_SET_HASH_IP=y$' "$TMP_DIR/expanded.config"
grep -q '^CONFIG_NOMOUNT=y$' "$TMP_DIR/expanded.config"

run_generator "$TMP_DIR/droidspaces-only.config" \
    KSU=next LTO_MODE=default MEMORY_PROFILE=default \
    STORAGE_PROFILE=default NETWORK_PROFILE=default DEBUGGING_PROFILE=default \
    FEATURE_SUSFS=true FEATURE_DROIDSPACES=true FEATURE_NOMOUNT=false \
    FEATURE_IPV6_NAT_IPSET=false FEATURE_TTL=false

grep -q '^CONFIG_SYSVIPC=y$' "$TMP_DIR/droidspaces-only.config"
grep -q '^# CONFIG_NOMOUNT is not set$' "$TMP_DIR/droidspaces-only.config"

run_generator "$TMP_DIR/nomount-only.config" \
    KSU=next LTO_MODE=default MEMORY_PROFILE=default \
    STORAGE_PROFILE=default NETWORK_PROFILE=default DEBUGGING_PROFILE=default \
    FEATURE_SUSFS=true FEATURE_DROIDSPACES=false FEATURE_NOMOUNT=true \
    FEATURE_IPV6_NAT_IPSET=false FEATURE_TTL=false

! grep -q '^CONFIG_SYSVIPC=y$' "$TMP_DIR/nomount-only.config"
! grep -q '^CONFIG_IP_SET_HASH_IP=y$' "$TMP_DIR/nomount-only.config"
grep -q '^CONFIG_NOMOUNT=y$' "$TMP_DIR/nomount-only.config"

if run_generator "$TMP_DIR/invalid.config" \
    KSU=bakasu FEATURE_SUSFS=false; then
    echo "Expected BakaSU/SUSFS conflict to fail" >&2
    exit 1
fi

if run_generator "$TMP_DIR/invalid-lto.config" LTO_MODE=unsupported; then
    echo "Expected unsupported LTO mode to fail" >&2
    exit 1
fi

echo "Optional feature selection matrix passed"
