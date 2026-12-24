
#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
declare -A FILENAMES=()
COUNT=0

for release in \
    6.6.89-A146PXXSMEZK1-dirty-MAJESTY \
    6.6.127-A146PXXSMEZK1-dirty-MAJESTY; do

    KERNEL_VERSION="${release%%-*}"

    for manager in KSUN FINASU SUKISU KAZESU BAKASU; do
        filename="$(
            bash "$ROOT/scripts/resolve_anykernel_filename.sh" \
                "$manager" 12345 "$release"
        )"

        if [[ "$manager" == KAZESU ]]; then
            expected="SM-A146P-KAZESU12345-BUILT-IN-${KERNEL_VERSION}-MAJESTY.zip"
        else
            expected="SM-A146P-${manager}12345-BUILT-IN-SUSFS-${KERNEL_VERSION}-MAJESTY.zip"
        fi

        [[ "$filename" == "$expected" ]] || {
            echo "Filename mismatch" >&2
            echo "Expected: $expected" >&2
            echo "Actual:   $filename" >&2
            exit 1
        }

        [[ -z "${FILENAMES[$filename]:-}" ]] || {
            echo "Duplicate filename: $filename" >&2
            exit 1
        }

        FILENAMES[$filename]=1
        COUNT=$((COUNT + 1))
    done
done

[[ "$COUNT" -eq 10 ]]

if bash "$ROOT/scripts/resolve_anykernel_filename.sh" \
    KSUN 12345 invalid-release >/dev/null 2>&1; then
    echo "Unexpected kernel release was accepted" >&2
    exit 1
fi

echo "Ten source-specific AnyKernel filenames passed"
