#!/usr/bin/env bash
set -euo pipefail

if [[ $# -ne 2 ]]; then
    echo "Usage: $0 <stage-name> <duration-seconds>" >&2
    exit 2
fi

stage="$1"
duration="$2"
[[ "$duration" =~ ^[0-9]+$ ]] || {
    echo "Invalid stage duration: $duration" >&2
    exit 2
}
[[ "$stage" != *$'\t'* && "$stage" != *$'\n'* ]] || {
    echo "Stage name cannot contain tabs or newlines" >&2
    exit 2
}

printf 'BUILD_STAGE name="%s" duration_seconds=%s\n' "$stage" "$duration"
if [[ -n "${BUILD_TIMINGS_FILE:-}" ]]; then
    mkdir -p "$(dirname "$BUILD_TIMINGS_FILE")"
    printf '%s\t%s\n' "$stage" "$duration" >> "$BUILD_TIMINGS_FILE"
fi
