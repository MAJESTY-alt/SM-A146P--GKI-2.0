#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SOURCE_ROOT="${1:?Usage: $0 <Samsung-source> <build-obj> <dist>}"
BUILD_OBJ="${2:?Usage: $0 <Samsung-source> <build-obj> <dist>}"
DIST="${3:?Usage: $0 <Samsung-source> <build-obj> <dist>}"
SOURCE_ROOT="$(cd "$SOURCE_ROOT" && pwd)"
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

MGK_RULES="$SOURCE_ROOT/kernel/build/bazel_mgk_rules/mgk.bzl"
[[ -f "$MGK_RULES" ]] || die "Samsung KLEAF module rules are missing: $MGK_RULES"

python3 - "$MGK_RULES" "${KLEAF_KSU_SRC:-}" "$BUILD_CONFIG_OVERLAY_REL" <<'PY'
import pathlib
import sys

rules = pathlib.Path(sys.argv[1])
ksu_src = pathlib.Path(sys.argv[2]).resolve() if sys.argv[2] else None
build_config_overlay = sys.argv[3]
text = rules.read_text()

empty_overlay_attr = "build_config_overlays = [],"
configured_overlay_attr = f'build_config_overlays = ["{build_config_overlay}"],'
if text.count(empty_overlay_attr) == 2:
    text = text.replace(empty_overlay_attr, configured_overlay_attr)
elif text.count(configured_overlay_attr) != 2:
    raise SystemExit("Expected two MGK build_config_overlays attributes")

impl_start = text.find("def _mgk_build_config_impl(ctx):")
overlay_loop = (
    "    for overlay in ctx.attr.build_config_overlays:\n"
    '        content.append(". ${ROOT_DIR}/" + overlay)\n'
)
if overlay_loop not in text:
    loop_position = text.find("    if ctx.attr.gki_mixed_build:", impl_start)
    if impl_start < 0 or loop_position < 0:
        raise SystemExit("MGK build-config implementation structure changed")
    text = text[:loop_position] + overlay_loop + text[loop_position:]

if ksu_src:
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
        goal = f'                    "KSU_SRC={ksu_src}",'
        if goal not in text[make_goals:list_end]:
            text = text[:list_end] + "\n" + goal + text[list_end:]

rules.write_text(text)
PY

mkdir -p "$BUILD_OBJ" "$DIST"
mkdir -p "$(dirname "$BUILD_CONFIG_OVERLAY")"
# Kleaf stamps Android branch and SCM metadata into kernel.release. The
# requested device release identity is supplied by the Kconfig overlay instead.
printf 'BRANCH=majesty\n' > "$BUILD_CONFIG_OVERLAY"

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

export DEVICE_MODULES_DIR
export BUILD_CONFIG="$BUILD_CONFIG_REL"
export OUT_DIR="../out/target/product/a14xm/obj/KLEAF_OBJ"
export DIST_DIR="$OUT_DIR/dist"
export DEFCONFIG_OVERLAYS="mt6833_overlay.config S96901AA1.config S96901AA1_debug.config $OVERLAY"
export PROJECT MODE

if [[ "${CONFIG_ONLY:-0}" == "1" ]]; then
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
else
    NATIVE_KLEAF_ARGS="${SANDBOX_ARGS:-}"
    if [[ "${SANDBOX:-1}" == "0" ]]; then
        NATIVE_KLEAF_ARGS="${NATIVE_KLEAF_ARGS:+$NATIVE_KLEAF_ARGS }--config=local"
    fi
    NATIVE_KLEAF_ARGS="${NATIVE_KLEAF_ARGS:+$NATIVE_KLEAF_ARGS }--nokleaf_localversion"
    (
        cd "$SOURCE_ROOT/kernel"
        SANDBOX=1 SANDBOX_ARGS="$NATIVE_KLEAF_ARGS" \
            "$DEVICE_MODULES_DIR/build.sh"
    )

    [[ -d "$KLEAF_DIST" ]] || die "KLEAF dist directory is missing: $KLEAF_DIST"

    CONFIG_FILE="$KLEAF_DIST/.config"
    if [[ ! -s "$CONFIG_FILE" ]]; then
        CONFIG_FILE="$(find -L "$KLEAF_DIST" -type f -name .config -print -quit)"
    fi
    [[ -n "$CONFIG_FILE" && -s "$CONFIG_FILE" ]] ||
        die "KLEAF did not place the resolved .config in its dist output"
    cp "$CONFIG_FILE" "$BUILD_OBJ/.config"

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
fi

[[ -s "$BUILD_OBJ/.config" ]] || die "KLEAF did not produce a kernel config"
cp "$BUILD_OBJ/.config" "$DIST/kernel.config"
