
#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
WORKFLOW="$ROOT/.github/workflows/build-kernel.yml"
TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT
declare -A FILENAMES=()
COUNT=0

PACKAGE_STEP="$(sed -n '/- name: Package AnyKernel3/,/- name: Repack stock boot image/p' "$WORKFLOW")"
grep -Fq 'KERNEL_SOURCE: ${{ matrix.kernel_source }}' <<< "$PACKAGE_STEP"
grep -Fq 'unzip -p "out/dist/${AK3_FILENAME}" Image | cmp - out/dist/Image' <<< "$PACKAGE_STEP"
grep -Fq 'unzip -p "out/dist/${AK3_FILENAME}" anykernel.sh | cmp - scripts/anykernel/anykernel.sh' \
    <<< "$PACKAGE_STEP"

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

for source in 6.6.89 6.6.127; do
    package_dir="$TMP_DIR/$source"
    image="$TMP_DIR/Image-$source"
    package="$TMP_DIR/SM-A146P-$source.zip"
    mkdir -p "$package_dir"
    printf 'compiled Image for %s\n' "$source" > "$image"
    cp "$image" "$package_dir/Image"
    cp "$ROOT/scripts/anykernel/anykernel.sh" "$package_dir/anykernel.sh"
    (
        cd "$package_dir"
        zip -q "$package" Image anykernel.sh
    )
    KERNEL_SOURCE="$source" bash -euo pipefail -c '
        unzip -t "$1" >/dev/null
        unzip -p "$1" Image | cmp - "$2"
        if [[ "$KERNEL_SOURCE" == "6.6.127" ]]; then
            unzip -p "$1" anykernel.sh | cmp - "$3"
        fi
    ' bash "$package" "$image" "$ROOT/scripts/anykernel/anykernel.sh"
done

if bash "$ROOT/scripts/resolve_anykernel_filename.sh" \
    KSUN 12345 invalid-release >/dev/null 2>&1; then
    echo "Unexpected kernel release was accepted" >&2
    exit 1
fi

echo "Ten source-specific AnyKernel filenames passed"
