#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
declare -A FILENAMES=()
COUNT=0

for release in \
    6.6.89-android15-8-A146PXXULEZJ3-MAJESTY \
    6.6.127-A146PXXULEZJ3-MAJESTY; do
    for manager in KSUN FINASU SUKISU KAZESU BAKASU; do
        filename="$(
            bash "$ROOT/scripts/resolve_anykernel_filename.sh" "$manager" 12345 "$release"
        )"
        [[ "$filename" == *"$release.zip" ]]
        [[ -z "${FILENAMES[$filename]:-}" ]] || {
            echo "Duplicate AnyKernel filename: $filename" >&2
            exit 1
        }
        FILENAMES[$filename]=1
        COUNT=$((COUNT + 1))
    done
done

[[ "$COUNT" -eq 10 ]]
if bash "$ROOT/scripts/resolve_anykernel_filename.sh" \
    KSUN 12345 6.6.89-android15-8-A146PXXULEZJ3-dirty-MAJESTY >/dev/null 2>&1; then
    echo "Unexpected kernel release was accepted for packaging" >&2
    exit 1
fi
echo "Ten source-specific AnyKernel filenames are unique"
