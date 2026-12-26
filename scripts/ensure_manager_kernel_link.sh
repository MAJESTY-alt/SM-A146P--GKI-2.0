#!/usr/bin/env bash
set -euo pipefail

INTEGRATION="${1:?Usage: $0 <integration-path> <manager-kernel-source>}"
SOURCE="${2:?Missing manager kernel source}"

[[ -d "$SOURCE" ]] || {
    echo "ERROR: Manager kernel source not found: $SOURCE" >&2
    exit 1
}

mkdir -p "$(dirname "$INTEGRATION")"

if [[ -L "$INTEGRATION" ]]; then
    [[ "$(realpath "$INTEGRATION")" == "$(realpath "$SOURCE")" ]] || {
        echo "ERROR: Manager integration points at an unexpected source: $INTEGRATION" >&2
        exit 1
    }
elif [[ -e "$INTEGRATION" ]]; then
    echo "ERROR: Refusing to replace non-symlink manager integration: $INTEGRATION" >&2
    exit 1
else
    relative_source="$(realpath --relative-to="$(dirname "$INTEGRATION")" "$SOURCE")"
    ln -s "$relative_source" "$INTEGRATION"
fi

[[ -L "$INTEGRATION" ]] &&
    [[ "$(realpath "$INTEGRATION")" == "$(realpath "$SOURCE")" ]] || {
        echo "ERROR: Manager source symlink verification failed: $INTEGRATION" >&2
        exit 1
    }
