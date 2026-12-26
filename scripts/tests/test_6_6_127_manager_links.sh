#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

! grep -Fq 'cp -a "$KSU_SRC/kernel"' "$ROOT/scripts/build_ksu.sh"
grep -Fq 'scripts/ensure_manager_kernel_link.sh' "$ROOT/scripts/build_ksu.sh"

managers=(next finasu sukisu kazesu bakasu)
for manager in "${managers[@]}"; do
    source="$TMP_DIR/$manager"
    integration="$TMP_DIR/kernel/drivers/kernelsu-$manager"
    mkdir -p "$source/kernel"
    printf 'obj-y += manager.o\n' > "$source/kernel/Kbuild"

    git -C "$source" init --quiet
    git -C "$source" config user.name "Manager link test"
    git -C "$source" config user.email "manager-link@example.invalid"
    git -C "$source" remote add origin "https://example.invalid/$manager.git"
    git -C "$source" add kernel/Kbuild
    git -C "$source" -c commit.gpgsign=false commit --quiet -m "Add selected manager source"
    git -C "$source" tag "selected-$manager"
    git -C "$source" checkout --quiet --detach "selected-$manager"

    selected_commit="$(git -C "$source" rev-parse HEAD)"
    selected_ref="$(git -C "$source" describe --tags --exact-match HEAD)"
    bash "$ROOT/scripts/ensure_manager_kernel_link.sh" "$integration" "$source/kernel"

    [[ -L "$integration" ]]
    [[ "$(realpath "$integration")" == "$(realpath "$source/kernel")" ]]
    [[ "$(git -C "$integration" rev-parse --show-toplevel)" == "$(realpath "$source")" ]]
    [[ "$(git -C "$source" remote get-url origin)" == "https://example.invalid/$manager.git" ]]
    [[ "$(git -C "$source" rev-parse HEAD)" == "$selected_commit" ]]
    [[ "$(git -C "$source" describe --tags --exact-match HEAD)" == "$selected_ref" ]]
done

unexpected="$TMP_DIR/kernel/drivers/unexpected"
mkdir -p "$unexpected"
if bash "$ROOT/scripts/ensure_manager_kernel_link.sh" \
    "$unexpected" "$TMP_DIR/next/kernel" >/dev/null 2>&1; then
    echo "Manager integration unexpectedly replaced a real directory" >&2
    exit 1
fi

echo "6.6.127 manager source links preserve source Git metadata and selected refs"
