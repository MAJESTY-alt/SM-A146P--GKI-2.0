#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
source "$ROOT/scripts/finasu_manager_identity.sh"
TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

SOURCE_ROOT="$TMP_DIR/samsung-source"
BUILD_OBJ="$TMP_DIR/build-obj"
DIST="$TMP_DIR/dist"
OVERLAY_DIR="$SOURCE_ROOT/kernel/kernel_device_modules-6.6/kernel/configs"
mkdir -p \
    "$OVERLAY_DIR" \
    "$SOURCE_ROOT/kernel/kernel_device_modules-6.6/scripts" \
    "$SOURCE_ROOT/kernel/kernel_device_modules-6.6/kernel/kleaf" \
    "$SOURCE_ROOT/kernel/build/kernel/kleaf" \
    "$SOURCE_ROOT/kernel-6.6" \
    "$SOURCE_ROOT/kernel/tools"
printf '# test overlay\n' > "$OVERLAY_DIR/majesty-workflow.config"
printf '<manifest><project name="kernel-6.6" path="kernel-6.6"/></manifest>\n' \
    > "$SOURCE_ROOT/kernel/kernel_device_modules-6.6/fake_manifest.xml"

cat > "$SOURCE_ROOT/kernel/kernel_device_modules-6.6/scripts/gen_build_config.py" <<'PY'
import os
from pathlib import Path
import sys

output = Path("../out/target/product/a14xm/obj/KERNEL_OBJ/build.config")
output.parent.mkdir(parents=True, exist_ok=True)
Path(os.environ["FAKE_SOURCE_ROOT"], "generator.args").write_text(
    "\n".join(sys.argv[1:]) + "\n"
)
output.write_text(
    'if [ "x${GKI_BUILD_CONFIG}" == "x" ]; then\n'
    '  GKI_CHECK=unset\n'
    'fi\n'
)
PY

cat > "$SOURCE_ROOT/kernel/kernel_device_modules-6.6/kernel/kleaf/_setup_env.sh" <<'SH'
KERNEL_VERSION_NUM=6.6
ROOT_DIR="$FAKE_SOURCE_ROOT/kernel"
source "$ROOT_DIR/$BUILD_CONFIG"
[[ "$GKI_CHECK" == "unset" ]]
SH

cat > "$SOURCE_ROOT/kernel/tools/bazel" <<'SH'
#!/usr/bin/env bash
set -euo pipefail
printf '%s\n' "$@" >> "$FAKE_SOURCE_ROOT/bazel.args"
printf 'KLEAF_REPO_MANIFEST=%s\n' "$KLEAF_REPO_MANIFEST" >> "$FAKE_SOURCE_ROOT/bazel.args"
for arg in "$@"; do
    if [[ "$arg" == "cquery" ]]; then
        mkdir -p "$FAKE_SOURCE_ROOT/kernel/bazel-out/test"
        printf 'test config\n' > "$FAKE_SOURCE_ROOT/kernel/bazel-out/test/.config"
        echo "bazel-out/test"
        exit 0
    fi
done
SH
chmod +x "$SOURCE_ROOT/kernel/tools/bazel"

cat > "$SOURCE_ROOT/kernel/kernel_device_modules-6.6/build.sh" <<'SH'
#!/usr/bin/env bash
set -euo pipefail
printf '%s\n' "${SANDBOX_ARGS:-}" > "$FAKE_SOURCE_ROOT/native-kleaf-args"
printf '%s\n' "$KLEAF_REPO_MANIFEST" > "$FAKE_SOURCE_ROOT/native-kleaf-manifest"
OUT="$FAKE_SOURCE_ROOT/out/target/product/a14xm/obj/KLEAF_OBJ"
mkdir -p "$OUT/dist" "$OUT/kernel/include/config"
printf 'test config\n' > "$OUT/dist/.config"
printf 'CONFIG_ZRAM=y\nCONFIG_ZSMALLOC=y\nCONFIG_ZRAM_WRITEBACK=y\n' >> "$OUT/dist/.config"
printf 'kernel image\n' > "$OUT/dist/Image"
printf '6.6.127-test\n' > "$OUT/kernel/include/config/kernel.release"
SH
chmod +x "$SOURCE_ROOT/kernel/kernel_device_modules-6.6/build.sh"

MGK_RULES="$SOURCE_ROOT/kernel/build/bazel_mgk_rules/mgk.bzl"
mkdir -p "$(dirname "$MGK_RULES")"
cat > "$MGK_RULES" <<'BZL'
mgk_build_config(
    build_config_overlays = [],
)
mgk_build_config(
    build_config_overlays = [],
)
def _mgk_build_config_impl(ctx):
    content = []
    content.append("""
. ${ROOT_DIR}/${KERNEL_DIR}/build.config.common
. ${ROOT_DIR}/${KERNEL_DIR}/build.config.aarch64
. ${ROOT_DIR}/${KERNEL_DIR}/build.config.gki

DEVICE_MODULES_PATH="$(srctree)/$(DEVICE_MODULES_REL_DIR)"
""")
    if ctx.attr.gki_mixed_build:
        pass
kernel_build(
    name = "{}_kernel_aarch64.{}".format(name, build),
    make_goals = [
                ],
)
kernel_build(
    name = "{}.{}".format(name, build),
    make_goals = [
                ],
)
BZL

MGK_MODULES="$SOURCE_ROOT/kernel/kernel_device_modules-6.6/kernel/kleaf/mgk_64.bzl"
mkdir -p "$(dirname "$MGK_MODULES")"
cat > "$MGK_MODULES" <<'BZL'
mtk_device_modules = [
    "drivers/mm/zsmalloc.ko",
    "drivers/block/zram/zram.ko",
    "drivers/char/sec-rng.ko",
]
BZL
GKI_MODULES="$SOURCE_ROOT/kernel-6.6/modules.bzl"
cat > "$GKI_MODULES" <<'BZL'
_COMMON_GKI_MODULES_LIST = [
    "drivers/block/zram/zram.ko",
    "kernel/kheaders.ko",
    "mm/zsmalloc.ko",
]

_COMMON_UNPROTECTED_MODULES_LIST = [
    "drivers/block/zram/zram.ko",
    "mm/zsmalloc.ko",
]
BZL

export FAKE_SOURCE_ROOT="$SOURCE_ROOT"
BAZEL_DISK_CACHE="$TMP_DIR/bazel-disk-cache" \
BAZEL_REPOSITORY_CACHE="$TMP_DIR/bazel-repository-cache" \
    KLEAF_OVERLAY_NAME=majesty-workflow.config CONFIG_ONLY=1 \
    KLEAF_KSU_VERSION=33457 \
    bash "$ROOT/scripts/build_samsung_kleaf.sh" "$SOURCE_ROOT" "$BUILD_OBJ" "$DIST"
grep -Fq 'path="../kernel-6.6"' \
    "$SOURCE_ROOT/kernel/kernel_device_modules-6.6/fake_manifest.xml"
cmp -s "$ROOT/kernel/build/kernel/kleaf/workspace_status_stamp.py" \
    "$SOURCE_ROOT/kernel/build/kernel/kleaf/workspace_status_stamp.py"
grep -Fxq "KLEAF_REPO_MANIFEST=$SOURCE_ROOT/kernel/kernel_device_modules-6.6/fake_manifest.xml" \
    "$SOURCE_ROOT/bazel.args"
grep -q '^test config$' "$BUILD_OBJ/.config"
grep -Fq 'kernel_device_modules-6.6/kernel/configs/majesty-release-identity.build.config' \
    "$SOURCE_ROOT/generator.args"
grep -Fxq 'BRANCH=majesty' \
    "$OVERLAY_DIR/majesty-release-identity.build.config"
grep -Fq 'content.append("BRANCH=majesty")' "$MGK_RULES"
grep -Fxq -- '--config=stamp' "$SOURCE_ROOT/bazel.args"
grep -Fxq -- '--nokleaf_localversion' "$SOURCE_ROOT/bazel.args"
grep -Fq -- "--disk_cache=$TMP_DIR/bazel-disk-cache" "$SOURCE_ROOT/bazel.args"
grep -Fq -- "--repository_cache=$TMP_DIR/bazel-repository-cache" \
    "$SOURCE_ROOT/bazel.args"
[[ "$(grep -Fc '"KSU_VERSION=33457"' "$MGK_RULES")" == 2 ]]

mkdir -p "$SOURCE_ROOT/kernel/KernelSU/kernel"
KLEAF_OVERLAY_NAME=majesty-workflow.config \
    KLEAF_KSU_SRC="$SOURCE_ROOT/kernel/KernelSU/kernel" \
    BAZEL_REPOSITORY_CACHE="$TMP_DIR/bazel-repository-cache" \
    CONFIG_ONLY=1 \
    bash "$ROOT/scripts/build_samsung_kleaf.sh" "$SOURCE_ROOT" "$BUILD_OBJ" "$DIST"
[[ "$(grep -Fc "KSU_SRC=$SOURCE_ROOT/kernel/KernelSU/kernel" "$MGK_RULES")" == 2 ]]
! grep -q '"KSU_VERSION=33457"' "$MGK_RULES"
! grep -q 'KCFLAGS' "$MGK_RULES"

TEST_FINASU="$TMP_DIR/finasu-metadata"
mkdir -p "$TEST_FINASU/kernel"
printf 'test manager source\n' > "$TEST_FINASU/kernel/source.c"
git -C "$TEST_FINASU" init --quiet
git -C "$TEST_FINASU" config user.name "KLEAF metadata test"
git -C "$TEST_FINASU" config user.email "kleaf-metadata@example.invalid"
git -C "$TEST_FINASU" add kernel/source.c
git -C "$TEST_FINASU" -c commit.gpgsign=false commit --quiet -m "Add manager source"
git -C "$TEST_FINASU" tag v9.8.7
git -C "$TEST_FINASU" checkout --quiet --detach v9.8.7
TEST_GIT_VERSION="$(git -C "$TEST_FINASU" rev-list --count HEAD)"
TEST_KSU_VERSION="$((30000 + TEST_GIT_VERSION))"
TEST_VERSION_TAG="$(git -C "$TEST_FINASU" describe --tags --abbrev=0 | sed 's/^v//')"
TEST_VERSION_SHA="$(git -C "$TEST_FINASU" rev-parse --short=8 HEAD)"
TEST_VERSION_BRANCH="$(git -C "$TEST_FINASU" rev-parse --abbrev-ref HEAD)"
TEST_VERSION_FULL="v${TEST_VERSION_TAG}-${TEST_VERSION_SHA}@${TEST_VERSION_BRANCH}"

KLEAF_OVERLAY_NAME=majesty-workflow.config \
    KLEAF_KSU_VERSION="$TEST_KSU_VERSION" \
    KLEAF_KSU_GIT_VERSION="$TEST_GIT_VERSION" \
    KLEAF_KSU_GIT_TAG="$TEST_VERSION_TAG" \
    KLEAF_KSU_VERSION_FULL="$TEST_VERSION_FULL" \
    KLEAF_KSU_EXPECTED_SIZE2="$FINASU_MANAGER_SIGNATURE_SIZE" \
    KLEAF_KSU_EXPECTED_HASH2="$FINASU_MANAGER_SIGNATURE_HASH" \
    KLEAF_KSU_SECOND_SIGNATURE_RELEASE=1 \
    KLEAF_KSU_MANAGER_PACKAGE="$FINASU_MANAGER_PACKAGE" \
    BAZEL_REPOSITORY_CACHE="$TMP_DIR/bazel-repository-cache" \
    CONFIG_ONLY=1 \
    bash "$ROOT/scripts/build_samsung_kleaf.sh" "$SOURCE_ROOT" "$BUILD_OBJ" "$DIST"
[[ "$(grep -Fc '"KSU_GIT_VERSION_VALID=1"' "$MGK_RULES")" == 2 ]]
[[ "$(grep -Fc "\"KSU_GIT_VERSION=$TEST_GIT_VERSION\"" "$MGK_RULES")" == 2 ]]
    [[ "$(grep -Fc '"KSU_GIT_TAG=9.8.7"' "$MGK_RULES")" == 2 ]]
    [[ "$(grep -Fc '"KSU_VERSION_TAG=9.8.7"' "$MGK_RULES")" == 2 ]]
[[ "$(grep -Fc "\"KSU_VERSION_FULL=$TEST_VERSION_FULL\"" "$MGK_RULES")" == 2 ]]
    [[ "$(grep -Fc "\"KSU_EXPECTED_SIZE2=$FINASU_MANAGER_SIGNATURE_SIZE\"" "$MGK_RULES")" == 2 ]]
    [[ "$(grep -Fc "\"KSU_EXPECTED_HASH2=$FINASU_MANAGER_SIGNATURE_HASH\"" "$MGK_RULES")" == 2 ]]
    [[ "$(grep -Fc '"KSU_SECOND_SIGNATURE_RELEASE=1"' "$MGK_RULES")" == 2 ]]
    [[ "$(grep -Fc "\"KSU_MANAGER_PACKAGE=$FINASU_MANAGER_PACKAGE\"" "$MGK_RULES")" == 2 ]]

    KLEAF_OVERLAY_NAME=majesty-workflow.config \
        KLEAF_KSU_VERSION="$TEST_KSU_VERSION" \
        KLEAF_KSU_GIT_VERSION="$TEST_GIT_VERSION" \
        KLEAF_KSU_GIT_TAG="$TEST_VERSION_TAG" \
        BAZEL_REPOSITORY_CACHE="$TMP_DIR/bazel-repository-cache" \
        CONFIG_ONLY=1 \
        bash "$ROOT/scripts/build_samsung_kleaf.sh" "$SOURCE_ROOT" "$BUILD_OBJ" "$DIST"
    [[ "$(grep -Fc '"KSU_GIT_VERSION_VALID=1"' "$MGK_RULES")" == 2 ]]
    [[ "$(grep -Fc "\"KSU_GIT_VERSION=$TEST_GIT_VERSION\"" "$MGK_RULES")" == 2 ]]
    [[ "$(grep -Fc '"KSU_GIT_TAG=9.8.7"' "$MGK_RULES")" == 2 ]]
    ! grep -q '"KSU_VERSION_TAG=' "$MGK_RULES"
    ! grep -q '"KSU_VERSION_FULL=' "$MGK_RULES"
    ! grep -q '"KSU_EXPECTED_HASH2=' "$MGK_RULES"

cat > "$BUILD_OBJ/.config" <<'CONFIG'
CONFIG_ZRAM=y
CONFIG_ZSMALLOC=y
CONFIG_ZRAM_WRITEBACK=y
CONFIG_LOCALVERSION="6.6.127"
# CONFIG_LOCALVERSION_AUTO is not set
CONFIG
BAZEL_DISK_CACHE="$TMP_DIR/bazel-disk-cache" \
BAZEL_REPOSITORY_CACHE="$TMP_DIR/bazel-repository-cache" \
SANDBOX=0 \
    KLEAF_OVERLAY_NAME=majesty-workflow.config CONFIG_ONLY=0 \
    bash "$ROOT/scripts/build_samsung_kleaf.sh" "$SOURCE_ROOT" "$BUILD_OBJ" "$DIST"
! grep -Eq '"KSU_(GIT_VERSION|GIT_VERSION_VALID|VERSION_FULL)=' "$MGK_RULES"
grep -Fq -- '--config=local --nokleaf_localversion' \
    "$SOURCE_ROOT/native-kleaf-args"
grep -Fxq "$SOURCE_ROOT/kernel/kernel_device_modules-6.6/fake_manifest.xml" \
    "$SOURCE_ROOT/native-kleaf-manifest"
grep -q '^kernel image$' "$DIST/Image"
grep -q '^6.6.127-test$' "$DIST/kernel.release"
grep -q '^test config$' "$DIST/kernel.config"
grep -Fq '# MAJESTY: built-in ZRAM/ZSMALLOC are supplied by vmlinux, not module staging.' "$MGK_MODULES"
! grep -Fq '"drivers/mm/zsmalloc.ko"' "$MGK_MODULES"
! grep -Fq '"drivers/block/zram/zram.ko"' "$MGK_MODULES"
grep -Fq '"drivers/char/sec-rng.ko"' "$MGK_MODULES"
grep -Fq '# MAJESTY: built-in ZRAM/ZSMALLOC are supplied by vmlinux, not module staging.' "$GKI_MODULES"
! sed -n '/_COMMON_GKI_MODULES_LIST = \[/,/^]/p' "$GKI_MODULES" |
    grep -Eq '"(drivers/block/zram/zram|mm/zsmalloc)\.ko"'
grep -Fq '"kernel/kheaders.ko"' "$GKI_MODULES"
grep -Fq '"drivers/block/zram/zram.ko"' "$GKI_MODULES" # ABI unprotected list is not a module-output request.
grep -Fq -- "--disk_cache=$TMP_DIR/bazel-disk-cache" "$SOURCE_ROOT/native-kleaf-args"
grep -Fq -- "--repository_cache=$TMP_DIR/bazel-repository-cache" "$SOURCE_ROOT/native-kleaf-args"
grep -Eq -- '--jobs=[0-9]+' "$SOURCE_ROOT/native-kleaf-args"

echo "Samsung KLEAF output normalization passed"
