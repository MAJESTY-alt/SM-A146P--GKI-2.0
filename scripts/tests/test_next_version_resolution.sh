#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

ORIGIN="$TMP_DIR/origin.git"
SOURCE="$TMP_DIR/kernel/KernelSU-Next"
mkdir -p "$(dirname "$SOURCE")"
git init --bare --quiet "$ORIGIN"
git clone --quiet "$ORIGIN" "$SOURCE"
mkdir -p "$SOURCE/manager"
git -C "$SOURCE" config user.name "KernelSU-Next version test"
git -C "$SOURCE" config user.email "ksun-version@example.invalid"
git -C "$SOURCE" checkout -q -b dev
cat > "$SOURCE/manager/build.gradle.kts" <<'GRADLE'
fun getVersionCode(): Int {
    val major = 1
    return major * 30000 + commitCount
}
GRADLE
printf 'base one\n' > "$SOURCE/version.txt"
git -C "$SOURCE" add version.txt
git -C "$SOURCE" add manager/build.gradle.kts
git -C "$SOURCE" -c commit.gpgsign=false commit --quiet -m "Add first base commit"
printf 'base two\n' >> "$SOURCE/version.txt"
git -C "$SOURCE" add version.txt
git -C "$SOURCE" -c commit.gpgsign=false commit --quiet -m "Add second base commit"
git -C "$SOURCE" tag v3.4.2
git -C "$SOURCE" push --quiet origin dev --tags
git -C "$SOURCE" checkout -q -b dev-susfs
printf 'feature commit\n' > "$SOURCE/feature.txt"
git -C "$SOURCE" add feature.txt
git -C "$SOURCE" -c commit.gpgsign=false commit --quiet -m "Add feature commit"
git -C "$SOURCE" push --quiet origin dev-susfs

MANAGER_INFO="$(
    KERNEL_DIR="$TMP_DIR/kernel" \
        bash "$ROOT/scripts/resolve_manager_version.sh" "$TMP_DIR" next
)"
VERSION=""
GIT_VERSION=""
GIT_TAG=""
FULL_VERSION=""
VERSION_NAME=""
while IFS='=' read -r key value; do
    case "$key" in
        ROOT_VERSION) VERSION="$value" ;;
        ROOT_GIT_VERSION) GIT_VERSION="$value" ;;
        ROOT_GIT_TAG) GIT_TAG="$value" ;;
        ROOT_VERSION_FULL) FULL_VERSION="$value" ;;
        ROOT_VERSION_NAME) VERSION_NAME="$value" ;;
    esac
done <<< "$MANAGER_INFO"

[[ "$GIT_VERSION" == 2 ]]
[[ "$VERSION" == 30002 ]]
[[ "$GIT_TAG" == v3.4.2 ]]
[[ "$FULL_VERSION" == "$GIT_TAG" ]]
[[ "$VERSION_NAME" == "$GIT_TAG-0-g$(git -C "$SOURCE" rev-parse --short=8 origin/dev)" ]]

echo "KernelSU-Next Kbuild version metadata resolved from the selected base commit"
