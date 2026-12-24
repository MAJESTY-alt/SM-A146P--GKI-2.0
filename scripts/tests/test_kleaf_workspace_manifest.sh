#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

SOURCE_ROOT="$TMP_DIR/samsung-source"
WORKSPACE="$SOURCE_ROOT/kernel"
KERNEL_SOURCE="$SOURCE_ROOT/kernel-6.6"
STATUS_DIR="$WORKSPACE/build/kernel/kleaf/workspace_status_dir"
STAMP_SCRIPT="$WORKSPACE/build/kernel/kleaf/workspace_status_stamp.py"
MANIFEST="$WORKSPACE/kernel_device_modules-6.6/fake_manifest.xml"

mkdir -p \
    "$STATUS_DIR/include/config" \
    "$(dirname "$STAMP_SCRIPT")" \
    "$WORKSPACE/kernel_device_modules-6.6" \
    "$WORKSPACE/build" \
    "$KERNEL_SOURCE/scripts"
cp "$ROOT/kernel/kernel_device_modules-6.6/fake_manifest.xml" "$MANIFEST"
cp "$ROOT/kernel/build/kernel/kleaf/workspace_status_stamp.py" "$STAMP_SCRIPT"
cp "$ROOT/kernel-6.6/scripts/setlocalversion" "$KERNEL_SOURCE/scripts/setlocalversion"
chmod +x "$KERNEL_SOURCE/scripts/setlocalversion"
printf 'CONFIG_LOCALVERSION=-A146PXXULEZJ3-MAJESTY\n' \
    > "$STATUS_DIR/include/config/auto.conf"
printf 'EXT_MODULES=\n' > "$WORKSPACE/build/build_utils.sh"
cat > "$WORKSPACE/build/_setup_env.sh" <<'SH'
printf 'WARNING: drop unavailable external module\n'
EXT_MODULES=../kernel-6.6
printf 'EXT_MODULES=%s\n' "$EXT_MODULES"
SH

git -C "$KERNEL_SOURCE" init -q
git -C "$KERNEL_SOURCE" config user.email test@example.invalid
git -C "$KERNEL_SOURCE" config user.name "Workspace Manifest Test"
git -C "$KERNEL_SOURCE" config commit.gpgsign false
git -C "$KERNEL_SOURCE" add scripts/setlocalversion
git -C "$KERNEL_SOURCE" commit -qm "Add setlocalversion fixture

Co-authored-by: copilot-swe-agent[bot] <198982749+Copilot@users.noreply.github.com>"

run_workspace_status() {
    (
        cd "$WORKSPACE"
        env -u SOURCE_DATE_EPOCH -u KLEAF_IGNORE_MISSING_PROJECTS \
            LOCALVERSION= \
            KLEAF_REPO_MANIFEST="$MANIFEST" \
            python3 "$STAMP_SCRIPT"
    )
}

OUTPUT="$(run_workspace_status)"
grep -Fq 'STABLE_SCMVERSIONS {"../kernel-6.6": "-A146PXXULEZJ3-MAJESTY"}' \
    <<< "$OUTPUT"
SOURCE_DATE_EPOCHS="$(sed -n 's/^STABLE_SOURCE_DATE_EPOCHS //p' <<< "$OUTPUT")"
python3 - "$SOURCE_DATE_EPOCHS" <<'PY'
import json
import sys

epochs = json.loads(sys.argv[1])
assert set(epochs) == {"../kernel-6.6"}, epochs
assert epochs["../kernel-6.6"].isdigit(), epochs
PY

printf '<manifest><project name="missing" path="../missing-kernel"/></manifest>\n' \
    > "$MANIFEST"
if run_workspace_status >"$TMP_DIR/missing.stdout" 2>"$TMP_DIR/missing.stderr"; then
    echo "Missing manifest project unexpectedly passed workspace status" >&2
    exit 1
fi
grep -Fq 'Project ../missing-kernel in repo manifest does not exist on disk.' \
    "$TMP_DIR/missing.stderr"

echo "KLEAF workspace manifest paths and missing-project validation passed"
