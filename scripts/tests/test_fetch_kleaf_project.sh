#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

WORKSPACE="$TMP_DIR/workspace"
REMOTE="$TMP_DIR/remote"
mkdir -p "$WORKSPACE" "$REMOTE"
git -C "$WORKSPACE" init -q
git -C "$WORKSPACE" config user.name "KLEAF fetch test"
git -C "$WORKSPACE" config user.email "kleaf-fetch-test@example.invalid"
git -C "$WORKSPACE" remote add origin https://example.invalid/main-repository
printf 'workflow checkout\n' > "$WORKSPACE/keep.txt"
git -C "$WORKSPACE" add keep.txt
git -C "$WORKSPACE" -c commit.gpgsign=false commit -qm "workflow checkout"
WORKSPACE_HEAD="$(git -C "$WORKSPACE" rev-parse HEAD)"

git -C "$REMOTE" init -q
git -C "$REMOTE" config user.name "KLEAF fetch test"
git -C "$REMOTE" config user.email "kleaf-fetch-test@example.invalid"
printf 'dependency source\n' > "$REMOTE/dependency.txt"
git -C "$REMOTE" add dependency.txt
git -C "$REMOTE" -c commit.gpgsign=false commit -qm "dependency source"
DEPENDENCY_HEAD="$(git -C "$REMOTE" rev-parse HEAD)"

source "$ROOT/scripts/fetch_kleaf_project.sh"
fetch_project "$WORKSPACE/out/vendor/project" "$REMOTE" "$DEPENDENCY_HEAD"
test "$(git -C "$WORKSPACE" rev-parse HEAD)" = "$WORKSPACE_HEAD"
test "$(git -C "$WORKSPACE" remote get-url origin)" = "https://example.invalid/main-repository"
test "$(git -C "$WORKSPACE/out/vendor/project" rev-parse HEAD)" = "$DEPENDENCY_HEAD"
test "$(cat "$WORKSPACE/out/vendor/project/dependency.txt")" = "dependency source"

mkdir -p "$WORKSPACE/out/source/external"
ln -s ../../vendor-link/project "$WORKSPACE/out/source/external/project"
fetch_project "$WORKSPACE/out/source/external/project" "$REMOTE" "$DEPENDENCY_HEAD"
test "$(git -C "$WORKSPACE" rev-parse HEAD)" = "$WORKSPACE_HEAD"
test "$(git -C "$WORKSPACE" remote get-url origin)" = "https://example.invalid/main-repository"
test "$(git -C "$WORKSPACE/out/vendor-link/project" rev-parse HEAD)" = "$DEPENDENCY_HEAD"

echo "KLEAF nested and symlinked dependency isolation passed"
