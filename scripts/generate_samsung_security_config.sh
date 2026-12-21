#!/usr/bin/env bash
set -euo pipefail

OUTPUT="${1:-}"
ROOT_FLAVOR="${2:-}"

if [[ -z "$OUTPUT" || -z "$ROOT_FLAVOR" ]]; then
    echo "Usage: $0 <output-config> <root-flavor>" >&2
    exit 1
fi

case "$ROOT_FLAVOR" in
    next|finasu|sukisu|kazesu|bakasu)
        cat > "$OUTPUT" <<'EOF'
# DEFEX blocks root processes started from applications; disable for root builds.
# CONFIG_SECURITY_DEFEX is not set
# CONFIG_SECURITY_DEFEX_USER is not set
EOF
        ;;
    none)
        cat > "$OUTPUT" <<'EOF'
# Keep the platform's Samsung DEFEX protection when no root manager is selected.
CONFIG_SECURITY_DEFEX=y
CONFIG_SECURITY_DEFEX_USER=y
EOF
        ;;
    *)
        echo "ERROR: Unknown root flavor: $ROOT_FLAVOR" >&2
        exit 1
        ;;
esac
