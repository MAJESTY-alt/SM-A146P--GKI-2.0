#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCRIPT_STARTED=$SECONDS
SOURCE_ROOT="${1:?Usage: $0 <Samsung-source> <build-obj> <dist>}"
BUILD_OBJ="${2:?Usage: $0 <Samsung-source> <build-obj> <dist>}"
DIST="${3:?Usage: $0 <Samsung-source> <build-obj> <dist>}"
SOURCE_ROOT="$(cd "$SOURCE_ROOT" && pwd)"
BAZEL_REPOSITORY_CACHE="${BAZEL_REPOSITORY_CACHE:-$ROOT/out/bazel-repository-cache}"
DEVICE_MODULES_DIR="kernel_device_modules-6.6"
PROJECT="mgk_64_k66"
MODE="user"
KLEAF_OUT="$SOURCE_ROOT/out/target/product/a14xm/obj/KLEAF_OBJ"
KLEAF_DIST="$KLEAF_OUT/dist"
BUILD_CONFIG_REL="../out/target/product/a14xm/obj/KERNEL_OBJ/build.config"
BUILD_CONFIG="$SOURCE_ROOT/kernel/$BUILD_CONFIG_REL"
OVERLAY="${KLEAF_OVERLAY_NAME:?KLEAF_OVERLAY_NAME is required}"
BUILD_CONFIG_OVERLAY_NAME="majesty-release-identity.build.config"
BUILD_CONFIG_OVERLAY_REL="$DEVICE_MODULES_DIR/kernel/configs/$BUILD_CONFIG_OVERLAY_NAME"
BUILD_CONFIG_OVERLAY="$SOURCE_ROOT/kernel/$BUILD_CONFIG_OVERLAY_REL"

die() {
    printf 'ERROR: %s\n' "$*" >&2
    exit 1
}

report_stage() {
    bash "$ROOT/scripts/record_build_stage.sh" "$1" "$2"
}

[[ -s "$SOURCE_ROOT/kernel/$DEVICE_MODULES_DIR/kernel/configs/$OVERLAY" ]] ||
    die "KLEAF workflow overlay is missing: $OVERLAY"
[[ -x "$SOURCE_ROOT/kernel/tools/bazel" ]] ||
    die "Samsung KLEAF Bazel launcher is missing"
[[ -f "$SOURCE_ROOT/kernel/$DEVICE_MODULES_DIR/scripts/gen_build_config.py" ]] ||
    die "Samsung KLEAF build-config generator is missing"
# The cloned Samsung source manifest assumes a different KLEAF workspace layout.
[[ -f "$ROOT/kernel/$DEVICE_MODULES_DIR/fake_manifest.xml" ]] ||
    die "KLEAF workspace manifest is missing: $ROOT/kernel/$DEVICE_MODULES_DIR/fake_manifest.xml"
[[ -f "$ROOT/kernel/build/kernel/kleaf/workspace_status_stamp.py" ]] ||
    die "KLEAF workspace status script is missing"
cp "$ROOT/kernel/$DEVICE_MODULES_DIR/fake_manifest.xml" \
    "$SOURCE_ROOT/kernel/$DEVICE_MODULES_DIR/fake_manifest.xml"
cp "$ROOT/kernel/build/kernel/kleaf/workspace_status_stamp.py" \
    "$SOURCE_ROOT/kernel/build/kernel/kleaf/workspace_status_stamp.py"
export KLEAF_REPO_MANIFEST="$SOURCE_ROOT/kernel/$DEVICE_MODULES_DIR/fake_manifest.xml"

omit_builtin_zram_modules() {
    local config="$BUILD_OBJ/.config"
    local device_modules="$SOURCE_ROOT/kernel/$DEVICE_MODULES_DIR/kernel/kleaf/mgk_64.bzl"
    local gki_modules="$SOURCE_ROOT/kernel-6.6/modules.bzl"

    [[ -s "$config" ]] || die "Resolved kernel config is missing: $config"
    [[ -s "$device_modules" ]] || die "KLEAF device module list is missing: $device_modules"
    [[ -s "$gki_modules" ]] || die "KLEAF GKI module list is missing: $gki_modules"
    for symbol in ZRAM ZSMALLOC ZRAM_WRITEBACK; do
        grep -Fxq "CONFIG_${symbol}=y" "$config" ||
            die "Built-in ZRAM staging requires CONFIG_${symbol}=y"
    done

    python3 - "$device_modules" "$gki_modules" <<'PY'
from pathlib import Path
import re
import sys

def remove_module_outputs(path, anchor, entries, marker):
    text = path.read_text()
    if text.count(anchor) != 1:
        raise SystemExit(f"KLEAF module list structure changed: {path} ({anchor})")
    start = text.index(anchor)
    end = text.index("\n]", start) + 2
    block = text[start:end]

    if marker in block:
        if any(f'"{entry}"' in block for entry in entries):
            raise SystemExit(f"Built-in ZRAM marker conflicts with module outputs in {path}")
        return

    for entry in entries:
        pattern = rf"^[ \t]*{re.escape(chr(34) + entry + chr(34))},?[ \t]*\n"
        block, count = re.subn(pattern, "", block, flags=re.MULTILINE)
        if count != 1:
            raise SystemExit(
                f"Expected exactly one {entry} entry in {path}, found {count}"
            )

    text = text[:start] + f"{marker}\n" + block + text[end:]
    path.write_text(text)

remove_module_outputs(
    Path(sys.argv[1]),
    "mtk_device_modules = [",
    ("drivers/mm/zsmalloc.ko", "drivers/block/zram/zram.ko"),
    "# MAJESTY: built-in ZRAM/ZSMALLOC are supplied by vmlinux, not module staging.",
)
remove_module_outputs(
    Path(sys.argv[2]),
    "_COMMON_GKI_MODULES_LIST = [",
    ("drivers/block/zram/zram.ko", "mm/zsmalloc.ko"),
    "# MAJESTY: built-in ZRAM/ZSMALLOC are supplied by vmlinux, not module staging.",
)
PY
}

RELEASE_BRANCH=majesty
mkdir -p "$(dirname "$BUILD_CONFIG_OVERLAY")"
# Kleaf stamps Android branch and SCM metadata into kernel.release. The
# requested device release identity is supplied by the Kconfig overlay instead.
printf 'BRANCH=%s\n' "$RELEASE_BRANCH" > "$BUILD_CONFIG_OVERLAY"

MGK_RULES="$SOURCE_ROOT/kernel/build/bazel_mgk_rules/mgk.bzl"
[[ -f "$MGK_RULES" ]] || die "Samsung KLEAF module rules are missing: $MGK_RULES"

python3 - "$MGK_RULES" "${KLEAF_KSU_SRC:-}" "$RELEASE_BRANCH" \
    "${KLEAF_KSU_VERSION:-}" "${KLEAF_KSU_GIT_VERSION:-}" \
    "${KLEAF_KSU_VERSION_FULL:-}" "${KLEAF_KSU_GIT_TAG:-}" \
    "${KLEAF_KSU_EXPECTED_SIZE2:-}" "${KLEAF_KSU_EXPECTED_HASH2:-}" \
    "${KLEAF_KSU_SECOND_SIGNATURE_RELEASE:-}" \
    "${KLEAF_KSU_MANAGER_PACKAGE:-}" <<'PY'
import json
import pathlib
import re
import sys

rules = pathlib.Path(sys.argv[1])
ksu_src = pathlib.Path(sys.argv[2]).resolve() if sys.argv[2] else None
release_branch = sys.argv[3]
ksu_version = sys.argv[4]
ksu_git_version = sys.argv[5]
ksu_version_full = sys.argv[6]
ksu_git_tag = sys.argv[7]
ksu_expected_size2 = sys.argv[8]
ksu_expected_hash2 = sys.argv[9]
ksu_second_signature_release = sys.argv[10]
ksu_manager_package = sys.argv[11]
text = rules.read_text()

if bool(ksu_git_version) != bool(ksu_git_tag):
    raise SystemExit("KLEAF manager Git version and tag must be supplied together")
if ksu_git_version and not ksu_git_version.isdecimal():
    raise SystemExit("KLEAF manager Git version must be numeric")
if ksu_git_tag and not re.fullmatch(r"[A-Za-z0-9._/@+-]+", ksu_git_tag):
    raise SystemExit("KLEAF manager Git tag is not safe to embed")
if ksu_version_full and (
    not re.fullmatch(r"[A-Za-z0-9._/@+-]+", ksu_version_full)
    or "@" not in ksu_version_full
):
    raise SystemExit("FinaSU KLEAF full version is not safe to embed")
if bool(ksu_expected_size2) != bool(ksu_expected_hash2):
    raise SystemExit("KLEAF second manager signature size and hash must be supplied together")
if ksu_expected_size2 and not re.fullmatch(r"0x[0-9a-fA-F]+", ksu_expected_size2):
    raise SystemExit("KLEAF second manager signature size must be hexadecimal")
if ksu_expected_hash2 and not re.fullmatch(r"[0-9a-f]{64}", ksu_expected_hash2):
    raise SystemExit("KLEAF second manager signature hash must be lowercase SHA-256")
if ksu_second_signature_release and ksu_second_signature_release != "1":
    raise SystemExit("KLEAF second manager signature release marker must be 1")
if ksu_second_signature_release and not ksu_expected_hash2:
    raise SystemExit("KLEAF second manager signature release marker has no signature")
if ksu_manager_package and not re.fullmatch(r"[A-Za-z0-9_.]+", ksu_manager_package):
    raise SystemExit("KLEAF manager package name is not safe to embed")

impl_start = text.find("def _mgk_build_config_impl(ctx):")
branch_assignment = f'    content.append("BRANCH={release_branch}")\n'
if branch_assignment not in text:
    branch_position = text.find("    if ctx.attr.gki_mixed_build:", impl_start)
    if impl_start < 0 or branch_position < 0:
        raise SystemExit("MGK build-config implementation structure changed")
    text = text[:branch_position] + branch_assignment + text[branch_position:]

markers = (
    'name = "{}_kernel_aarch64.{}".format(name, build),',
    'name = "{}.{}".format(name, build),',
)
for marker in markers:
    target = text.find(marker)
    if target < 0:
        raise SystemExit(f"KLEAF kernel target not found: {marker}")
    make_goals = text.find("make_goals = [", target)
    if make_goals < 0:
        raise SystemExit(f"KLEAF make_goals not found after: {marker}")
    list_end = text.find("\n                ],", make_goals)
    if list_end < 0:
        raise SystemExit(f"KLEAF make_goals list is malformed after: {marker}")
    block = text[make_goals:list_end]
    block = "\n".join(
        line for line in block.split("\n")
        if not re.match(
            r'^[ \t]*"KSU_(?:SRC|VERSION|VERSION_FULL|GIT_VERSION|GIT_VERSION_VALID|'
            r'GIT_TAG|EXPECTED_SIZE2|EXPECTED_HASH2|SECOND_SIGNATURE_RELEASE|MANAGER_PACKAGE)=',
            line,
        )
    )
    goal_lines = []
    if ksu_src:
        goal = f'                    "KSU_SRC={ksu_src}",'
        goal_lines.append(goal)
    if ksu_version:
        goal = f'                    "KSU_VERSION={ksu_version}",'
        goal_lines.append(goal)
    if ksu_git_version:
        goal_lines.extend((
            "                    " + json.dumps("KSU_GIT_VERSION_VALID=1") + ",",
            "                    " + json.dumps(f"KSU_GIT_VERSION={ksu_git_version}") + ",",
            "                    " + json.dumps(f"KSU_GIT_TAG={ksu_git_tag}") + ",",
        ))
    if ksu_version_full:
        goal_lines.append(
            "                    " + json.dumps(f"KSU_VERSION_FULL={ksu_version_full}") + ","
        )
        goal_lines.append(
            "                    " + json.dumps(f"KSU_VERSION_TAG={ksu_git_tag}") + ","
        )
    if ksu_expected_size2:
        goal_lines.extend((
            "                    " + json.dumps(f"KSU_EXPECTED_SIZE2={ksu_expected_size2}") + ",",
            "                    " + json.dumps(f"KSU_EXPECTED_HASH2={ksu_expected_hash2}") + ",",
        ))
    if ksu_second_signature_release:
        goal_lines.append(
            "                    " + json.dumps(
                f"KSU_SECOND_SIGNATURE_RELEASE={ksu_second_signature_release}"
            ) + ","
        )
    if ksu_manager_package:
        goal_lines.append(
            "                    " + json.dumps(f"KSU_MANAGER_PACKAGE={ksu_manager_package}") + ","
        )
    block += ("\n" if block else "") + "\n".join(goal_lines)
    text = text[:make_goals] + block + text[list_end:]

rules.write_text(text)
PY

mkdir -p "$BUILD_OBJ" "$DIST"

CONFIG_GENERATION_STARTED=$SECONDS
(
    cd "$SOURCE_ROOT/kernel"
    python3 "$DEVICE_MODULES_DIR/scripts/gen_build_config.py" \
        --kernel-defconfig mediatek-bazel_defconfig \
        --kernel-defconfig-overlays \
        "mt6833_overlay.config S96901AA1.config S96901AA1_debug.config $OVERLAY" \
        --kernel-build-config-overlays "$BUILD_CONFIG_OVERLAY_REL" \
        -m "$MODE" \
        -o "$BUILD_CONFIG_REL"
)
report_stage "KLEAF build config generation" "$((SECONDS - CONFIG_GENERATION_STARTED))"

export DEVICE_MODULES_DIR
export BUILD_CONFIG="$BUILD_CONFIG_REL"
export OUT_DIR="../out/target/product/a14xm/obj/KLEAF_OBJ"
export DIST_DIR="$OUT_DIR/dist"
export DEFCONFIG_OVERLAYS="mt6833_overlay.config S96901AA1.config S96901AA1_debug.config $OVERLAY"
export PROJECT MODE

if [[ "${CONFIG_ONLY:-0}" == "1" ]]; then
    KLEAF_SETUP_STARTED=$SECONDS
    (
        cd "$SOURCE_ROOT/kernel"
        # Samsung's native build.sh uses `set -e`, not `set -u`. Its generated
        # build.config checks optional variables such as GKI_BUILD_CONFIG
        # before assigning them, so source the native environment accordingly.
        set +u
        source "$DEVICE_MODULES_DIR/kernel/kleaf/_setup_env.sh"
        set -u

        BAZEL_OUT_ARGS=(
            "--output_user_root=$OUT_DIR"
            "--output_base=$OUT_DIR/bazel/output_user_root/output_base"
        )
        BAZEL_ARGS=(
            --config=stamp
            --nokleaf_localversion
            "--repo_manifest=$SOURCE_ROOT/kernel/$DEVICE_MODULES_DIR/fake_manifest.xml"
            --experimental_writable_outputs
            --noenable_bzlmod
            "--//build/bazel_mgk_rules:kernel_version=${KERNEL_VERSION_NUM}"
        )
        if [[ -n "${BAZEL_DISK_CACHE:-}" ]]; then
            mkdir -p "$BAZEL_DISK_CACHE"
            BAZEL_ARGS+=(
                "--disk_cache=$BAZEL_DISK_CACHE"
            )
        fi
        mkdir -p "$BAZEL_REPOSITORY_CACHE"
        BAZEL_ARGS+=("--repository_cache=$BAZEL_REPOSITORY_CACHE")
        CONFIG_TARGET="//$DEVICE_MODULES_DIR:${PROJECT}_kernel_aarch64.${MODE}_config"

        ./tools/bazel "${BAZEL_OUT_ARGS[@]}" build \
            "${BAZEL_ARGS[@]}" "$CONFIG_TARGET"

        CONFIG_PATH="$(
            ./tools/bazel "${BAZEL_OUT_ARGS[@]}" cquery \
                "${BAZEL_ARGS[@]}" --output=files "$CONFIG_TARGET" |
                head -n 1
        )"
        [[ -n "$CONFIG_PATH" ]] || die "KLEAF config target did not expose an output directory"
        [[ "$CONFIG_PATH" = /* ]] || CONFIG_PATH="$SOURCE_ROOT/kernel/$CONFIG_PATH"
        if [[ -d "$CONFIG_PATH" ]]; then
            CONFIG_PATH="$CONFIG_PATH/.config"
        fi
        [[ -s "$CONFIG_PATH" ]] || die "KLEAF config output is missing: $CONFIG_PATH"
        cp "$CONFIG_PATH" "$BUILD_OBJ/.config"
        CONFIG_DIR="${CONFIG_PATH%/.config}"
        RELEASE_FILE="$CONFIG_DIR/include/config/kernel.release"
        if [[ -s "$RELEASE_FILE" ]]; then
            cp "$RELEASE_FILE" "$DIST/kernel.release"
        fi
    )
    report_stage "KLEAF/Bazel configuration setup" "$((SECONDS - KLEAF_SETUP_STARTED))"
else
    omit_builtin_zram_modules

    KLEAF_SETUP_STARTED=$SECONDS
    NATIVE_KLEAF_ARGS="${SANDBOX_ARGS:-}"
    if [[ -n "${BAZEL_DISK_CACHE:-}" ]]; then
        mkdir -p "$BAZEL_DISK_CACHE"
        NATIVE_KLEAF_ARGS="${NATIVE_KLEAF_ARGS:+$NATIVE_KLEAF_ARGS }--disk_cache=$BAZEL_DISK_CACHE"
    fi
    mkdir -p "$BAZEL_REPOSITORY_CACHE"
    NATIVE_KLEAF_ARGS="${NATIVE_KLEAF_ARGS:+$NATIVE_KLEAF_ARGS }--repository_cache=$BAZEL_REPOSITORY_CACHE"
    KLEAF_JOBS="${KLEAF_JOBS:-$(nproc)}"
    NATIVE_KLEAF_ARGS="${NATIVE_KLEAF_ARGS:+$NATIVE_KLEAF_ARGS }--jobs=$KLEAF_JOBS"
    if [[ "${SANDBOX:-1}" == "0" ]]; then
        NATIVE_KLEAF_ARGS="${NATIVE_KLEAF_ARGS:+$NATIVE_KLEAF_ARGS }--config=local"
    fi
    NATIVE_KLEAF_ARGS="${NATIVE_KLEAF_ARGS:+$NATIVE_KLEAF_ARGS }--nokleaf_localversion"
    report_stage "KLEAF/Bazel setup" "$((SECONDS - KLEAF_SETUP_STARTED))"
    KLEAF_BUILD_STARTED=$SECONDS
    (
        cd "$SOURCE_ROOT/kernel"
        if [[ -n "${KLEAF_KSU_VERSION:-}" ]]; then
            printf 'KLEAF root version argument: %s\n' "$KLEAF_KSU_VERSION"
        fi
        if [[ -n "${KLEAF_KSU_GIT_VERSION:-}" ]]; then
            printf 'KLEAF root Git version argument: %s\n' "$KLEAF_KSU_GIT_VERSION"
            printf 'KLEAF root Git tag argument: %s\n' "$KLEAF_KSU_GIT_TAG"
        fi
        SANDBOX=1 SANDBOX_ARGS="$NATIVE_KLEAF_ARGS" \
            "$DEVICE_MODULES_DIR/build.sh"
    ) 2>&1 | tee "$DIST/kleaf-build.log"
    report_stage "KLEAF compile, link/BTF, and module staging" \
        "$((SECONDS - KLEAF_BUILD_STARTED))"

    [[ -d "$KLEAF_DIST" ]] || die "KLEAF dist directory is missing: $KLEAF_DIST"

    CONFIG_FILE="$KLEAF_DIST/.config"
    if [[ ! -s "$CONFIG_FILE" ]]; then
        CONFIG_FILE="$(find -L "$KLEAF_DIST" -type f -name .config -print -quit)"
    fi
    [[ -n "$CONFIG_FILE" && -s "$CONFIG_FILE" ]] ||
        die "KLEAF did not place the resolved .config in its dist output"
    cp "$CONFIG_FILE" "$BUILD_OBJ/.config"

    IMAGE_STARTED=$SECONDS
    IMAGE_FILE="$KLEAF_DIST/Image"
    if [[ -s "$IMAGE_FILE" ]]; then
        cp "$IMAGE_FILE" "$DIST/Image"
    else
        IMAGE_FILE="$(
            find -L "$KLEAF_DIST" -type f \( -name Image.lz4 -o -name Image.gz \) -print -quit
        )"
        [[ -n "$IMAGE_FILE" ]] || die "KLEAF dist output contains no kernel Image"
        case "$IMAGE_FILE" in
            *.lz4) lz4 -d -f "$IMAGE_FILE" "$DIST/Image" ;;
            *.gz) gzip -dc "$IMAGE_FILE" > "$DIST/Image" ;;
        esac
    fi

    for image in Image.gz Image.lz4; do
        IMAGE_FILE="$(
            find -L "$KLEAF_DIST" -type f -name "$image" -print -quit
        )"
        if [[ -n "$IMAGE_FILE" ]]; then
            cp "$IMAGE_FILE" "$DIST/$image"
        fi
    done

    RELEASE_FILE="$(
        find -L "$KLEAF_OUT" -type f -path '*/include/config/kernel.release' -print -quit
    )"
    if [[ -s "$RELEASE_FILE" ]]; then
        cp "$RELEASE_FILE" "$DIST/kernel.release"
    elif [[ ! -s "$DIST/kernel.release" ]]; then
        die "KLEAF did not produce include/config/kernel.release"
    fi
    cp "$BUILD_OBJ/.config" "$DIST/kernel.config"

    SYSTEM_MAP="$(
        find -L "$KLEAF_DIST" -type f -name System.map -print -quit
    )"
    [[ -z "$SYSTEM_MAP" ]] || cp "$SYSTEM_MAP" "$DIST/System.map"
    report_stage "KLEAF image and artifact normalization" "$((SECONDS - IMAGE_STARTED))"
fi

[[ -s "$BUILD_OBJ/.config" ]] || die "KLEAF did not produce a kernel config"
cp "$BUILD_OBJ/.config" "$DIST/kernel.config"
report_stage "KLEAF orchestration" "$((SECONDS - SCRIPT_STARTED))"
